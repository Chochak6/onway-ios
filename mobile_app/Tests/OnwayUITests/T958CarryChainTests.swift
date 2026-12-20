import XCTest
import OnwayDomain
import OnwayData
@testable import OnwayUI
import OnwayUIKit

/// T958（二轮验收 T951 的 Carrier 链缺陷修复）：
///   P1-1 接受任务必须成功（列表数据源 = `fetchAvailableRequests`，可接受项可被 `acceptRequest` 接受）
///   P1-2 接受成功 → 进 29 进度（`.carryOrderProgress`，且状态从 accepted 起步、可经订单仓储推进到 delivered）
///   P1-3 全部接受后 27 列表空 → 30 空态（真实数据驱动）
///   P2-A 27 顶部路线 = 刚发布的 `carryOrderDraft`（不再硬编码 Pavilion KL / Perodua Bezza）
///   P2-B 时间段模式 Step4/浮卡显示「最早 – 最晚」窗口（`.exact` 保持单时刻）
final class T958CarryChainTests: XCTestCase {

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/OnwayUITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // mobile_app
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func pendingQuery() -> OrderQuery {
        OrderQuery(relationship: .all, group: .pending, page: PositiveInt(1)!, pageSize: PositiveInt(50)!)
    }

    // MARK: - P1-1 / P1-3 · 数据源与 acceptRequest 同源

    /// 仓储 seed 里只有他人发的 `REQ-SEED-4` 可接；接受成功，之后可接列表为空（→ 30 空态）。
    func testSeededRequestRepositoryOnlyOffersAcceptableOtherSenderRequest() async throws {
        let repo = RequestRepositoryMock.seeded()
        let before = try await repo.fetchAvailableRequests(pendingQuery())
        XCTAssertEqual(before.items.map(\.requestId), ["REQ-SEED-4"], "可接列表只应出现他人发的 PENDING 请求（自己的 REQ-SEED-1..3 不可接）")

        let accepted = try await repo.acceptRequest(id: before.items[0].requestId)
        XCTAssertEqual(accepted.orderId, "REQ-SEED-4", "列表里的 id 必须就是 acceptRequest 认的 id")
        XCTAssertEqual(accepted.status, .accepted)

        let after = try await repo.fetchAvailableRequests(pendingQuery())
        XCTAssertTrue(after.items.isEmpty, "接受成功后该请求不再是 PENDING → 27 列表为空 → 30 空态（真实数据驱动）")
    }

    /// HomeView：`.carryAvailable` 不再硬编码 GP-2614 / GP-2609 两条任务 + 写死路线；改为从仓储拉。
    func testHomeViewCarryAvailableIsDataDriven() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")

        XCTAssertFalse(home.contains("id: \"GP-2614\""), "27 任务卡不得再硬编码 GP-2614")
        XCTAssertFalse(home.contains("id: \"GP-2609\""), "27 任务卡不得再硬编码 GP-2609")
        XCTAssertFalse(home.contains("summary: \"Pavilion KL → Mid Valley\""), "27 顶部路线不得再写死")
        XCTAssertFalse(home.contains("Perodua Bezza"), "27 顶部副行不得再写死")

