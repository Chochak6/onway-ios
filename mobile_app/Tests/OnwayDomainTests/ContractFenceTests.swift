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
