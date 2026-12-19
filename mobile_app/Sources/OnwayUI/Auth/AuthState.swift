import Foundation
import OnwayDomain

// MARK: - 认证失败语义

/// 一次认证请求失败的原因。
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
    case createdButUnreadable

    /// 是否值得重试。
    public var isRetryable: Bool {
        if case .network(let retryable) = self { return retryable }
        return false
    }
}

// MARK: - Token 存储抽象

/// token 安全存储。真实实现是 Keychain（engineering-frontend.md §7）。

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
