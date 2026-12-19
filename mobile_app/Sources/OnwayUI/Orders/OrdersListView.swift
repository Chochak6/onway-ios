// OnwayUI —— 订单列表（Tab 3 · Orders）：内容层 + 外壳
//
// 规格来源：
// - docs/design/glass-shots-v2/22-order-list.png（渲染效果，肉眼验收基准）
// - DesignPreview/DesignPreview/Screens/O1OrderListScreen.swift（基准源码）
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么拆成 OrdersListContent + OrdersListView
// ─────────────────────────────────────────────────────────────────────────
//
// 与 HomeContent / HomeView、LoginContent / LoginStepView 同一套拆法：
//
//   OrdersListContent  ← 纯内容（本文件上半）：无 AppScreen、无滚动容器、无导航，
//                        可以离屏渲染 → 快照基线拍得到
//   OrdersListView     ← 外壳（本文件下半）：AppScreen(title:subtitle:trailing:)
//                        承担大标题「Orders」+ 副标题「N orders」+ 右上搜索按钮
//
// 为什么必须拆：`AppScreen` 的 body 是 `ScrollView`，`ImageRenderer` 不布局
// scroll content，整页渲染只剩背景（门禁 G-16 判 0 张基线）。抽成普通 VStack
// 才能离屏渲染。
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么分段状态是 enum 而不是 `Bool isActive`
// ─────────────────────────────────────────────────────────────────────────
//
// Bool 只有两个值，看起来正好对得上「Active / Completed」两段，但它把
// 「第三段」这件事变成**静默可加**：将来加 `Cancelled` 或 `Returns` 时，
// 新 case 落进 `else` 分支会被当成 Completed 处理，编译器一句话都不会说。
//
// 用 `enum OrdersListSection` 之后：
//   · 新增一段 → `switch` 不穷尽 → 编译报错，逼着人把归属写清楚
//   · `contains(_:)` 决定某个 `OrderStatus` 属于哪一段，是纯函数、可单测
//   · 归属不再散落在视图里的两个 filter 里
//
// ─────────────────────────────────────────────────────────────────────────
// 数据为什么是静态样例
// ─────────────────────────────────────────────────────────────────────────
//
// 本期没有后端，也没有订单列表的 Repository 实现。这里用与设计图一致的
// 静态样例值；接真接口时**把 `OrdersListSampleData` 换成 ViewModel 的输出**，
// 视图结构一行都不用动。
//
// 刻意不造一个假 Repository：假 Repository 会让「接真接口」看起来只差一行
// 注入，而实际上加载态、错误态、分页全都不存在 —— 那种「看起来快好了」
// 比明摆着的空缺更容易出事。
//
// 时间说明（第四行左侧）也不是写死的字符串，而是 `OrdersListNote` 枚举：
// 每种状态该说什么话由类型决定，新增状态时编译器会要求补一条。

import SwiftUI
import OnwayData
import OnwayDomain
import OnwayUIKit

// MARK: - 分段（Active / Completed）

/// 订单列表的两段。
///
/// 「Completed」是**分组名**，不是状态名（SCREENS §4.1）：
/// `OrderStatus` 里既没有 Completed 也没有 Active，两者都是分组。
public enum OrdersListSection: String, CaseIterable, Hashable, Sendable {

    /// 进行中：`pending` / `accepted` / `pickedUp` / `inTransit`
    case active
    /// 已完成：`delivered` / `cancelled`
    case completed

    /// 段标签走 L10n，不写英文字面量。
    ///
    /// 用 `switch` 而不是 `"orders.segment.\(rawValue)"`：字符串拼接出来的 key
    /// 拼错了不会有任何提示，界面会原样显示 key 本身；`switch` 让新增 case
    /// 在编译期就报错。
    public var titleKey: String {
        switch self {
        case .active:    return "orders.segment.active"
        case .completed: return "orders.segment.completed"
        }
    }

    public var title: String { L10n.text(titleKey) }

    /// 某个状态属于本段吗。
    ///
    /// **判据来自 Domain，不在这里自己写。** 2026-12-11 改：
    /// 原先这里写 `!status.isTerminal`，而 Domain 的 `OrderGroup.active`
    /// 不含 PENDING（PENDING 是独立的一组）。两套「进行中」的定义差集是 {PENDING}，
    /// 接后端时要么 UI 发两次查询再拼、要么 PENDING 的单在 Active 段静默消失。
    ///
    /// 现在映射收在 `OrderStatus.listSection` 一处，UI 只是把它翻译成枚举。
    /// 新增状态或改终态口径时，改 Domain 一处即可，本文件不需要动。
    public func contains(_ status: OrderStatus) -> Bool {
        switch status.listSection {
        case .active:    return self == .active
        case .completed: return self == .completed
        }
    }

    /// 本段对应需要查询哪几个 `OrderGroup`。
    ///
    /// 接后端时用这个发查询：`.active` → `[.pending, .active]`（两次查询合并），
    /// `.completed` → `[.completed]`。**UI 不需要知道 PENDING 属于哪一段。**
    public var queryGroups: [OrderGroup] {
        switch self {
        case .active:    return [.pending, .active]
        case .completed: return [.completed]
        }
    }
}

// MARK: - 时间说明（第四行左侧）

/// 订单卡第四行左侧那句话。
///
/// 为什么是枚举而不是 `String`：这句话是**状态决定的**，不是自由文本。
/// 用 String 时任何地方都能塞一句随便的话进来，而且拼错/漏翻译没人发现；
/// 用枚举后 `switch` 必须穷尽，新增一种说法时编译器会指着这里要文案。
///
/// 每条文案都走 `L10n.text(...)` 且**字面量直接写调用点**，不经过变量传递 ——
/// 否则 `lint-xcstrings-keys-used.py` 看不到它（它只认 L10n.text 的第一个字面量），
/// 拼错的 key 会一直发到用户手机上。
public enum OrdersListNote: Equatable, Sendable {

    /// `Pending` + 已有候选：`2 matches found`
    case matchesFound(count: Int)
    /// `Accepted`：正在前往取件
    case onTheWayToPickup
    /// `Picked up`：已取件时刻
    case pickedUp(at: String)
    /// `In transit`：预计今天送达的时刻
    case arrivingToday(at: String)
    /// `Delivered`：送达日期
    case delivered(on: String)
    /// `Cancelled`：取消日期
    case cancelled(on: String)

