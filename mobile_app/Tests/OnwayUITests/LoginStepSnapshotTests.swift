import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwayDomain
import OnwaySnapshotSupport

/// 两步登录页的像素基线。
///
/// ## 为什么拍 `LoginStepContent` 而不是 `LoginStepView`
///
/// 与 `RegisterView` / `LoginView` / `HomeView` 完全同一个原因：
/// `LoginStepView` 的 body 是 `AppScreen`，内部是 ScrollView 家族；
/// `ImageRenderer` 没有滚动宿主，不布局 scroll content，整页只剩背景。
/// 所以拍内容层——它是普通 `VStack`，可离屏渲染。
///
/// ## ⚠️ 基线里系统输入框是黄色禁止符，这是已知限制，不是 bug
///
/// `AppTextField` 内部是系统 `TextField` / `SecureField`。在没有 GUI 会话的
/// `ImageRenderer` 里，系统控件渲染成**黄色禁止符占位**（与
/// `AppTextField_default.png`、`LoginContent_default.png` 等既有基线一致）。
///
/// 因此这两张基线**只负责看守**：
/// - 两步各自的布局与纵向节奏（第一步只有邮箱、第二步有账号摘要 + 密码）
/// - 「第一步不出现密码框」这条结构约束——这是本卡的核心
/// - 标签文案与按钮高度、卡片内边距与圆角 token
///
/// **不看守**：输入框内的文字渲染、光标、键盘。键盘避让由 `AppScreen` 的
/// `safeAreaPadding(.bottom)` 承担（T152），那条链在 `swift test` 里没有键盘，
/// 测不到——只能在真机上验。这一点写在 PR 正文里，不假装测过了。
final class LoginStepSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    // MARK: - 共用脚手架

    /// 给内容层套上页面底色与页边距。
    ///
    /// 不套 `AppColor.background` 的话画布是透明的，深色基线在透明底上
    /// 肉眼分不出深色到底生效没有。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    /// 基线用的 ViewModel。
    ///
    /// 只做快照，不发请求，所以一个最小 stub 就够——
    /// 不 import OnwayData 的 Mock，避免为拍图把整层数据依赖拖进来。
    @MainActor
    private func makeViewModel() -> AuthViewModel {
        AuthViewModel(
            repository: LoginStepSnapshotRepository(),
            tokenStore: InMemoryAuthTokenStore()
        )
    }

    // MARK: - 第一步：邮箱

    /// 第一步：只有 Email + Continue，**没有密码框**。
    ///
    /// 这张基线最大的看守价值就是"没有密码框"——
    /// 如果有人把两步又合并回同屏，这张图会立刻变高、变复杂。
    @MainActor
    func testLoginStepEmail() throws {
        try SnapshotHarness.assert(
            stage(LoginStepContent(viewModel: makeViewModel())),
            name: "LoginStepContent_email",
            size: CGSize(width: width, height: 260)
        )
    }

    // MARK: - 第二步：密码

    /// 第二步：账号摘要 + Password + Sign in + 返回上一步。
    ///
    /// 用预填邮箱进第二步——这与真实路径一致（第一步确认后才到这里）。
    @MainActor
    func testLoginStepPassword() throws {
        try SnapshotHarness.assert(
            stage(
                LoginStepContent(
                    viewModel: makeViewModel(),
                    prefilledEmail: "siti.aminah@example.com",
                    // 显式构造第二步：预填邮箱不会自动跳步（那是刻意的），
                    // 不给这个参数拍到的永远是第一步的图。
                    initialStep: .password
                )
            ),
            name: "LoginStepContent_password",
            size: CGSize(width: width, height: 420)
        )
    }
}

// MARK: - 最小 Repository

/// 只实现协议、不参与任何断言。
///
/// 快照测试关心的是「渲染出来的像素」，不是「请求怎么走」；
/// 后者由 `AuthViewModelTests` 看守。
private struct LoginStepSnapshotRepository: AuthRepository {
    func register(_ draft: RegistrationDraft) async throws -> RegistrationResult {
        RegistrationResult(
            userId: UserId("U-0001"),
            displayName: draft.displayName,
            email: draft.email
        )
    }

    func login(email: String, password: String) async throws -> LoginResult {
        LoginResult(userId: UserId("U-0001"), displayName: "Siti Aminah", token: "snapshot")
    }
}
