import Foundation
import Observation
import OnwayDomain

/// 登录表单的草稿与校验状态。
@Observable
public final class LoginFormState {

    /// 邮箱草稿。用户每敲一个字符都写这里。
    public var email: String

    /// 密码草稿。
    public var password: String

    /// 是否已经点过提交。
    public var hasAttemptedSubmit: Bool

    public init(email: String = "", password: String = "") {
        self.email = email
        self.password = password
        self.hasAttemptedSubmit = false
    }

    // MARK: - 校验

    /// 当前输入是否可以提交。
    public var isSubmittable: Bool {
        AuthValidation.loginIssues(email: email, password: password).isEmpty
    }

    /// 邮箱字段该显示的错误文案。`nil` 表示不显示。
    public var emailError: String? {
        guard let error = AuthValidation.emailError(email) else { return nil }
        guard hasAttemptedSubmit || !email.isEmpty else { return nil }
        return FieldErrorText.text(for: error)
    }

    /// 密码字段该显示的错误文案。
    public var passwordError: String? {
        guard let error = AuthValidation.loginPasswordError(password) else { return nil }
        guard hasAttemptedSubmit || !password.isEmpty else { return nil }
        return FieldErrorText.text(for: error)
    }

    /// 清掉「已经点过提交」这个标记。
    public func clearAttemptFlag() {
        hasAttemptedSubmit = false
    }
}
