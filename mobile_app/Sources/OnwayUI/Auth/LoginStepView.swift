// OnwayUI —— F-01 认证：两步登录界面（先账号 → 下一页密码）
//
// 来源：
// - Owner 明确要求「先输入账号 → 进入下一页 → 输入密码」（2026-12-10）
// - 前置：`LoginStepState` / `LoginStep`（LoginStep.swift，PR #31）
// - 前置：`AppScreen` 的键盘避让（AppScreen.swift `scrolls == false` 分支，PR #33）
// - docs/design/UIKIT-MAPPING.md（页面只能从 OnwayUIKit 取组件）
//
// ─────────────────────────────────────────────────────────────────
// 键盘为什么不会盖住密码框（本卡的核心问题，写在这里防止以后被"修"坏）
// ─────────────────────────────────────────────────────────────────
//
// **不需要在这个文件里加任何键盘处理。** 原因是一条链，不是一句话：
//
//   1. 页面走 `AppScreen(scrolls: false)`。
//   2. `AppScreen` 的 `scrolls == false` 分支在 `stack` 上有 `.safeAreaPadding(.bottom)`。
//   3. 键盘弹出时，SwiftUI 把键盘高度计入**底部 safe area**；
//      `safeAreaPadding` 不是固定值，它读的正是这个动态安全区，于是内容整体上推。
//   4. 键盘收起时该安全区归零，padding 自动消失——不需要监听通知、不需要手写偏移。
//
// 关键差别（AppScreen 里已写明，这里再点一次因为最容易搞反）：
//   `.ignoresSafeArea(.keyboard)` 的效果是**无视**键盘安全区 → 内容**不上推**、被盖住，
//   恰好是要解决的那个毛病。所以这里只能靠 safe area，绝不能去忽略它。
//
// 如果将来发现密码框真的被盖住了，**先查 `AppScreen` 的 `scrolls: false` 分支**，
// 不要在本文件里再加一层 padding —— 那会把键盘高度补偿两次，内容弹到屏幕外，
// 而且 `scrolls: true` 的另外 23 个页面完全不受这条链影响，两边会开始漂移。
//
// ─────────────────────────────────────────────────────────────────
// 为什么拆成 外壳 + Content 两层（与本项目其他页面同一约定）
// ─────────────────────────────────────────────────────────────────
//
//   LoginStepContent  ← 纯内容：无 AppScreen、无导航，可离屏渲染
//   LoginStepView     ← 外壳：AppScreen { LoginStepContent() }
//
// `AppScreen` 内部是 ScrollView 家族；`ImageRenderer` 没有滚动宿主，
// 整页渲染出来只剩背景 → 拿不到像素基线（门禁 G-16 判 0 张）。
// 内容层是普通 `VStack`，可以离屏渲染，基线才拍得出来。
// 这与 RegisterContent / LoginContent / HomeContent 的拆法完全一致。
//
// 本内容的两个步骤都**不含任何滚动容器**，所以 `scrolls: false` 是如实的声明，
// 不是为了让渲染通过而撒的谎。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 两步登录的全部可见文案。
///
/// 全部走 L10n 真源（`localization/Localizable.xcstrings`），本文件不写任何字面量。
/// 这样 `lint-no-cjk-literals.py` 与 `lint-xcstrings-keys-used.py` 两条门禁都能过，
/// 而且以后加语言只需要动 catalog。
public enum LoginStepCopy {

    public static var title: String { L10n.text("auth.login.title") }

    /// 第一步的副标题：明确告诉用户"这一步只填邮箱"。
    ///
    /// 复用 `auth.login.subtitle`（"Sign in with the email you registered."）——
    /// 它本来就是描述登录的，而且第一页确实是在填注册时的邮箱。
    /// 不为它新造 key：同一句话两处文案是最容易漂移的地方。
    public static var emailStepSubtitle: String { L10n.text("auth.login.subtitle") }

