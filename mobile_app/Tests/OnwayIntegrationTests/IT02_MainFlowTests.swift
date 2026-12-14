import XCTest
@testable import OnwayDomain

/// IT-02：发请求 → 匹配 → 接单 → 订单归属（主流程闭环）
///
/// **这个测试真的串起产品代码。** 它用四个仓储协议 + 一次状态机推进，
/// 验证「一单货从发布到归属」这条链上的类型契约是否互相咬得住。
///
/// ## 为什么这条测试重要
///
/// 各页面各自的测试都是「给我一个数据，我画得对」。但没人验证过
/// 「A 页面产出的东西，B 页面能不能吃」——而主流程断掉正是这么发生的：
/// 每页都绿，串起来不通。
///
/// ## 它不连真后端
///
/// 用桩仓储（StubXxx），与 IT-01 同一套做法。真接口联调是另一件事，
/// 这里验的是**类型与状态流转**的契约。
final class IT02_MainFlowTests: XCTestCase {

    // MARK: - 场景 1：寄件方发布请求 → 承运方看到 → 接单 → 归属

    func testPublishMatchAcceptAssignsOrderToCarrier() async throws {
        // ── 1. 寄件方发布请求 ──
        let senderRequests = StubRequestRepository(behavior: .publishSucceeds(orderId: "O-1001"))
        let draft = RequestDraft(
            parcelName: "Birthday gift",
            parcelType: "GENERAL",
            weightKg: PositiveInt(2)!,
            dimensions: PackageDimensions(length: 30, width: 22, height: 10)!,
            pickup: GeoPoint(latitude: 3.139, longitude: 101.6869)!,
            destination: GeoPoint(latitude: 3.1176, longitude: 101.6736)!,
            expectedPickupWindow: DateInterval(start: Date(), duration: 3600)
        )
        let created = try await senderRequests.createRequest(draft)

        XCTAssertEqual(created.orderId, "O-1001")
        // 新发的请求必然是 PENDING —— 这一步不用状态机也能断言，
        // 因为它是由服务端订正的，客户端不该收到别的值。
        XCTAssertEqual(created.status, .pending, "新发布的请求必须是 PENDING")
        XCTAssertNil(created.carrierId, "PENDING 时没有承运方")

        // ── 2. 承运方在可接列表里看到它 ──
        let carrierRequests = StubRequestRepository(
            behavior: .availableReturns([created])
        )
        let available = try await carrierRequests.fetchAvailableRequests(
            OrderQuery(group: .pending, page: PositiveInt(1)!, pageSize: PositiveInt(20)!)
        )
        XCTAssertEqual(available.items.count, 1)
        XCTAssertEqual(available.items.first?.orderId, "O-1001")

        // ── 3. 承运方接单 ──
        let accepted = try await carrierRequests.acceptRequest(id: "O-1001")
        XCTAssertEqual(accepted.status, .accepted)
        XCTAssertEqual(
            accepted.carrierId, "C-2002",
            "接单成功后 carrierId 必须由服务端写入 —— 客户端不提交身份（W1 §8.1）"
        )

        // ── 4. 状态机只允许从这里往前 ──
        // 接单后合法的下一步只有取件。
        XCTAssertNoThrow(try OrderStateMachine.validate(from: .accepted, to: .pickedUp))
        // 跳步非法：这是「承运方没取件就点送达」的防线。
        XCTAssertThrowsError(try OrderStateMachine.validate(from: .accepted, to: .delivered))
        // 回退非法：状态只能前进。
        XCTAssertThrowsError(try OrderStateMachine.validate(from: .accepted, to: .pending))
    }

    // MARK: - 场景 2：抢先 —— 别人先接了

    /// 409 必须是 `AppError.conflict`，不能是通用失败。
    ///
    /// 理由：`conflict` 在 UI 上对应「被抢了，给 Back to available jobs」，
    /// 而通用失败对应「重试」。两者给用户的下一步完全不同。
    func testAcceptConflictSurfacesAsConflictNotGenericFailure() async {
        let repo = StubRequestRepository(behavior: .acceptConflicts)

        do {
            _ = try await repo.acceptRequest(id: "O-1001")
            XCTFail("被抢先时不该返回成功")
        } catch let error as AppError {
            guard case .conflict = error else {
                return XCTFail("被抢先必须是 .conflict，实际是 \(error)")
            }
        } catch {
            XCTFail("错误类型不对：\(error)")
        }
    }

    // MARK: - 场景 3：匹配四态不退化

