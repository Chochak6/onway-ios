// OnwayUI —— 注册表单的可共享状态
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么需要这个类型（2026-12-11，T171）
// ═══════════════════════════════════════════════════════════════════════════
//
// 与登录页同一件事（`LoginFormState`，2026-12-11 修键盘遮挡时引入）：
// 主按钮从内容层移到了 `AppScreen` 的 `footer` 闭包 —— 那才是它「不随键盘漂移」
// 的原因。于是出现同一个新问题：
//
//   字段在 `RegisterContent` 里，按钮在 `RegisterView` 的 footer 里 ——
//   两者必须看到**同一份**草稿，否则按钮拿不到用户填的四个字段。
//
// 做法与登录页一字不差，采用第三个候选：
//
//   ① 用 4 个 `@Binding` 逐个往下传。
//      不选：footer 那段要写四行传参，将来加一个字段就要同时改两处，
//      很容易只改一边（注册页有 4 个字段，这个风险比登录页大一倍）。
//
//   ② 把字段也搬到外壳，内容层只做展示。
//      不选：那等于把 `RegisterContent` 掏空 —— 而它是**离屏渲染的载体**
//      （像素基线拍的就是它）。内容层没有输入，基线就拍不到真实表单。
//
//   ③（采用）一个 `@Observable` 的纯数据模型，内容层与外壳共享同一实例。
//
// 为什么不用 `ObservableObject` + `@Published`：与 `LoginFormState` 及
// `OnwayUIKit` 其余部分保持一致。

import Foundation
import Observation
import OnwayDomain

/// 注册表单的草稿与校验状态。
///
/// **纯数据**：不 import SwiftUI，不碰视图，因此可以被单测直接构造与断言
/// （与 `LoginFormState` / `LoginStepState` 同一取舍）。
///
/// 唯一的副作用是「提交中」标记 —— 它来自 ViewModel 的 phase，本类型只读不写，
/// 避免两处各存一份「正在提交」而不同步。
@Observable
public final class RegisterFormState {

    /// 显示名草稿。用户每敲一个字符都写这里。
    public var displayName: String

    /// 邮箱草稿。
    ///
    /// 注册时的邮箱是**不可更改**的（decisions.md 决策 4）：拼错 + 无找回密码 +
    /// 无改邮箱 = 账号从创建那刻起永久无法恢复。所以这里存的是「用户最终确认要
    /// 用它注册的那个地址」，提交前只会被 `AuthViewModel` 归一化，不会被改写。
    public var email: String

    /// 密码草稿。
    ///
    /// 为什么明文存在内存里而不是立刻哈希：注册要把它**原样**发给服务端。
    /// 它只在内存里、随页面销毁，不落盘、不进日志。
    public var password: String

    /// 确认密码草稿。与 `password` **逐字节**比较，不 trim ——
    /// 空格是合法密码字符（AC-F01-18）。
    public var confirmation: String

    /// 是否已经点过提交。
    ///
    /// 用途：必填提示不能一进页面就红一片 —— 用户还没动手，先被指责一遍。
    /// 点了按钮之后才展示行内错误。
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
    //
    // 校验规则本身**不在这里**，在 `AuthValidation`。
    // 这个类型只负责「什么时候该显示哪条错误」，规则留在原处，
    // 两处各写一份规则必然漂移。

    /// 当前输入是否可以提交。
    ///
    /// 注册侧套完整的注册规则（显示名 1–80、邮箱格式、密码 8–64 字符且
    /// UTF-8 ≤ 72 字节、两次一致）—— 这里与登录侧相反，登录只卡非空 + 格式。
    /// 理由是注册动作会**建出一个账号**，在客户端就把非法输入挡住，
    /// 用户拿到的是可自救的行内提示，而不是一个 400。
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
    ///
    /// 用在哪：用户开始修改输入时。他改一个字就说明在尝试修，
    /// 那时还挂着上一次的红字会让人以为改了也没用。
    ///
    /// ⚠️ 已知取舍（与登录页一致，不在本卡扩大范围）：这是**一个整页标记**，
    /// 不是逐字段的 touched 集合。注册页有 4 个字段，所以「在邮箱里敲一个字」
    /// 会把密码/确认密码上还没填的必填提示一起收起来 —— 用户再点一次提交
    /// 就会重新出现。要改成逐字段 touched 需要给每个字段各存一个标记，
    /// 属于另一张卡，不在 T171 里顺手做。
    public func clearAttemptFlag() {
        hasAttemptedSubmit = false
    }
}