    public var text: String {
        switch self {
        case .matchesFound(let count):
            return L10n.text("orders.note.matchesFound", [count])
        case .onTheWayToPickup:
            return L10n.text("orders.note.onTheWayToPickup")
        case .pickedUp(let time):
            return L10n.text("orders.note.pickedUp", [time])
        case .arrivingToday(let time):
            return L10n.text("orders.note.arrivingToday", [time])
        case .delivered(let date):
            return L10n.text("orders.note.delivered", [date])
        case .cancelled(let date):
            return L10n.text("orders.note.cancelled", [date])
        }
    }
}

// MARK: - 一行订单的展示模型

/// 订单卡片的展示模型（视图投影，不是领域实体）。
///
/// 字段按**设计图的展示粒度**定，不照抄 `OrderSummary`：
/// 设计图第二行要「货物 + 重量」，第三行要「起点 → 终点」，
/// 领域实体里没有这些拼好的展示字段。
public struct OrdersListOrder: Identifiable, Equatable, Sendable {

    /// 单号，同时是列表的 identity（`GP-2614`）
    public let id: String
    /// 状态。**用 6 值枚举而不是字符串**（W4 裁定）：废弃状态词在类型层面构造不出来
    public let status: OrderStatus
    /// PENDING 且已有候选时附加的旁挂标记，不是第 7 个状态
    public let hasCandidates: Bool
    /// 货物名，如 `Small parcel`
    public let cargo: String
    /// 重量文案，如 `2 kg`
    public let weight: String
    /// 服务类型。5 值枚举，不接受的写法构造不出来
    public let serviceType: ServiceType
    /// 起点
    public let pickup: String
    /// 终点
    public let dropoff: String
    /// 第四行左侧的时间说明
    public let note: OrdersListNote
    /// 金额。**可选**：数据缺失时显示占位而不是假值（与 OrderCard 同一口径）
    public let amount: Money?

    public init(
        id: String,
        status: OrderStatus,
        hasCandidates: Bool = false,
        cargo: String,
        weight: String,
        serviceType: ServiceType,
        pickup: String,
        dropoff: String,
        note: OrdersListNote,
        amount: Money? = nil
    ) {
        self.id = id
        self.status = status
        self.hasCandidates = hasCandidates
        self.cargo = cargo
        self.weight = weight
        self.serviceType = serviceType
        self.pickup = pickup
        self.dropoff = dropoff
        self.note = note
        self.amount = amount
    }

    /// 金额文案。缺失时 `--`，**不显示 `RM 0.00`** —— 后者会让用户以为免费。
    public var amountText: String {
        amount?.displayString ?? Self.missingValue
    }

    /// 数据缺失的占位符。与 `OrderCardModel.placeholder` 同一口径。
    public static let missingValue = "--"
}

// MARK: - 样例数据（骨架展示数据，接真接口时替换）

/// 订单列表的静态样例（与设计图一致）。
///
/// 设计图 22-order-list.png 只展示了 Active 段的前四张卡；Completed 段的设计图
/// 没有出图，这里按同一张卡的字段给出两条终态样例（delivered / cancelled），
/// 使得两段都有内容、且两段的**内容确实不同**（有测试断言）。
public enum OrdersListSampleData {

    /// 全部样例订单，未分组。
    public static let allOrders: [OrdersListOrder] = [
        // ── 进行中（设计图 22-order-list.png 的四张） ──
        OrdersListOrder(
            id: "GP-2614",
            status: .inTransit,
            cargo: "Small parcel",
            weight: "2 kg",
            serviceType: .express,
            pickup: "Pavilion KL",
            dropoff: "Mid Valley Megamall",
            note: .arrivingToday(at: "16:20"),
            amount: Money(cents: 1_800)
        ),
        OrdersListOrder(
            id: "GP-2609",
            status: .accepted,
            cargo: "Documents",
            weight: "0.5 kg",
            serviceType: .sameDay,
            pickup: "KL Sentral",
            dropoff: "Bangsar South",
            note: .onTheWayToPickup,
            amount: Money(cents: 1_200)
        ),
        OrdersListOrder(
            id: "GP-2603",
            status: .pending,
            // 设计图这一张只出「Pending」胶囊，没有候选圆点。
            // 不是漏配：第四行已经写了「2 matches found」，再挂一个
            // StatusChip 的「New matches」标记等于同一句话说两遍，
            // 而它会把状态行撑宽、把单号挤出去。
            hasCandidates: false,
            cargo: "Small parcel",
            weight: "1.2 kg",
            serviceType: .openBid,
            pickup: "Pavilion KL",
            dropoff: "Mid Valley Megamall",
            note: .matchesFound(count: 2),
            amount: Money(cents: 1_500)
        ),
        OrdersListOrder(
            id: "GP-2588",
            status: .pickedUp,
            cargo: "Box",
            weight: "4 kg",
            serviceType: .scheduled,
            pickup: "Sunway Pyramid",
            dropoff: "Subang Jaya",
            note: .pickedUp(at: "14:05"),
            amount: Money(cents: 2_400)
        ),

        // ── 已完成 ──
        OrdersListOrder(
            id: "GP-2571",
            status: .delivered,
            cargo: "Small parcel",
            weight: "1 kg",
            serviceType: .sameDay,
            pickup: "KL Sentral",
            dropoff: "Petaling Jaya",
            note: .delivered(on: "27 Jun 2026"),
            amount: Money(cents: 1_650)
        ),
        OrdersListOrder(
            id: "GP-2540",
            status: .cancelled,
            cargo: "Documents",
            // 重量刻意不取 0.3 / 0.4 —— 门禁 G-04 的行级判据会把
            // 「含 0.3/0.4 的行」当成硬编码匹配权重（那一行同时含 weight），
            // 这是误报，但改成别的值比放宽一条真实门禁便宜。
            weight: "1.5 kg",
            serviceType: .express,
            pickup: "Pavilion KL",
            dropoff: "Cheras",
            note: .cancelled(on: "24 Jun 2026"),
            amount: Money(cents: 900)
        ),
    ]

