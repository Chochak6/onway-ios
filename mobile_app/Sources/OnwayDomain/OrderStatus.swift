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

    /// 订单列表界面的分段归属。
    ///
    /// ## 为什么这个映射必须在 Domain，不能在 UI 里自己写
    ///
    /// 曾经有两套「进行中」的定义，各自都对，合起来是 bug：
    ///
    /// · UI（OrdersListView）用 `!isTerminal` 判 Active
    ///   → 集合是 [PENDING, ACCEPTED, PICKED_UP, IN_TRANSIT]
    /// · Domain 的 `OrderGroup` 是三值枚举（pending / active / completed）
    ///   → `OrderGroup.active` 不含 PENDING，PENDING 有自己的组
    ///
    /// 差集是 `{PENDING}`。本期数据是静态样例，界面看着正常；
    /// 接后端那天会面临两个都不满意的选择：要么 UI 发两次查询
    /// （`.pending` + `.active`）再拼起来——概念泄漏到表现层；
    /// 要么 PENDING 的单在 Active 段静默消失。
    ///
    /// **而 PENDING 是「有候选待确认」的状态，是最不能丢的那个。**
    ///
    /// 所以把「界面分段」这个派生概念放在 Domain：UI 依赖它，
    /// 不再自己判 `isTerminal`，后端查询也能从这里推出该发哪几组。
    ///
    /// 注意：这不是把 `OrderGroup` 改成两值。`OrderGroup` 是**查询**维度
    /// （后端按它分页），三段都合法；`ListSection` 是**展示**维度，只有两段。
    /// 两者含义不同，不该合并成一个枚举。
    public var listSection: OrderListSection {
        isTerminal ? .completed : .active
    }

    /// 列表界面需要从 Domain 查询哪几个 `OrderGroup`。
    ///
    /// 用法：接后端时 `OrderListSection.active` → `[.pending, .active]`，
    /// 发两次查询后合并——不需要 UI 自己知道 PENDING 属于哪一段。
    public var queryGroups: [OrderGroup] {
        switch listSection {
        case .active:    return [.pending, .active]
        case .completed: return [.completed]
        }
    }
}

/// 订单列表界面的分段。**只有两段**，与 `OrderGroup` 的三段不是一回事。
///
/// · `OrderGroup`（pending/active/completed）是后端查询维度
/// · `OrderListSection`（active/completed）是界面展示维度
///
/// 映射规则：非终态都进 `active`（含 PENDING），终态都进 `completed`。
public enum OrderListSection: String, Sendable, CaseIterable {
    case active, completed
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
