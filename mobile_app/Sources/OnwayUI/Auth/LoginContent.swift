// OnwayUI —— F-01 认证：登录页「可离屏渲染的内容层」
//
// 与 RegisterContent 同一套拆法（全项目 25 个页面都要遵守的约定）：
//
//   LoginContent  ← 纯内容（本文件）：无 AppScreen、无 ScrollView、无导航，可离屏渲染
//   LoginView     ← 外壳（LoginView.swift）：AppScreen(title:subtitle:) { LoginContent() } + 导航
//
// 为什么必须拆：`AppScreen` 的 body 是 `ScrollView`，而 `ImageRenderer` 没有滚动宿主、
// 不布局 scroll content，整页渲染只剩背景 → 拿不到像素基线 → 门禁 G-16 判 0 张，
// 「UI 必须有 Snapshot Test」在页面上不可执行。抽成普通 VStack 才能离屏渲染。
//
// 本文件**不得**出现：AppScreen、ScrollView、navigationTitle、toolbar。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 登录页内容

/// 登录表单的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 文案统一取自 `LoginCopy`（在 LoginView.swift），本文件不写字面量。
public struct LoginContent: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onCreateAccount: () -> Void

    // MARK: 表单草稿
    //
    // 为什么是外部传入的 `LoginFormState` 而不是三个 `@State`：
    // 主按钮已经移到 `LoginView` 的 `AppScreen.footer` 闭包里（那才是它
    // 不随键盘漂移的原因）。字段在这里、按钮在那里，两者必须看到**同一份**草稿，
    // 否则按钮拿不到用户填的邮箱密码。共享一个 @Observable 模型是最小改动。
    //
    // 为什么不改成把字段也搬进外壳：`LoginContent` 是**离屏渲染的载体**
    // （像素基线拍的就是它），掏空之后基线就拍不到真实表单了。
    private let form: LoginFormState

    // MARK: 初始化

    /// - Parameters:
    ///   - viewModel: 认证状态机
    ///   - form: 表单草稿与校验状态。由外壳持有并与底部主按钮共享
    ///   - onCreateAccount: 跳到注册页
    public init(
        viewModel: AuthViewModel,
        form: LoginFormState,
        onCreateAccount: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.form = form
        self.onCreateAccount = onCreateAccount
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T649 品牌头：图标托 + Onway（替代已删的导航大标题「Welcome back」）。
            // 头部在内容流顶部，键盘弹起靠滚动避让，不压输入框（T162 口径）。
            AuthBrandHeader()
            formCard
            failureSection
            createAccountRow
        }
    }

    // MARK: - 表单
    //
    // 2026-12-11 重做：改成设计图的「一张卡 + 两行 + 中间一条发丝线」。
    //
    // 旧形态是「标签在框外 + 独立 1pt 描边白框」，两个字段各套一层框 ——
    // 与设计图相比多了一层边框，且每页自己拼，形态逐页漂移。
    // 现在统一走 AppFormRow（无描边，图标槽 + 标签 + 值）与 AppFormDivider。
    //
    // ⚠️ 主按钮**不在**这里了 —— 它移到了 LoginView 的 AppScreen footer 闭包。
    //   原因：按钮放在内容流里，键盘一弹出内容被挤压，按钮相对屏幕的位置
    //   就取决于内容多高，必然上漂（Owner 实测反馈的原缺陷）。
    //   底栏走 safeAreaInset(edge: .bottom)，位置相对键盘恒定。

    private var formCard: some View {
        CardContainer {
            VStack(spacing: 0) {
                AppFormRow(
                    icon: AppIcon.Field.email,
                    label: LoginCopy.emailLabel,
                    errorMessage: serverErrorText(for: AuthValidation.Field.email)
                        ?? form.emailError
                ) {
                    AppTextField.bareInput(
                        kind: .plain,
                        text: Binding(
                            get: { form.email },
                            set: { form.email = $0; form.clearAttemptFlag() }
                        ),
                        placeholder: LoginCopy.emailPlaceholder
                    )
                }

                AppFormDivider()

                AppFormRow(
                    icon: AppIcon.Field.password,
                    label: LoginCopy.passwordLabel,
                    errorMessage: serverErrorText(for: AuthValidation.Field.password)
                        ?? form.passwordError
                ) {
                    AppTextField.bareInput(
                        kind: .secure,
                        text: Binding(
                            get: { form.password },
                            set: { form.password = $0; form.clearAttemptFlag() }
                        ),
                        // H3（UI-AUDIT-20261212）：这里原本没传 placeholder，
                        // 于是密码行是个**纯空白行** —— 而上面邮箱行有
                        // `you@example.com` 示例值，两行并排看，密码那行像
                        // 「没加载出来」。占位提示不是装饰：它告诉用户
                        // 「这一行是等你要填的」。
                        placeholder: LoginCopy.passwordPlaceholder
                    )
                }
            }
        }
    }

    private var createAccountRow: some View {
        VStack(spacing: AppSpacing.xs) {
            Text(LoginCopy.createAccountPrompt)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
            AppButton(LoginCopy.createAccountAction, style: .text) {
                onCreateAccount()
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 行内错误
    //
    // 提交动作本身**不在这里**了：主按钮在 LoginView 的 footer 里，
    // 由外壳调用 `AuthViewModel.login`。内容层只负责把服务端错误显示出来。
    // 两条规则（本地校验 vs 服务端错误）不能各写一份，本地那条在
    // `LoginFormState.emailError` / `.passwordError`，这里只管服务端那条。

    /// 服务端返回的字段错误文案。没有则 `nil`。
    private func serverErrorText(for field: String) -> String? {
        guard let serverError = serverFieldErrors[field] else { return nil }
        return FieldErrorText.text(for: serverError)
    }

    private var serverFieldErrors: [String: FieldError] {
        if case .loginFailed(.validation(let errors)) = viewModel.phase {
            return AuthValidation.codesByField(errors)
        }
        return [:]
    }

    // MARK: - 整页提示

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
}
