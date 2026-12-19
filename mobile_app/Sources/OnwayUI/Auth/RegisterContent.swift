import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 注册页内容

/// 注册表单的全部视觉内容。**不含任何导航或滚动容器。**
public struct RegisterContent: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onSignIn: () -> Void

    // MARK: 表单草稿
    private let form: RegisterFormState

    // MARK: 初始化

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

    private var glassTitle: some View {
        Text(RegisterCopy.submitTitle)
            .appGlassType(.t40)
            .foregroundStyle(AppGlassColor.ink)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - 玻璃表单（T859）

    private var formFields: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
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

    private var showsEmailImmutableNote: Bool {
        guard !form.email.isEmpty else { return false }
        return AuthValidation.isValidEmail(form.email)
    }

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



    // MARK: - 行内错误

    private func inlineError(field: String, local: String?) -> String? {
        if let serverError = serverFieldErrors[field] {
            return FieldErrorText.text(for: serverError)
        }
        return local
    }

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

                Text(RegisterCopy.emailReminderStrong)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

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
