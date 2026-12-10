// OnwayUI —— 登录表单的可共享状态
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么需要这个类型（2026-12-11）
// ═══════════════════════════════════════════════════════════════════════════
//
// 主按钮从内容层移到了 `AppScreen` 的 `footer` 闭包（那才是它能「不随键盘漂移」
// 的原因）。于是出现一个新问题：
//
//   字段在 `LoginContent` 里，按钮在 `LoginView` 的 footer 里 ——
//   两者必须看到**同一份**草稿，否则按钮拿不到用户填的邮箱和密码。
//
// 三个候选做法，选的是第三个：
//
//   ① 用一个巨大的 `@Binding` 把 email/password/hasAttempted 逐个传下去。
//      不选：三个 binding 意味着 footer 那段要写三行传参，
//      将来加一个字段就要同时改两处，很容易只改一边。
//
//   ② 把字段也搬到外壳，内容层只做展示。
//      不选：那等于把 `LoginContent` 掏空 —— 而它是**离屏渲染的载体**
//      （图片基线拍的就是它）。内容层没有输入，基线就拍不到真实表单。
//
//   ③（采用）一个 `@Observable` 的纯数据模型，内容层与外壳共享同一实例。
//      字段、草稿、校验结果都在这一个对象上，两处看到的永远是同一份状态。
//
// 为什么不用 `ObservableObject` + `@Published`：本项目最低支持版本、
// 以及 `OnwayUIKit` 其余部分已经用 `@Observable` 风格，保持一致。

import Foundation
import Observation
import OnwayDomain

/// 登录表单的草稿与校验状态。
///
/// **纯数据**：不 import SwiftUI，不碰视图，因此可以被单测直接构造与断言
/// （与 `LoginStepState` / `HomeSegmentState` 同一取舍）。
///
/// 唯一的副作用是 `isSubmitting` 这类「提交中」标记 —— 它来自 ViewModel 的
/// phase，这里只读不写，避免两处各存一份「正在提交」而不同步。
@Observable
public final class LoginFormState {

    /// 邮箱草稿。用户每敲一个字符都写这里。
    public var email: String

    /// 密码草稿。
    ///
    /// 为什么明文存在内存里而不是立刻哈希：登录要把它**原样**发给服务端，
    /// 客户端做任何变换都会导致服务端比对失败。它只在内存里、随页面销毁，
    /// 不落盘、不进日志（Views 层不对它做 print）。
    public var password: String

    /// 是否已经点过提交。
    ///
    /// 用途：必填提示不能一进页面就红一片 —— 用户还没动手，先被指责一遍。
    /// 点了按钮之后才展示行内错误。
    public var hasAttemptedSubmit: Bool

    public init(email: String = "", password: String = "") {
        self.email = email
        self.password = password
        self.hasAttemptedSubmit = false
    }

    // MARK: - 校验
    //
    // 校验规则本身**不在这里**，在 `AuthValidation`。
    // 这个类型只负责「什么时候该显示哪条错误」，规则留在原处，
    // 两处各写一份规则必然漂移。

    /// 当前输入是否可以提交。
    ///
    /// 登录侧只卡「非空 + 邮箱格式」。不套注册的 8–64 长度规则：
    /// 那是「新密码要满足什么」，不是「登录时密码必须多长」。
    /// 卡错了会把老账号挡在客户端门口，用户连 401 都收不到。
    public var isSubmittable: Bool {
        AuthValidation.loginIssues(email: email, password: password).isEmpty
    }

    /// 邮箱字段该显示的错误文案。`nil` 表示不显示。
    public var emailError: String? {
        guard let error = AuthValidation.emailError(email) else { return nil }
        // 用户还没提交、且这一栏也还不是空的时候，先不要跳出来指责他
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
    ///
    /// 用在哪：用户开始修改输入时。他改一个字就说明在尝试修，
    /// 那时还挂着上一次的红字会让人以为改了也没用。
    public func clearAttemptFlag() {
        hasAttemptedSubmit = false
    }
}
