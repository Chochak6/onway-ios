import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 登录页全部可见文案。
public enum LoginCopy {

    /// T859：新设计 03-auth-login 的大标题 / 副标（catalog 既有键，`allStrings` 口径不变）。
    public static var title: String { L10n.text("auth.login.title") }
    public static var subtitle: String { L10n.text("auth.login.subtitle") }

    public static var emailLabel: String { L10n.text("auth.login.emailLabel") }
    public static var emailPlaceholder: String { L10n.text("auth.login.emailPlaceholder") }
    public static var passwordLabel: String { L10n.text("auth.login.passwordLabel") }
    /// 密码行的占位提示。
    public static var passwordPlaceholder: String { L10n.text("auth.login.passwordPlaceholder") }
    public static var submitTitle: String { L10n.text("auth.login.submitTitle") }

    public static var createAccountPrompt: String { L10n.text("auth.login.footerPrompt") }
    public static var createAccountAction: String { L10n.text("auth.login.footerAction") }

    public static var forgotPassword: String { L10n.text("auth.login.forgotPassword") }
    public static var forgotPasswordAlertTitle: String { L10n.text("auth.login.forgotPasswordAlertTitle") }
    public static var forgotPasswordAlertMessage: String { L10n.text("auth.login.forgotPasswordAlertMessage") }
    public static var forgotPasswordAlertOK: String { L10n.text("auth.login.forgotPasswordAlertOK") }
    public static var forgotPasswordAlertCancel: String { L10n.text("auth.login.forgotPasswordAlertCancel") }

    /// 渲染顺序即清单顺序。
    public static var allStrings: [String] {
        [
            title, subtitle,
            emailLabel, emailPlaceholder,
            passwordLabel, passwordPlaceholder,
            forgotPassword,
            forgotPasswordAlertTitle, forgotPasswordAlertMessage,
            forgotPasswordAlertOK, forgotPasswordAlertCancel,
            submitTitle,
            createAccountPrompt, createAccountAction,
        ]
    }
}

// MARK: - 登录页（外壳）

/// 登录页外壳。
public struct LoginView: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onAuthenticated: () -> Void
    private let onCreateAccount: () -> Void

    @State private var form: LoginFormState

    // MARK: 初始化

    /// （function.md §2.1：引导到登录页并预填邮箱），用户不必凭记忆重打
    public init(
        viewModel: AuthViewModel,
        prefilledEmail: String = "",
        onAuthenticated: @escaping () -> Void = {},
        onCreateAccount: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.onAuthenticated = onAuthenticated
        self.onCreateAccount = onCreateAccount
        self._form = State(initialValue: LoginFormState(email: prefilledEmail))
    }

    // MARK: - Body

    public var body: some View {
        AuthGlassScreen(
            content: {
                LoginContent(
                    viewModel: viewModel,
                    form: form,
                    onCreateAccount: onCreateAccount
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .containerRelativeFrame(.vertical, alignment: .top)
            },
            footer: {
                VStack(spacing: AppSpacing.xs) {
                    AppButton(
                        LoginCopy.submitTitle,
                        isLoading: viewModel.phase.isSubmitting,
                        isEnabled: !viewModel.phase.isSubmitting,
                        glass: true
                    ) {
                        submit()
                    }

                    HStack(spacing: AppSpacing.xs) {
                        // 设计 03：整行 teal 15/600（「还没有账号？立即注册」两部分同色同字阶）。
                        Text(LoginCopy.createAccountPrompt)
                            .appGlassType(.t15)
                            .fontWeight(.semibold)
                            .foregroundStyle(AppGlassColor.teal)

                        AppPlainButton(action: onCreateAccount) {
                            Text(LoginCopy.createAccountAction)
                                .appGlassType(.t15)
                                .fontWeight(.semibold)
                                .foregroundStyle(AppGlassColor.teal)
                                .frame(minHeight: AppTouchTarget.minimum, alignment: .leading)
                        }
                    }
                }
            }
        )
        .onChange(of: viewModel.phase) { _, newPhase in
            if newPhase == .succeeded {
                onAuthenticated()
            }
        }
    }

    // MARK: - 提交

    private func submit() {
        form.hasAttemptedSubmit = true

        guard form.isSubmittable else { return }

        Task {
            await viewModel.login(email: form.email, password: form.password)
        }
    }
}

// MARK: - Previews

#Preview("Login") {
    LoginView(
        viewModel: AuthViewModel(
            repository: LoginPreviewRepository(),
            tokenStore: InMemoryAuthTokenStore()
        ),
        prefilledEmail: "siti.aminah@example.com"
    )
}

private struct LoginPreviewRepository: AuthRepository {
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
