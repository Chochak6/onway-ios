import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwayDomain
import OnwaySnapshotSupport

/// F-01 两个页面的像素基线。
///
/// ## 为什么拍的是 `*Content` 而不是 `*View`
///
/// `RegisterView` / `LoginView` 的 body 是 `AppScreen`，而 `AppScreen` 内部是 `ScrollView`。
/// `ImageRenderer` 没有滚动宿主，**不布局 scroll content**，整页渲染出来只剩背景。
/// 所以那两个 View 一张基线也拿不到，门禁 G-16 会判 `LoginView(0张) RegisterView(0张)`。
///
/// 解法是把页面拆成「内容层 + 外壳」：
/// - `RegisterContent` / `LoginContent` 是普通 `VStack`，可离屏渲染 → **本文件拍它们**
/// - `RegisterView` / `LoginView` 只剩 `AppScreen` 外壳与导航，不承载视觉信息 → 不需要基线
///
/// 这条约定对后面 25 个页面同样成立：**先抽 Content，再拍基线**。
///
/// ## ⚠️ 基线里系统输入框是黄色禁止符，这是已知限制，不是 bug
///
/// `AppTextField` 内部是系统 `TextField` / `SecureField`。在没有 GUI 会话的
/// `ImageRenderer` 里，系统控件渲染成**黄色禁止符占位**（与 `AppTextField_default.png`
/// 等既有基线完全一致）。这是渲染环境限制，不是布局错误。
///
/// 因此本文件的 4 张基线**只负责看守**：
/// - 布局与间距（卡片内边距、字段纵向节奏、按钮高度）
/// - 标签文案与层级（Display name / Email / Password / Confirm password）
/// - 边框与圆角 token（`AppColor.outline` / `AppRadius.input`）
/// - 提示文案与行内错误（含 `Email cannot be changed after account creation.`）
/// - 深色 token（`AppColor.background` / `surface` / `textPrimary` / `textSecondary`）
///
/// **不看守**：输入框内的实际文字渲染、光标、键盘。
/// 下一个人看到基线里有黄方块时，不要当 bug 去修 —— 先读这段。
///
/// ## 尺寸
///
/// 宽 358 = iPhone 390 减两侧 16pt 页边距，与既有 `SnapshotCoverageTests` 一致。
/// 高度按内容实际高度给足并留余量：**高度不足会把内容裁掉，然后被误读成布局回归**。
final class PageSnapshotTests: XCTestCase {

    private let width: CGFloat = 393

    // MARK: - 共用脚手架

    /// 给内容层套上页面底色与页边距。
    ///
    /// 为什么要套 `AppColor.background`：不套的话画布是透明的，
    /// 深色基线在透明底上肉眼分不出深色到底生效没有。
    /// T859：玻璃重设计后基线舞台 = 整屏 `AppGlassCanvas` 画布 + 与 AppScreen
    /// 同口径的左右 20pt 页边距。LoginContent / RegisterContent / AuthBrandHeader
    /// 的玻璃外观都画在这张画布上（深浅由画布自动切换）。
    private func stage<V: View>(_ view: V) -> some View {
        ZStack {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// 基线用的 ViewModel。
    ///
    /// 只做快照，不发请求，所以用一个最小 stub 就够——
    /// 不在这个文件里 import OnwayData 的 Mock，避免为了拍图把整层数据依赖拖进来。
    @MainActor
    private func makeViewModel() -> AuthViewModel {
        AuthViewModel(
            repository: PageSnapshotRepository(),
            tokenStore: InMemoryAuthTokenStore()
        )
    }

    // MARK: - 注册页内容层

    // MARK: - 品牌头（T649）

    @MainActor
    func testAuthBrandHeaderDefault() throws {
        try SnapshotHarness.assert(
            stage(AuthBrandHeader(tagline: "Shared delivery, on your way")),
            name: "AuthBrandHeader_default",
            size: CGSize(width: width, height: 240)
        )
    }

    @MainActor
    func testAuthBrandHeaderDark() throws {
        try SnapshotHarness.assert(
            stage(AuthBrandHeader()),
            name: "AuthBrandHeader_default_dark",
            size: CGSize(width: width, height: 240),
            scheme: .dark
        )
    }

    @MainActor
    func testRegisterContentDefault() throws {
        try SnapshotHarness.assert(
            stage(
                RegisterContent(
                    viewModel: makeViewModel(),
                    form: RegisterFormState()
                )
            ),
            name: "RegisterContent_default",
            size: CGSize(width: width, height: 852)
        )
    }

    @MainActor
    func testRegisterContentDark() throws {
        try SnapshotHarness.assert(
            stage(
                RegisterContent(
                    viewModel: makeViewModel(),
                    form: RegisterFormState()
                )
            ),
            name: "RegisterContent_default_dark",
            size: CGSize(width: width, height: 852),
            scheme: .dark
        )
    }

    // MARK: - 登录页内容层

    @MainActor
    func testLoginContentDefault() throws {
        try SnapshotHarness.assert(
            stage(
                LoginContent(
                    viewModel: makeViewModel(),
                    form: LoginFormState(email: "siti.aminah@example.com")
                )
            ),
            name: "LoginContent_default",
            size: CGSize(width: width, height: 852)
        )
    }

    @MainActor
    func testLoginContentDark() throws {
        try SnapshotHarness.assert(
            stage(
                LoginContent(
                    viewModel: makeViewModel(),
                    form: LoginFormState(email: "siti.aminah@example.com")
                )
            ),
            name: "LoginContent_default_dark",
            size: CGSize(width: width, height: 852),
            scheme: .dark
        )
    }
}

// MARK: - 最小 Repository

/// 只实现协议、不参与任何断言。
///
/// 快照测试关心的是「渲染出来的像素」，不是「请求怎么走」；
/// 后者由 `AuthViewModelTests`（19 个用例）看守。
private struct PageSnapshotRepository: AuthRepository {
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
