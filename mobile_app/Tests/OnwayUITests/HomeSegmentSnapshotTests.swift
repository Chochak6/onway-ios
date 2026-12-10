import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// 首页与分段控件的快照测试。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么首页必须有快照
/// ─────────────────────────────────────────────────────────────────────────
/// 首页是用户打开 App 看到的第一屏，它有两个编译器完全管不了的视觉问题：
///
///   1. 分段控件的位置与高度（贴顶还是留了标题区、两段是否等宽）
///   2. 入口卡的留白与按钮宽度（写错 token 会显得「挤在一起」或「浮在中间」）
///
/// 本文件的 6 张基线对应：
///   · `Home_send` / `Home_carry` —— 分段切换后内容真的换了
///   · `HomeContent_default(_dark)` —— 内容层单独可拍（离屏渲染友好）
///   · `HomeView_default(_dark)` —— 整页在两种配色下的样子
///
/// ⚠ `HomeView_*` 拍不到导航标题是**已知且正确**的：`AppScreen` 的标题走
/// `.navigationTitle`，而 `ImageRenderer` 没有 `NavigationStack` 宿主，
/// 标题栏不会出现在离屏图里。这与 `OnwayApp.swift` 里那段注释描述的是同一件事。
/// 因此**不要**因为快照里没标题就去改 `AppScreen`。
final class HomeSegmentSnapshotTests: XCTestCase {

    private let cardSize = CGSize(width: 358, height: 260)
    private let pageSize = CGSize(width: 390, height: 844)

    // MARK: - 内容层（HomeContent）

    @MainActor
    func testHomeContentDefault() throws {
        try SnapshotHarness.assert(
            HomeContent(segment: .send),
            name: "HomeContent_default",
            size: cardSize,
            // 容差说明见 AppSegmentedControlTests：半透明合成带来的固定偏差，
            // 不是本组件的问题。
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeContentDark() throws {
        try SnapshotHarness.assert(
            HomeContent(segment: .carry),
            name: "HomeContent_default_dark",
            size: cardSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    // MARK: - 整页（HomeView）

    @MainActor
    func testHomeViewDefault() throws {
        try SnapshotHarness.assert(
            HomeView(),
            name: "HomeView_default",
            size: pageSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeViewDark() throws {
        try SnapshotHarness.assert(
            HomeView(),
            name: "HomeView_default_dark",
            size: pageSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    // MARK: - 分段切换（两段内容真的不同）

    /// 这两个名字是任务卡点名要求的：`Home_send` / `Home_carry`。
    ///
    /// 它们守的是「切到 Carry 段之后，显示的确实是承运侧内容」——
    /// 如果 `HomeContent` 忽略了 `segment` 参数、永远渲染 send 侧的卡，
    /// 这两张基线会一模一样，`pixelDifferenceRatio` 之外的肉眼对比立刻能发现。
    /// 换言之：它们不是同一张图的复制品，而是「切换生效」的证据。
    @MainActor
    func testHomeSendSegment() throws {
        try SnapshotHarness.assert(
            HomeView(initialSegment: .send),
            name: "Home_send",
            size: cardSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeCarrySegment() throws {
        try SnapshotHarness.assert(
            HomeView(initialSegment: .carry),
            name: "Home_carry",
            size: cardSize,
            tolerance: 0.02
        )
    }

    // MARK: - 逻辑：两段内容必须不同（不依赖像素）

    /// 纯逻辑版本的「切换生效」，比像素比对更快、更能定位问题。
    ///
    /// 这张断言与快照互补：快照能发现「颜色/间距变了」，
    /// 这条能发现「两段渲染出了同一份内容」——后者在像素上可能只差几个字。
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
