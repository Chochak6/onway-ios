import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwayDomain
import OnwaySnapshotSupport

/// 历史页（T480）的像素基线、复用证据与文案清单。
///
/// 拍 `HistoryContent`（纯内容层）而不是 `HistoryView`：
/// 外壳里是 `AppScreen`（ScrollView 家族），`ImageRenderer` 没有滚动宿主，
/// 整页渲染出来只剩背景 —— 与 SavedRoutesSnapshotTests 同一约定。
///
/// 两态基线守的不是样例文案本身，是：
/// - 有数据态：T964 起不再借 `OrdersListContent`（它带三段分段控件，历史上被写死
///   `.completed` + 空闭包 → T957 P2 假控件）；`HistoryContent` 自己排只读订单卡
///   （视觉同订单页：状态胶囊 + 单号 / 货名·重量 + 金额 / 路线），页头只读副标计数。
/// - 空态：`EmptyStateView(.noData)` 插图 + 本页 `history.empty.*` 文案的居中排布
/// - 深色 token（`AppGlassCanvas`）
///
/// 尺寸：宽 393 与 OrdersListSnapshotTests 同画布（iPhone 393pt 宽）；
/// completed 段高度沿用其 `shortCanvas`（440），空态同高。
final class HistorySnapshotTests: XCTestCase {

    private let canvas = CGSize(width: 393, height: 440)

    /// 有数据态样例：与订单页 Completed 段同一入口（`OrdersListSampleData`）。
    private var completedOrders: [OrdersListOrder] {
        OrdersListSampleData.orders(in: .completed)
    }

    // MARK: - 脚手架

    private func stage<V: View>(_ view: V) -> some View {
        // T867 玻璃重设计：页面底换成 AppGlassCanvas（与 HistoryView 玻璃外壳一致）。
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - 有数据态

    @MainActor
    func testHistoryContentDefault() throws {
        try SnapshotHarness.assert(
            stage(HistoryContent(orders: completedOrders)),
            name: "HistoryContent_default",
            size: canvas,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHistoryContentDark() throws {
        try SnapshotHarness.assert(
            stage(HistoryContent(orders: completedOrders)),
            name: "HistoryContent_default_dark",
            size: canvas,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    // MARK: - 空态

    @MainActor
    func testHistoryContentEmpty() throws {
        try SnapshotHarness.assert(
            stage(HistoryContent(orders: [])),
            name: "HistoryContent_empty",
            size: canvas,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHistoryContentEmptyDark() throws {
        try SnapshotHarness.assert(
            stage(HistoryContent(orders: [])),
            name: "HistoryContent_empty_dark",
            size: canvas,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    // MARK: - 复用证据（纯逻辑）

    /// 有数据态的数据必须是已完成段的非空集合，且与订单页同源：
    /// 同一份 `OrdersListSampleData.orders(in: .completed)`，
    /// 只含终态（delivered / cancelled），不含进行中状态。
    func testCompletedOrdersAreTerminalOnlyAndNonEmpty() {
        XCTAssertFalse(completedOrders.isEmpty)
        for order in completedOrders {
            XCTAssertTrue(
                order.status == .delivered || order.status == .cancelled,
                "历史页混入了非终态订单 \(order.id)（\(order.status)）"
            )
        }
        // 与订单页 Completed 段是同一份数据（同一入口取数，不另抄一份）。
        XCTAssertEqual(completedOrders, OrdersListSampleData.orders(in: .completed))
    }

    // MARK: - T964：历史页没有假分段（设计 19 无分段控件）

    /// 设计 19（`pages/19-history-*.png`）：历史页 = 标题 +「已完成的 N 单」+ 只读订单卡，
    /// **没有分段控件**。`HistoryContent` 不得再借带三段的 `OrdersListContent`，也不得出现
    /// `AppSegmentedControl` / `onSelectSection`（T957 P2 假控件）。
    func testHistoryContentHasNoSegmentedControl() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
            .appendingPathComponent("Sources/OnwayUI/History/HistoryView.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        // 只看代码行（去掉 `//` 注释行；历史注释里会提到旧的 OrdersListContent/onSelectSection）
        let code = source.split(separator: "\n")
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")

        for forbidden in ["OrdersListContent(", "AppSegmentedControl", "onSelectSection", "OrdersListSection"] {
            XCTAssertFalse(code.contains(forbidden), "HistoryView 仍含假分段/旧复用：\(forbidden)")
        }
        for expected in [
            "private func historyCard(_ order: OrdersListOrder)",
            "HistoryStatusChip(status: order.status)",
            "HistoryCopy.countSubtitle(orders.count)",
            "subtitle: HistoryCopy.countSubtitle(orders.count)",
            ".navigationDestination(item: $selectedOrderId)",
        ] {
            XCTAssertTrue(code.contains(expected), "HistoryView.swift 缺 \(expected)")
        }
    }

    // MARK: - 文案清单

    /// 三条 `history.*` 必须真的能取到译文（不是 key 原文）。
    func testHistoryCopyKeysResolveToTranslations() {
        for key in ["history.title", "history.empty.title", "history.empty.body"] {
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty, "history 文案取到了空串：\(key)")
            XCTAssertNotEqual(text, key, "history.* 文案没有译文，界面会显示生 key：\(key)")
        }
    }
}