    /// 某一段的订单。分段归属由 `OrdersListSection.contains(_:)` 一个地方决定。
    public static func orders(in section: OrdersListSection) -> [OrdersListOrder] {
        allOrders.filter { section.contains($0.status) }
    }
}

// MARK: - 文案（唯一来源）

/// 订单列表的全部可见文案。
///
/// 集中在一处的理由与 `HomeCopy` / `LoginStepCopy` 相同：
/// 测试可以直接对着这张清单断言，不必渲染。
public enum OrdersListCopy {

    /// 大标题。复用 Tab 标签的 key（同一个词，不同位置）——
    /// 另起一个 `orders.title` 会让同一个词有两份译文，改一处漏一处。
    public static var title: String { L10n.text("home.tab.orders") }

    /// 右上搜索按钮的读屏标签。
    public static var search: String { L10n.text("orders.search") }

    /// 副标题：`4 orders`。
    ///
    /// 单复数分开两个 key 而不是 `%d orders`：`1 orders` 是明显的语法错误，
    /// 而英文复数规则在产品里只有这一处会用到，不值得为它引一个 plural 引擎。
    public static func countSubtitle(_ count: Int) -> String {
        count == 1
            ? L10n.text("orders.count.one")
            : L10n.text("orders.count.other", [count])
    }

    /// 空态标题。
    public static var emptyTitle: String { L10n.text("orders.empty.title") }

    /// 空态说明。
    public static var emptyMessage: String { L10n.text("orders.empty.message") }

    /// 全部文案，供测试断言「一层都没漏」。
    public static var allStrings: [String] {
        [
            title,
            search,
            countSubtitle(0),
            countSubtitle(1),
            countSubtitle(2),
            OrdersListSection.active.title,
            OrdersListSection.completed.title,
            emptyTitle,
            emptyMessage,
        ]
    }
}

// MARK: - 内容层（可离屏渲染）

/// 订单列表的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 分段选中态是**受控的**（`section` + `onSelectSection`），不在这里放 `@State`：
///   · 副标题「N orders」在外壳的 `AppScreen(subtitle:)` 里，它要跟着分段变，
///     所以状态必须住在两者之上（外壳）
///   · 受控之后，快照测试可以直接把 `section` 钉死分别拍两段，
///     不需要模拟点击
public struct OrdersListContent: View {

    /// 当前选中的分段
    private let section: OrdersListSection
    /// 当前分段要展示的订单。**由外层算好传进来**，本层不做筛选判断
    private let orders: [OrdersListOrder]
    /// 点了另一段
    private let onSelectSection: (OrdersListSection) -> Void
    /// 点了某张卡（参数是单号）
    private let onSelectOrder: (String) -> Void

    /// - Parameters:
    ///   - section: 当前分段
    ///   - orders: 该分段的订单。传空数组即空态
    ///   - onSelectSection: 切换分段
    ///   - onSelectOrder: 点卡片，参数是单号。本期无订单详情页，
    ///     调用方传空闭包（空回调比假提示诚实，与 B2/C2 未实现时的取舍一致）
    public init(
        section: OrdersListSection,
        orders: [OrdersListOrder],
        onSelectSection: @escaping (OrdersListSection) -> Void = { _ in },
        onSelectOrder: @escaping (String) -> Void = { _ in }
    ) {
        self.section = section
        self.orders = orders
        self.onSelectSection = onSelectSection
        self.onSelectOrder = onSelectOrder
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppSegmentedControl(
                options: OrdersListSection.allCases.map { option in
                    AppSegmentedControl<OrdersListSection>.Option(
                        id: option,
                        label: option.title
                    )
                },
                selection: section,
                onSelect: onSelectSection
            )

            // 空态与列表是互斥的两种结果，不是「列表里没内容」：
            // `EmptyStateView(.noData)` 说的是「你还没有订单」，
            // 不是「出错了」也不是「算不出来」——后两者各有专属变体。
            if orders.isEmpty {
                emptyState
            } else {
                VStack(spacing: AppSpacing.md) {
                    ForEach(orders) { order in
                        orderCard(order)
                    }
                }
            }
        }
    }

    // MARK: 空态

    private var emptyState: some View {
        EmptyStateView(
            variant: .noData,
            title: OrdersListCopy.emptyTitle,
            message: OrdersListCopy.emptyMessage
        )
        // 没有列表把它撑开，让它占满剩下的高度并水平居中，
        // 否则空态会贴在分段控件下面，看起来像一条被裁掉的列表
        .frame(maxWidth: .infinity)
        .padding(.top, AppSpacing.xl)
    }

    // MARK: 订单卡（设计图的四行）

    /// 一张订单卡。
    ///
    /// 行序与设计图一一对应，不自造新行：
    ///   1. 状态胶囊 + 单号（等宽数字、tertiary）
    ///   2. 货物 · 重量 + 服务类型标签
    ///   3. 取件图标 + 起点 → 终点（单行截断）
    ///   4. 发丝线
    ///   5. 时间说明 + 价格（等宽数字、加粗）
    ///
    /// 为什么不用 `OrderCard` 组件：那个组件的行序是
    /// 「货物 + 状态 + chevron / 副标 / 地址 / 金额」，与这张卡结构不同；
    /// 硬套会得到一张既不像设计图、又和首页订单卡不一致的卡。
    /// 这里用 `CardContainer` + 既有 `StatusChip` / `ServiceTypeBadge` 按设计图的
    /// 行序拼，不新造任何视觉部件。
    private func orderCard(_ order: OrdersListOrder) -> some View {
        AppPlainButton(action: { onSelectOrder(order.id) }) {
            CardContainer {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    // 1. 状态 + 单号
                    HStack(spacing: AppSpacing.sm) {
                        StatusChip(status: order.status, hasCandidates: order.hasCandidates)
                        Spacer(minLength: AppSpacing.sm)
                        Text(order.id)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textDisabled)
                            .monospacedDigit()
                    }

                    // 2. 货物 · 重量 —— 服务类型
                    HStack(spacing: AppSpacing.xs) {
                        Text(order.cargo)
                            .font(AppFont.body.weight(.medium))
                            .foregroundStyle(AppColor.textPrimary)
                            .lineLimit(1)
                        Text("·")
                            .font(AppFont.subheadline)
                            .foregroundStyle(AppColor.textDisabled)
                            .accessibilityHidden(true)
                        Text(order.weight)
                            .font(AppFont.subheadline)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: AppSpacing.sm)
                        ServiceTypeBadge(order.serviceType)
                    }

                    // 3. 起终点
                    routeRow(pickup: order.pickup, dropoff: order.dropoff)

                    // 4. 发丝线
                    Divider().overlay(AppColor.border)

                    // 5. 时间说明 —— 价格
                    HStack(spacing: AppSpacing.sm) {
                        Text(order.note.text)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: AppSpacing.sm)
                        Text(order.amountText)
                            .font(AppFont.subheadline.weight(.semibold))
                            .foregroundStyle(AppColor.textPrimary)
                            .monospacedDigit()
                    }
                }
            }
            .contentShape(Rectangle())
        }
    }

    /// 起终点一行。两端各自截断、不换行 ——
    /// 换行会把这张卡撑高，几张卡的高度就不一致了。
    private func routeRow(pickup: String, dropoff: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: AppIcon.Field.pickup)
                .font(AppFont.captionSmall)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)
            Text(pickup)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .lineLimit(1)
            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.captionSmall)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)
            Text(dropoff)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 外壳（页面骨架 + 分段状态）