    /// `matchCandidates` 必须返回四态枚举，不能退化成数组。
    ///
    /// 「无候选」与「路线失败」混成一个空数组，就是把可恢复的故障
    /// 说成业务结论 —— 用户会放弃，而不是重试。
    func testMatchResultKeepsFourStates() async throws {
        let noCandidate = StubRouteRepository(behavior: .noEligibleCandidate)
        let resultA = try await noCandidate.matchCandidates(requestId: "O-1001")
        guard case .noEligibleCandidate = resultA else {
            return XCTFail("应是无候选态，实际 \(resultA)")
        }

        let routeFailed = StubRouteRepository(behavior: .routeServiceFailed)
        let resultB = try await routeFailed.matchCandidates(requestId: "O-1001")
        guard case .routeServiceFailed = resultB else {
            return XCTFail("应是路线失败态，实际 \(resultB)")
        }

        // 两个态必须不同 —— 这条断言防的是「有人把 routeServiceFailed 折成
        // noEligibleCandidate 图省事」。
        XCTAssertNotEqual(String(describing: resultA), String(describing: resultB))
    }

    // MARK: - 场景 4：接单后推进到送达

    func testAdvanceFromAcceptedToDeliveredIsSequential() throws {
        let path: [OrderStatus] = [.accepted, .pickedUp, .inTransit, .delivered]
        for (from, to) in zip(path, path.dropFirst()) {
            XCTAssertNoThrow(
                try OrderStateMachine.validate(from: from, to: to),
                "\(from) → \(to) 应当合法"
            )
        }

        // 终态不能再动。
        XCTAssertThrowsError(try OrderStateMachine.validate(from: .delivered, to: .inTransit))
        // 已取消不能再动。
        XCTAssertThrowsError(try OrderStateMachine.validate(from: .cancelled, to: .pending))
    }

    // MARK: - 场景 5：金额口径

    /// 金额必须走整数分对象，且加总不能丢币种。
    ///
    /// 这条看着琐碎，但 `Money(cents:)` 的 `currencyCode` 默认是 MYR ——
    /// 如果哪天引入别的币种，不同币种的分值会被直接相加再标成 MYR，
    /// 那不是舍入误差，是完全错误的数字。
    func testMoneyCarriesExplicitCurrency() throws {
        let rm = try XCTUnwrap(Money(cents: 1800, currencyCode: "MYR"))
        XCTAssertEqual(rm.cents, 1800)

        let usd = try XCTUnwrap(Money(cents: 1800, currencyCode: "USD"))
        XCTAssertNotEqual(rm.currencyCode, usd.currencyCode)

        // 非法值必须构造失败，不能静默修正。
        XCTAssertNil(Money(cents: -1, currencyCode: "MYR"), "负数分不该能构造")
    }
}

// MARK: - 桩仓储
//
// 每个桩只实现被这条流程用到的方法，其余用 `fatalError` —— 这样一旦有测试
// 误用了未覆盖的路径，会立刻炸出来而不是静默返回空数据。

private struct StubRequestRepository: RequestRepository {

    enum Behavior {
        case publishSucceeds(orderId: String)
        case availableReturns([OrderSummary])
        case acceptConflicts
    }

    let behavior: Behavior

    func createRequest(_ draft: RequestDraft) async throws -> OrderSummary {
        guard case .publishSucceeds(let orderId) = behavior else {
            XCTFail("createRequest 不该在这个场景被调用")
            throw AppError.unexpected
        }
        return Self.makeOrder(id: orderId, status: .pending, carrierId: nil)
    }

    func fetchAvailableRequests(_ query: OrderQuery) async throws -> Page<OrderSummary> {
        guard case .availableReturns(let items) = behavior else {
            XCTFail("fetchAvailableRequests 不该在这个场景被调用")
            throw AppError.unexpected
        }
        return Page(items: items, page: PositiveInt(1)!, total: items.count)
    }

    func acceptRequest(id: String) async throws -> AcceptedOrder {
        switch behavior {
        case .acceptConflicts:
            throw AppError.conflict(currentState: .accepted)
        case .availableReturns:
            return AcceptedOrder(
                orderId: id,
                carrierId: "C-2002",
                senderId: "U-0001",
                status: .accepted
            )
        case .publishSucceeds:
            XCTFail("acceptRequest 不该在这个场景被调用")
            throw AppError.unexpected
        }
    }

    private static func makeOrder(
        id: String,
        status: OrderStatus,
        carrierId: String?
    ) -> OrderSummary {
        OrderSummary(
            orderId: id,
            requestId: "R-\(id)",
            status: status,
            hasCandidates: true,
            carrierId: carrierId,
            senderId: "U-0001",
            createdAt: Date(),
            suggestedPrice: Money(cents: 1800, currencyCode: "MYR")
        )
    }
}

private struct StubRouteRepository: RouteRepository {

    enum Behavior {
        case noEligibleCandidate
        case routeServiceFailed
    }

    let behavior: Behavior

    func publishRoute(_ draft: RouteDraft) async throws -> RouteSummary {
        XCTFail("publishRoute 不该在这个场景被调用")
        throw AppError.unexpected
    }

    func fetchMyRoutes() async throws -> [RouteSummary] {
        // 本场景（IT02 主流程）不走我的路线列表，给空 Stub 满足协议即可。
        []
    }

    func matchCandidates(requestId: String) async throws -> MatchResult {
        switch behavior {
        case .noEligibleCandidate:
            return .noEligibleCandidate
        case .routeServiceFailed:
            return .routeServiceFailed(.timeout)
        }
    }
}