    /// 第二步的副标题：只显示已确认的邮箱，让用户知道自己在给哪个账号输密码。
    public static var passwordStepSubtitle: String { L10n.text("auth.login.passwordStepSubtitle") }

    public static var emailLabel: String { L10n.text("auth.login.emailLabel") }
    public static var emailPlaceholder: String { L10n.text("auth.login.emailPlaceholder") }
    public static var passwordLabel: String { L10n.text("auth.login.passwordLabel") }

    /// 第一步的主按钮。用「Continue」而不是「Next」：
    /// 它表达的是"这一步完成了，继续"，而不是"跳到下一个编号"。
    public static var continueTitle: String { L10n.text("auth.login.continueTitle") }

    /// 第二步的主按钮。
    public static var signInTitle: String { L10n.text("auth.login.submitTitle") }

    /// 第二步的「返回上一步」。
    public static var backToEmailTitle: String { L10n.text("auth.login.backToEmail") }

    /// 注册入口的引导语与动作。
    ///
    /// **复用 `LoginView` 用的那两条 key，不新造文字**：注册是同一个动作，
    /// 两处文案必须字字相同。新造 key 就会出现「New to Onway?」和
    /// 「New here?」两种说法，用户以为点了不一样的东西。
    public static var createAccountPrompt: String { L10n.text("auth.login.createAccountPrompt") }
    public static var createAccountAction: String { L10n.text("auth.login.createAccountAction") }
}

// MARK: - 内容层