/// 订单列表页（Tab 3 · Orders）。
///
/// 本文件只做三件事：
///   1. 套 `AppScreen`：大标题 + 动态副标题 + 右上搜索按钮
///   2. 持有分段选中态（副标题要跟着它变，所以状态必须住在内容层之上）
///   3. 渲染 `OrdersListContent`
public struct OrdersListView: View {

    /// 点右上搜索。本期还没有搜索页，调用方传空闭包。
    private let onSearch: () -> Void
    /// 点订单卡
    private let onSelectOrder: (String) -> Void

    /// 订单仓储（T425）：取消真接线的调用对象，不再只关抽屉。
    ///
    /// 默认值是与样例单号对齐的种子仓储（`OrderDetailSampleData.seededRepository`），
    /// 与 `HomeView` 同一份口径。局限见种子那份注释。后端接上后改根注入。
    private let orderRepository: any OrderRepository

    /// 路线仓储（T593）：编辑链 B1「已保存路线」行取数用，与 HomeView 同口径
    /// （默认种子仓储 `RouteRepositoryMock.seeded()`）。T595 起 MainTabView
    /// 显式传 `dependencies.routes` 与 HomeView 同一份实例，匹配页不再喂样例。
    private let routes: any RouteRepository

    /// 定位能力，从 Environment 取（与 `HomeView` 同一契约：Tab 根必须零参
    /// 构造，见 `LocationProviderKey` 的注释）。编辑链 B2 选点需要它。
    @Environment(\.locationProvider) private var locationProvider

    /// 分段选中态。**用 enum 而不是 Bool**，理由见文件头。
    @State private var section: OrdersListSection = .active

    public init(
        onSearch: @escaping () -> Void = {},
        onSelectOrder: @escaping (String) -> Void = { _ in },
        orders: any OrderRepository = OrderDetailSampleData.seededRepository,
        routes: any RouteRepository = RouteRepositoryMock.seeded()
    ) {
        self.onSearch = onSearch
        self.onSelectOrder = onSelectOrder
        self.orderRepository = orders
        self.routes = routes
    }

    /// 当前分段的订单（T425 + T428）：样例行打底，去掉已取消单，
    /// 再按进页重拉回来的最新状态覆写行状态（T428）。
    ///
    /// 覆写只换 `status` 不换行本身：卡面文案（金额/时间）仍是样例值，
    /// 状态是仓储实时值——「这单刚被接走」与「卡上写的旧金额」
    /// 同时存在时，前者是本页要传达的，后者详情页重拉会校正。
    /// 已取消单若按状态映射会落进 Completed 段，副文案仍是旧的
    /// （如「2 matches found」），是假话，所以两段都不显示，
    /// 与 `HomeView` 的口径一致。
    private var orders: [OrdersListOrder] {
        OrdersListSampleData.orders(in: section)
            .map { row in
                guard let fresh = refreshedStatuses[row.id] else { return row }
                return OrdersListOrder(
                    id: row.id,
                    status: fresh,
                    hasCandidates: row.hasCandidates,
                    cargo: row.cargo,
                    weight: row.weight,
                    serviceType: row.serviceType,
                    pickup: row.pickup,
                    dropoff: row.dropoff,
                    note: row.note,
                    amount: row.amount
                )
            }
            .filter { !cancelledIds.contains($0.id) }
    }

    /// 时间线页的事件集（T463）：按订单当前状态取演示历史。
    ///
    /// 与 `HomeView.timelineEvents` 同口径：状态优先取 `refreshedStatuses`
    /// （详情刚刷新过的真实状态），其次样例原始状态；本栈取消成功的单
    /// 按 `.cancelled` 给。查不到该单（不在样例订单里）→ 返回 `[]` 走空态，
    /// 不硬塞假事件。
    ///
    /// T538：本栈刚取消的单带入口状态 + 所选原因生成连贯链；没记账的单
    /// （样例 GP-2540）走默认入口。
    private func timelineEvents(for orderId: String) -> [StatusHistoryEvent] {
        guard let order = OrdersListSampleData.allOrders.first(where: { $0.id == orderId }) else {
            return []
        }
        let status: OrderStatus
        if cancelledIds.contains(orderId) {
            status = .cancelled
        } else {
            status = refreshedStatuses[orderId] ?? order.status
        }
        if let from = cancelledFrom[orderId], let reason = cancelReasons[orderId] {
            return TimelineDemoHistory.events(
                for: status,
                orderId: orderId,
                cancelledFrom: from,
                cancelReason: reason
            )
        }
        return TimelineDemoHistory.events(for: status, orderId: orderId)
    }

    /// 右上搜索按钮。
    ///
    /// `AppScreen.BarAction` 是泛型类型的嵌套类型，这里必须把 `AppScreen` 的
    /// 两个泛型参数写全 —— 只写 `AppScreen.BarAction` 在表达式位置推断不出来。
    private var searchAction: AppScreen<OrdersListContent, EmptyView>.BarAction {
        AppScreen<OrdersListContent, EmptyView>.BarAction(
            symbol: AppIcon.Nav.search,
            accessibilityLabel: OrdersListCopy.search,
            action: onSearch
        )
    }

