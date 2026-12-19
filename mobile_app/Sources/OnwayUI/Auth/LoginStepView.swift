import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 两步登录的全部可见文案。
public enum LoginStepCopy {

    public static var title: String { L10n.text("auth.login.title") }

    /// 第一步的副标题：明确告诉用户"这一步只填邮箱"。
    public static var emailStepSubtitle: String { L10n.text("auth.login.subtitle") }

    /// 第二步的副标题：只显示已确认的邮箱，让用户知道自己在给哪个账号输密码。
    public static var passwordStepSubtitle: String { L10n.text("auth.login.passwordStepSubtitle") }

    public static var emailLabel: String { L10n.text("auth.login.emailLabel") }
    public static var emailPlaceholder: String { L10n.text("auth.login.emailPlaceholder") }
    public static var passwordLabel: String { L10n.text("auth.login.passwordLabel") }

    /// 第一步的主按钮。用「Continue」而不是「Next」： 它表达的是"这一步完成了，继续"，而不是"跳到下一个编号"。
    public static var continueTitle: String { L10n.text("auth.login.continueTitle") }

    /// 第二步的主按钮。
    public static var signInTitle: String { L10n.text("auth.login.submitTitle") }

    /// 第二步的「返回上一步」。
    public static var backToEmailTitle: String { L10n.text("auth.login.backToEmail") }

    /// 注册入口的引导语与动作。
    public static var createAccountPrompt: String { L10n.text("auth.login.createAccountPrompt") }
    public static var createAccountAction: String { L10n.text("auth.login.createAccountAction") }
}

// MARK: - 内容层

/// 两步登录的全部视觉内容。**不含任何导航或滚动容器。**
public struct LoginStepContent: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onAuthenticated: () -> Void
    private let onCreateAccount: () -> Void

    // MARK: 状态

    @State private var stepState: LoginStepState

    @State private var password = ""

    @State private var hasAttemptedAdvance = false

    @State private var emailStepError: FieldError?

    // MARK: 初始化

    /// （function.md §2.1），用户不必凭记忆重打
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
        self._stepState = State(
            initialValue: LoginStepState(step: initialStep, email: prefilledEmail)
        )
    }

    // MARK: - Body

    public var body: some View {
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

    // MARK: - 第一步：邮箱

    private var emailStep: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            CardContainer {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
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

            createAccountRow
        }
    }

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

    private var emailBinding: Binding<String> {
        Binding(
            get: { stepState.email },
            set: { newValue in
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

    private func advance() {
        hasAttemptedAdvance = true
        emailStepError = nil

        let error = AuthValidation.emailError(stepState.email)
        guard error == nil else {
            emailStepError = error
            return
        }

        guard stepState.advance(email: stepState.email) else {
            emailStepError = AuthValidation.emailError(stepState.email)
            return
        }
    }

    // MARK: - 第二步：密码

    private var passwordStep: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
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
            stepState.back()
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

    private func submit() {
        guard stepState.canSubmitPassword else { return }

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
