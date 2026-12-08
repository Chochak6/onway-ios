import SwiftUI

// A2 注册 —— `/auth/register`
// 层次：大标题 → 表单（邮箱/密码/确认）→ 主按钮 → 底部已有账号
// 原生组件：TextField(.roundedBorder 不用，用 Form 风格的裸字段 + 分割线)

struct A2RegisterScreen: View {
    @State private var email = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var agreed = false

    var body: some View {
        DKPage(title: "Create account", subtitle: "Step 1 of 2", showsBack: true) {
            DKCard(padding: DK.Space.md) {
                field(icon: DKIcon.Field.parcel, label: "Email",
                      text: $email, keyboard: .emailAddress, secure: false)
                Divider().overlay(DK.Color2.hairline)
                field(icon: DKIcon.Field.lock, label: "Password",
                      text: $password, keyboard: .default, secure: true)
                Divider().overlay(DK.Color2.hairline)
                field(icon: DKIcon.Field.lock, label: "Confirm password",
                      text: $confirm, keyboard: .default, secure: true)
            }

            // 密码规则：即时提示，不是提交后才报错
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 11))
                Text("At least 8 characters")
                    .font(DK.Font2.meta)
            }
            .foregroundStyle(password.count >= 8 ? DK.Color2.success : Color.secondary)
            .padding(.leading, DK.Space.xxs)

            Button {
                agreed.toggle()
            } label: {
                HStack(alignment: .top, spacing: DK.Space.xs) {
                    Image(systemName: agreed ? "checkmark.square.fill" : "square")
                        .font(.system(size: 17))
                        .foregroundStyle(agreed ? DK.Color2.accent : Color.secondary)
                    Text("I agree to the Terms of Service and Privacy Policy.")
                        .font(DK.Font2.meta)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(.plain)
            .padding(.top, DK.Space.xs)

            DKPrimaryButton(title: "Continue", style: .filled)
                .padding(.top, DK.Space.xs)

            Spacer(minLength: DK.Space.lg)

            HStack(spacing: 4) {
                Text("Already registered?").font(DK.Font2.meta).foregroundStyle(.secondary)
                Text("Sign in").font(DK.Font2.meta.weight(.medium)).foregroundStyle(DK.Color2.accent)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func field(icon: String, label: String, text: Binding<String>,
                       keyboard: UIKeyboardType, secure: Bool) -> some View {
        HStack(spacing: DK.Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(.tertiary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(DK.Font2.meta)
                    .foregroundStyle(.secondary)
                if secure {
                    SecureField("", text: text).font(DK.Font2.body)
                } else {
                    TextField("", text: text)
                        .font(DK.Font2.body)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(.never)
                }
            }
        }
        .padding(.vertical, 6)
    }
}