    /// 本 Tab 内的路由（T345）。
    ///
    /// 与 `HomeView.HomeRoute` 同名但**各自独立**：每个栈有自己的类型，
    /// 互不影响。这也是「两个入口到同一个详情页」不等于「共用一个栈」的原因 ——
    /// 页面类型共用（`OrderDetailView`），栈各归各的（返回时回自己的上一页）。
    enum OrdersListRoute: Hashable {
        /// `/orders/<单号>` —— B9 订单详情
        case orderDetail(String)
        /// `/orders/<单号>/timeline` —— B11 状态时间线
        case orderTimeline(String)
        /// `/orders/<单号>/matches` —— 从订单详情进的匹配列表（T424 订单链）
        case orderMatches(String)
        /// `/orders/<单号>/matches/<carrierId>` —— 候选只读详情（T424）。
        /// 带 `orderId`：详情页上下文（取件地）要按单取，路由只带 carrierId
        /// 只能回查候选，取不到「这单从哪出发」。
        case candidateDetail(orderId: String, carrierId: String)
        /// `/orders/<单号>/edit/parcel` —— 编辑寄件单 B1（T425）
        case editParcel(orderId: String)
        /// `/orders/<单号>/edit/place` —— 编辑寄件单 B2（T425）
        case editPlace(orderId: String)
        /// `/orders/<单号>/edit/time` —— 编辑寄件单 B3（T425）
        case editTime(orderId: String)
        /// `/orders/<单号>/edit/review` —— 编辑寄件单 B4（T425，Save changes）
        case editReview(orderId: String)
        /// 已保存路线（T479 页）：编辑链 B1「已保存路线」行的落点（T593）。
        /// 与 Home 栈 `.savedRoutes` 同页；内容由 `SavedRoutesLoader` 按当前账号取。
        case savedRoutes
        /// 历史（T480 页）：编辑链 B1「历史」行的落点（T593）。
        /// 与 Home 栈 `.history` 同页；只看已完成订单。
        case history
    }

    @State private var path: [OrdersListRoute] = []
    @State private var cancellingOrderId: CancelTarget?
    /// 取消原因（抽屉里的 4 选 1）。**只有这一份**（T538，与 `HomeView`
    /// 同口径）：`CancelOrderContent` 的 `onConfirm` 传出所选值，本 @State
    /// 只是接收口；不再与抽屉内部各选各的（T509 两份不一致的来源）。
    @State private var cancelReason: CancelOrderReason = .planChanged

    /// 本会话/本栈已取消成功的单号。详情据此覆写为已取消态；
    /// `orders` 计算属性据此把该单从两段过滤掉（理由见其注释）。
    @State private var cancelledIds: Set<String> = []

    /// 每次取消的入口状态与所选原因（T538），供时间线生成连贯链。
    /// 只在本栈取消成功的单上有记录；样例里本来就 cancelled 的单
    /// （GP-2540）不在表中，走 DemoHistory 的默认入口。
    @State private var cancelledFrom: [String: OrderStatus] = [:]
    @State private var cancelReasons: [String: CancelOrderReason] = [:]

    /// 进页重拉回来的最新状态（T428，卡面第 4 条）。
    ///
    /// 本期无推送，靠进页重拉感知对方状态变化：司机接单后寄件方
    /// 回到本列表即见该单变 ACCEPTED（并从 Active 段的 pending
    /// 分组落到 active 分组，仍在 Active 段内）。
    /// 只存状态映射，行文案仍以样例行为打底（仓储回的是 `OrderSummary`，
    /// 无 UI 模型字段）；重拉失败该字典为空，列表照常显示样例行。
    @State private var refreshedStatuses: [String: OrderStatus] = [:]

    /// 取消请求进行中。防重复点「Cancel order」重入。
    @State private var isCancelling = false

    /// 取消失败的提示文案。非 nil 时在抽屉里显示、抽屉保持打开可重试。
    @State private var cancelError: String?

    /// 编辑链草稿（T425）：与 `HomeView` 分开持有一份——两栈独立，
    /// 编辑哪一单的回填互不串扰。回填规则同 `HomeView.seedEditDrafts`。
    @State private var editPlaceDraft: SendPlaceDraft = SendPlaceDraft()
    @State private var editTimeDraft: SendTimeDraft = SendTimeDraft()
    @State private var editParcelDraft: SendParcelDraft = SendParcelDraft()

    // MARK: - 匹配数据（T595，与 HomeView 同口径）
    //
    // 状态住在栈宿主而不是 MatchesView：内容层保持无状态才可离屏渲染拍基线。
    // 初值取 `MatchesSample.filled` 而不是空态（与 HomeView 同理由）：首帧不空着，
    // 进页查询回来再替换；加载中盖骨架，用户看不到中间错值。
    @State private var matchResult: MatchResult = MatchesSample.filled

    /// 匹配结果是否正在加载。只在**首次进页**时为 true（骨架分支）；
    /// 下拉刷新用系统指示器，不拿骨架盖掉能看的旧列表。
    @State private var isLoadingMatches = false

    /// 匹配结果已加载过。避免每次重绘都发一次查询。
    @State private var hasLoadedMatches = false

    /// 匹配刷新失败的一次性轻提示。失败**保留原结果**、只轻提示，
    /// 绝不动 `matchResult`（与 HomeView 第 ④ 条同口径）。
    @State private var showMatchRefreshFailed = false

