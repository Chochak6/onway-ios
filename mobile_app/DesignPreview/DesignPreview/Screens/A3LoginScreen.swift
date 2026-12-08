import SwiftUI

// A3 登录 —— `/auth/login`
// 层次：标题 → 邮箱/密码 → 登录主按钮 → 忘记密码（说明不可用）
//
// 注意：本期没有「找回密码」接口（W5 裁定），所以这里**不画**忘记密码入口。
// 画了一个点不动的按钮比不画更糟——用户会以为功能坏了。

struct A3LoginScreen: View {
    @State private var email = "meng@example.com"
    @State private var password = "••••••••"
    @State private var showError = false

    var body: some View {
        DKPage(title: "Welcome back", subtitle: nil, showsBack: true) {
            DKCard {
                loginField(icon: "envelope", label: "Email", text: $email)
                Divider().overlay(DK.Color2.hairline)
                loginField(icon: DKIcon.Field.lock, label: "Password", text: $password, secure: true)
            }

            // 错误态：内联在字段下方，不是弹窗
            if showError {
                HStack(spacing: 6) {
                    Image(systemName: DKIcon.Field.info).font(.system(size: 12))
                    Text("Email or password is incorrect.")
                        .font(DK.Font2.meta)
                }
                .foregroundStyle(DK.Color2.danger)
                .padding(.leading, DK.Space.xxs)
            }

            DKPrimaryButton(title: "Sign in", style: .filled)
                .padding(.top, DK.Space.xs)

            HStack(spacing: DK.Space.xs) {
                Rectangle().fill(DK.Color2.hairline).frame(height: 0.5)
                Text("or").font(DK.Font2.meta).foregroundStyle(.tertiary)
                Rectangle().fill(DK.Color2.hairline).frame(height: 0.5)
            }
            .padding(.vertical, DK.Space.sm)

            DKPrimaryButton(title: "Continue with Apple", icon: "apple.logo", style: .plain)

            Spacer(minLength: DK.Space.lg)

            VStack(spacing: 4) {
                Text("Password reset is not available in this version.")
                    .font(DK.Font2.meta)
                    .foregroundStyle(.tertiary)
                Text("Contact support to regain access.")
                    .font(DK.Font2.meta)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
        }
    }

    private func loginField(icon: String, label: String, text: Binding<String>,
                            secure: Bool = false) -> some View {
        HStack(spacing: DK.Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(.tertiary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(DK.Font2.meta).foregroundStyle(.secondary)
                if secure {
                    SecureField("", text: text).font(DK.Font2.body)
                } else {
                    TextField("", text: text)
                        .font(DK.Font2.body)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
        }
        .padding(.vertical, 6)
    }
}
