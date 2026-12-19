import Foundation
import OnwayDomain
import OnwayUIKit

// MARK: - 字段错误 → 文案

public enum FieldErrorText {

    /// 把 `FieldError` 渲染成当前语言的文案。
    public static func text(for error: FieldError) -> String {
        let fieldLabel = L10n.text("field.\(error.field)")
        let args = error.arguments.map { $0 as CVarArg }

        switch error.code {
        case .required:
            return L10n.text("error.field.required", [fieldLabel])
        case .invalidFormat:
            return L10n.text("error.field.invalidFormat")
        case .tooShort:
            return L10n.text("error.field.tooShort", args)
        case .tooLong:
            if error.field == "weight" {
                return L10n.text("error.field.weightTooLong", args)
            }
            return L10n.text("error.field.tooLong", args)
        case .tooLongBytes:
            return L10n.text("error.field.tooLongBytes", args)
        case .mismatch:
            return L10n.text("error.field.mismatch")
        case .alreadyRegistered:
            return L10n.text("error.field.alreadyRegistered")
        }
    }

    /// 整页失败提示的文案。`nil` 表示不显示整页提示（逐字段错误走行内）。
    public static func text(forRegistration failure: AuthFailure) -> String? {
        guard let key = AuthFailureCopy.registrationKey(for: failure) else { return nil }
        return L10n.text(key)
    }

    public static func text(forLogin failure: AuthFailure) -> String? {
        guard let key = AuthFailureCopy.loginKey(for: failure) else { return nil }
        return L10n.text(key)
    }
}