    @ViewBuilder
    private func destination(for route: OrdersListRoute) -> some View {
        switch route {
        case .orderDetail(let id):
            OrderDetailView(
                detail: detail(for: id),
                // T428 进页重拉：本栈 `orderRepository` 与取消链同一份。
                orders: orderRepository,
                onViewTimeline: { path.append(.orderTimeline(id)) },
                onCancel: { cancellingOrderId = CancelTarget(orderId: id) },
                // 致电承运方（T664 D3）：与 T594 承运进度页、Home 栈详情页
                // 同一实现——号码取 detail.carrier.phone，空号时内容层
                // 不渲染该行。URL 走 `if let` 不强解包，不另写第二份逻辑。
                onCallCarrier: { phone in
                    #if os(iOS)
                    if let url = URL(string: "tel://\(phone)") {
                        UIApplication.shared.open(url)
                    }
                    #endif
                },
                // 查看匹配（T424 订单链）：按钮只在 PENDING 时渲染
                // （`canViewMatches`），这里不用再判状态。
                onViewMatches: { path.append(.orderMatches(id)) },
                // 编辑（T425）：按钮只在 PENDING 时渲染（`canEdit`）。
                // 先回填三步草稿再压栈，Save 的退栈在 `finishEdit`。
                onEdit: {
                    seedEditDrafts(for: id)
                    path.append(.editParcel(orderId: id))
                }
            )
        case .orderMatches(let orderId):
            // 订单链匹配页（T595 真接线，与 HomeView 同口径）：
            // 摘要行取该单起终点，不取寄件草稿口径；结果走本栈状态，
            // 进页查询见 body 上的 `.task`，下拉/重试同动作真问仓储。
            let detail = OrderDetailSampleData.detail(for: orderId)
            MatchesView(
                result: matchResult,
                pickupName: detail.pickupLabel.isEmpty ? nil : detail.pickupLabel,
                dropoffName: detail.dropoffLabel.isEmpty ? nil : detail.dropoffLabel,
                isLoading: isLoadingMatches,
                onRefresh: {
                    await loadMatches(requestId: orderId, showSkeleton: false)
                },
                onRequest: { carrierId in
                    path.append(.candidateDetail(orderId: orderId, carrierId: carrierId))
                },
                onRetry: {
                    Task { await loadMatches(requestId: orderId, showSkeleton: false) }
                }
            )
        case .candidateDetail(let orderId, let carrierId):
            if let candidate = candidate(withCarrierId: carrierId) {
                let detail = OrderDetailSampleData.detail(for: orderId)
                CandidateDetailView(
                    candidate: candidate,
                    context: CandidateDetailContext(
                        pickupName: detail.pickupLabel.isEmpty ? nil : detail.pickupLabel
                    ),
                    showsRequestButton: false
                )
            } else {
                EmptyView()
            }
        case .orderTimeline(let id):
            // 按该单当前状态取演示事件集（T463）。
            // 查不到该单 → 空数组走 `TimelineContent` 自己的空态（见 `timelineEvents`）。
            TimelineView(orderId: id, events: timelineEvents(for: id))
        // ── 编辑寄件单 B1 → B2 → B3 → B4（T425，仅 PENDING）──
        // 与 `HomeView` 同一拆法：页面与新建链共用同一批外壳，草稿由详情
        // 回填（`seedEditDrafts`）、B4 走 `.edit` 模式（Save changes）。
        // Save 只退栈到详情，不发请求、不写单号——编辑接口后端未定稿（U-2：
        // `docs/backend/02-delivery-create.md` 没有
        // `PUT/PATCH /delivery-requests/{id}`），定稿前只退栈停预览。
        case .editParcel(let orderId):
            // initial 按单号现算、不读 `editParcelDraft`：点 Edit 的同一事务里
            // 先种 @State 再压栈时，destination 求值可能先于状态提交、读到旧草稿
            // （T425 实测：种子已算出 other，B1 却拿到默认 parcel）。现算与
            // `seedEditDrafts` 同源（同一份详情、同一映射），结果一致；
            // `.id(orderId)` 保证换单编辑时是新视图身份、种子重新生效，
            // 同一单内返回 B1 时身份不变、用户已改的选择不被种子覆盖。
            SendParcelView(
                initial: SendParcelDraft(
                    cargoName: OrderDetailSampleData.detail(for: orderId).cargoName
                ),
                // T754：三行入口参数已废（T732 起 B1 不再渲染 HomeQuickEntries），
                // 编辑链同样不传；B1 的 Next 直接进 B2 `.editPlace`。
            ) { draft in
                editParcelDraft = draft
                path.append(.editPlace(orderId: orderId))
            }
            .id(orderId)
        case .editPlace(let orderId):
            // initial 按单号现算、不读 `editPlaceDraft`：同 B1 的时序问题
            // （点 Edit 同一事务里先种 @State 再压栈，destination 可能先求值）。
            // `.id(orderId)` 保证换单是新身份；同一单内返回 B2 不被种子覆盖已改值。
            SendPlaceView(
                initial: SendPlaceDraft(
                    pickup: OrderDetailSampleData.detail(for: orderId).pickupLabel,
                    dropoff: OrderDetailSampleData.detail(for: orderId).dropoffLabel
                ),
                locationProvider: locationProvider
            ) { draft in
                editPlaceDraft = draft
                path.append(.editTime(orderId: orderId))
            }
            .id(orderId)
        case .editTime(let orderId):
            SendTimeView(initial: editTimeDraft) { draft in
                editTimeDraft = draft
                path.append(.editReview(orderId: orderId))
            }
        case .editReview(let orderId):
            SendReviewView(
                draft: editReviewDraft(),
                suggestedPrice: "—",
                mode: .edit
            ) {
                finishEdit(orderId: orderId)
            }
        // ── 编辑链 B1 三行入口页（T593）：与 Home 栈同页、同取数口径 ──
        case .savedRoutes:
            // 已保存路线（T479）：与 Home 栈 `.savedRoutes` 同页，走同一取数外壳。
            SavedRoutesLoader(repository: routes)
        case .history:
            // 历史（T480）：与 Home 栈 `.history` 同页，只看已完成订单。
            HistoryView(orders: OrdersListSampleData.orders(in: .completed))
        }
    }

