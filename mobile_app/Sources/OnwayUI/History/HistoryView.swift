// OnwayUI —— 历史页（T480）
//
// ═══════════════════════════════════════════════════════════════════════════
// 本页做什么
// ═══════════════════════════════════════════════════════════════════════════
// 手机底部「订单」页的 Completed 段（delivered / cancelled）是同一批数据、
// 同一套卡片。历史页是它在首页快捷行（「历史」）的独立入口页：
// 只展示已完成订单，**不复制一份列表实现**——订单卡、分段控件、空态
// 插图的渲染全部复用订单页的 `OrdersListContent`（见下方「复用方式」）。
//
// 本轮范围（Lead 21:45 拆分）：只建页面本体，不接首页导航。入口接线
// （HomeRoute case + destination(for:) 装配 + HomeContent 的 onHistory）
// 等 T481 的首页结构重构合入后另开小卡补。本页已可独立渲染与快照测试。
//
// ─────────────────────────────────────────────────────────────────
// 复用方式：为什么空态不走 OrdersListContent 的空态
// ─────────────────────────────────────────────────────────────────
// `OrdersListContent` 的空数组分支渲染的是订单列表空态，文案是
// 「你还没有订单」（`orders.empty.*`，说的是「从没下过单」）。
// 历史页的空数组说的是「下过单、但还没有已完成的」——两种「空」
// 语义不同，共用同一句文案会让用户以为自己从没下过单。
//
// 所以两态分开处理，渲染部件仍然全部复用：
//   · 有数据：整块委托 `OrdersListContent`（含它内部的分段控件与订单卡）
//   · 空态：`EmptyStateView(.noData)`（同一个插图组件）+ 本页 `history.empty.*`
//     两键（说的是「还没有已完成订单」）
// 不复制卡片、不复制分段控件、不新造空态插图。
//
// ─────────────────────────────────────────────────────────────────
// 分段控件为什么钉在 Completed、且只读
// ─────────────────────────────────────────────────────────────────
// 委托 `OrdersListContent` 时传 `section: .completed`，行数据传
// `OrdersListSampleData.orders(in: .completed)`（与订单页 Completed 段
// 同一份数据、同一个入口）。
//
// 分段控件在已完成页继续渲染是**有意为之的复用代价**：
//   · 它让用户看到「历史 = 订单的已完成段」，与订单页心智一致；
//   · 切到 Active 段是只读的——`onSelectSection` 不改任何状态
//     （见 `HistoryContent` 的注释），点了不跳转、不闪烁。
// 若产品日后决定历史页只留单段列表，再换无分段的内容层，不在本卡范围。
//
// ─────────────────────────────────────────────────────────────────
// 数据来源：既有样例入口，不在页面里硬编码数组
// ─────────────────────────────────────────────────────────────────
// 本期没有订单历史的 Repository 实现，数据与订单页同一口径：
// `OrdersListSampleData.orders(in: .completed)`（静态样例，接真接口时
// 把这里换成仓储查询，分段判据 `OrdersListSection.contains` 不用动）。
// 页面组件只接收注入的 `orders` 值，自身不读样例、不拼单号。
//
// ─────────────────────────────────────────────────────────────────
// 列表项点击：诚实标注，不冒充可用（与 T479 同口径）
// ─────────────────────────────────────────────────────────────────
// 点已完成订单卡应进详情页，但本轮不接首页导航（见文件头「本轮范围」），
// 详情路由的接线要在入口小卡里一并补。所以这里 `onSelectOrder` 传空闭包
// 并在此写明：**卡片看起来可点、点了不跳转是已知的未接线状态**，
// 不是「功能已通」的冒充。入口小卡落地时在这里接 `.orderDetail(id)`。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（单一来源）

/// 历史页的全部可见文案。
///
/// 与 `SavedRoutesCopy` / `HomeCopy` 同一取舍：集中一处，视图只引用成员，
/// 全部走 L10n 字面量 key（`lint-xcstrings-keys-used.py` 只认调用点的字面量）。
enum HistoryCopy {

    /// 大标题「History / 历史」。
    static var title: String { L10n.text("history.title") }

    /// 空态标题：说的是「还没有已完成订单」，不是「从没下过单」
    /// （与 `orders.empty.title` 的语义差别见文件头）。
    static var emptyTitle: String { L10n.text("history.empty.title") }

    /// 空态说明。
    static var emptyBody: String { L10n.text("history.empty.body") }
}

// MARK: - 页面

/// 「历史」页（已完成订单的独立入口页）。
///
/// 导航形态：将来被首页栈 push 的子页，只用内容层
/// （`AppScreen`），**不自带 `NavigationStack`** —— 再套一层就是
/// 两个返回键（与 `SavedRoutesView` 同一约束）。
public struct HistoryView: View {

    /// 已完成订单。由装配层注入（本期与订单页同口径，取样例 Completed 段）。
    private let orders: [OrdersListOrder]

    /// T867 玻璃页头的返回圆钮动作（pop 当前页）。
    @Environment(\.dismiss) private var dismiss

    public init(orders: [OrdersListOrder]) {
        self.orders = orders
    }

    public var body: some View {
        // T867 玻璃外壳：AppGlassCanvas + ScrollView + AppGlassPageHeader（返回圆钮 → dismiss）。
        // 仍不自带 NavigationStack；系统导航栏隐藏（防止与自绘页头叠两份）。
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
///
/// 与 `SavedRoutesContent` / `OrdersListContent` 同一分拆约定：
/// 外壳 `HistoryView` 只套 AppScreen，视觉全在这里。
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

    /// 整块委托订单页同款内容组件 `OrdersListContent`：
    /// 分段控件 + 订单卡渲染全部复用，本文件不重写任何一行列表视图。
    ///
    /// - `section: .completed`：历史页只看已完成段。
    /// - `onSelectSection: { _ in }`：**只读**。分段控件是复用进来一起
    ///   渲染的，点了不切段、不跳转（理由见文件头「分段控件为什么钉在
    ///   Completed、且只读」)。这不是空闭包冒充可用——它明确不提供
    ///   切换能力，控件只是订单页视觉的组成部分。
    /// - `onSelectOrder`：默认空闭包，详情接线待入口小卡（见文件头）。
    private var listContent: some View {
        OrdersListContent(
            section: .completed,
            orders: orders,
            onSelectSection: { _ in }
        )
    }

    // MARK: 空态

    /// 暂无已完成订单：复用与订单页相同的空态插图组件（`noData`），
    /// 只换成本页语义的两键文案，不自绘空态（见文件头）。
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
