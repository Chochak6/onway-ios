import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// T870：玻璃重设计 ②c —— 反馈/搜索类控件的 **glass 皮肤** default + dark 快照。
///
/// 覆盖：AppToast / AppBanner / AppGlassAlertDialog / AppPriceDock / EmptyStateView /
/// AppSearchField / AppGlassSearchResultsCard / AppGlassSearchMessageCard / AppSearchPanel。
/// 全部 baseline 名以 `_glass_` 或新组件名开头，旧 `*_default` 基线不在此文件。
///
/// 草案依据：`docs/design/new design/redesign-2026-12-19/components/14-feedback.png`、`15-search.png`
/// 与其 `src/html/{14-feedback,15-search}.html` 的 CSS 真值（padding / 圆角 / 字阶 / 色）。
final class T870GlassFeedbackSearchSnapshotTests: XCTestCase {

    private let width: CGFloat = 393

    /// 套玻璃画布与页边距（与真机 glass 页一致：AppGlassCanvas 作底）。
    private func stage<V: View>(_ view: V) -> some View {
        ZStack {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - AppToast（14-feedback `.toast`）

    @MainActor
    func testToastGlass() throws {
        try SnapshotHarness.assert(
            stage(AppToast(message: "路线已保存", tone: .success, style: .glass)),
            name: "AppToast_glass_default",
            size: CGSize(width: width, height: 84)
        )
        try SnapshotHarness.assert(
            stage(AppToast(message: "路线已保存", tone: .success, style: .glass)),
            name: "AppToast_glass_default_dark",
            size: CGSize(width: width, height: 84),
            scheme: .dark
        )
    }

    // MARK: - AppBanner（14-feedback「Banner · 路线摘要」）

    private func glassBannerModel() -> AppBannerModel {
        AppBannerModel(
            glyph: .route,
            title: "Pavilion KL → Mid Valley",
            subtitle: "今天 14:30 出发 · Perodua Bezza",
            actionTitle: "更换路线",
            onAction: {}
        )
    }

    @MainActor
    func testBannerGlass() throws {
        try SnapshotHarness.assert(
            stage(AppBanner(model: glassBannerModel(), style: .glass)),
            name: "AppBanner_glass_default",
            size: CGSize(width: width, height: 120)
        )
        try SnapshotHarness.assert(
            stage(AppBanner(model: glassBannerModel(), style: .glass)),
            name: "AppBanner_glass_default_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }

    // MARK: - AppGlassAlertDialog（T870 玻璃确认弹窗卡）

    private func alertConfig() -> AppAlertConfig {
        AppAlertConfig(
            title: "Cancel this order?",
            message: "取消后承运方将看到该订单已取消，已产生的状态记录不会被删除。",
            confirmTitle: "Cancel order",
            cancelTitle: "Keep it",
            isDestructive: true
        )
    }

    @MainActor
    func testGlassAlertDialog() throws {
        try SnapshotHarness.assert(
            stage(AppGlassAlertDialog(config: alertConfig(), onConfirm: {}, onCancel: {})),
            name: "AppGlassAlertDialog_default",
            size: CGSize(width: width, height: 250)
        )
        try SnapshotHarness.assert(
            stage(AppGlassAlertDialog(config: alertConfig(), onConfirm: {}, onCancel: {})),
            name: "AppGlassAlertDialog_default_dark",
            size: CGSize(width: width, height: 250),
            scheme: .dark
        )
    }

    /// loading 期间两钮禁用 + 转圈行（规格 §2.8.4 语义在玻璃皮肤下同样成立）。
    @MainActor
    func testGlassAlertDialogLoading() throws {
        try SnapshotHarness.assert(
            stage(AppGlassAlertDialog(config: alertConfig(), phase: .loading, onConfirm: {}, onCancel: {})),
            name: "AppGlassAlertDialog_loading",
            size: CGSize(width: width, height: 270)
        )
        try SnapshotHarness.assert(
            stage(AppGlassAlertDialog(config: alertConfig(), phase: .loading, onConfirm: {}, onCancel: {})),
            name: "AppGlassAlertDialog_loading_dark",
            size: CGSize(width: width, height: 270),
            scheme: .dark
        )
    }

    // MARK: - AppPriceDock（玻璃价格条）

    @MainActor
    func testPriceDockGlass() throws {
        try SnapshotHarness.assert(
            stage(AppPriceDock(label: "Total · cash on delivery", amountText: "RM 18.00", style: .glass)),
            name: "AppPriceDock_glass_default",
            size: CGSize(width: width, height: 150)
        )
        try SnapshotHarness.assert(
            stage(AppPriceDock(label: "Total · cash on delivery", amountText: "RM 18.00", style: .glass)),
            name: "AppPriceDock_glass_default_dark",
            size: CGSize(width: width, height: 150),
            scheme: .dark
        )
    }

    // MARK: - EmptyStateView（14-feedback「Empty state」）

    @MainActor
    func testEmptyStateGlass() throws {
        let empty = EmptyStateView(
            variant: .noData,
            title: "这条路线暂时没有顺路的活",
            message: "有人发布请求时会出现在这里。",
            style: .glass
        )
        try SnapshotHarness.assert(
            stage(empty),
            name: "EmptyStateView_glass_default",
            size: CGSize(width: width, height: 260)
        )
        try SnapshotHarness.assert(
            stage(empty),
            name: "EmptyStateView_glass_default_dark",
            size: CGSize(width: width, height: 260),
            scheme: .dark
        )
    }

    // MARK: - AppSearchField（15-search「搜索框 AppSearchField」）

    private func glassFieldCopy() -> AppSearchFieldCopy {
        AppSearchFieldCopy(
            placeholder: "搜索地点",
            searching: "搜索中…",
            noResult: "没有找到匹配的地点",
            failed: "搜索失败",
            retry: "重试",
            clear: "清除搜索内容",
            clearTitle: "清除"
        )
    }

    @MainActor
    func testSearchFieldGlassEmpty() throws {
        @State var query = ""
        try SnapshotHarness.assert(
            stage(AppSearchField(text: $query, copy: glassFieldCopy(), style: .glass)),
            name: "AppSearchField_glass_default",
            size: CGSize(width: width, height: 100)
        )
        try SnapshotHarness.assert(
            stage(AppSearchField(text: $query, copy: glassFieldCopy(), style: .glass)),
            name: "AppSearchField_glass_default_dark",
            size: CGSize(width: width, height: 100),
            scheme: .dark
        )
    }

    @MainActor
    func testSearchFieldGlassFilled() throws {
        @State var query = "Pavilion"
        try SnapshotHarness.assert(
            stage(AppSearchField(text: $query, copy: glassFieldCopy(), style: .glass)),
            name: "AppSearchField_glass_filled",
            size: CGSize(width: width, height: 100)
        )
        try SnapshotHarness.assert(
            stage(AppSearchField(text: $query, copy: glassFieldCopy(), style: .glass)),
            name: "AppSearchField_glass_filled_dark",
            size: CGSize(width: width, height: 100),
            scheme: .dark
        )
    }

    // MARK: - AppGlassSearchResultsCard（15-search「结果列表 AppSearchPanel」）

    private func glassResultItems() -> [AppGlassSearchResultItem] {
        [
            AppGlassSearchResultItem(id: 0, title: "Pavilion Kuala Lumpur", subtitle: "武吉免登，吉隆坡"),
            AppGlassSearchResultItem(id: 1, title: "Pavilion Bukit Bintang", subtitle: "吉隆坡联邦直辖区"),
            AppGlassSearchResultItem(id: 2, title: "Mid Valley Megamall", subtitle: "Lingkaran Syed Putra，吉隆坡"),
        ]
    }

    @MainActor
    func testGlassSearchResultsCard() throws {
        try SnapshotHarness.assert(
            stage(AppGlassSearchResultsCard(items: glassResultItems())),
            name: "AppGlassSearchResultsCard_default",
            size: CGSize(width: width, height: 230)
        )
        try SnapshotHarness.assert(
            stage(AppGlassSearchResultsCard(items: glassResultItems())),
            name: "AppGlassSearchResultsCard_default_dark",
            size: CGSize(width: width, height: 230),
            scheme: .dark
        )
    }

    /// T999：多候选时结果列表必须装在 ScrollView 里再限高。
    /// 原写法把 `maxHeight: 280` 直接加在非滚动的 `AppGlassSearchResultsCard` 上：卡片理想高度
    /// 大于 280 时 `.frame(maxHeight:)` 会把内容居中并在**上下两侧**溢出 → 第一行压住搜索框、
    /// 最后一行画到「在地图上选点」行后面（用户实机深色截图）。
    /// （像素基线拍不到 ScrollView 内容：`ImageRenderer` 不布局滚动内容，故这里做源码结构断言。）
    func testSearchFieldGlassListIsScrollableBeforeCappingHeight() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUIKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
            .appendingPathComponent("Sources/OnwayUIKit/Components/AppSearchField.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let code = source.split(separator: "\n")
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")

        // standardBody 里也有一个 `if showsList {`；只看 glassBody 之后的那个。
        guard let glassRange = code.range(of: "private var glassBody: some View {"),
              let range = code.range(of: "if showsList {", range: glassRange.lowerBound..<code.endIndex) else {
            return XCTFail("AppSearchField 缺少 glassBody/showsList 分支")
        }
        let block = String(code[range.lowerBound...].prefix(400))
        XCTAssertTrue(block.contains("ScrollView {"), "结果列表必须先包 ScrollView 再限高，否则内容会溢出卡片")
        XCTAssertTrue(block.contains(".frame(maxHeight: 280)"), "限高仍保留在 ScrollView 上")
        XCTAssertFalse(block.contains("glassList\n                    .padding(.top, AppSpacing.sm)\n                    .frame(maxHeight: 280)"),
                       "不得把 maxHeight 直接加在非滚动的结果卡上")
    }

    // MARK: - AppGlassSearchMessageCard（15-search「空结果」）

    @MainActor
    func testGlassSearchMessageCard() throws {
        let card = AppGlassSearchMessageCard(text: "没有找到匹配的地点", detail: "试试更短的关键词")
        try SnapshotHarness.assert(
            stage(card),
            name: "AppGlassSearchMessageCard_default",
            size: CGSize(width: width, height: 110)
        )
        try SnapshotHarness.assert(
            stage(card),
            name: "AppGlassSearchMessageCard_default_dark",
            size: CGSize(width: width, height: 110),
            scheme: .dark
        )
    }

    // MARK: - AppSearchPanel（玻璃搜索面板 · idle 态）

    private func searchCopy() -> AppSearchPanelCopy {
        AppSearchPanelCopy(
            title: "Pickup address",
            placeholder: "Search address",
            hint: "Type to search for an address",
            searching: "Searching…",
            noResult: "No matching place",
            failed: "Search failed",
            retry: "Retry",
            useTypedPrefix: "Use what you typed",
            close: "Close"
        )
    }

    @MainActor
    func testSearchPanelGlass() throws {
        let panel = AppSearchPanel(
            copy: searchCopy(),
            initialQuery: "",
            onPick: { _ in },
            onCancel: {},
            style: .glass
        )
        try SnapshotHarness.assert(
            panel,
            name: "AppSearchPanel_glass_default",
            size: CGSize(width: width, height: 300)
        )
        try SnapshotHarness.assert(
            panel,
            name: "AppSearchPanel_glass_default_dark",
            size: CGSize(width: width, height: 300),
            scheme: .dark
        )
    }

    // MARK: - additive API 契约（旧调用零改动）

    func testLegacyCallSitesKeepDefaults() {
        // AppBannerModel 旧构造仍是 symbol/message/tint/actionTitle；新字段默认 nil。
        let legacy = AppBannerModel(symbol: "exclamationmark.triangle", message: "Denied", tint: AppColor.danger)
        XCTAssertNil(legacy.subtitle)
        XCTAssertNil(legacy.glyph)
        XCTAssertNil(legacy.actionTitle)

        // 玻璃便捷构造填好 title/subtitle/glyph。
        let glass = AppBannerModel(glyph: .route, title: "A → B", subtitle: "14:30")
        XCTAssertEqual(glass.message, "A → B")
        XCTAssertEqual(glass.subtitle, "14:30")
        XCTAssertEqual(glass.glyph, .route)
        XCTAssertEqual(glass.symbol, AppGlyph.route.symbolName)

        // AppSearchFieldCopy 旧六参构造默认 clearTitle nil（玻璃皮肤回退 clear）。
        let oldCopy = AppSearchFieldCopy(
            placeholder: "p", searching: "s", noResult: "n", failed: "f", retry: "r", clear: "c"
        )
        XCTAssertNil(oldCopy.clearTitle)

        // 空态玻璃图标映射：三变体互不相同。
        XCTAssertNotEqual(EmptyStateVariant.noData.glassGlyph, EmptyStateVariant.noMatch.glassGlyph)
        XCTAssertNotEqual(EmptyStateVariant.noMatch.glassGlyph, EmptyStateVariant.routeFailure.glassGlyph)
    }
}
