import SwiftUI

/// 登录页 — 结构照报告 p111，视觉用 iOS 26 原生玻璃。
/// 不自绘输入框、不自绘按钮、不自绘导航栏。
struct LoginScreen: View {
    private var email: Binding<String> { .constant("name@example.com") }
    private var password: Binding<String> { .constant("password") }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    // 品牌区：玻璃底承载标题与说明
                    VStack(spacing: 10) {
                        Image(systemName: "shippingbox.and.arrow.backward")
                            .font(.system(.largeTitle))
                            .symbolRenderingMode(.hierarchical)
                        Text("Welcome")
                            .font(.largeTitle.bold())
                        Text("Sign in to book trucks, schedule moves, and track every order.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .padding(.horizontal, 20)
                    .glassEffect(.regular, in: .rect(cornerRadius: 28))

                    // 表单：原生 TextField
                    VStack(spacing: 0) {
                        TextField("Email address", text: email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .padding(.vertical, 14)
                        Divider()
                        SecureField("Password", text: password)
                            .textContentType(.password)
                            .padding(.vertical, 14)
                    }
                    .padding(.horizontal, 18)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))

                    // 原生玻璃按钮
                    VStack(spacing: 12) {
                        Button { } label: {
                            Text("Sign In").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)

                        Button { } label: {
                            Text("Create Account").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                    }

                    Text("New here? Create an account")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .glassBackdrop()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
