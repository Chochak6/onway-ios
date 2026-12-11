import Foundation

// MARK: - 应用错误（HTTP 状态码的收口）
//
// 来源：.team/wiki/domain-skeleton.md §5.1
// 铁律：UI 里不得出现 `if statusCode == 409` 这种裸判断。
// 判断集中在 OnwayData 的 HTTPErrorMapper。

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

    /// **2xx 但响应体不可读** —— 服务端违约（形状不对）。
    ///
    /// ## 为什么不能复用 `.unexpected`
    ///
    /// 两者在 UI 上的含义**相反**：
    ///
    /// · `.unexpected`（5xx）= 请求没成功。用户重试是安全的。
    /// · `.createdButUnreadable`（2xx）= **服务端那边已经创建了**，只是响应读不出来。
    ///   用户重试 → 409「邮箱已注册」→ 困惑：「我刚才不是没注册成功吗？」
    ///
    /// 具体场景（AuthRepositoryLive 的 register）：201 表示资源已创建
    /// （BACKEND-SPEC.md §5.8），但 body 解码失败。如果抛 `.unexpected`，
    /// 上层 `AuthViewModel` 会映射成 `registrationFailed`，而那个 phase 的
    /// 文档语义明确是「账号没有被创建」——**把成功说成失败**。
    ///
    /// 讽刺的是 `AuthPhase` 里早就有 `registeredButLoginFailed` 这个 phase，
    /// 正是为这种情形设计的；只是 AppError 里没有能表达它的 case，
    /// 于是这条路走不通。加这个 case 就是把那条设计接通。
    case createdButUnreadable

    /// 是否可重试。
    ///
    /// `.createdButUnreadable` **不可重试**：东西已经建好了，重发只会撞 409。
    /// 正确处置是让用户去登录。
    public var isRetryable: Bool {
        switch self {
        case .dependencyUnavailable(let retryable): return retryable
        case .unexpected: return true
        case .validation, .unauthenticated, .forbidden, .notFound, .conflict, .createdButUnreadable:
            return false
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
// 已移到 OnwayData/Error/HTTPErrorMapper.swift。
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

    /// 空 token 不可构造。
    ///
    /// 为什么是 `internal` 而不是 `public`：`internal` 对 `OnwayUI` / `OnwayUIKit`
    /// 等同不可见（不同 module），所以 UI 层依然**无法凭空造出一个已登录状态**；
    /// 而 `@testable import` 能看见它，空串拒绝这条规则才测得到。
    ///
    /// 之前是 `fileprivate`——比 `internal` 更严，但也让测试无从下手，于是测试里
    /// 留下了一句 `XCTAssertTrue(true)`。**一个严到测不了的访问级别，最后会变成
    /// 一个没人验证的规则。**
    internal init?(raw: String) {
        // 先 trim 再判空：`"   "` 不是空串，但语义上就是没 token。
        // 放过去的话会带着空壳 token 发请求、收 401、被踢回登录，
        // 用户看到「莫名其妙被登出」，排查时找不到原因。
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        self.raw = trimmed
    }

    /// 仅供网络层读取；UI 层不得调用。
    internal var rawValue: String { raw }

    /// 打码后的展示形式。日志与错误上报只能用它，不能碰 `rawValue`。
    public var redacted: String {
        // 保留前 4 位便于排查，其余一律替换。长度不足 4 位时全打码，
        // 否则短 token 会等于明文。
        guard raw.count > 4 else { return String(repeating: "*", count: raw.count) }
        return String(raw.prefix(4)) + String(repeating: "*", count: raw.count - 4)
    }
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