        XCTAssertTrue(home.contains("requests.fetchAvailableRequests("), "列表必须从仓储 fetchAvailableRequests 取（与 acceptRequest 同源）")
        XCTAssertTrue(home.contains("@State private var carryAvailableState: CarryAvailableState = .loading"), "列表状态：loading / loaded / failed")
        XCTAssertTrue(home.contains(".task { await loadCarryAvailable() }"), "进 27 时拉可接任务（每次重进重拉 → 接受后回来是空态）")
        XCTAssertTrue(home.contains("onRetry: { Task { await loadCarryAvailable() } }"), "失败态重试也走同一 loader")
        XCTAssertTrue(home.contains("CarryAvailableView(\n                state: carryAvailableState"), "27 状态传给 CarryAvailableView（loaded(jobs: []) → 30 空态）")
        XCTAssertTrue(home.contains("onChangeRoute: {\n                    segmentState = .carry\n                    path.removeAll()\n                }"), "空态「更换路线」回承运主页（既有 onReplace 接线保留）")
        XCTAssertTrue(home.contains("acceptState = .idle\n                    acceptingRequestId = nil\n                    path.append(.carryTaskDetail(id))"),
                      "点任务卡先清上一单的接受态，再进 28")
    }

    // MARK: - P1-2 · 接受成功 → 29 进度

    func testAcceptSuccessNavigatesToOrderProgress() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")

        // confirmAccept 里：不再跳 orderDetail；改为登记 + 状态 accepted + 替换成 .carryOrderProgress。
        let start = try XCTUnwrap(home.range(of: "private func confirmAccept(requestId: String) {")?.lowerBound)
        let end = try XCTUnwrap(home.range(of: "private func retryAccept()", range: start..<home.endIndex)?.lowerBound)
        let body = home[start..<end]

        XCTAssertTrue(body.contains("registerAcceptedOrderForProgress(accepted)"), "接单成功要把它登记进订单仓储（否则 29 推进 updateStatus notFound）")
        XCTAssertTrue(body.contains("advancedStatusByOrder[accepted.orderId] = accepted.status"), "进度页状态必须从 accepted 起步（不是样例的 inTransit）")
        XCTAssertTrue(body.contains("path[path.count - 1] = .carryOrderProgress(accepted.orderId)"), "接单成功 → 替换 28 的 destination 为 29 进度页（返回即回 27）")
        XCTAssertTrue(body.contains("path.append(.carryOrderProgress(accepted.orderId))"), "兜底：若 28 不在栈顶也 append 进度页")
        XCTAssertFalse(body.contains("path.append(.orderDetail(accepted.orderId))"), "不得再跳去订单详情（T951：29 进度无入口）")
        XCTAssertFalse(body.contains("path.append(.carryAvailable)"), "接单成功不该退回列表")
        XCTAssertTrue(body.contains("catch AppError.conflict"), "409 被抢语义保留")
        XCTAssertTrue(body.contains("acceptState = .takenByOther"))
        XCTAssertTrue(body.contains("acceptState = .gone"), "404 gone 语义保留")
    }

    /// 未登记的 REQ-SEED-4 在订单仓储里 updateStatus 会 notFound；登记（同 HomeView 的 seed）后
    /// accepted → pickedUp → inTransit → delivered 全链可推进，fetchOrderDetail 查得到（进度页刷新用）。
    func testAcceptedOrderProgressAdvancesThroughOrderRepository() async throws {
        let orders = OrderRepositoryMock() // 默认不认识 REQ-SEED-4（正是 T951 P1-1 的第二段缺口）
        do {
            _ = try await orders.updateStatus(id: "REQ-SEED-4", to: .pickedUp, remark: nil)
            XCTFail("未登记的接单不该能推进 —— 说明这个测试没守住 register 的必要性")
        } catch AppError.notFound {
            // 预期
        } catch {
            XCTFail("未登记应 notFound，实际 \(error)")
        }

        // HomeView.registerAcceptedOrderForProgress 的同一写法。
        orders.seed(OrderSummary(
            orderId: "REQ-SEED-4",
            requestId: "REQ-SEED-4",
            status: .accepted,
            hasCandidates: false,
            carrierId: "U-a1b2c3d4",
            senderId: "U-other-seed",
            createdAt: Date(),
            suggestedPrice: nil
        ))

        var latest: OrderStatus = .accepted
        for next in [OrderStatus.pickedUp, .inTransit, .delivered] {
            let result = try await orders.updateStatus(id: "REQ-SEED-4", to: next, remark: nil)
            XCTAssertEqual(result.order.status, next, "进度应能逐级推进到 \(next.rawValue)")
            latest = result.order.status
        }
        XCTAssertEqual(latest, .delivered, "29 完成态可达")

        let detail = try await orders.fetchOrderDetail(id: "REQ-SEED-4")
        XCTAssertEqual(detail.status, .delivered, "29 冲突刷新（fetchOrderDetail）能查到这单")
    }

    func testRegisterAcceptedOrderSeedsOrderRepositoryMock() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        let start = try XCTUnwrap(home.range(of: "private func registerAcceptedOrderForProgress(")?.lowerBound)
        let end = try XCTUnwrap(home.range(of: "private func progressJob(for orderNumber: String)", range: start..<home.endIndex)?.lowerBound)
        let body = home[start..<end]
        XCTAssertTrue(body.contains("guard let mock = orders as? OrderRepositoryMock else { return }"))
        XCTAssertTrue(body.contains("mock.seed(OrderSummary("))
        XCTAssertTrue(body.contains("orderId: accepted.orderId"))
        XCTAssertTrue(body.contains("status: accepted.status"))
        XCTAssertTrue(body.contains("carrierId: accepted.carrierId"))
        XCTAssertTrue(body.contains("senderId: accepted.senderId"))
    }

    // MARK: - P2-A · 27 顶部路线 = 刚发布路线

    func testCarryAvailableRouteUsesPublishedDraft() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        let start = try XCTUnwrap(home.range(of: "private var carryAvailableRoute: CarryCurrentRoute")?.lowerBound)
        let end = try XCTUnwrap(home.range(of: "private func carryAvailableJob(for summary: OrderSummary)", range: start..<home.endIndex)?.lowerBound)
        let block = home[start..<end]
        XCTAssertTrue(block.contains("CarryOrderDisplay.routeLine(\n            origin: carryOrderDraft.origin,\n            destination: carryOrderDraft.destination\n        )"),
                      "summary = 起点 → 终点（取刚发布草稿）")
        XCTAssertTrue(block.contains("CarryOrderDisplay.departureText(carryOrderDraft)"), "detail 出发时间取草稿（时间段含范围）")
        // T968：车型改为「类型 · 档位」（设计 27），断言随之更新但强度不降：必须仍取草稿。
        XCTAssertTrue(
            block.contains("CarryOrderDisplay.vehicleSummaryText(")
                && block.contains("type: carryOrderDraft.vehicleType")
                && block.contains("size: carryOrderDraft.vehicleSize"),
            "detail 车型取草稿（类型 · 档位）"
        )
        XCTAssertTrue(block.contains("CarryCurrentRoute(summary: summary, detail: detail)"))

        let homeCase = try XCTUnwrap(home.range(of: "case .carryAvailable:")?.lowerBound)
        let tail = home[homeCase...].prefix(900)
        XCTAssertTrue(tail.contains("state: carryAvailableState"), "27 用 carryAvailableState（loadCarryAvailable 里 route = carryAvailableRoute）")
    }

    // MARK: - P2-B · 时间段模式显示「最早 – 最晚」窗口

    private func fixedDate(day: Int, hour: Int, minute: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")!
        return cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testDepartureTextShowsWindowRangeOnlyInWindowMode() {
        var draft = CarryOrderDraft()
        let earliest = fixedDate(day: 15, hour: 9)
        let latest = fixedDate(day: 18, hour: 12)

        draft.timeMode = .window
        draft.earliest = earliest
        draft.latest = latest
        let range = CarryOrderDisplay.departureText(draft)
        XCTAssertTrue(range.contains(CarryOrderDisplay.dateTimeText(earliest)), "窗口要含最早时刻：\(range)")
        XCTAssertTrue(range.contains(CarryOrderDisplay.dateTimeText(latest)), "窗口要含最晚时刻：\(range)")
        XCTAssertTrue(range.contains("–"), "窗口用区间分隔：\(range)")
        XCTAssertNotEqual(range, CarryOrderDisplay.dash)

        draft.timeMode = .exact
        draft.exact = earliest
        XCTAssertEqual(CarryOrderDisplay.departureText(draft), CarryOrderDisplay.dateTimeText(earliest), ".exact 保持单时刻（设计 25 原样）")

        draft.timeMode = .window
        draft.latest = nil
        XCTAssertEqual(CarryOrderDisplay.departureText(draft), CarryOrderDisplay.dateTimeText(earliest), "缺最晚时回退只显示最早（不造半截区间）")
    }

    func testStep4AndMatchingCardUseDepartureText() throws {
        let step3 = try source("Sources/OnwayUI/Carry/CarryOrderStep3View.swift")
        XCTAssertTrue(step3.contains("static func departureText(_ draft: CarryOrderDraft) -> String"), "CarryOrderDisplay 新增 departureText")
        XCTAssertTrue(step3.contains("value: CarryOrderDisplay.departureText(draft)"), "Step4 出发时间行走 departureText（时间段 → 窗口）")
        XCTAssertFalse(step3.contains("value: CarryOrderDisplay.dateTimeText(CarryOrderDisplay.departureMoment(draft))"), "Step4 不再只显示最早时刻")

        let card = try source("Sources/OnwayUI/Carry/CarryMatchingCard.swift")
        XCTAssertTrue(card.contains("if draft.timeMode == .window"), "浮卡按时间段模式分支")
        XCTAssertTrue(card.contains("let range = CarryOrderDisplay.departureText(draft)"), "浮卡 detail 用窗口文本")
        XCTAssertTrue(card.contains("String(format: L10n.text(\"carry.order.matching.departingAt\"), range)"), "浮卡沿用既有 departingAt 本地化模板")
    }
}