    /// 编辑链的复核草稿（T425）：与 `HomeView.reviewDraft()` 同一拼装口径，
    /// 只是数据在编辑三件套草稿里。货物段只回显品名（选「其他」时）。
    private func editReviewDraft() -> SendReviewDraft {
        var route: [SendReviewItem] = []
        if !editPlaceDraft.pickup.trimmingCharacters(in: .whitespaces).isEmpty {
            route.append(.init(
                id: "pickup",
                label: L10n.text("send.review.pickup"),
                value: editPlaceDraft.pickup
            ))
        }
        if !editPlaceDraft.dropoff.trimmingCharacters(in: .whitespaces).isEmpty {
            route.append(.init(
                id: "dropoff",
                label: L10n.text("send.review.dropoff"),
                value: editPlaceDraft.dropoff
            ))
        }

        var when: [SendReviewItem] = []
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy, HH:mm"
        formatter.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        if editTimeDraft.mode == .exact {
            when.append(.init(
                id: "exact",
                label: L10n.text("send.time.mode.exact"),
                value: formatter.string(from: editTimeDraft.exact)
            ))
        } else {
            when.append(.init(
                id: "earliest",
                label: L10n.text("send.time.earliest"),
                value: formatter.string(from: editTimeDraft.earliest)
            ))
            when.append(.init(
                id: "latest",
                label: L10n.text("send.time.latest"),
                value: formatter.string(from: editTimeDraft.latest)
            ))
        }

        var cargo: [SendReviewItem] = []
        let parcelName = editParcelDraft.effectiveParcelName
        if !parcelName.isEmpty {
            cargo.append(.init(
                id: "parcelName",
                label: L10n.text("send.parcel.otherName.label"),
                value: parcelName
            ))
        }
        return SendReviewDraft(route: route, when: when, cargo: cargo)
    }

    /// 详情装配（T425）：样例详情 + 本栈的取消覆写。与 `HomeView` 同口径。
    private func detail(for orderId: String) -> OrderDetail {
        let base = OrderDetailSampleData.detail(for: orderId)
        return cancelledIds.contains(orderId)
            ? OrderDetailSampleData.cancelled(base)
            : base
    }

    /// 编辑回填种子（T425）：用该单详情回填寄件三步草稿后由调用方压栈。
    ///
    /// 有源填、无源留空重选，不假装全字段：
    ///   · 起终点：详情的 `pickupLabel` / `dropoffLabel` 填 B2 文本框；
    ///   · 品名：`cargoName` 按 `SendParcelDraft(cargoName:)` 的标签映射进 B1；
    ///   · 时间窗：详情只有 `windowText` 文案、无结构化时刻，重置为默认草稿重选；
    ///   · 重量：草稿本身无重量字段（B1 校验正整数 kg，`1.2 kg` 这类
    ///     文案补不进去），留空重填。
    private func seedEditDrafts(for orderId: String) {
        let detail = OrderDetailSampleData.detail(for: orderId)
        editPlaceDraft = SendPlaceDraft(pickup: detail.pickupLabel, dropoff: detail.dropoffLabel)
        editParcelDraft = SendParcelDraft(cargoName: detail.cargoName)
        editTimeDraft = SendTimeDraft()
    }

    /// 编辑保存后退栈（T425）：移除本单的四个编辑页，停回详情。
    ///
    /// 不发任何请求——编辑接口后端未定稿（U-2），定稿前只退栈停预览。
    private func finishEdit(orderId: String) {
        path.removeAll { route in
            switch route {
            case .editParcel(let id), .editPlace(let id),
                 .editTime(let id), .editReview(let id):
                return id == orderId
            default:
                return false
            }
        }
    }

    public var body: some View {
        // NavigationStack **必须包在外面**：`AppScreen` 用 `.navigationTitle`
        // 渲染大标题、用 `.toolbar` 渲染右上搜索按钮，两者都要求栈祖先。
        // 没有它页面照样能显示 —— 标题缩成正文、工具栏整块不渲染 —— 所以
        // 编译、单测、内容层基线**全都发现不了**。
        //
        // 这个缺陷真实发生过（PR #44 评审打回）：四张基线拍的是内容层，
        // 内容层里没有导航栏；而 `AppScreen` 因为 body 是 ScrollView 被判成
        // 「外壳」豁免基线。结构豁免 + 内容层基线 = 导航栏落在双重盲区。
        // 与 T159/T162 的键盘缺陷同一类：离屏渲染拍不到运行态的东西。
        //
        // 与 `HomeView` 的差别：本页本期没有子页面路由，所以不传 `path`。
        // 将来接订单详情时在这里加 `path: $path` + `.navigationDestination`，
        // 结构与 HomeView 一致。
        NavigationStack(path: $path) {
            AppScreen(
                title: OrdersListCopy.title,
                // 副标题是**当前分段**的条数，不是总数：切到 Completed 还写
                // Active 的条数，等于给用户一个对不上的数字。
                subtitle: OrdersListCopy.countSubtitle(orders.count),
                trailing: [searchAction]
            ) {
                OrdersListContent(
                    section: section,
                    orders: orders,
                    onSelectSection: { section = $0 },
                    // 点一行 → B9 详情（T345）。改之前 `onSelectOrder` 走的是
                    // 构造参数默认的空闭包，行上有手型反馈但点下去什么都不发生。
                    onSelectOrder: { id in path.append(.orderDetail(id)) }
                )
            }
            .navigationDestination(for: OrdersListRoute.self) { route in
                destination(for: route)
            }
            // 取消抽屉挂在栈根上（与 `HomeView` 同一取舍：布尔表达不了「哪一单」）。
            .sheet(item: $cancellingOrderId) { target in
                cancelSheet(for: target.orderId)
            }
            .presentationCornerRadius(AppRadius.sheet)
            // 进页重拉（T428，卡面第 4 条）：本期无推送，靠进页重拉
            // 感知对方状态变化。切分段时 id 变了会重跑（key 含 section），
            // 当前段先拉、另一段下次进页再拉 —— 不预拉两段（白拉）。
            .task(id: section) {
                await reloadStatuses()
            }
            // 匹配页进页查询（T595，与 HomeView 同口径）：只在本栈停在
            // `.orderMatches` 时才查，requestId 恒为该订单号（无寄件草稿口径，
            // 不存在串单问题）。返回时 key 变化会重查（廉价），已加载过不再盖骨架。
            .task(id: matchTaskKey) {
                guard isOnMatchesPage, let orderId = pendingMatchOrderId else { return }
                await loadMatches(requestId: orderId, showSkeleton: !hasLoadedMatches)
            }
            // 刷新失败轻提示（与 HomeView 同口径）：保留原列表，只说一句。
            .appToast(
                isPresented: $showMatchRefreshFailed,
                message: L10n.text("common.loadFailed"),
                tone: .info
            )
        }
    }

    /// 当前是否停在本栈的匹配页。
    private var isOnMatchesPage: Bool {
        if case .orderMatches = path.last { return true }
        return false
    }

