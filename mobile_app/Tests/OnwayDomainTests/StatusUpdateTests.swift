import XCTest
@testable import OnwayDomain

/// 状态更新与历史事件测试。
/// 来源：mock orders/status_200.json + W4 §3.6
final class StatusUpdateTests: XCTestCase {

    private func makeOrder(status: OrderStatus, carrierId: String? = "U-0002") -> OrderSummary {
        OrderSummary(
            orderId: "ORD-1", requestId: "REQ-1", status: status,
            hasCandidates: true, carrierId: carrierId, senderId: "U-0001",
            createdAt: Date(timeIntervalSince1970: 1_764_000_000),
            suggestedPrice: Money(cents: 2400)
        )
    }

    // MARK: - 历史事件记录流转的正确性

    func testHistoryEventCapturesTransition() {
        let event = StatusHistoryEvent(
            orderId: "ORD-1",
            fromStatus: .accepted,
            toStatus: .pickedUp,
            actorId: "U-0002",
            at: Date(),
            note: "Picked up at KL Sentral locker"
        )
        XCTAssertEqual(event.fromStatus, .accepted)
        XCTAssertEqual(event.toStatus, .pickedUp)
        XCTAssertEqual(event.actorId, "U-0002", "必须记录操作者（NFR-10 可审计）")
        XCTAssertNotNil(event.note)
    }

    func testHistoryEventTransitionMustBeLegal() {
        // 历史事件描述的流转本身必须是合法的
        let legalEvent = StatusHistoryEvent(
            orderId: "ORD-1", fromStatus: .inTransit, toStatus: .delivered,
            actorId: "U-0002", at: Date()
        )
        XCTAssertNoThrow(try OrderStateMachine.validate(
            from: legalEvent.fromStatus, to: legalEvent.toStatus))

        // 非法流转的历史事件不该被产出
        let illegalEvent = StatusHistoryEvent(
            orderId: "ORD-1", fromStatus: .delivered, toStatus: .pending,
            actorId: "U-0002", at: Date()
        )
        XCTAssertThrowsError(try OrderStateMachine.validate(
            from: illegalEvent.fromStatus, to: illegalEvent.toStatus),
            "终态回流的历史事件不该存在")
    }

    // MARK: - StatusUpdateResult 结构

    func testStatusUpdateResultCarriesBothOrderAndHistory() {
        let order = makeOrder(status: .pickedUp)
        let event = StatusHistoryEvent(
            orderId: "ORD-1", fromStatus: .accepted, toStatus: .pickedUp,
            actorId: "U-0002", at: Date()
        )
        let result = StatusUpdateResult(order: order, historyEvent: event)

        XCTAssertEqual(result.order.status, .pickedUp)
        XCTAssertEqual(result.historyEvent.toStatus, .pickedUp)
        // 关键：结果里的订单状态必须和历史的 toStatus 一致
        XCTAssertEqual(result.order.status, result.historyEvent.toStatus,
            "订单状态与历史事件的目标状态必须一致，否则数据错位")
    }

    // MARK: - 承运方推进的完整链路

    func testCarrierProgressionChainIsLegal() {
        // ACCEPTED → PICKED_UP → IN_TRANSIT → DELIVERED 必须一路合法
        var current = OrderStatus.accepted
        let chain: [OrderStatus] = [.pickedUp, .inTransit, .delivered]

        for next in chain {
            XCTAssertNoThrow(
                try OrderStateMachine.validate(from: current, to: next),
                "\(current.rawValue) → \(next.rawValue) 应当合法"
            )
            // 每一步都必须由被指派承运方触发
            let t = OrderStateMachine.Transition(from: current, to: next)
            XCTAssertEqual(OrderStateMachine.authority(for: t), .assignedCarrierOnly)
            current = next
        }
        XCTAssertEqual(current, .delivered)
    }

    // MARK: - 状态更新不得越权

    func testSenderCannotAdvanceStatus() {
        // 寄件方不能触发 PICKED_UP / IN_TRANSIT / DELIVERED
        for to in [OrderStatus.pickedUp, .inTransit, .delivered] {
            let t = OrderStateMachine.Transition(from: .accepted, to: to)
            XCTAssertEqual(OrderStateMachine.authority(for: t), .assignedCarrierOnly,
                "寄件方不得触发 \(to.rawValue)")
        }
    }

    func testCarrierCannotCancel() {
        // 承运方的唯一「退出」是不接受。接受之后没有取消路径。
        for from in [OrderStatus.accepted, .pickedUp, .inTransit] {
            let cancel = OrderStateMachine.Transition(from: from, to: .cancelled)
            if OrderStateMachine.isLegal(from: from, to: .cancelled) {
                XCTAssertEqual(OrderStateMachine.authority(for: cancel), .senderOnly,
                    "取消只能由寄件方触发，承运方无退出路径")
            }
        }
    }
}
