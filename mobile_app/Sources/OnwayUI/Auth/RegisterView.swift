// OnwayUI —— F-01 认证：注册页（A2）
//
// 来源：
// - docs/features/F-01-注册登录/product.md §3.2 / §4（AC-F01-1/2/3/12/13/19）
// - docs/features/F-01-注册登录/function.md §2.1 / §3.2 / §4.1
// - docs/features/F-01-注册登录/decisions.md 决策 4（邮箱不可更改的免责文案）
// - docs/design/UIKIT-MAPPING.md（页面只能从 OnwayUIKit 取组件）
//
// 三条必须在这里做对的事：
//
// 1. **邮箱字段下方常驻「不可更改」提示**（decisions.md 决策 4）。原因是三个缺口
//    叠起来不可逆：拼错邮箱 + 无找回密码 + 无改邮箱 = 账号从创建那刻起永久无法恢复，
//    而拼错邮箱是高频事件（手机上打字、自动补全抢跑）。这条不能做成弹窗，
//    弹窗会被无脑点掉；必须常驻在字段旁边。
//
// 2. **提交前必过 AuthValidation**，不通过就不发请求（AC-F01-1 / AC-F01-2）。
//    校验规则本身在 AuthValidation.swift，本文件只负责「什么时候展示、展示在哪」。
//
// 3. **「注册失败」与「账号已创建但自动登录失败」是两种完全不同的提示**
//    （function.md §3.2）。后者若也报「注册失败」，用户会再注册一次、收到 409、
//    彻底困惑。判别入口是 `AuthPhase.registeredButLoginFailed` 这个独立 case。
//
// 本页所有可见文案集中在 `RegisterCopy`——快照测试比对的就是它（见
// Tests/OnwayUITests/AuthValidationTests.swift 的 copySnapshot 用例）。
// 文案不许散落在 body 里，否则快照测试测不到真正渲染出来的字。

import SwiftUI
import OnwayDomain
import OnwayUIKit
import OnwayLocalization
// 只给 Preview 的 ViewModel 工厂用（AuthRepositoryMock）。页面本身只依赖
// AuthViewModel，不直接碰 Repository 实现——那层由外壳注入。
import OnwayData

// MARK: - 文案（唯一来源）

/// 注册页全部可见文案。
///
/// 为什么单独抽一个 enum：快照测试需要一份**可编程读取**的文案清单。
/// 若字符串直接写在 `body` 里，测试只能靠源码 grep，改一个字就漏。
public enum RegisterCopy {

    public static var title: String { L10n.text("auth.register.title") }

    // 表单
    public static var displayNameLabel: String { L10n.text("auth.register.displayNameLabel") }
    public static var displayNamePlaceholder: String { L10n.text("auth.register.displayNamePlaceholder") }
    public static var emailLabel: String { L10n.text("auth.register.emailLabel") }
    public static var emailPlaceholder: String { L10n.text("auth.register.emailPlaceholder") }

    /// 决策 4 的免责文案。**验收会 grep `cannot be changed`**（英文源语言里）
    public static var emailImmutableNote: String { L10n.text("auth.register.emailImmutableNote") }

    public static var passwordLabel: String { L10n.text("auth.register.passwordLabel") }
    // 密码规则不再有常驻 hint（Owner 2026-12-09 修订）。
    // 规则文案在 tooShort / tooLong / tooLongBytes 三个错误态里，违规时才出现。
    // 对应的 catalog key `auth.register.passwordHint` 已随本次修订删除。
    public static var confirmPasswordLabel: String { L10n.text("auth.register.confirmPasswordLabel") }
    public static var confirmPasswordPlaceholder: String { L10n.text("auth.register.confirmPasswordPlaceholder") }

    // 操作
    public static var submitTitle: String { L10n.text("auth.register.submitTitle") }
    public static var signInPrompt: String { L10n.text("auth.register.signInPrompt") }
    public static var signInAction: String { L10n.text("auth.register.signInAction") }

    // 账号已创建（自动登录失败）
    public static var accountCreatedTitle: String { L10n.text("auth.register.accountCreatedTitle") }
    public static var accountCreatedMessage: String { L10n.text("auth.register.accountCreatedMessage") }
    /// 决策 4 要求的「注册成功后强化一次」。
    public static var emailReminderStrong: String { L10n.text("auth.register.emailReminderStrong") }

