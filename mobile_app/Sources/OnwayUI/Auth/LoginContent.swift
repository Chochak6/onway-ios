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

    @State private var email: String
    @State private var password = ""
    @State private var hasAttemptedSubmit = false

    // MARK: 初始化

    /// - Parameters:
    ///   - viewModel: 认证状态机
    ///   - prefilledEmail: 预填邮箱。注册成功后「账号已创建，请登录」会带过来
    ///     （function.md §2.1：引导到登录页并预填邮箱），用户不必凭记忆重打
    ///   - onCreateAccount: 跳到注册页
    public init(
        viewModel: AuthViewModel,
        prefilledEmail: String = "",
        onCreateAccount: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.onCreateAccount = onCreateAccount
        self._email = State(initialValue: prefilledEmail)
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            formCard
            submitButton
            failureSection
            createAccountRow
        }
    }

    // MARK: - 表单

    private var formCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                AppTextField(
                    label: LoginCopy.emailLabel,
                    text: $email,
                    errorMessage: inlineError(
                        field: AuthValidation.Field.email,
                        text: email,
                        local: AuthValidation.emailError(email)
                    ),
                    placeholder: LoginCopy.emailPlaceholder
                )

                AppTextField(
                    label: LoginCopy.passwordLabel,
                    text: $password,
                    kind: .secure,
                    errorMessage: inlineError(
                        field: AuthValidation.Field.password,
                        text: password,
                        // 登录只要求非空，不套注册的 8–64 长度规则
                        local: AuthValidation.loginPasswordError(password)
                    )
                )
            }
        }
    }

    private var submitButton: some View {
        AppButton(
            LoginCopy.submitTitle,
            isLoading: viewModel.phase.isSubmitting,
            isEnabled: !viewModel.phase.isSubmitting
        ) {
            submit()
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

    // MARK: - 提交

    private func submit() {
        hasAttemptedSubmit = true

        // 登录侧只卡「非空 + 邮箱格式」。
        // 不套注册的 8–64 长度规则：那是「新密码要满足什么」，
        // 不是「登录时密码必须多长」。卡错了会把老账号挡在客户端门口，
        // 用户连 401 都收不到，永远查不出原因。
        let issues = AuthValidation.loginIssues(email: email, password: password)
        guard issues.isEmpty else { return }

        Task {
            await viewModel.login(email: email, password: password)
        }
    }

    // MARK: - 行内错误

    private func inlineError(field: String, text: String, local: FieldError?) -> String? {
        if let serverError = serverFieldErrors[field] {
            return FieldErrorText.text(for: serverError)
        }
        guard hasAttemptedSubmit || !text.isEmpty else { return nil }
        guard let local else { return nil }
        return FieldErrorText.text(for: local)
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