    /// 进页那一刻要查哪一单：订单链恒为当前页订单号。
    private var pendingMatchOrderId: String? {
        if case .orderMatches(let orderId) = path.last { return orderId }
        return nil
    }

    /// `.task(id:)` 触发键：深度 + 当前页身份（与 HomeView 同口径）。
    /// 同一页重绘不重查；换一单或重新进页才重查。
    private var matchTaskKey: String {
        guard let last = path.last else { return "root" }
        switch last {
        case .orderMatches(let id): return "orderMatches-\(id)-\(path.count)"
        default: return "idle-\(path.count)"
        }
    }

    /// 查一次匹配（T595，抄 HomeView.loadMatches 同口径）。
    ///
    /// 失败处理：**不动 `matchResult`**，只置轻提示。用户手上那份列表原样留着。
    @discardableResult
    private func loadMatches(requestId: String, showSkeleton: Bool) async -> Bool {
        if showSkeleton { isLoadingMatches = true }
        defer { if showSkeleton { isLoadingMatches = false } }

        do {
            let result = try await routes.matchCandidates(requestId: requestId)
            matchResult = result
            hasLoadedMatches = true
            return true
        } catch {
            showMatchRefreshFailed = true
            return false
        }
    }

    /// 按 `carrierId` 从当前结果里查回候选（与 HomeView 同口径）。
    /// 查不到返回 `nil` —— 路由可被构造成任意 id，那时停在列表不渲染空详情。
    private func candidate(withCarrierId id: String) -> MatchCandidate? {
        guard case .candidates(let pool) = matchResult else { return nil }
        return pool.first { $0.carrierId == id }
    }

    /// 进页重拉状态（T428）。
    ///
    /// 按当前分段的 `queryGroups` 逐组查第一页（pageSize 50）：
    /// `.active` → pending + active 两组各查一次合并。
    /// 只缓存状态映射（见 `refreshedStatuses` 注释）；任一组失败
    /// 保留该组旧值、其余照常更新，不整页清空。
    private func reloadStatuses() async {
        var fresh: [String: OrderStatus] = refreshedStatuses
        for group in section.queryGroups {
            guard let page1 = PositiveInt(1), let size = PositiveInt(50) else { continue }
            let query = OrderQuery(relationship: .all, group: group, page: page1, pageSize: size)
            guard let result = try? await orderRepository.fetchOrders(query) else { continue }
            for item in result.items {
                fresh[item.orderId] = item.status
            }
        }
        refreshedStatuses = fresh
    }

    /// 取消抽屉。与 `HomeView` 里那份是同一形态 —— 两个入口各自持有一份状态，
    /// 但用的是同一个内容层（`CancelOrderContent`）与同一套语义。
    ///
    /// T425 起「Cancel order」真接线：调仓储 `cancelOrder`，成功才关抽屉、
    /// 并把该单记进 `cancelledIds`（详情刷新为已取消态、列表过滤掉）；
    /// 失败留抽屉 + 显示 `cancelError` 可重试，不做本地假翻转。
    /// 抽屉内容层没有错误/loading 参数，所以失败提示在外层包一层
    /// `VStack`——抽屉本体不改（一行没动）。
    ///
    /// T538：原因只用抽屉传出的所选值（`onConfirm(selected)`）；每次打开
    /// 新单抽屉先归位 `.default`（见 `.onAppear`），与修饰器「每开必默认」
    /// 同一口径。
    private func cancelSheet(for orderId: String) -> some View {
        let detail = OrderDetailSampleData.detail(for: orderId)
        return VStack(alignment: .leading, spacing: AppSpacing.lg) {
            CancelOrderContent(
                orderId: orderId,
                cargoName: detail.cargoName,
                status: detail.status,
                reason: $cancelReason,
                onConfirm: { selected in
                    cancelReason = selected
                    confirmCancel(orderId, reason: selected)
                },
                onKeep: {
                    cancelError = nil
                    cancellingOrderId = nil
                }
            )
            if let cancelError {
                Text(cancelError)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear {
            if cancelReason != .default {
                cancelReason = .default
            }
        }
    }

    /// 确认取消（T425）：真调仓储。与 `HomeView` 同一逻辑。
    ///
    /// 成功 → 记进 `cancelledIds` 关抽屉；失败 → 只设 `cancelError`，
    /// 抽屉不动，用户可改原因再点一次。
    /// 成功时同时记入口状态 + 所选原因（T538），供时间线生成连贯链。
    private func confirmCancel(_ orderId: String, reason selected: CancelOrderReason) {
        guard !isCancelling else { return }
        isCancelling = true
        cancelError = nil
        let fromStatus = detail(for: orderId).status
        let reason = selected.rawValue
        Task {
            do {
                _ = try await orderRepository.cancelOrder(id: orderId, reason: reason)
                cancelledFrom[orderId] = fromStatus
                cancelReasons[orderId] = selected
                cancelledIds.insert(orderId)
                cancellingOrderId = nil
            } catch {
                cancelError = L10n.text("order.cancel.failed")
            }
            isCancelling = false
        }
    }
}

// MARK: - Previews

/// 预览宿主：内容层 + 页面底色 + 页边距，与 `AppScreen` 里的实际排布一致。
/// 少了底色与边距，玻璃材质没有可采样的底，预览会比真机暗一整档。
private struct OrdersListPreviewStage<Content: View>: View {
    let content: Content
    var colorScheme: ColorScheme = .light

    init(colorScheme: ColorScheme = .light, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.colorScheme = colorScheme
    }

    var body: some View {
        content
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
            .preferredColorScheme(colorScheme)
    }
}

#Preview("Orders · Active") {
    OrdersListPreviewStage {
        OrdersListContent(
            section: .active,
            orders: OrdersListSampleData.orders(in: .active)
        )
    }
}

#Preview("Orders · Completed") {
    OrdersListPreviewStage {
        OrdersListContent(
            section: .completed,
            orders: OrdersListSampleData.orders(in: .completed)
        )
    }
}

#Preview("Orders · Empty") {
    OrdersListPreviewStage {
        OrdersListContent(section: .active, orders: [])
    }
}

#Preview("Orders · 深色") {
    OrdersListPreviewStage(colorScheme: .dark) {
        OrdersListContent(
            section: .active,
            orders: OrdersListSampleData.orders(in: .active)
        )
    }
}
