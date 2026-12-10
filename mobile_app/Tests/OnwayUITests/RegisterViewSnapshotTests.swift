import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
@testable import OnwayData
import OnwaySnapshotSupport

/// `RegisterView` 的快照基线。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么这个文件现在才存在（一段值得记的历史）
/// ─────────────────────────────────────────────────────────────────────────
/// 在此之前 `RegisterView` **拍不出来**：它的标题走 `.navigationTitle`，而
/// `ImageRenderer` 没有 `NavigationStack` 宿主，渲染结果是一张只有背景的空图。
/// G-16（每个 View 至少 2 张基线）按「能否离屏渲染」动态判定，所以它一直不要求这张。
///
/// T162 把它改成**页内自绘标题**之后，能拍了 —— 于是 G-16 立刻要求补基线。
///
/// **这不是门禁变严了，是它一直按同一个判据在工作**：能渲染的组件就必须有人看守。
/// 修好渲染反而触发新要求，这条规律已写进台账。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 这两张基线守什么
/// ─────────────────────────────────────────────────────────────────────────
///   1. 四个字段的顺序（Email → Password → Confirm → Display name）
///   2. 页内标题的位置与字号 —— 它替代了导航栏标题，位置错了整页观感就散了
///   3. 没有常驻的密码规则提示（T95 的修订要求，删掉后不该再长回来）
final class RegisterViewSnapshotTests: XCTestCase {

    private let size = CGSize(width: 390, height: 844)

    /// 造一个**干净**的 ViewModel：不预填任何字段、不触发网络。
    ///
    /// 为什么不用真实仓储：快照要的是**初始空态**的像素。用 mock 仓储时
    /// 若它有任何延迟返回，图片会在不同运行间抖动（这正是 T156 踩过的坑）。
    @MainActor
    private func makeViewModel() -> AuthViewModel {
        AuthViewModel(
            repository: AuthRepositoryMock(),
            tokenStore: InMemoryAuthTokenStore()
        )
    }

    @MainActor
    func testRegisterViewDefault() throws {
        try SnapshotHarness.assert(
            RegisterView(viewModel: makeViewModel()),
            name: "RegisterView_default",
            size: size,
            // 与 AppSegmentedControlTests 同源：半透明 token 合成带来的固定偏差。
            tolerance: 0.02
        )
    }

    @MainActor
    func testRegisterViewDark() throws {
        try SnapshotHarness.assert(
            RegisterView(viewModel: makeViewModel()),
            name: "RegisterView_default_dark",
            size: size,
            scheme: .dark,
            tolerance: 0.02
        )
    }
}
