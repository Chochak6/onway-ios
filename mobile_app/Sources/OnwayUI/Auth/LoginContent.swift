import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 登录页内容

/// 登录表单的全部视觉内容。**不含任何导航或滚动容器。**
public struct LoginContent: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onCreateAccount: () -> Void

    // MARK: 表单草稿
    private let form: LoginFormState

    // MARK: 初始化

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
        VStack(alignment: .leading, spacing: 0) {
            titleBlock
            formFields
                .padding(.top, AppSpacing.xxl)
            failureSection
                .padding(.top, AppSpacing.lg)
        }
        .padding(.top, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(LoginCopy.title)
                .appGlassType(.t40)
                .foregroundStyle(AppGlassColor.ink)
                .accessibilityAddTraits(.isHeader)

            Text(LoginCopy.subtitle)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 表单

    private var formFields: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppTextField(
                label: LoginCopy.emailLabel,
                text: Binding(
                    get: { form.email },
                    set: { form.email = $0; form.clearAttemptFlag() }
                ),
                placeholder: LoginCopy.emailPlaceholder,
                glass: true,
                errorMessage: serverErrorText(for: AuthValidation.Field.email)
                    ?? form.emailError
            )

            AppTextField(
                label: LoginCopy.passwordLabel,
                text: Binding(
                    get: { form.password },
                    set: { form.password = $0; form.clearAttemptFlag() }
                ),
                kind: .secure,
                placeholder: LoginCopy.passwordPlaceholder,
                glass: true,
                errorMessage: serverErrorText(for: AuthValidation.Field.password)
                    ?? form.passwordError
            )
        }
    }

    // MARK: - 行内错误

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
            CardContainer(padding: .compact, glass: .glass) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    AppGlyphView(.warning, size: 13, weight: .regular)
                        .foregroundStyle(AppGlassColor.danger)
                        .accessibilityHidden(true)
                    Text(message)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
