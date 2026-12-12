// OnwayUI —— F-01 认证：注册页「可离屏渲染的内容层」
//
// 为什么要有这一层（这是全项目 25 个页面都要遵守的约定）：
//
// `AppScreen` 的 body 是 `ScrollView`。`ImageRenderer` 没有滚动宿主，
// **不布局 scroll content**，于是整页渲染出来只剩背景——像素基线拿不到，
// 门禁 G-16 判「0 张基线」，用户「UI 必须有 Snapshot Test」的硬规则在页面上不可执行。
//
// 拆法：
//   RegisterContent  ← 纯内容（本文件）：无 AppScreen、无 ScrollView、无导航，可离屏渲染
//   RegisterView     ← 外壳（RegisterView.swift）：AppScreen(title:) { RegisterContent() } + 导航
//
// 于是快照测试拍 `RegisterContent`，看守布局/标签/边框/错误文案/深色 token；
// 外壳那层只是导航容器，不承载视觉信息，不需要像素基线。
//
// 本文件**不得**出现：AppScreen、ScrollView、navigationTitle、toolbar。
// 一旦出现，页面就退回「拍不出基线」的状态，G-16 会重新报 0 张。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 注册页内容

/// 注册表单的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 文案统一取自 `RegisterCopy`（在 RegisterView.swift），本文件不写字面量——
/// 否则快照测试比对的字符串会与实际渲染的字符串分叉。
public struct RegisterContent: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onSignIn: () -> Void

    // MARK: 表单草稿
    //
    // 为什么是外部传入的 `RegisterFormState` 而不是 5 个 `@State`（T171）：
    // 主按钮已经移到 `RegisterView` 的 `AppScreen.footer` 闭包里 —— 那才是它
    // 不随键盘漂移的原因（旧位置在内容流里，位置 = f(内容高度)，键盘一挤压就漂移，
    // 实测被盖住 83pt）。字段在这里、按钮在那里，两者必须看到**同一份**草稿，
    // 否则按钮拿不到用户填的四个字段。
    //
    // 为什么不改成把字段也搬进外壳：`RegisterContent` 是**离屏渲染的载体**
    // （像素基线拍的就是它），掏空之后基线就拍不到真实表单了。
    //
    // 草稿**任何失败都不清空**（function.md §4.1 / NFR-11）—— 清空表单是用户
    // 暴怒的头号原因，所以这些字段没有「重置」入口，状态放在共享模型里也一样。
    private let form: RegisterFormState

    // MARK: 初始化

    /// - Parameters:
    ///   - viewModel: 认证状态机（归一化、请求编排、phase 都在它里面）
    ///   - form: 表单草稿与校验状态。由外壳持有，并与底部主按钮共享
    ///   - onSignIn: 跳到登录页（409 的提示里必须带可点的登录入口，AC-F01-19）
    public init(
        viewModel: AuthViewModel,
        form: RegisterFormState,
        onSignIn: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.form = form
        self.onSignIn = onSignIn
    }

    // MARK: - Body

    public var body: some View {
        // ⚠️ 主按钮**不在**这里 —— 它移到了 `RegisterView` 的 AppScreen footer 闭包
        //   （T171）。按钮放在内容流里时，位置 = f(内容总高度)，键盘一挤压就漂移，
        //   实测被盖住 83pt。底栏走 safeAreaInset(edge: .bottom)，
        //   位置相对键盘恒定，是平台行为，不靠任何手算补偿量。
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            formCard
            signInRow
            phaseSection
        }
    }

    // MARK: - 表单

    private var formCard: some View {
        // H2（UI-AUDIT-20261212）：这里原先直接堆 4 个 `AppTextField`，
        // 而 `AppTextField` 自带 1pt 描边白框 —— 于是卡片里又套了四个白框，
        // 是**两层容器**。设计稿 `glass-shots-v2/02-register.png` 里卡片内是
        // 「图标 + 标签 + 值」无边框；`AppFormRow.swift:34-38` 的视觉契约也明写
        // 同一句话：「**无描边**。卡片本身就是容器，行不套第二个框」。
        //
        // 现在改成与登录页同一套：`AppFormRow` 提供图标/标签/错误位，
        // 输入本身用 `AppTextField.bareInput`（无框、无描边），行间用
        // `AppFormDivider` 分隔。两页形态一致，也不会再各长各的。
        //
        // 顺序（Owner 2026-12-09 修订）：Email → Password → Confirm → Display name。
        // 「先输入账号，才输入密码」符合用户对表单的心理模型；
        // Display name 是资料项而不是凭据，放最后。
        //
        // 刻意**全部内联**在这个 VStack 里，不抽成 emailSection 之类的子属性：
        // 抽出去之后，源码里 emailLabel 会跑到 passwordLabel 后面（属性定义在下面），
        // 读源码的人看到的是「密码在邮箱之前」，与实际渲染顺序相反。
        // 验收也按行号比较（e < p < n），抽出去会直接判失败。
        //
        // 这个顺序同时决定 VoiceOver 的朗读顺序。
        CardContainer {
            VStack(spacing: 0) {
                AppFormRow(
                    icon: AppIcon.Field.email,
                    label: RegisterCopy.emailLabel,
                    errorMessage: inlineError(
                        field: AuthValidation.Field.email,
                        local: form.emailError
                    )
                ) {
                    AppTextField.bareInput(
                        kind: .plain,
                        text: text(for: \.email),
                        placeholder: RegisterCopy.emailPlaceholder
                    )
                    // 「不可更改」提示**按需显示**（Owner 2026-12-09 修订）：
                    // 只在邮箱已通过格式校验后出现一行 caption，不再常驻。
                    if showsEmailImmutableNote {
                        hint(RegisterCopy.emailImmutableNote, symbol: AppIcon.Field.info)
                    }
                }

                AppFormDivider()

                AppFormRow(
                    icon: AppIcon.Field.password,
                    label: RegisterCopy.passwordLabel,
                    errorMessage: inlineError(
                        field: AuthValidation.Field.password,
                        local: form.passwordError
                    )
                ) {
                    // H4（UI-AUDIT-20261212）：这里原先没传 placeholder，
                    // 于是四个框里只有 Password 是纯空白 —— 用户会以为
                    // 这栏「没加载出来」。补上与另外三栏同规格的占位提示。
                    AppTextField.bareInput(
                        kind: .secure,
                        text: text(for: \.password),
                        placeholder: RegisterCopy.passwordPlaceholder
                    )
                }
                // 密码规则**不再常驻**（Owner 2026-12-09 修订）。
                // 规则已在 tooShort / tooLong / tooLongBytes 三个错误态里，
                // 违规时才会出现——常驻只是把同一句话提前复述一遍，白占首屏。

                AppFormDivider()

                AppFormRow(
                    icon: AppIcon.Field.checkmarkCircle,
                    label: RegisterCopy.confirmPasswordLabel,
                    errorMessage: inlineError(
                        field: AuthValidation.Field.confirmation,
                        local: form.confirmationError
                    )
                ) {
                    AppTextField.bareInput(
                        kind: .secure,
                        text: text(for: \.confirmation),
                        placeholder: RegisterCopy.confirmPasswordPlaceholder
                    )
                }

                AppFormDivider()

                AppFormRow(
                    icon: AppIcon.Field.displayName,
                    label: RegisterCopy.displayNameLabel,
                    errorMessage: inlineError(
                        field: AuthValidation.Field.displayName,
                        local: form.displayNameError
                    )
                ) {
                    AppTextField.bareInput(
                        kind: .plain,
                        text: text(for: \.displayName),
                        placeholder: RegisterCopy.displayNamePlaceholder
                    )
                }
            }
        }
    }

    /// 邮箱格式是否已通过校验（且非空）。
    ///
    /// 提示降级（Owner 2026-12-09 修订）：`emailImmutableNote` 只在**邮箱已通过
    /// 格式校验**后才显示。这句话是产品级告知（拼错邮箱 + 无找回密码 + 无改邮箱 =
    /// 账号永久无法恢复），删了会让用户失去唯一的挽救时机；但常驻会在用户还没
    /// 开始输入时就占掉一行视觉。
    ///
    /// 判定用 `isValidEmail` 而不是另写一条正则：两处规则分叉时会出现
    /// 「这里说格式对、那里说格式错」的自相矛盾。
    /// 空字符串不算通过——`emailError("")` 返回 `.required`，这里显式挡掉。
    private var showsEmailImmutableNote: Bool {
        guard !form.email.isEmpty else { return false }
        return AuthValidation.isValidEmail(form.email)
    }

    /// 字段下方的说明行。图标纯装饰（同一句话已由文字表达），对 VoiceOver 隐藏。
    private func hint(_ text: String, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            Image(systemName: symbol)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityHidden(true)
            Text(text)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 草稿绑定

    /// 字段 → 共享草稿的双向绑定。
    ///
    /// 字段在内容层、主按钮在 `RegisterView` 的 footer，草稿必须只有一份
    /// （否则按钮拿不到用户填的值），所以不能再用 `$email` 这类 `@State` 投影，
    /// 改成显式 `Binding`。
    ///
    /// 写入时顺手 `clearAttemptFlag()`：用户开始改输入就说明在尝试修，
    /// 那时还挂着上一次提交的红字会让人以为改了也没用（与登录页同一处理）。
    private func text(
        for keyPath: ReferenceWritableKeyPath<RegisterFormState, String>
    ) -> Binding<String> {
        Binding(
            get: { self.form[keyPath: keyPath] },
            set: { newValue in
                self.form[keyPath: keyPath] = newValue
                self.form.clearAttemptFlag()
            }
        )
    }

    // MARK: - 操作

    // ⚠️ 主按钮**不在这里**（T171）。它由 `RegisterView` 交给
    //   `AppScreen` 的 footer 闭包，走 safeAreaInset(edge: .bottom)。
    //   内容层只保留次要入口（去登录页）与整页提示。

    private var signInRow: some View {
        // 上下排而不是左右排：AppButton 自身是 maxWidth: .infinity，
        // 塞进 HStack 会把左侧文案挤成两三个字一行。
        VStack(spacing: AppSpacing.xs) {
            Text(RegisterCopy.signInPrompt)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
            AppButton(RegisterCopy.signInAction, style: .text) {
                onSignIn()
            }
        }
        .frame(maxWidth: .infinity)
    }

    // 提交动作**不在这里**了（T171）：主按钮在 `RegisterView` 的 footer 里，
    // 由外壳读同一份 `RegisterFormState` 后调 `AuthViewModel.register`。
    // 内容层只把错误显示出来，不重复实现一遍校验与请求。

    // MARK: - 行内错误

    /// 某字段此刻该显示的错误文案。
    ///
    /// 优先级：**服务端逐字段错误 > 本地校验错误**。
    /// 服务端说的是这次请求的最终裁决，本地规则再对也不该盖掉它。
    ///
    /// 本地那一条（含「什么时候才显示」：用户开始输入或点过提交之后）
    /// 在 `RegisterFormState` 的 `*Error` 里算，本方法不重复一遍门控 ——
    /// 两处各写一份「什么时候显示」必然漂移。
    private func inlineError(field: String, local: String?) -> String? {
        // 服务端给的 FieldError 与本地产生的走同一条渲染路径：
        // 两者都只带 code，文案在 `FieldErrorText` 里统一由 catalog 解析。
        if let serverError = serverFieldErrors[field] {
            return FieldErrorText.text(for: serverError)
        }
        return local
    }

    /// 服务端 400 的逐字段错误（原样保留 code，不在这里转文案）。
    private var serverFieldErrors: [String: FieldError] {
        if case .registrationFailed(.validation(let errors)) = viewModel.phase {
            return AuthValidation.codesByField(errors)
        }
        return [:]
    }

    // MARK: - 阶段提示

    @ViewBuilder
    private var phaseSection: some View {
        switch viewModel.phase {
        case .registeredButLoginFailed(let createdEmail):
            accountCreatedSection(email: createdEmail)
        case .registrationFailed(let failure):
            failureSection(failure)
        case .idle, .submitting, .succeeded, .loginFailed:
            EmptyView()
        }
    }

    /// 账号已创建、但自动登录失败。**不是错误**——账号是真的建好了。
    private func accountCreatedSection(email createdEmail: String) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.confirm)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.success)
                        .accessibilityHidden(true)
                    Text(RegisterCopy.accountCreatedTitle)
                        .font(AppFont.headline)
                        .foregroundStyle(AppColor.textPrimary)
                }

                Text(RegisterCopy.accountCreatedMessage)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                // 决策 4：注册成功后强化一次。此刻账号确实已建，
                // 是唯一还能把这句话递到用户眼前的时机（成功后页面就跳走了）。
                Text(RegisterCopy.emailReminderStrong)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                // 已建账号的邮箱直接展示，避免用户去登录页凭记忆重打一遍
                Text(createdEmail)
                    .font(AppFont.callout)
                    .foregroundStyle(AppColor.primary)
                    .textSelection(.enabled)

                AppButton(RegisterCopy.signInAction, style: .secondary) {
                    onSignIn()
                }
            }
        }
    }

    @ViewBuilder
    private func failureSection(_ failure: AuthFailure) -> some View {
        // 逐字段错误由输入框行内承担，这里不再重复一遍
        if let message = FieldErrorText.text(forRegistration: failure) {
            CardContainer(padding: .compact) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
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

                    // AC-F01-19：409 的提示里必须带可点的登录入口。
                    // 场景是真实的：超时重试后收到的 409，那个账号其实是自己刚建的。
                    if failure == .emailAlreadyRegistered {
                        AppButton(RegisterCopy.signInAction, style: .secondary) {
                            onSignIn()
                        }
                    }
                }
            }
        }
    }
}
