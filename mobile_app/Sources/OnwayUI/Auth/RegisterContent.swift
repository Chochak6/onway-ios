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
        // T859 玻璃重设计（pages/02-auth-register）：
        //   大标题 `t40` ink → 四个独立 `AppTextField(glass:)` 玻璃槽（标签在槽上方）
        //   → 阶段提示玻璃卡（已建账号但自动登录失败 / 409 等，逻辑与文案不变）。
        // 注册入口（signInRow）移到外壳 footer 主按钮下方，与新设计页面底部一致。
        VStack(alignment: .leading, spacing: 0) {
            glassTitle
            formFields
                .padding(.top, AppSpacing.xxl)
            phaseSection
                .padding(.top, AppSpacing.lg)
        }
        .padding(.top, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 玻璃标题（T859）

    /// 玻璃注册页的大标题 `t40` 700 `ink`。文案沿用既有「创建账号」键
    /// `auth.register.submitTitle`（catalog 无独立 title 键；不新增 L10n key）。
    private var glassTitle: some View {
        Text(RegisterCopy.submitTitle)
            .appGlassType(.t40)
            .foregroundStyle(AppGlassColor.ink)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - 玻璃表单（T859）

    /// 四个独立的 `AppTextField(glass: true)` 玻璃槽 + 槽上方 t13 ink2 标签；
    /// 行内错误由槽自带 `errorMessage` 承载（文案来源不变）。
    ///
    /// **字段顺序不变**（Owner 2026-12-09 修订）：Email → Password → Confirm → Display name；
    /// 刻意全部内联在这个 VStack 里（源码顺序 = 渲染顺序，与旧实现同一验收口径）。
    private var formFields: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // Email + 条件提示（邮箱格式合法后才显示「不可更改」，T859 前既有口径）。
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                AppTextField(
                    label: RegisterCopy.emailLabel,
                    text: text(for: \.email),
                    placeholder: RegisterCopy.emailPlaceholder,
                    glass: true,
                    errorMessage: inlineError(
                        field: AuthValidation.Field.email,
                        local: form.emailError
                    )
                )

                if showsEmailImmutableNote {
                    hint(RegisterCopy.emailImmutableNote)
                }
            }

            AppTextField(
                label: RegisterCopy.passwordLabel,
                text: text(for: \.password),
                kind: .secure,
                placeholder: RegisterCopy.passwordPlaceholder,
                glass: true,
                errorMessage: inlineError(
                    field: AuthValidation.Field.password,
                    local: form.passwordError
                )
            )

            AppTextField(
                label: RegisterCopy.confirmPasswordLabel,
                text: text(for: \.confirmation),
                kind: .secure,
                placeholder: RegisterCopy.confirmPasswordPlaceholder,
                glass: true,
                errorMessage: inlineError(
                    field: AuthValidation.Field.confirmation,
                    local: form.confirmationError
                )
            )

            AppTextField(
                label: RegisterCopy.displayNameLabel,
                text: text(for: \.displayName),
                placeholder: RegisterCopy.displayNamePlaceholder,
                glass: true,
                errorMessage: inlineError(
                    field: AuthValidation.Field.displayName,
                    local: form.displayNameError
                )
            )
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

    /// 字段下方的说明行（T859 玻璃档：t13 ink2 + `AppGlyphView(.info)`）。
    /// 图标纯装饰（同一句话已由文字表达），对 VoiceOver 隐藏。
    private func hint(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            AppGlyphView(.info, size: 13, weight: .regular)
                .foregroundStyle(AppGlassColor.ink2)
                .accessibilityHidden(true)
            Text(text)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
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
    /// T859：改 L1 玻璃卡（`CardContainer(glass: .glass)`）+ 玻璃字阶；逻辑/文案零改。
    private func accountCreatedSection(email createdEmail: String) -> some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    AppGlyphView(.check, size: 13, weight: .semibold)
                        .foregroundStyle(AppGlassColor.ok)
                        .accessibilityHidden(true)
                    Text(RegisterCopy.accountCreatedTitle)
                        .appGlassType(.t17)
                        .foregroundStyle(AppGlassColor.ink)
                }

                Text(RegisterCopy.accountCreatedMessage)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)

                // 决策 4：注册成功后强化一次。此刻账号确实已建，
                // 是唯一还能把这句话递到用户眼前的时机（成功后页面就跳走了）。
                Text(RegisterCopy.emailReminderStrong)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                // 已建账号的邮箱直接展示，避免用户去登录页凭记忆重打一遍
                Text(createdEmail)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.teal)
                    .textSelection(.enabled)

                AppButton(RegisterCopy.signInAction, style: .secondary, glass: true) {
                    onSignIn()
                }
            }
        }
    }

    @ViewBuilder
    private func failureSection(_ failure: AuthFailure) -> some View {
        // 逐字段错误由输入框行内承担，这里不再重复一遍
        if let message = FieldErrorText.text(forRegistration: failure) {
            CardContainer(padding: .compact, glass: .glass) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                        AppGlyphView(.warning, size: 13, weight: .regular)
                            .foregroundStyle(AppGlassColor.danger)
                            .accessibilityHidden(true)
                        Text(message)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // AC-F01-19：409 的提示里必须带可点的登录入口。
                    // 场景是真实的：超时重试后收到的 409，那个账号其实是自己刚建的。
                    if failure == .emailAlreadyRegistered {
                        AppButton(RegisterCopy.signInAction, style: .secondary, glass: true) {
                            onSignIn()
                        }
                    }
                }
            }
        }
    }

}
