import SwiftUI
import OnwayDomain
import OnwayUIKit
import OnwayData

// MARK: - 文案（唯一来源）

/// 注册页全部可见文案。
public enum RegisterCopy {

    public static var subtitle: String { L10n.text("auth.register.subtitle") }

    public static var displayNameLabel: String { L10n.text("auth.register.displayNameLabel") }
    public static var displayNamePlaceholder: String { L10n.text("auth.register.displayNamePlaceholder") }
    public static var emailLabel: String { L10n.text("auth.register.emailLabel") }
    public static var emailPlaceholder: String { L10n.text("auth.register.emailPlaceholder") }

    /// 决策 4 的免责文案。**验收会 grep `cannot be changed`**（英文源语言里）
    public static var emailImmutableNote: String { L10n.text("auth.register.emailImmutableNote") }
    /// 设计 02 的常驻密码规则 helper（T921）。
    public static var passwordRuleHelper: String { L10n.text("auth.register.passwordRuleHelper") }

    public static var passwordLabel: String { L10n.text("auth.register.passwordLabel") }
    /// 密码框的占位提示。
    public static var passwordPlaceholder: String { L10n.text("auth.register.passwordPlaceholder") }
    public static var confirmPasswordLabel: String { L10n.text("auth.register.confirmPasswordLabel") }
    public static var confirmPasswordPlaceholder: String { L10n.text("auth.register.confirmPasswordPlaceholder") }

    public static var submitTitle: String { L10n.text("auth.register.submitTitle") }
    public static var signInPrompt: String { L10n.text("auth.register.signInPrompt") }
    public static var signInAction: String { L10n.text("auth.register.signInAction") }

    public static var accountCreatedTitle: String { L10n.text("auth.register.accountCreatedTitle") }
    public static var accountCreatedMessage: String { L10n.text("auth.register.accountCreatedMessage") }
    /// 决策 4 要求的「注册成功后强化一次」。
    public static var emailReminderStrong: String { L10n.text("auth.register.emailReminderStrong") }

    /// 渲染顺序即清单顺序。快照/文案测试按此顺序比对，顺序变化等同于文案变化。
    public static var allStrings: [String] {
        [
            subtitle,
            displayNameLabel, displayNamePlaceholder,
            emailLabel, emailPlaceholder,
            passwordLabel, passwordPlaceholder,
            confirmPasswordLabel, confirmPasswordPlaceholder,
            emailImmutableNote, passwordRuleHelper,
            submitTitle,
            signInPrompt, signInAction,
            accountCreatedTitle, accountCreatedMessage, emailReminderStrong,
        ]
    }
}

// MARK: - 注册页（外壳）

/// 注册页外壳。
public struct RegisterView: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onAuthenticated: () -> Void
    private let onSignIn: () -> Void

    @State private var form = RegisterFormState()

    // MARK: 初始化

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
        AuthGlassScreen(
            content: {
                RegisterContent(
                    viewModel: viewModel,
                    form: form,
                    onSignIn: onSignIn
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            },
            footer: {
                VStack(spacing: AppSpacing.xs) {
                    AppButton(
                        RegisterCopy.submitTitle,
                        isLoading: viewModel.phase.isSubmitting,
                        isEnabled: !viewModel.phase.isSubmitting,
                        glass: true
                    ) {
                        submit()
                    }

                    HStack(spacing: AppSpacing.xs) {
                        Text(RegisterCopy.signInPrompt)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)

                        AppPlainButton(action: onSignIn) {
                            Text(RegisterCopy.signInAction)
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
