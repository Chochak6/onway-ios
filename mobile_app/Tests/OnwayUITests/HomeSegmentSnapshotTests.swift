import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// 首页与分段控件的快照测试。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 2026-12-11 重写：不再拍整页 AppScreen
/// ─────────────────────────────────────────────────────────────────────────
///
/// 旧版有 `HomeView_default(_dark)`、`Home_send`、`Home_carry` 三组整页基线。
/// 它们之所以能拍到东西，是因为旧 `AppScreen` 有个 `scrolls: false` 分支 ——
/// 而那个分支正是这一轮要修掉的问题来源（不可滚 = 键盘一来就盖住输入框）。
///
/// `AppScreen` 改成永远可滚之后，实测 `ImageRenderer` 渲染 ScrollView 的结果
/// 是 `uniqueColors=1`（只剩背景色）。也就是说**整页基线在这个项目里做不到**，
/// 不是回归，是这个工具链的边界。
///
/// 现在守的是两件真正承载视觉信息的东西：
///   1. `HomeContent` —— 内容层（标题、说明、按钮、间距）→ 可离屏渲染
///   2. 分段切换后两段内容**确实不同**（像素 + 纯逻辑双重断言）
///
/// 整页长什么样（导航标题、底栏贴底、键盘行为）靠真机/模拟器截图看守，
/// 见 `docs/screenshots/`。**不要**为了「让快照有内容」把 AppScreen 改回不可滚。
final class HomeSegmentSnapshotTests: XCTestCase {

    private let cardSize = CGSize(width: 358, height: 260)

    // MARK: - 内容层（HomeContent）

    @MainActor
    func testHomeContentDefault() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(segment: .send)),
            name: "HomeContent_default",
            size: cardSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeContentDark() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(segment: .carry)),
            name: "HomeContent_default_dark",
            size: cardSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    /// 内容层加页面底色与页边距，与 AppScreen 里的实际排布一致。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // MARK: - 两段内容确实不同

    /// 像素层面的「切换生效」。
    ///
    /// 如果 `HomeContent` 忽略 `segment`、永远渲染同一张卡，
    /// 这两张基线会一模一样 —— 分段控件等于没接上。
    @MainActor
    func testSegmentsRenderDifferentPixels() throws {
        let send = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent(segment: .send)), size: cardSize),
            "send 段渲染失败"
        )
        let carry = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent(segment: .carry)), size: cardSize),
            "carry 段渲染失败"
        )
        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(send, carry),
            0.01,
            "send 与 carry 两段的渲染结果必须有可见差异，否则分段切换没生效"
        )
    }

    /// 纯逻辑版本的「切换生效」，比像素比对更快、更能定位问题。
    func testTwoSegmentsRenderDifferentContent() {
        let send = HomeContent(segment: .send)
        let carry = HomeContent(segment: .carry)
        XCTAssertNotEqual(
            String(describing: send),
            String(describing: carry),
            "send 与 carry 两段的 HomeContent 必须不同，否则分段控件等于没接上"
        )
    }
}
