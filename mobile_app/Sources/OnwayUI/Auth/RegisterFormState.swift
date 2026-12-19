import Foundation
import Observation
import OnwayDomain

/// 注册表单的草稿与校验状态。
@Observable
public final class RegisterFormState {

    /// 显示名草稿。用户每敲一个字符都写这里。
    public var displayName: String

    /// 邮箱草稿。
    public var email: String

    /// 密码草稿。
    public var password: String

    /// 确认密码草稿。与 `password` **逐字节**比较，不 trim —— 空格是合法密码字符（AC-F01-18）。
    public var confirmation: String

    /// 是否已经点过提交。
    public var hasAttemptedSubmit: Bool

    public init(
        displayName: String = "",
        email: String = "",
        password: String = "",
        confirmation: String = ""
    ) {
        self.displayName = displayName
        self.email = email
        self.password = password
        self.confirmation = confirmation
        self.hasAttemptedSubmit = false
    }

    // MARK: - 校验

    /// 当前输入是否可以提交。
    public var isSubmittable: Bool {
        AuthValidation.registerIssues(
            displayName: displayName,
            email: email,
            password: password,
            confirmation: confirmation
        ).isEmpty
    }

    /// 显示名字段该显示的错误文案。`nil` 表示不显示。
    public var displayNameError: String? {
        guard let error = AuthValidation.displayNameError(displayName) else { return nil }
        guard hasAttemptedSubmit || !displayName.isEmpty else { return nil }
        return FieldErrorText.text(for: error)
    }

    /// 邮箱字段该显示的错误文案。
    public var emailError: String? {
        guard let error = AuthValidation.emailError(email) else { return nil }
        guard hasAttemptedSubmit || !email.isEmpty else { return nil }
        return FieldErrorText.text(for: error)
    }

    /// 密码字段该显示的错误文案。
    public var passwordError: String? {
        guard let error = AuthValidation.passwordError(password) else { return nil }
        guard hasAttemptedSubmit || !password.isEmpty else { return nil }
        return FieldErrorText.text(for: error)
    }

    /// 确认密码字段该显示的错误文案。
    public var confirmationError: String? {
        guard let error = AuthValidation.confirmationError(confirmation, password: password)
        else { return nil }
        guard hasAttemptedSubmit || !confirmation.isEmpty else { return nil }
        return FieldErrorText.text(for: error)
    }

    /// 清掉「已经点过提交」这个标记。
    public func clearAttemptFlag() {
        hasAttemptedSubmit = false
    }
}
