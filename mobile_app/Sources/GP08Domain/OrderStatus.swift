import Foundation

// MARK: - 订单状态
//
// 权威来源：.team/wiki/state-machine-ruling.md（W4）
// 6 个值，全部大写。Matched 不是状态，见 OrderView.hasCandidates。
//
// 铁律：这个类型之外，任何地方不得出现订单状态的字符串字面量。

public enum OrderStatus: String, CaseIterable, Codable, Sendable {
    case pending    = "PENDING"
    case accepted   = "ACCEPTED"
    case pickedUp   = "PICKED_UP"
    case inTransit  = "IN_TRANSIT"
    case delivered  = "DELIVERED"
    case cancelled  = "CANCELLED"

    /// 终态不可再流转。
    public var isTerminal: Bool {
        switch self {
        case .delivered, .cancelled: return true
        case .pending, .accepted, .pickedUp, .inTransit: return false
        }
    }
}

// MARK: - 非法状态流转

public enum TransitionError: Error, Equatable, Sendable {
    case illegal(from: OrderStatus, to: OrderStatus)
    case fromTerminal(OrderStatus)
    case sameState(OrderStatus)
}

// MARK: - 流转权威
//
// 谁可以触发哪个流转。承运方不能取消（W4 §3.5）：
// 承运方的退出方式是「不接受」，接受之后没有退出路径。

public enum TransitionAuthority: Sendable, Equatable {
    /// 仅寄件方本人。只有 CANCELLED 走这条。
    case senderOnly
    /// 仅被指派的承运方。PICKED_UP / IN_TRANSIT / DELIVERED 走这条。
    case assignedCarrierOnly
    /// ACCEPTED：任何符合条件、且不是寄件方本人的账号。
    case eligibleNonOwner
}

// MARK: - 流转规则（纯函数，必须逐格单测）
//
// 36 格全覆盖：6 个状态 × 6 个目标，每格一个用例。
// 只测合法路径不算完成。

public enum OrderStateMachine {

    /// 全部合法流转对。与 W4 §3.4 逐条对应。
    /// 注意：只有 6 对合法，其余 30 对全部非法。
    public static let legalTransitions: Set<Transition> = [
        Transition(from: .pending,   to: .accepted),
        Transition(from: .pending,   to: .cancelled),
        Transition(from: .accepted,  to: .pickedUp),
        Transition(from: .accepted,  to: .cancelled),
        Transition(from: .pickedUp,  to: .inTransit),
        Transition(from: .inTransit, to: .delivered),
    ]

    public struct Transition: Hashable, Sendable {
        public let from: OrderStatus
        public let to: OrderStatus
        public init(from: OrderStatus, to: OrderStatus) {
            self.from = from
            self.to = to
        }
    }

    /// 是否合法流转。
    public static func isLegal(from: OrderStatus, to: OrderStatus) -> Bool {
        legalTransitions.contains(Transition(from: from, to: to))
    }

    /// 校验流转，非法则抛错。UI 与 data 层都必须走这里，不得自行判断。
    public static func validate(from: OrderStatus, to: OrderStatus) throws {
        if from == to { throw TransitionError.sameState(from) }
        if from.isTerminal { throw TransitionError.fromTerminal(from) }
        guard isLegal(from: from, to: to) else {
            throw TransitionError.illegal(from: from, to: to)
        }
    }

    /// 某个流转由谁触发。
    /// PICKED_UP / IN_TRANSIT / DELIVERED 只能由被指派的承运方触发。
    /// CANCELLED 只能由寄件方触发。
    /// ACCEPTED 由任何非寄件方的合格账号触发。
    public static func authority(for transition: Transition) -> TransitionAuthority {
        switch transition.to {
        case .accepted:
            return .eligibleNonOwner
        case .cancelled:
            return .senderOnly
        case .pickedUp, .inTransit, .delivered:
            return .assignedCarrierOnly
        case .pending:
            // 没有任何流转以 PENDING 为目标——订单创建即 PENDING，不经流转。
            preconditionFailure("no transition should target PENDING")
        }
    }
}
