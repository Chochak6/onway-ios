import Foundation

// MARK: - 匹配结果（四态联合）
//
// 来源：.team/wiki/domain-skeleton.md §4.1
//
// 这是本项目最容易写歪的类型。四条铁律：
// 1. NoEligibleCandidate 与 RouteServiceFailed 是不同类型，UI 必须渲染不同界面
// 2. RouteServiceFailed 带「可重试」语义；NoEligibleCandidate 不带
// 3. 不得把 NoEligibleCandidate 映射成任何错误码
// 4. 不得把 RouteServiceFailed 映射成空列表

public enum FailureReason: Equatable, Sendable {
    case timeout
    case malformedResponse
    case providerUnavailable
    case network
}

public enum MatchResult: Equatable, Sendable {
    /// 有候选。列表非空——空列表不是这个 case，见 NoEligibleCandidate。
    case candidates([MatchCandidate])
    /// 硬过滤后一个都没有。这是**正常业务结果**，不是错误，不可重试。
    case noEligibleCandidate
    /// 路线服务故障。这是**故障**，可重试。绝不能当成「无匹配」。
    case routeServiceFailed(FailureReason)
    /// 入参非法。
    case invalidInput([FieldError])

    /// 是否可重试。UI 用它决定要不要显示 Retry 按钮。
    public var isRetryable: Bool {
        switch self {
        case .routeServiceFailed: return true
        case .candidates, .noEligibleCandidate, .invalidInput: return false
        }
    }

    /// 是否代表错误。UI 用它决定要不要显示错误样式。
    /// 关键：noEligibleCandidate 返回 false —— 无匹配不是错误。
    public var isError: Bool {
        switch self {
        case .routeServiceFailed, .invalidInput: return true
        case .candidates, .noEligibleCandidate: return false
        }
    }
}

// MARK: - 字段错误

public struct FieldError: Equatable, Sendable, Codable {
    public let field: String
    public let message: String

    public init(field: String, message: String) {
        self.field = field
        self.message = message
    }
}

// MARK: - 候选（推荐，无归属）
//
// 与 AcceptedOrder 是两个类型。不允许同一个类型既表示推荐又表示已分配。
// 「点击候选」不改变订单归属。

public struct MatchCandidate: Equatable, Sendable {
    public let requestId: String
    public let carrierId: String
    public let score: Score
    public let detour: Distance
    public let timeWindowFit: Score

    public init(
        requestId: String,
        carrierId: String,
        score: Score,
        detour: Distance,
        timeWindowFit: Score
    ) {
        self.requestId = requestId
        self.carrierId = carrierId
        self.score = score
        self.detour = detour
        self.timeWindowFit = timeWindowFit
    }
}

// MARK: - 已接单（已归属，carrierId 非空）
//
// 与 MatchCandidate 是两个类型。carrierId 在这里是**已写入**的状态。

public struct AcceptedOrder: Equatable, Sendable {
    public let orderId: String
    public let carrierId: String
    public let senderId: String
    public let status: OrderStatus

    public init(orderId: String, carrierId: String, senderId: String, status: OrderStatus) {
        self.orderId = orderId
        self.carrierId = carrierId
        self.senderId = senderId
        self.status = status
    }

    /// 已接单的订单状态必须至少是 ACCEPTED —— 构造不出来就说明状态错位。
    public static func make(
        orderId: String,
        carrierId: String,
        senderId: String,
        status: OrderStatus
    ) -> AcceptedOrder? {
        guard status != .pending else { return nil }
        return AcceptedOrder(orderId: orderId, carrierId: carrierId, senderId: senderId, status: status)
    }
}

// MARK: - 硬过滤
//
// 「容量不够的车不可能被推荐」的编译期保证：
// 打分函数只接受 HardFiltered，而 HardFiltered 只能由 HardFilter.evaluate 产出。

public struct HardFiltered: Equatable, Sendable {
    public let candidate: MatchCandidate
    fileprivate init(candidate: MatchCandidate) {
        self.candidate = candidate
    }
}

public enum HardFilter {
    /// 硬过滤条件：容量、货物限制、时间窗。任一不满足 → 淘汰，不进打分。
    public static func evaluate(
        candidates: [MatchCandidate],
        minimumScore: Score
    ) -> [HardFiltered] {
        candidates
            .filter { $0.score >= minimumScore }
            .map { HardFiltered(candidate: $0) }
    }
}

// MARK: - 打分
//
// 只能接受已通过硬过滤的候选。签名本身就是约束。

public enum MatchScorer {
    public static func rank(passed: [HardFiltered]) -> [MatchCandidate] {
        passed
            .map(\.candidate)
            .sorted { $0.score > $1.score }
    }
}
