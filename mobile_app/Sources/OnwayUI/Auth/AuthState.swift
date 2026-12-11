// OnwayUI —— F-01 认证：状态定义与纯判据
//
// 来源：
// - docs/features/F-01-注册登录/function.md §3.1 / §3.2 / §4.2
// - docs/features/F-01-注册登录/decisions.md 决策 1 / 2 / 3
// - docs/features/F-01-注册登录/engineering-frontend.md §3.1
//
// 这个文件只放**类型与纯函数**，不放编排逻辑。编排在 AuthViewModel.swift。
// 这样状态机可以脱离界面被单测直接构造——验收要求「不要依赖界面」。

import Foundation
import OnwayDomain

// MARK: - 认证失败语义
//
// 为什么不直接用 `AppError`：
// 1. `AppError` 在本任务允许修改的范围之外（Domain 层），不能加 case；
// 2. 更重要的是——「注册成功但自动登录失败」**根本不是错误**。
//    账号已经建好了，只是会话没拿到。它必须是独立状态（见 AuthPhase）。
//    把它塞进 AppError 会诱使调用方当成「操作失败」，用户就会再注册一次。

/// 一次认证请求失败的原因。
///
/// 刻意区分 `emailAlreadyRegistered` 与 `credentialsInvalid`：
/// 前者是注册场景 409，后者是登录场景 401。两者文案完全不同
/// （409 明说「该邮箱已注册」，401 只说「账号或密码错误」，见 function.md §2.2）。
public enum AuthFailure: Equatable, Sendable {
    /// 400 —— 逐字段错误
    case validation([FieldError])
    /// 409 —— 该邮箱已注册（注册场景专有）
    case emailAlreadyRegistered
    /// 401 —— 凭证错误。**不得区分是邮箱错还是密码错**（防枚举，function.md §2.2）
    case credentialsInvalid
    /// 网络/依赖不可用。`retryable` 决定要不要给重试入口
    case network(retryable: Bool)
    /// 500 及其他
    case unexpected
    /// 注册时 2xx 但响应读不出 —— **账号其实已经建好了**。
    ///
    /// 不能归进 `.unexpected`：那个语义是「账号没有被创建」，
    /// 用户会重试注册 → 409「邮箱已注册」→ 困惑。
    /// 正确处置：告诉用户「账号已创建，请直接登录」，并给登录入口。
    case createdButUnreadable

    /// 是否值得重试。
    public var isRetryable: Bool {
        if case .network(let retryable) = self { return retryable }
        return false
    }
}

// MARK: - Token 存储抽象

/// token 安全存储。真实实现是 Keychain（engineering-frontend.md §7）。
///
/// 为什么要协议：AuthViewModel 必须能在不碰系统钥匙串的情况下被单测。
/// 真实 Keychain 实现在 Core 层，属另一任务；本任务只提供内存实现。
///
/// 注意 `read()` 是 `throws` 的：设备锁定时 Keychain 读取会失败，
/// function.md §3.1 明确要求这种情况「进登录页，**不崩**」。
// `AuthTokenStore` 协议已移到 `OnwayDomain/AuthTokenStore.swift`。
//
// 为什么搬：`OnwayData` 只依赖 `OnwayDomain`，看不见 `OnwayUI`。
// 协议留在这里时，`HTTPClient` 与未来的 `*RepositoryLive` 都取不到 token ——
// 「接后端只换实现、UI 一行不改」这条路会被直接堵死。

/// 内存 token 存储。仅供测试与骨架阶段使用，**不持久化**。
public final class InMemoryAuthTokenStore: AuthTokenStore, @unchecked Sendable {

    private let lock = NSLock()
    private var token: String?

    public init(initialToken: String? = nil) {
        self.token = initialToken
    }

    public func read() throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    public func write(_ token: String) throws {
        lock.lock()
        defer { lock.unlock() }
        self.token = token
    }

    public func clear() throws {
        lock.lock()
        defer { lock.unlock() }
        token = nil
    }

    /// 当前是否存有 token（测试断言用）。
    public var isEmpty: Bool {
        lock.lock()
        defer { lock.unlock() }
        return token == nil
    }
}

// MARK: - JWT payload 读取（只读 exp / sub）
//
// ⚠️ 关键：这里**只解 payload 的字段，不做签名校验**。
// 详见 AuthViewModel.restoreSession() 的注释——那句话是这个类型存在的唯一理由。

enum JWTPayloadReader {

    /// 取 JWT payload 的声明字典。token 不是三段式或 payload 不是合法 JSON → nil。
    static func claims(from token: String) -> [String: Any]? {
        let segments = token.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3 else { return nil }
        guard let data = base64URLDecode(String(segments[1])) else { return nil }
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return object as? [String: Any]
    }

    /// 取 `exp`。解不出 → nil（调用方必须当成「不可用会话」处理）。
    static func expirationDate(of token: String) -> Date? {
        guard let claims = claims(from: token) else { return nil }

        // 不同签发方可能给 Int 也可能给 Double，两种都接
        if let seconds = claims["exp"] as? Double {
            return Date(timeIntervalSince1970: seconds)
        }
        if let seconds = claims["exp"] as? Int {
            return Date(timeIntervalSince1970: TimeInterval(seconds))
        }
        return nil
    }

    /// 取 `sub`（用户标识）。解不出 → nil。
    static func subject(of token: String) -> String? {
        guard let claims = claims(from: token) else { return nil }
        guard let subject = claims["sub"] as? String else { return nil }
        return subject.isEmpty ? nil : subject
    }

    /// base64url → Data（JWT 用 `-` `_` 且无 padding）。
    private static func base64URLDecode(_ string: String) -> Data? {
        var normalized = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")

        let remainder = normalized.count % 4
        if remainder > 0 {
            normalized += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: normalized)
    }
}
