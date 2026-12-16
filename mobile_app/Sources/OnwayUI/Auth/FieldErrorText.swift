// OnwayUI —— 字段错误的「呈现」：code → 当前语言文案
//
// 为什么单独一个文件（T47 从 AuthValidation.swift 搬出来）：
// `AuthValidation` 是**校验逻辑**——它只判断「这个输入合不合法」，必须能脱框架单测。
// 而本文件做的是**呈现映射**：把 `FieldErrorCode` 翻成一句话，并且是唯一收口点。
// 两件事混在一个文件里，结果是逻辑文件 import 了本地化层，校验的纯净性被呈现细节污染。
//
// 这条也正是 T45 定下的规则：**本地化映射只在视图层做**。
// 本文件属于视图层（OnwayUI），不属于校验层。
//
// 铁律：任何地方想显示字段错误，都必须经过 `FieldErrorText.text(for:)`，
// 不允许自己拼字符串——否则又多一处语言硬编码。

import Foundation
import OnwayDomain
import OnwayUIKit

// MARK: - 字段错误 → 文案

public enum FieldErrorText {

    /// 把 `FieldError` 渲染成当前语言的文案。
    ///
    /// 这里是「code → 文案」唯一的收口点。任何地方想显示字段错误，
    /// 都必须经过它，不允许自己拼字符串——否则又多一处语言硬编码。
    public static func text(for error: FieldError) -> String {
        let fieldLabel = L10n.text("field.\(error.field)")
        let args = error.arguments.map { $0 as CVarArg }

        switch error.code {
        case .required:
            // 必填错误要把字段名拼进句子，读起来才像人话
            return L10n.text("error.field.required", [fieldLabel])
        case .invalidFormat:
            return L10n.text("error.field.invalidFormat")
        case .tooShort:
            return L10n.text("error.field.tooShort", args)
        case .tooLong:
            // 重量超上限单独口径（T678）：weight 的 tooLong 讲的是 kg，不是字符长度，
            // 走统一键会显示「Length must not exceed 500 characters.」字不对。
            // dimension 的 tooLong 仍走原键，不动。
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