/// 两步登录的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 状态：`@State` 持有一个 `LoginStepState`（值类型），`step` 与已确认的 `email`
/// 都在它里面。这里自己不再存一份 email——两份状态一定会不同步。
public struct LoginStepContent: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onAuthenticated: () -> Void
    /// 跳到注册页。
    ///
    /// 为什么两步页也必须带这个入口：`AuthFlowRoot` 里 `case .register` 的唯一
    /// 入口原本在 `LoginView.onCreateAccount`。把登录换成两步页之后，
    /// 若这里不接，`.register` 就成了死代码——**新用户无法注册**。
    /// 这是 Lead 明确点出的底线要求（原「不要加注册页跳转」约束已撤销）。
    private let onCreateAccount: () -> Void

    // MARK: 状态

    /// 两步状态机。`step` 与 `email` 的唯一来源。
    @State private var stepState: LoginStepState

    /// 密码草稿。
    ///
    /// 为什么密码**不放**在 `LoginStepState` 里：那是个纯值类型，要能被单测
    /// 逐帧断言、要能 `Equatable`。把密码塞进去，等于让"哪一步"的状态机
    /// 同时承担"敏感数据保管"的职责，而后者要的不是值语义，是"别被打印到日志"。
    /// 两件事分开，各自才能做对。
    @State private var password = ""

    /// 是否已经按过第一步的 Continue。
    ///
    /// 用途：必填提示不能一进页面就红一片——用户还没动手，先被指责一遍。
    /// 点了 Continue 之后才展示。
    @State private var hasAttemptedAdvance = false

    /// 第一步被拒后要显示的错误。
    ///
    /// 存在 `@State` 而不是从 `viewModel` 读：这一步**根本不发请求**，
    /// `viewModel.phase` 在这里永远是 `.idle`，读它拿不到任何东西。
    @State private var emailStepError: FieldError?

    // MARK: 初始化

    /// - Parameters:
    ///   - viewModel: 认证状态机（真正的登录请求由它发）
    ///   - prefilledEmail: 预填邮箱。注册成功后「账号已创建，请登录」会带过来
    ///     （function.md §2.1），用户不必凭记忆重打
    ///   - initialStep: 起始步骤。默认 `.email`。
    ///
    ///     **预填邮箱不会自动跳到第二步**——这是刻意的：预填值可能来自上一个页面，
    ///     用户还没确认过它，不该被当成"已确认"。所以预填只填内容，不改变步骤。
    ///
    ///     需要直接构造第二步时（快照测试、深链恢复），显式传 `initialStep: .password`。
    ///     不给这个参数，第二步就只有"用户点了 Continue"这一条到达路径，
    ///     测试里根本拍不到它——第一版就是这样，`LoginStep_password` 那张基线
    ///     实际渲染成了第一步，等于没测。
    ///   - onAuthenticated: 登录成功后的回调（由外壳决定跳哪一页）
    public init(
        viewModel: AuthViewModel,
        prefilledEmail: String = "",
        initialStep: LoginStep = .email,
        onAuthenticated: @escaping () -> Void = {},
        onCreateAccount: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.onAuthenticated = onAuthenticated
        self.onCreateAccount = onCreateAccount
        // 预填邮箱直接落在状态机里：它不是"用户刚输入的"，不经过校验。
        // 校验发生在他点 Continue 的时候。
        self._stepState = State(
            initialValue: LoginStepState(step: initialStep, email: prefilledEmail)
        )
    }

    // MARK: - Body

    public var body: some View {
        // 步骤之间用 switch 穷尽。加第三步（如验证码）时编译期强制回来处理，
        // 不会像 `if isPasswordStep { … } else { … }` 那样把新情况悄悄吸进 else。
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            switch stepState.step {
            case .email:
                emailStep
            case .password:
                passwordStep
            }
        }
        .onChange(of: viewModel.phase) { _, newPhase in
            if newPhase == .succeeded {
                onAuthenticated()
            }
        }
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 第一步：邮箱
    // ═══════════════════════════════════════════════════════════════════
    //
    // 这一步**只有** Email 输入 + Continue。没有密码框、没有注册入口。
    // 「只有邮箱」是 Owner 的明确要求，也是本卡存在的理由：
    // 同屏两栏时用户会先看到密码框，注意力被分走，填错邮箱的概率更高。

    private var emailStep: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            CardContainer {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    // T758：`errorMessage` 参数已删（README #16）。错误仍可见——
                    // 由调用处在字段下方用 `inlineFieldError` 渲染同一文案。
                    AppTextField(
                        label: LoginStepCopy.emailLabel,
                        text: emailBinding,
                        placeholder: LoginStepCopy.emailPlaceholder
                    )
                    inlineFieldError(emailInlineError)
                }
            }

            AppButton(LoginStepCopy.continueTitle) {
                advance()
            }

            // 注册入口放**第一步**，不放第二步。
            //
            // 理由：新用户进来是"还没有账号"的状态，他看到的第一屏就是这一步。
            // 若藏到第二步，他得先随便填个邮箱、点 Continue，到输密码那页
            // 才发现可以注册——那时他会以为自己已经进了某个流程，中途退出来注册。
            // 放在第一屏底部，与 `LoginView` 原来的位置一致，用户不用重新找。
            createAccountRow
        }
    }

    /// 「New to Onway? / Create an account」。
    ///
    /// 用 `AppButton(.text)` 而不是自绘一段可点文字：G-14 要求用 App 系列原语，
    /// 而且文字按钮已经带好 44pt 触控高度与无障碍特征（自绘那段会丢掉）。
    private var createAccountRow: some View {
        VStack(spacing: AppSpacing.xs) {
            Text(LoginStepCopy.createAccountPrompt)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
            AppButton(LoginStepCopy.createAccountAction, style: .text) {
                onCreateAccount()
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 邮箱字段的绑定。
    ///
    /// 走一个 computed Binding 而不是直接把 `stepState.email` 拿出来：
    /// `LoginStepState.email` 是 `private(set)`（状态只能经 `advance` / `back` 改），
    /// 而输入框每敲一个字符就要写回。这里让 setter 只写「未确认的草稿」那一层，
    /// 确认（trim + 校验 + 落库）仍然只发生在 `advance(email:)` 一处。
    ///
    /// 具体做法：`back()` 时状态机保留了 email，用户继续编辑就覆盖它；
    /// 但**不改 step**。于是"改了但没点继续"不会让状态机以为邮箱已确认。
    private var emailBinding: Binding<String> {
        Binding(
            get: { stepState.email },
            set: { newValue in
                // 清掉上一次的错误：用户一开始改，那条红字就该消失，
                // 否则他会以为改了也没用。
                if emailStepError != nil { emailStepError = nil }
                stepState = LoginStepState(step: stepState.step, email: newValue)
            }
        )
    }

    private var emailInlineError: String? {
        guard hasAttemptedAdvance || !stepState.email.isEmpty else { return nil }
        guard let emailStepError else { return nil }
        return FieldErrorText.text(for: emailStepError)
    }

    /// 点 Continue：校验通过才进下一步。
    ///
    /// **不合法就原地不动**，并在邮箱框下方显示原因。
    /// 如果这里改成"先跳过去再说"，用户会在一个空邮箱的密码页输完密码，
    /// 然后拿到一句与邮箱无关的 401，永远想不明白哪里错了。
    private func advance() {
        hasAttemptedAdvance = true
        emailStepError = nil

        // 先算出错误（用于展示），再让状态机决定要不要前进。
        // 两者用的是同一个 `AuthValidation.emailError`，不会分叉。
        let error = AuthValidation.emailError(stepState.email)
        guard error == nil else {
            emailStepError = error
            return
        }

        // `advance` 自己再校验一次（它是状态机的公开契约，不能依赖调用方先查过）。
        // 返回 false 说明两边判断不一致——那种情况不该静默吞掉。
        guard stepState.advance(email: stepState.email) else {
            emailStepError = AuthValidation.emailError(stepState.email)
            return
        }
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 第二步：密码
    // ═══════════════════════════════════════════════════════════════════
    //
    // 这一步**只有** Password 输入 + Sign in + 返回上一步。
    // 邮箱不在这里重新输入——它已经确认过了，重输一遍只会让用户怀疑是不是搞错了。
    // 也没有注册入口：注册留在既有 LoginView（本卡约束 2）。

    private var passwordStep: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // 展示已确认的邮箱，并给一个"改它"的入口。
            // 不给的话，用户发现邮箱打错就只能杀进程重来。
            accountSummary

            CardContainer {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppTextField(
                        label: LoginStepCopy.passwordLabel,
                        text: $password,
                        kind: .secure
                    )
                    inlineFieldError(passwordInlineError)
                }
            }

            AppButton(
                LoginStepCopy.signInTitle,
                isLoading: viewModel.phase.isSubmitting,
                isEnabled: !viewModel.phase.isSubmitting
            ) {
                submit()
            }

            backRow
            failureSection
        }
    }

    /// 已确认的邮箱 + 返回上一步。
    private var accountSummary: some View {
        CardContainer(padding: .compact) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(LoginStepCopy.emailLabel)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                Text(stepState.email)
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }

    private var backRow: some View {
        AppButton(LoginStepCopy.backToEmailTitle, style: .text) {
            // `back()` 保留 email（状态机的公开契约），所以用户回来时
            // 看到的是自己刚填的地址，光标放进去改一个字就能继续。
            stepState.back()
            // 回到邮箱步时把密码清掉：它属于上一步的尝试，留着既没用又是敏感数据。
            // 同时清掉"已经点过"的标记，让必填提示不要立刻跳出来。
            password = ""
            hasAttemptedAdvance = false
            emailStepError = nil
        }
    }

    private var passwordInlineError: String? {
        guard let error = serverFieldErrors[AuthValidation.Field.password] else { return nil }
        return FieldErrorText.text(for: error)
    }

    private var serverFieldErrors: [String: FieldError] {
        if case .loginFailed(.validation(let errors)) = viewModel.phase {
            return AuthValidation.codesByField(errors)
        }
        return [:]
    }

    /// 提交登录。
    ///
    /// 只把 `stepState.email`（已确认、已 trim）和密码交给 ViewModel。
    /// 归一化（小写 / NFC）在 ViewModel 里做——这里再做一次就是两处规则。
    private func submit() {
        guard stepState.canSubmitPassword else { return }

        // 空密码本地拦下，省一次必然 401 的往返。
        // 注意**只**判非空：登录不套注册的 8–64 长度规则，
        // 那会把老账号挡在客户端门口，用户连 401 都收不到。
        guard !password.isEmpty else { return }

        Task {
            await viewModel.login(email: stepState.email, password: password)
        }
    }

    // MARK: - 整页失败提示

    @ViewBuilder
    private var failureSection: some View {
        if case .loginFailed(let failure) = viewModel.phase,
           let message = FieldErrorText.text(forLogin: failure) {
            CardContainer(padding: .compact) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.warning)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .accessibilityHidden(true)
                    Text(message)
                        .font(AppFont.subheadline)
                        .foregroundStyle(AppColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    /// 字段级错误行（T758 取代 `AppTextField.errorMessage`）。
    ///
    /// 为什么放在调用处而不是组件里：README #16 的结论是「错误展示由页面用
    /// `FieldErrorText` / `Text` 承担」，组件不再持有校验语义。文案来源不变
    /// （`FieldErrorText`），只是渲染位置从组件内部挪到字段下方一行 —— 用户看到的
    /// 仍是同一句红字，错误没有被静默。
    @ViewBuilder
    private func inlineFieldError(_ message: String?) -> some View {
        if let message, !message.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Image(systemName: "exclamationmark.circle")
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .accessibilityHidden(true)
                Text(message)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 外壳

/// 两步登录页外壳。
///
/// 只做两件事：套 `AppScreen` 导航骨架、把内容交给 `LoginStepContent`。
/// 视觉细节一律在 `LoginStepContent`，本类型不写任何布局。
///
/// `scrolls: false` 是这个页面能真的可用（键盘不盖住密码框）的前提，
/// 也是它能被离屏渲染出基线的前提——两条理由都指向同一个参数，见文件头。
public struct LoginStepView: View {

    private let viewModel: AuthViewModel
    private let prefilledEmail: String
    private let initialStep: LoginStep
    private let onAuthenticated: () -> Void
    private let onCreateAccount: () -> Void

    public init(
        viewModel: AuthViewModel,
        prefilledEmail: String = "",
        initialStep: LoginStep = .email,
        onAuthenticated: @escaping () -> Void = {},
        onCreateAccount: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.prefilledEmail = prefilledEmail
        self.initialStep = initialStep
        self.onAuthenticated = onAuthenticated
        self.onCreateAccount = onCreateAccount
    }

    public var body: some View {
        AppScreen(title: LoginStepCopy.title) {
            LoginStepContent(
                viewModel: viewModel,
                prefilledEmail: prefilledEmail,
                initialStep: initialStep,
                onAuthenticated: onAuthenticated,
                onCreateAccount: onCreateAccount
            )
        }
    }
}

// MARK: - Previews

/// Preview 专用的最小 Repository。
///
/// 不 import OnwayData 的 Mock：两步页只关心"点下去之后走哪条分支"，
/// 顺手引入完整 Mock 会让这个文件的依赖看起来比实际重。
private struct LoginStepPreviewRepository: AuthRepository {
    func register(_ draft: RegistrationDraft) async throws -> RegistrationResult {
        RegistrationResult(
            userId: UserId("U-0001"),
            displayName: draft.displayName,
            email: draft.email
        )
    }

    func login(email: String, password: String) async throws -> LoginResult {
        LoginResult(userId: UserId("U-0001"), displayName: "Siti Aminah", token: "preview")
    }
}

#Preview("Step 1 · Email") {
    LoginStepView(
        viewModel: AuthViewModel(
            repository: LoginStepPreviewRepository(),
            tokenStore: InMemoryAuthTokenStore()
        )
    )
}

#Preview("Step 2 · Password") {
    LoginStepView(
        viewModel: AuthViewModel(
            repository: LoginStepPreviewRepository(),
            tokenStore: InMemoryAuthTokenStore()
        ),
        prefilledEmail: "siti.aminah@example.com"
    )

}
