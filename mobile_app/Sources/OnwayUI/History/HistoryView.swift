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

    /// T938：点已完成订单卡 → 进该单详情。状态与 `navigationDestination(item:)` 放在本页根上
    /// （`ScrollView` 外）——T931 实测：挂在 `HistoryContent` 里（ScrollView 内部）时，
    /// 经 Home 栈 `navigationDestination(for:)` 推入的这条路径不触发（「我的→订单历史」
    /// 同名卡能进，是因为那边的 destination 挂在 `AccountGlassScreen` 根外层）。
    @State private var selectedOrderId: String?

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
                    HistoryContent(orders: orders, onSelectOrder: { selectedOrderId = $0 })
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .modifier(GlassNavBarHiddenModifier())
        // T918：推入页收起 MainTabView 的悬浮玻璃 TabBar（T747 口径）；返回根页自动恢复。
        .modifier(HidesTabBarOnPush())
        .navigationDestination(item: $selectedOrderId) { orderId in
            // 复用订单详情页（玻璃页头/返回圆钮 → dismiss 回历史页）；详情页同样收起浮条。
            OrderDetailView(detail: OrderDetailSampleData.detail(for: orderId))
                .modifier(HidesTabBarOnPush())
        }
    }
}

/// 纯内容层（可离屏渲染，快照基线拍它）。
public struct HistoryContent: View {

    let orders: [OrdersListOrder]
    /// T918/T938：点已完成订单卡的回调（由 `HistoryView` 接到它根上的 `navigationDestination(item:)`）。
    let onSelectOrder: (String) -> Void

    public init(
        orders: [OrdersListOrder],
        onSelectOrder: @escaping (String) -> Void = { _ in }
    ) {
        self.orders = orders
        self.onSelectOrder = onSelectOrder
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
            onSelectSection: { _ in },
            // T918/T938：原走默认空闭包 → 已完成订单卡是死按钮；现在由页面根 push 该订单详情。
            onSelectOrder: onSelectOrder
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
