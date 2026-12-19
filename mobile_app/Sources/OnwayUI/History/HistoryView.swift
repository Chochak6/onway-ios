import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（单一来源）

/// 历史页的全部可见文案。
enum HistoryCopy {

    /// 大标题「History / 历史」。
    static var title: String { L10n.text("history.title") }

    /// 空态标题：说的是「还没有已完成订单」，不是「从没下过单」 （与 `orders.empty.title` 的语义差别见文件头）。
    static var emptyTitle: String { L10n.text("history.empty.title") }

    /// 空态说明。
    static var emptyBody: String { L10n.text("history.empty.body") }
}

// MARK: - 页面

/// 「历史」页（已完成订单的独立入口页）。
public struct HistoryView: View {

    private let orders: [OrdersListOrder]

    @Environment(\.dismiss) private var dismiss

    public init(orders: [OrdersListOrder]) {
        self.orders = orders
    }

    public var body: some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: HistoryCopy.title,
                        backLabel: L10n.text("map.picker.back"),
                        onBack: { dismiss() }
                    )
                    HistoryContent(orders: orders)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .modifier(GlassNavBarHiddenModifier())
    }
}

/// 纯内容层（可离屏渲染，快照基线拍它）。
public struct HistoryContent: View {

    let orders: [OrdersListOrder]

    public init(orders: [OrdersListOrder]) {
        self.orders = orders
    }

    public var body: some View {
        Group {
            if orders.isEmpty {
                emptyContent
            } else {
                listContent
            }
        }
    }

    // MARK: 有数据态（复用订单页内容层）

    private var listContent: some View {
        OrdersListContent(
            section: .completed,
            orders: orders,
            onSelectSection: { _ in }
        )
    }

    // MARK: 空态

    private var emptyContent: some View {
        EmptyStateView(
            variant: .noData,
            title: HistoryCopy.emptyTitle,
            message: HistoryCopy.emptyBody,
            style: .glass
        )
        .frame(maxWidth: .infinity)
    }
}
