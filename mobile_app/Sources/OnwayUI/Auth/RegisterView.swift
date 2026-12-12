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
    /// 密码框的占位提示。
    ///
    /// H4（UI-AUDIT-20261212）：这里原本没传，于是 Email / Confirm / Display name
    /// 三个框都有占位提示，**只有 Password 是纯白框** —— 四个框里唯一的空白。
    ///
    /// 措辞是「创建密码」而不是复用登录页的「你的密码」：
    /// 注册是**新建**一个密码，登录是**输入已有的**，两句话的语境不同，
    /// 复用会让用户在注册页读到「输入你的密码」而困惑「我哪来的密码」。
    public static var passwordPlaceholder: String { L10n.text("auth.register.passwordPlaceholder") }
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
            passwordLabel, passwordPlaceholder,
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

    /// 表单草稿与校验状态。
    ///
    /// 由**外壳**持有，因为底部主按钮也在这个文件里（footer 闭包）。
    /// 内容层 `RegisterContent` 拿到同一个实例，两处看到的永远是同一份草稿 ——
    /// 这也是主按钮能离开内容流（从而不随键盘漂移）的前提（T171）。
    @State private var form = RegisterFormState()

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
        // 注册页用**页内自绘标题**，导航栏不写标题（T162 最终修法，方案②）。
        //
        // 为什么必须换掉导航栏标题：注册页 4 个字段 + 键盘，可用高度约 510pt、
        // 内容要 520pt，物理上放不下。`navigationTitle` 属于导航栏、不参与内容推挤，
        // 键盘一出现就把内容顶到导航栏那一行 —— 实测标题 y=73、Email 标签 y=72，
        // `Create account` 直接横穿在 Email 输入框上（t162-STILL-BAD-register.png）。
        //
        // 试过但不够的三种：
        //   · `.safeAreaPadding` 调参 → 只是推多推少的差别，放不下就是放不下；
        //   · `titleDisplayMode: .inline` → 登录页（字段少）够用，注册页仍重叠；
        //   · 换滚动容器 → `ImageRenderer` 渲染不了 scroll content，
        //     `HomeSegmentSnapshotTests` 判「与只有背景相似度 100%」，Hard fail。
        //
        // 自绘标题后，标题是内容流的一部分，键盘挤压时跟着一起被压缩/推移，
        // 不可能再与字段重叠。代价是失去导航栏大标题的滚动放大效果——
        // 但本页本来就不可滚动，那个效果原本也不存在。
        //
        // ⚠️ 2026-12-12（UI-AUDIT-20261212 H1）：上面这段注释写的是「导航栏不写
        // 标题」，但代码一度仍传着 `title: RegisterCopy.title` —— 于是导航栏渲染
        // 一个大标题、页内又画一遍，**同屏两个 "Create account" 上下叠着**。
        // 实现与它自己的注释矛盾，是回归。现在 `title` 传空串，与注释一致：
        // 标题只有页内那一份。
        //
        // 为什么是空串而不是别的：`AppScreen` 的 `navigationTitle` 不接受 nil，
        // 而这里不能跳过 `AppScreen`（导航骨架、返回键、底栏都在它身上）。
        // 空串在 iOS 上不渲染标题文字，只剩导航栏条本身。
        //
        // ⚠️ 这条缺陷**任何快照基线都抓不到**：`RegisterView` 的 body 是
        // `AppScreen` → `ScrollView`，`ImageRenderer` 不布局 scroll content，
        // 所以外壳一拍就只剩背景。只能真机/模拟器截图验证。
        // `#Preview` 已套上 `NavigationStack`（见文件末尾），否则画布上也看不到导航栏。
        //
        // content 与 footer 两个闭包都读同一个 `form`：
        // 字段在内容层、主按钮在底栏，草稿只有一份。
        AppScreen(
            title: "",
            content: {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    // 页内标题：字号与视觉沿用大标题档位（AppFont.titleLarge）。
                    Text(RegisterCopy.title)
                        .font(AppFont.titleLarge)
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                    RegisterContent(
                        viewModel: viewModel,
                        form: form,
                        onSignIn: onSignIn
                    )
                }
                // 内容超高时**优先从顶部裁**，而不是整体上移到状态栏下面。
                // 没这行的话，键盘挤压会把标题推到 y=16，与状态栏时钟重叠
                // （实测截图：Create account 压在 11:14 上）。
                // `alignment: .top` 配合 `clipped()` 保证超出的部分在底部被裁，
                // 顶部始终贴着安全区，不会越过状态栏。
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            },
            footer: {
                // ── 主按钮固定在底栏，不在内容流里（T171）──────────────────
                //
                // 这是「Create account 被键盘盖住 83pt」那个缺陷的修复点。
                //
                // 旧位置：按钮是内容层的一个 block。内容被键盘挤压时，
                //   按钮相对屏幕的 y 坐标 = f(内容总高度)，内容越高它越靠上，
                //   位置完全由布局推导出来 —— 实测 y=564..612，而键盘顶边 y=529。
                //
                // 新位置：`AppScreen` 把它放进 `safeAreaInset(edge: .bottom)`。
                //   键盘弹出时系统把整个底栏顶到键盘上方，按钮相对键盘的距离恒定；
                //   键盘收起时回到底部安全区。这是平台行为，不靠任何手算补偿量。
                AppButton(
                    RegisterCopy.submitTitle,
                    isLoading: viewModel.phase.isSubmitting,
                    isEnabled: !viewModel.phase.isSubmitting
                ) {
                    submit()
                }
            }
        )
        // 注册 + 自动登录成功 → 交给外壳跳页。
        // 页面自己不导航：导航归 App 外壳，页面只管「这一次提交成不成功」。
        .onChange(of: viewModel.phase) { _, newPhase in
            if newPhase == .succeeded {
                onAuthenticated()
            }
        }
    }

    // MARK: - 提交

    /// 提交注册。
    ///
    /// 校验分两层，顺序不能反：
    ///   1. 本地先过完整的注册规则（`form.isSubmittable`，内部调
    ///      `AuthValidation.registerIssues`），省一次必然 400 的往返
    ///      （AC-F01-1 / AC-F01-2）
    ///   2. 通过后把**原始草稿**交给 ViewModel，由它做归一化与请求
    ///
    /// 为什么不在这里归一化：trim / NFC / POSIX 小写的唯一实现在
    /// `AuthViewModel.normalizeEmail(_:)`。页面再归一化一次 = 两处规则，
    /// 将来必然改漏一处。
    ///
    /// 重复提交：`AuthViewModel.register` 自己就有 `guard !phase.isSubmitting`
    /// （快速连点第二次直接返回，不会发第二个请求），外层按钮也在提交中置灰。
    /// 两层都留着不是冗余 —— 按钮置灰只管得住 UI，管不住已经排进队列的那一次。
    private func submit() {
        form.hasAttemptedSubmit = true

        guard form.isSubmittable else { return }

        Task {
            await viewModel.register(
                displayName: form.displayName,
                email: form.email,
                password: form.password,
                confirmation: form.confirmation
            )
        }
    }
}

// MARK: - Previews

// ⚠️ 两个 Preview 都套了 `NavigationStack`。
//
// `AppScreen` 的 `.navigationTitle` / `.toolbar` 需要栈祖先，没有它画布上
// 不会渲染导航栏 —— 于是在 Xcode 预览里根本看不到 H1 那种「导航栏 + 页内
// 两个标题」的缺陷，改了也不知道对不对。真机与 App 运行时本来就有栈
// （`OnwayApp.swift` 的 `RootView` 提供），Preview 补上才和运行态一致。
#Preview("Register") {
    NavigationStack {
        RegisterView(viewModel: RegisterPreviewFactory.make())
    }
}

#Preview("Register · 已建账号但自动登录失败") {
    NavigationStack {
        RegisterView(viewModel: RegisterPreviewFactory.make(failingLogin: true))
    }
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
