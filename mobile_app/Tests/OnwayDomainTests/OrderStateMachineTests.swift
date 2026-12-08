import XCTest
@testable import OnwayDomain

/// 状态机流转表 —— 36 格全覆盖。
///
/// 要求来源：W4 §3.4 + DOMAIN-SKELETON §1.3
/// 只测合法路径不算完成，必须 6×6 逐格。
final class OrderStateMachineTests: XCTestCase {

    // MARK: - 36 格全覆盖

    /// 与 W4 §3.4 逐条对应的 6 个合法对。
    private let expectedLegal: Set<String> = [
        "PENDING→ACCEPTED",
        "PENDING→CANCELLED",
        "ACCEPTED→PICKED_UP",
        "ACCEPTED→CANCELLED",
        "PICKED_UP→IN_TRANSIT",
        "IN_TRANSIT→DELIVERED",
    ]

    func testAllThirtySixTransitions() {
        var legalCount = 0
        var illegalCount = 0

        for from in OrderStatus.allCases {
            for to in OrderStatus.allCases {
                let key = "\(from.rawValue)→\(to.rawValue)"
                let legal = OrderStateMachine.isLegal(from: from, to: to)
                let expected = expectedLegal.contains(key)

                XCTAssertEqual(
                    legal, expected,
                    "格 \(key) 判定错误：期望 \(expected)，实际 \(legal)"
                )

                if legal { legalCount += 1 } else { illegalCount += 1 }
            }
        }

        // 6 合法 + 30 非法 = 36 格。这两个数字写死，防止有人悄悄放开流转。
        XCTAssertEqual(legalCount, 6, "合法对必须正好 6 个")
        XCTAssertEqual(illegalCount, 30, "非法对必须正好 30 个")
        XCTAssertEqual(legalCount + illegalCount, 36, "必须覆盖全部 36 格")
    }

    // MARK: - 终态不可流出

    func testTerminalStatesHaveNoOutgoingTransitions() {
        for terminal in [OrderStatus.delivered, .cancelled] {
            for to in OrderStatus.allCases {
                XCTAssertFalse(
                    OrderStateMachine.isLegal(from: terminal, to: to),
                    "终态 \(terminal.rawValue) 不应能流转到 \(to.rawValue)"
                )
            }
        }
    }

    // MARK: - 跳步必须被拒

    func testSkippingStatesIsIllegal() {
        XCTAssertFalse(OrderStateMachine.isLegal(from: .pending, to: .pickedUp))
        XCTAssertFalse(OrderStateMachine.isLegal(from: .pending, to: .inTransit))
        XCTAssertFalse(OrderStateMachine.isLegal(from: .pending, to: .delivered))
        XCTAssertFalse(OrderStateMachine.isLegal(from: .accepted, to: .inTransit))
        XCTAssertFalse(OrderStateMachine.isLegal(from: .accepted, to: .delivered))
    }

    // MARK: - 运输中不可取消（货已在路上）

    func testCannotCancelOncePickedUp() {
        XCTAssertFalse(OrderStateMachine.isLegal(from: .pickedUp, to: .cancelled))
        XCTAssertFalse(OrderStateMachine.isLegal(from: .inTransit, to: .cancelled))
        XCTAssertFalse(OrderStateMachine.isLegal(from: .delivered, to: .cancelled))
    }

    // MARK: - validate 的错误类型

    func testValidateThrowsCorrectError() {
        XCTAssertThrowsError(try OrderStateMachine.validate(from: .pending, to: .pending)) { error in
            XCTAssertEqual(error as? TransitionError, .sameState(.pending))
        }
        XCTAssertThrowsError(try OrderStateMachine.validate(from: .delivered, to: .pending)) { error in
            XCTAssertEqual(error as? TransitionError, .fromTerminal(.delivered))
        }
        XCTAssertThrowsError(try OrderStateMachine.validate(from: .pending, to: .delivered)) { error in
            XCTAssertEqual(error as? TransitionError, .illegal(from: .pending, to: .delivered))
        }
        // 合法流转不抛错
        XCTAssertNoThrow(try OrderStateMachine.validate(from: .pending, to: .accepted))
    }

    // MARK: - 权威归属

    func testOnlySenderCanCancel() {
        let cancel = OrderStateMachine.Transition(from: .pending, to: .cancelled)
        XCTAssertEqual(OrderStateMachine.authority(for: cancel), .senderOnly)

        let cancelAfterAccept = OrderStateMachine.Transition(from: .accepted, to: .cancelled)
        XCTAssertEqual(OrderStateMachine.authority(for: cancelAfterAccept), .senderOnly)
    }

    func testCarrierControlsProgressTransitions() {
        for to in [OrderStatus.pickedUp, .inTransit, .delivered] {
            for from in OrderStatus.allCases where OrderStateMachine.isLegal(from: from, to: to) {
                let t = OrderStateMachine.Transition(from: from, to: to)
                XCTAssertEqual(
                    OrderStateMachine.authority(for: t), .assignedCarrierOnly,
                    "\(from.rawValue)→\(to.rawValue) 必须只能由被指派承运方触发"
                )
            }
        }
    }

    func testAcceptanceIsNotRestrictedToSender() {
        let accept = OrderStateMachine.Transition(from: .pending, to: .accepted)
        XCTAssertEqual(OrderStateMachine.authority(for: accept), .eligibleNonOwner)
    }

    // MARK: - 反序列化：未知字符串必须失败，不得降级

    func testUnknownStatusFailsToDecode() {
        let json = "\"MATCHED\"".data(using: .utf8)!
        XCTAssertThrowsError(
            try JSONDecoder().decode(OrderStatus.self, from: json),
            "MATCHED 不是合法状态，反序列化必须失败而不是降级成默认值"
        )
    }

    func testLegacyCompletedNameFailsToDecode() {
        let json = "\"COMPLETED\"".data(using: .utf8)!
        XCTAssertThrowsError(
            try JSONDecoder().decode(OrderStatus.self, from: json),
            "COMPLETED 已废弃，应为 DELIVERED"
        )
    }

    func testAllSixStatusesDecode() throws {
        for status in OrderStatus.allCases {
            let json = "\"\(status.rawValue)\"".data(using: .utf8)!
            let decoded = try JSONDecoder().decode(OrderStatus.self, from: json)
            XCTAssertEqual(decoded, status)
        }
        XCTAssertEqual(OrderStatus.allCases.count, 6, "状态必须正好 6 个")
    }
}
