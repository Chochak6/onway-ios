import Foundation

// MARK: - 应用错误（HTTP 状态码的收口）
//
// 来源：.team/wiki/domain-skeleton.md §5.1
// 铁律：UI 里不得出现 `if statusCode == 409` 这种裸判断。
// 判断集中在 GP08Core 的 HTTPErrorMapper。

public enum AppError: Error, Equatable, Sendable {
    /// 400 —— 逐字段错误
    case validation([FieldError])
    /// 401 —— 清会话，回登录页
    case unauthenticated
    /// 403 —— 有身份但无权限/无关系。**留在原页**，不清会话。
    case forbidden
    /// 404
    case notFound
    /// 409 —— 状态冲突。处理方式是**刷新**，不是重发原请求。
    case conflict(currentState: OrderStatus?)
    /// 外部依赖不可用
    case dependencyUnavailable(retryable: Bool)
    /// 500 —— 不暴露内部细节
    case unexpected

    /// 是否可重试。
    public var isRetryable: Bool {
        switch self {
        case .dependencyUnavailable(let retryable): return retryable
        case .unexpected: return true
        case .validation, .unauthenticated, .forbidden, .notFound, .conflict: return false
        }
    }

    /// 是否应该踢回登录页。只有 401 是。403 绝不踢。
    public var shouldForceLogout: Bool {
        if case .unauthenticated = self { return true }
        return false
    }

    /// 冲突时应该刷新而不是重试。
    public var shouldRefreshInsteadOfRetry: Bool {
        if case .conflict = self { return true }
        return false
    }
}

// MARK: - 关于 HTTP 状态码映射
//
// 已移到 GP08Core/Error/HTTPErrorMapper.swift。
// 原因：Domain 定义「什么是业务错误」，但「400 代表什么」是 HTTP 协议知识，
// 属于基础设施层。Domain 不该知道 HTTP 存在。

// MARK: - 可加载状态（四态是底线）
//
// 来源：.team/wiki/domain-skeleton.md §5
// 铁律：Empty 与 Failed 必须分开——空列表不是错误。

public enum Loadable<T: Equatable & Sendable>: Equatable, Sendable {
    case idle
    case loading
    /// 请求成功但无数据。**不是错误**。
    case empty
    case failed(AppError)
    case ready(T)

    public var isRetryable: Bool {
        if case .failed(let e) = self { return e.isRetryable }
        return false
    }

    public var shouldRefreshing: Bool {
        if case .failed(let e) = self { return e.shouldRefreshInsteadOfRetry }
        return false
    }
}

// MARK: - 会话状态
//
// 铁律：UI 拿不到 token 原始字符串；不存在 userId 可空的已登录状态。

public struct AuthToken: Equatable, Sendable {
    private let raw: String
    fileprivate init?(raw: String) {
        guard !raw.isEmpty else { return nil }
        self.raw = raw
    }
    /// 仅供网络层读取；UI 层不得调用。
    fileprivate var rawValue: String { raw }
}

public struct UserId: Equatable, Sendable, Codable {
    public let raw: String
    public init(_ raw: String) {
        self.raw = raw
    }
}

public enum SessionState: Equatable, Sendable {
    case unauthenticated
    case authenticated(userId: UserId)
    case expired

    /// 401 后必须变成 expired 或 unauthenticated，由统一入口处理。
    public var isUsable: Bool {
        if case .authenticated = self { return true }
        return false
    }
}