    /// 渲染顺序即清单顺序。快照/文案测试按此顺序比对，顺序变化等同于文案变化。
    ///
    /// 注意：这里列的是**页面实际会渲染的文案**。`emailImmutableNote` 仍在清单里，
    /// 但它在运行时是**条件显示**的（邮箱通过格式校验后才出现，Owner 2026-12-09 修订），
    /// 清单本身不表达条件——条件在 RegisterContent.showsEmailImmutableNote。
    public static var allStrings: [String] {
        [
            title,
            emailLabel, emailPlaceholder, emailImmutableNote,
            passwordLabel,
            confirmPasswordLabel, confirmPasswordPlaceholder,
            displayNameLabel, displayNamePlaceholder,
            submitTitle,
            signInPrompt, signInAction,
            accountCreatedTitle, accountCreatedMessage, emailReminderStrong,
        ]
    }
}

// MARK: - 注册页（外壳）

/// 注册页外壳。
///
/// 只做三件事：套 `AppScreen` 导航骨架、把内容交给 `RegisterContent`、成功后通知外部跳页。
///
/// 为什么内容不在这个文件里：`AppScreen` 的 body 是 `ScrollView`，`ImageRenderer`
/// 渲染不了 scroll content，整页只剩背景 → 拿不到像素基线（门禁 G-16 判 0 张）。
/// 内容层 `RegisterContent` 是普通 `VStack`，可以离屏渲染，基线才拍得出来。
///
/// 视觉细节一律在 RegisterContent.swift；本文件不写任何布局与样式。
public struct RegisterView: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onAuthenticated: () -> Void
    private let onSignIn: () -> Void

    // MARK: 初始化

    /// - Parameters:
    ///   - viewModel: 认证状态机（归一化、请求编排、phase 都在它里面）
    ///   - onAuthenticated: 注册 + 自动登录成功后的回调（由 App 外壳决定跳哪一页）
    ///   - onSignIn: 跳到登录页（409 的提示里必须带可点的登录入口，AC-F01-19）
    public init(
        viewModel: AuthViewModel,
        onAuthenticated: @escaping () -> Void = {},
        onSignIn: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.onAuthenticated = onAuthenticated
        self.onSignIn = onSignIn
    }

    // MARK: - Body

    public var body: some View {
        // scrolls: false —— 注册页内容一屏放得下（Owner 2026-12-09 修订）。
        // 注意：这里的「一屏放得下」是就 4 个字段 + 按钮 + 一行入口而言；
        // 错误态展开（409 提示卡、账号已创建卡）时会变高，届时靠 AX 字号下的
        // 内容自适应，不靠滚动——两害相权，页面静止更符合表单页预期。
        AppScreen(title: RegisterCopy.title, scrolls: false) {
            RegisterContent(viewModel: viewModel, onSignIn: onSignIn)
        }
        // 注册 + 自动登录成功 → 交给外壳跳页。
        // 页面自己不导航：导航归 App 外壳，页面只管「这一次提交成不成功」。
        .onChange(of: viewModel.phase) { _, newPhase in
            if newPhase == .succeeded {
                onAuthenticated()
            }
        }
    }
}

// MARK: - Previews

#Preview("Register") {
    RegisterView(viewModel: RegisterPreviewFactory.make())
}

#Preview("Register · 已建账号但自动登录失败") {
    RegisterView(viewModel: RegisterPreviewFactory.make(failingLogin: true))
}

/// Preview 用的 ViewModel 工厂。
///
/// 只用于 Preview。测试里各自构造，不共用——共用会让某个用例改了
/// Mock 行为后，别的用例静默换语义。
@MainActor
enum RegisterPreviewFactory {
    static func make(failingLogin: Bool = false) -> AuthViewModel {
        let repository = AuthRepositoryMock()
        if failingLogin {
            repository.failNextLogin = true
        }
        return AuthViewModel(
            repository: repository,
            tokenStore: InMemoryAuthTokenStore()
        )
    }
}
