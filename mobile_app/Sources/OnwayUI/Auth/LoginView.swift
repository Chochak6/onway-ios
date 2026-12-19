// OnwayUI —— F-01 认证：登录页（A3）
//
// 来源：
// - docs/features/F-01-注册登录/product.md §3.2 / §4（AC-F01-5/8/16/19）
// - docs/features/F-01-注册登录/function.md §2.2 / §2.3 / §4
// - docs/design/UIKIT-MAPPING.md（页面只能从 OnwayUIKit 取组件）
//
// 三条必须在这里做对的事：
//
// 1. **本页没有凭据恢复入口**（AC-F01-8）。契约里没有这个接口，
//    所以不是置灰、是**不画**。画一个点不动的按钮比不画更糟——
//    用户会以为功能坏了，然后去找客服。
//
// 2. **401 的文案不区分哪一项错**（AC-F01-5）。必须写「邮箱或密码不对」，
//    不能写「该邮箱未注册」，否则登录接口就成了邮箱枚举接口。
//    文案在 `AuthFailureCopy.loginMessage(for:)`，测试钉住它。
//
// 3. **失败不清表单**（function.md §4.1 / NFR-11）。草稿在 @State 里，
//    任何失败分支都不重置，用户改一个字就能重试。
//
// 本页所有可见文案集中在 `LoginCopy`——快照测试比对的就是它，
// 并且「不得出现凭据恢复入口」也由它来机器判定。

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
    ///
    /// 与邮箱行对称 —— 没有它，密码行就是一条空白，两行并排看像「没加载出来」。
    /// 措辞是「输入你已有的密码」，与注册页的 `passwordPlaceholder`
    /// （「创建密码」）刻意区分：注册是新建，登录是输入已有的。
    public static var passwordPlaceholder: String { L10n.text("auth.login.passwordPlaceholder") }
    public static var submitTitle: String { L10n.text("auth.login.submitTitle") }

    public static var createAccountPrompt: String { L10n.text("auth.login.createAccountPrompt") }
    public static var createAccountAction: String { L10n.text("auth.login.createAccountAction") }

    /// 渲染顺序即清单顺序。
    public static var allStrings: [String] {
        [
            emailLabel, emailPlaceholder,
            passwordLabel, passwordPlaceholder,
            submitTitle,
            createAccountPrompt, createAccountAction,
        ]
    }
}

// MARK: - 登录页（外壳）

/// 登录页外壳。
///
/// 只做三件事：套 `AppScreen` 导航骨架（标题 + 副标题）、把内容交给 `LoginContent`、
/// 成功后通知外部跳页。
///
/// 为什么内容不在这个文件里：`AppScreen` 的 body 是 `ScrollView`，`ImageRenderer`
/// 渲染不了 scroll content，整页只剩背景 → 拿不到像素基线（门禁 G-16 判 0 张）。
/// 内容层 `LoginContent` 是普通 `VStack`，可以离屏渲染，基线才拍得出来。
///
/// 视觉细节一律在 LoginContent.swift；本文件不写任何布局与样式。
///
/// 另外一条必须守住的：**本页没有凭据恢复入口**（AC-F01-8）。契约里没有这个接口，
/// 所以不是置灰、是**不画**。画一个点不动的按钮比不画更糟。
public struct LoginView: View {

    // MARK: 依赖

    private let viewModel: AuthViewModel
    private let onAuthenticated: () -> Void
    private let onCreateAccount: () -> Void

    /// 表单草稿与校验状态。
    ///
    /// 由**外壳**持有，因为底部主按钮也在这个文件里（footer 闭包）。
    /// 内容层 `LoginContent` 拿到同一个实例，两处看到的永远是同一份草稿。
    @State private var form: LoginFormState

    // MARK: 初始化

    /// - Parameters:
    ///   - viewModel: 认证状态机
    ///   - prefilledEmail: 预填邮箱。注册成功后「账号已创建，请登录」会带过来
    ///     （function.md §2.1：引导到登录页并预填邮箱），用户不必凭记忆重打
    ///   - onAuthenticated: 登录成功后的回调（由 App 外壳决定跳哪一页）
    ///   - onCreateAccount: 跳到注册页
    public init(
        viewModel: AuthViewModel,
        prefilledEmail: String = "",
        onAuthenticated: @escaping () -> Void = {},
        onCreateAccount: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.onAuthenticated = onAuthenticated
        self.onCreateAccount = onCreateAccount
        // 预填邮箱直接落进共享草稿：注册成功后「账号已创建，请登录」会带过来，
        // 用户不必凭记忆重打（function.md §2.1）。它不是"用户刚输入的"，不经过校验。
        self._form = State(initialValue: LoginFormState(email: prefilledEmail))
    }

    // MARK: - Body

    public var body: some View {
        // T649：删导航栏大标题+副标题（用户真机原话不要「Welcome back」），
        // 改为内容流顶部的品牌头（AuthBrandHeader，在 LoginContent 内）。
        // 导航栏标题传空串：与 RegisterView 同口径（那边早就是页内自绘标题、
        // 导航栏不写标题，T162 方案②）。品牌头在内容流里，键盘挤压时跟着
        // 滚动/压缩，不会压住输入框（避开 T162 重叠坑）；且只有一个品牌字，
        // 不会出现导航栏+页内双标题（T611）。
        AuthGlassScreen(
            content: {
                LoginContent(
                    viewModel: viewModel,
                    form: form,
                    onCreateAccount: onCreateAccount
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            },
            footer: {
                // ── 主按钮固定在底栏，不在内容流里 ──────────────────────
                //
                // 这是「登录按钮会随着键盘往上推」那个缺陷的修复点。
                //
                // 旧位置：按钮是内容层的最后一个 block。内容被键盘挤压时，
                //   按钮相对屏幕的 y 坐标 = f(内容总高度)，内容越高它越靠上，
                //   位置完全由布局推导出来 —— 用户看到的就是"按钮在跑"。
                //
                // 新位置：`AuthGlassScreen`（同 AppScreen 的 T747/T840 口径）把它放进
                //   `safeAreaInset(edge: .bottom)`，键盘弹出时视觉钉回物理屏底 +
                //   内容 inset 留缓冲。这是平台行为，不靠任何手算补偿量。
                VStack(spacing: AppSpacing.xs) {
                    AppButton(
                        LoginCopy.submitTitle,
                        isLoading: viewModel.phase.isSubmitting,
                        isEnabled: !viewModel.phase.isSubmitting,
                        glass: true
                    ) {
                        submit()
                    }

                    // T859：注册入口移到主按钮下方（新设计 03-auth-login 的位置）：
                    // 「还没有账号？」ink2 t13 + 动作 teal t15/600 文字链（原生 AppPlainButton）。
                    HStack(spacing: AppSpacing.xs) {
                        Text(LoginCopy.createAccountPrompt)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)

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

    /// 提交登录。
    ///
    /// 校验分两层，顺序不能反：
    ///   1. 本地先卡「非空 + 邮箱格式」（`form.isSubmittable`），省一次必然 401 的往返
    ///   2. 通过后把**已确认的草稿**交给 ViewModel，由它做归一化与请求
    ///
    /// 为什么本地那层只判非空与格式、不判密码长度：登录不套注册的 8–64 规则。
    /// 卡错了会把老账号挡在客户端门口，用户连 401 都收不到，永远查不出原因。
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

/// Preview 专用的最小 Repository。
///
/// 不在这里 import OnwayData 的 Mock：登录页只需要「一个账号」这一件事，
/// 顺手引入完整 Mock 会让这个文件的依赖看起来比实际重。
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
