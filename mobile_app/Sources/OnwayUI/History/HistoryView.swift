// 历史页（设计 19）：标题 +「已完成的 N 单」+ 只读已完成订单卡；无分段控件（T964 去掉假分段）。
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

    /// T964：页头副标计数（设计 19「已完成的 N 单」；暂复用订单页既有计数 key
    /// `orders.count.one/other` → 「N 个订单 / N orders」，未新增 L10n key）。
    static func countSubtitle(_ count: Int) -> String {
        OrdersListCopy.countSubtitle(count)
    }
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
                        subtitle: HistoryCopy.countSubtitle(orders.count),
                        backLabel: L10n.text("map.picker.back"),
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
        // T1011（用户指令）：不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，不自绘圆钮。
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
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

    // MARK: 有数据态（设计 19：只读已完成列表，无分段控件）

    /// 设计 19（`pages/19-history-light/dark.png`）：标题 +「已完成的 N 单」副标 + 只读订单卡列表，
    /// **没有分段控件**。T957 P2：原先借 `OrdersListContent(section: .completed, onSelectSection: { _ in })`
    /// 留下了长得可点却无效的三段「全部/进行中/已完成」→ 这里直接排卡片，不再渲染分段。
    private var listContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(orders) { order in
                historyCard(order)
            }
        }
    }

    /// 订单卡视觉沿用订单页 `OrdersListContent.orderCard`（状态胶囊 + 单号 / 货名·重量 + 金额 / 路线）。
    private func historyCard(_ order: OrdersListOrder) -> some View {
        AppPlainButton(action: { onSelectOrder(order.id) }) {
            CardContainer(glass: .glass) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack(alignment: .center, spacing: AppSpacing.sm) {
                        HistoryStatusChip(status: order.status)
                        Spacer(minLength: AppSpacing.sm)
                        Text(order.id)
                            .font(AppFont.caption)
                            .foregroundStyle(AppGlassColor.ink3)
                            .monospacedDigit()
                    }

                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text("\(order.cargo) · \(order.weight)")
                            .appGlassType(.t17)
                            .foregroundStyle(AppGlassColor.ink)
                            .lineLimit(1)
                        Spacer(minLength: AppSpacing.sm)
                        Text(order.amountText)
                            .appGlassType(.t17)
                            .foregroundStyle(AppGlassColor.ink)
                            .monospacedDigit()
                            .lineLimit(1)
                    }

                    Text("\(order.pickup) → \(order.dropoff)")
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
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

/// 历史卡的状态胶囊（与订单页 `OrdersStatusChip` 同视觉；那个是 OrdersListView 的 private，
/// 本卡不允许改 OrdersListView，故这里放一份同类实现）。
private struct HistoryStatusChip: View {

    let status: OrderStatus

    private var isInProgress: Bool { status.listSection == .active }

    var body: some View {
        Text(OrdersListCopy.statusChipTitle(status))
            .appGlassType(.t13)
            .fontWeight(.medium)
            .foregroundStyle(isInProgress ? AppGlassColor.teal : AppGlassColor.ink2)
            .padding(.horizontal, AppSpacing.sm + 2)
            .padding(.vertical, AppSpacing.xs)
            .background {
                Capsule(style: .continuous)
                    .fill(isInProgress ? AppGlassColor.soft : AppGlassColor.strip)
            }
            .overlay {
                if isInProgress {
                    Capsule(style: .continuous)
                        .strokeBorder(AppGlassColor.teal, lineWidth: 1)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
    }
}
