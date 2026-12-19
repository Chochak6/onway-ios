import Foundation

// MARK: - 步骤

/// 登录的两步。
public enum LoginStep: Equatable, Sendable {

    /// 第一步：输入邮箱
    case email

    /// 第二步：输入密码
    case password
}

// MARK: - 状态机

/// 两步登录的状态。
public struct LoginStepState: Equatable, Sendable {

    // MARK: 对外状态

    /// 当前步骤。初始为 `.email`（卡上的硬要求：初始就是邮箱步）。
    public private(set) var step: LoginStep

    /// 已确认的邮箱。
    public private(set) var email: String

    // MARK: 初始化

    /// 注意：预填值**不经过校验**就会被存下来——它可能来自服务端/上一个页面， 此时用户还没做任何操作，不该被这个状态机判成非法。
    public init(step: LoginStep = .email, email: String = "") {
        self.step = step
        self.email = email
    }

    // MARK: - 纯函数

    /// 这个邮箱够不够格进密码步。
    public static func canAdvance(email: String) -> Bool {
        AuthValidation.emailError(email) == nil
    }

    // MARK: - 转移

    /// 前进到密码步。邮箱不合法则**原地不动**并返回 false。
    @discardableResult
    public mutating func advance(email raw: String) -> Bool {
        guard Self.canAdvance(email: raw) else { return false }

        email = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        step = .password
        return true
    }

    /// 退回邮箱步。**保留 email**（用户是回去改，不是回去重打）。
    public mutating func back() {
        step = .email
    }

    // MARK: - 便利判据

    /// 是否停在邮箱步。
    public var isAtEmail: Bool { step == .email }

    /// 是否停在密码步。
    public var isAtPassword: Bool { step == .password }

    /// 当前步骤可否提交（邮箱步永远不可提交密码，密码步要求邮箱已通过校验）。
    public var canSubmitPassword: Bool {
        step == .password && Self.canAdvance(email: email)
    }
}
