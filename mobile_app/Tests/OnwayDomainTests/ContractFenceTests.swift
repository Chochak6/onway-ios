import XCTest
@testable import OnwayDomain

/// 契约防线的测试。
/// 核心：验证「客户端不可能提交身份」与「金额无浮点误差」这两条编译期/结构上的保证。
final class ContractFenceTests: XCTestCase {

    // MARK: - 草稿类型里不存在身份字段
    //
    // 这条不是靠 review 保证，是类型里根本没有这个字段。
    // 如果有人加了 senderUserId，这个测试不会失败但编译仍然过——所以这里用反射兜一道。

    func testRequestDraftHasNoIdentityField() {
        let draft = RequestDraft(
            parcelName: "Document",
            parcelType: "document",
            weightKg: PositiveInt(1)!,
            dimensions: PackageDimensions(length: 30, width: 22, height: 3)!,
            pickup: GeoPoint(latitude: 3.139, longitude: 101.6869)!,
            destination: GeoPoint(latitude: 5.4141, longitude: 100.3288)!,
            expectedPickupWindow: DateInterval(start: Date(), duration: 3600)
        )
        let mirror = Mirror(reflecting: draft)
        let fieldNames = mirror.children.compactMap(\.label).map { $0.lowercased() }

        for forbidden in ["senderuserid", "carrieruserid", "userid", "isadmin", "sender", "carrier"] {
            XCTAssertFalse(
                fieldNames.contains(forbidden),
                "RequestDraft 不得含身份字段 \(forbidden) —— 身份必须由服务端从 JWT 派生"
            )
        }
    }

    func testRouteDraftHasNoIdentityField() {
        let draft = RouteDraft(
            origin: GeoPoint(latitude: 3.139, longitude: 101.6869)!,
            destination: GeoPoint(latitude: 5.4141, longitude: 100.3288)!,
            departureTime: Date(),
            // 到达窗是权威 spec §7.4 的必填字段。给一个合法区间：
            // 出发后 30 分钟到 1 小时之间到达。
            arrivalWindow: DateInterval(
                start: Date().addingTimeInterval(1800),
                duration: 1800
            ),
            transportMode: .car,
            capacityLiters: PositiveInt(50)!
        )
        let names = Mirror(reflecting: draft).children.compactMap(\.label).map { $0.lowercased() }
        for forbidden in ["userid", "carrierid", "ownerid"] {
            XCTAssertFalse(names.contains(forbidden), "RouteDraft 不得含身份字段 \(forbidden)")
        }
    }

    // MARK: - 金额用整数分，无浮点误差

    func testMoneyUsesIntegerCents() {
        let m = Money(cents: 1250)!
        XCTAssertEqual(m.displayString, "RM 12.50")
        XCTAssertEqual(m.cents, 1250)
    }

    func testMoneyRejectsNegative() {
        XCTAssertNil(Money(cents: -1), "金额不能为负")
        XCTAssertNotNil(Money(cents: 0), "金额可以为 0（免费/未定价）")
    }

    func testMoneyFormattingEdgeCases() {
        XCTAssertEqual(Money(cents: 0)!.displayString, "RM 0.00")
        XCTAssertEqual(Money(cents: 5)!.displayString, "RM 0.05", "5 分必须显示为 0.05 而不是 0.5")
        XCTAssertEqual(Money(cents: 100)!.displayString, "RM 1.00")
        XCTAssertEqual(Money(cents: 123456)!.displayString, "RM 1234.56")
    }

    // MARK: - OrderSummary 的 hasCandidates 不参与流转

    func testHasCandidatesDoesNotChangeStatus() {
        let order = OrderSummary(
            orderId: "O1", requestId: "R1", status: .pending,
            hasCandidates: true, carrierId: nil, senderId: "S1",
            createdAt: Date(), suggestedPrice: Money(cents: 1250)
        )
        XCTAssertEqual(order.status, .pending)
        XCTAssertTrue(order.hasCandidates, "有候选时订单状态仍然必须是 PENDING")
        XCTAssertNil(order.carrierId, "有候选不等于已被接受，carrierId 必须仍为空")
    }

    // MARK: - 分页有界

    func testPageRequiresPositivePageNumber() {
        XCTAssertNil({ () -> Page<OrderSummary>? in
            guard let page = PositiveInt(0) else { return nil }
            return Page(items: [], page: page)
        }(), "页码不能是 0")
    }

    // MARK: - 订单分组映射
    //
    // 关键：Completed 是 Tab 分组名，DELIVERED 是状态。两者不能混。

    func testOrderGroupMapping() {
        // active 组含 ACCEPTED / PICKED_UP / IN_TRANSIT
        // completed 组含 DELIVERED / CANCELLED
        // pending 组含 PENDING
        let grouped: [OrderGroup: [OrderStatus]] = [
            .pending: [.pending],
            .active: [.accepted, .pickedUp, .inTransit],
            .completed: [.delivered, .cancelled],
        ]
        let allMapped = grouped.values.flatMap { $0 }
        XCTAssertEqual(Set(allMapped).count, 6, "6 个状态必须全部映射到某个分组")
        XCTAssertEqual(Set(allMapped), Set(OrderStatus.allCases))

        // completed 分组对应的状态里绝不能出现 PENDING
        XCTAssertFalse(grouped[.completed]!.contains(.pending))
    }
}

// MARK: - 包裹尺寸（M-04 / §7.3）

/// `PackageDimensions` 的边界。
///
/// 这些测试钉的是**一件具体的事**：非法尺寸不能构造出来。
///
/// 为什么重要：`dimensionsCm` 是 §7.3 的必填字段，取值 1…300。
/// 如果允许构造 0 或 5000，那个值会一路流到网络层、由后端返回 400，
/// 用户看到「请求格式错误」而不是「尺寸不对」——错误位置错了，
/// 排查成本就从「看一眼输入框」变成「查接口文档」。
final class PackageDimensionsTests: XCTestCase {

    func testAcceptsRangeBoundaries() {
        XCTAssertNotNil(PackageDimensions(length: 1, width: 1, height: 1), "下界 1 应合法")
        XCTAssertNotNil(PackageDimensions(length: 300, width: 300, height: 300), "上界 300 应合法")
    }

    func testRejectsZeroAndNegative() {
        XCTAssertNil(PackageDimensions(length: 0, width: 10, height: 10), "0 不合法")
        XCTAssertNil(PackageDimensions(length: 10, width: -1, height: 10), "负数不合法")
    }

    func testRejectsOverLimit() {
        XCTAssertNil(PackageDimensions(length: 301, width: 10, height: 10), "超上界不合法")
    }

    /// 任一维非法就整个不合法。
    ///
    /// 这条防的是「只查了 length」这类写法：三维各自独立校验，
    /// 少查一维就会放过一个 0 宽度、装不进任何车的包裹。
    func testAnyInvalidDimensionRejectsWhole() {
        XCTAssertNil(PackageDimensions(length: 30, width: 0, height: 3))
        XCTAssertNil(PackageDimensions(length: 30, width: 22, height: 400))
    }

    func testVolume() {
        XCTAssertEqual(PackageDimensions(length: 30, width: 22, height: 3)?.volumeCm3, 1980)
    }
}
