
import SwiftUI


// MARK: - T863：订单域玻璃页外壳

/// 订单四页共用玻璃外壳：`AppGlassCanvas` 画布 + `ScrollView` + `AppGlassPageHeader`
///（大标题 / 副标 / 毛玻璃返回圆钮）+ 可选右上 trailing（订单列表搜索圆钮）。
/// `showsBack == false` 不画返回钮（Tab 根页）；被 push 的详情 / 时间线传 `true` 走原生 dismiss。
struct OrdersGlassScreen<Trailing: View, Content: View>: View {

    private let title: String
    private let subtitle: String?
    private let showsBack: Bool
    private let trailing: Trailing
    private let content: Content

    @Environment(\.dismiss) private var dismiss

    init(
        title: String,
        subtitle: String? = nil,
        showsBack: Bool = false,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.showsBack = showsBack
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        ZStack {
            AppGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: title,
                        subtitle: subtitle,
                        backLabel: L10n.text("map.picker.back"),
                                            )
                    .overlay(alignment: .bottomTrailing) { trailing }
                    content
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.xs)
                // T1117：自绘底栏占位。
                .padding(.bottom, AppSpacing.xxl * 3 + AppGlassTabBar<Int>.totalHeight)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        #if os(iOS)
        // T1011（用户指令）：不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，不自绘圆钮。
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
import OnwayData
import OnwayDomain
import OnwayUIKit

// MARK: - 分段（All / Active / Completed）

/// 订单列表的三段（T920：新增 `.all` = 全部订单，设计 13；默认仍是 `.active` 进行中）。
public enum OrdersListSection: String, CaseIterable, Hashable, Sendable {

    /// 全部：进行中 + 已完成/已取消。
    case all
    /// 进行中：`pending` / `accepted` / `pickedUp` / `inTransit`
    case active
    /// 已完成：`delivered` / `cancelled`
    case completed

    /// 段标签走 L10n，不写英文字面量。声明顺序即分段顺序：全部 / 进行中 / 已完成。
    public var titleKey: String {
        switch self {
        case .all:       return "orders.segment.all"
        case .active:    return "orders.segment.active"
        case .completed: return "orders.segment.completed"
        }
    }

    public var title: String { L10n.text(titleKey) }

    /// 某个状态属于本段吗。
    public func contains(_ status: OrderStatus) -> Bool {
        switch self {
        case .all:       return true
        case .active:    return status.listSection == .active
        case .completed: return status.listSection == .completed
        }
    }

    /// 本段对应需要查询哪几个 `OrderGroup`。
    public var queryGroups: [OrderGroup] {
        switch self {
        case .all:       return [.pending, .active, .completed]
        case .active:    return [.pending, .active]
        case .completed: return [.completed]
        }
    }
}

// MARK: - 时间说明（第四行左侧）

/// 订单卡第四行左侧那句话。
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
public enum OrdersListSampleData {

    /// 全部样例订单，未分组。
    public static let allOrders: [OrdersListOrder] = [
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
            weight: "1.5 kg",
            serviceType: .express,
            pickup: "Pavilion KL",
            dropoff: "Cheras",
            note: .cancelled(on: "24 Jun 2026"),
            amount: Money(cents: 900)
        ),
    ]

    /// 某一段的订单。分段归属由 `OrdersListSection.contains(_:)` 一个地方决定。
    ///
    /// T914：`cancelledIds` = 本次会话取消成功的订单号（`OrdersListView` 传入）。
    ///  - `.active`：剔除已取消单（它们不再属于进行中）；
    ///  - `.completed`：静态样本的 Completed 单（GP-2571/GP-2540）原样保留，再把本次取消的
    ///    订单按原静态样本字段补成 `status: .cancelled` 行追加在后（同一单不重复）。
    /// 默认 `cancelledIds` 为空 → 返回值与改前逐项相同（History 等复用方行为不变）。
    /// 本次取消的日期文案（与静态样本 `cancelled(on: "24 Jun 2026")` 同一格式；en_US_POSIX 避免受系统地区影响）。
    private static func cancelledOnText(_ now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMM yyyy"
        return formatter.string(from: now)
    }

    public static func orders(
        in section: OrdersListSection,
        cancelledIds: Set<String> = []
    ) -> [OrdersListOrder] {
        let base = allOrders.filter { section.contains($0.status) }
        guard !cancelledIds.isEmpty else { return base }
        if section == .active {
            // Active 只剔除（已取消单改在 Completed / All 出现）。
            return base.filter { !cancelledIds.contains($0.id) }
        }
        // `.all`：先把已取消单的旧状态行（如 GP-2609 accepted）拿掉，再由下面统一补 `.cancelled` 行；
        // `.completed`：base 是静态 Completed 两单（GP-2571 delivered / GP-2540 cancelled），原样保留。
        let keptBase: [OrdersListOrder]
        if section == .all {
            keptBase = base.filter { !(cancelledIds.contains($0.id) && $0.status != .cancelled) }
        } else {
            keptBase = base
        }
        // 静态样本中已含的 id 不重复追加（如 GP-2540 本来就是 cancelled 样本）。
        let existing = Set(keptBase.map(\.id))
        let cancelledRows = allOrders
            .filter { cancelledIds.contains($0.id) && !existing.contains($0.id) }
            .map { row in
                OrdersListOrder(
                    id: row.id,
                    status: .cancelled,
                    hasCandidates: row.hasCandidates,
                    cargo: row.cargo,
                    weight: row.weight,
                    serviceType: row.serviceType,
                    pickup: row.pickup,
                    dropoff: row.dropoff,
                    // 已取消行的副文案必须与状态一致：`<date> 已取消`，不沿用原状态文案（如「正在前往取件」）。
                    note: .cancelled(on: cancelledOnText()),
                    amount: row.amount
                )
            }
        return keptBase + cancelledRows
    }
}

// MARK: - 文案（唯一来源）

/// 订单列表的全部可见文案。
public enum OrdersListCopy {

    public static var title: String { L10n.text("home.tab.orders") }

    /// 右上搜索按钮的读屏标签。
    public static var search: String { L10n.text("orders.search") }

    /// 副标题：`4 orders`。
    public static func countSubtitle(_ count: Int) -> String {
        count == 1
            ? L10n.text("orders.count.one")
            : L10n.text("orders.count.other", [count])
    }

    /// 副标题：设计 13 的固定句「你寄出与承运的全部订单」（不再用计数代替）。
    public static var listSubtitle: String { L10n.text("orders.list.subtitle") }

    /// 订单卡状态胶囊文案：中文（设计 13）。终态沿用 order.status.*；待处理用 T920 新增 key。
    public static func statusChipTitle(_ status: OrderStatus) -> String {
        switch status {
        case .pending:   return L10n.text("orders.chip.pending")
        case .accepted:  return L10n.text("order.status.accepted")
        case .pickedUp:  return L10n.text("order.status.pickedUp")
        case .inTransit: return L10n.text("order.status.inTransit")
        case .delivered: return L10n.text("order.status.delivered")
        case .cancelled: return L10n.text("order.status.cancelled")
        }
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
            listSubtitle,
            OrdersListSection.all.title,
            OrdersListSection.active.title,
            OrdersListSection.completed.title,
            emptyTitle,
            emptyMessage,
        ] + OrderStatus.allCases.map(statusChipTitle)
    }
}

// MARK: - 内容层（可离屏渲染）

/// 订单列表的全部视觉内容。**不含任何导航或滚动容器。**
public struct OrdersListContent: View {

    private let section: OrdersListSection
    private let orders: [OrdersListOrder]
    private let onSelectSection: (OrdersListSection) -> Void
    private let onSelectOrder: (String) -> Void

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
        .frame(maxWidth: .infinity)
        .padding(.top, AppSpacing.xl)
    }

    // MARK: 订单卡（设计 13：中文描边胶囊 + 单号 → 货名·重量 + 金额 → 路线）

    private func orderCard(_ order: OrdersListOrder) -> some View {
        AppPlainButton(action: { onSelectOrder(order.id) }) {
            CardContainer(glass: .glass) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    // 1. 中文状态胶囊（teal 描边） + 单号（等宽、右）
                    HStack(alignment: .center, spacing: AppSpacing.sm) {
                        OrdersStatusChip(status: order.status)
                        Spacer(minLength: AppSpacing.sm)
                        Text(order.id)
                            .font(AppFont.caption)
                            .foregroundStyle(AppGlassColor.ink3)
                            .monospacedDigit()
                    }

                    // 2. 货物 · 重量（左，粗） —— 金额（右，粗；设计 13：金额在卡片右上）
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

                    // 3. 路线（小字、灰；设计 13 无服务类型/时间副行）
                    Text("\(order.pickup) → \(order.dropoff)")
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
    }
}

// MARK: - 外壳（页面骨架 + 分段状态）

/// 订单列表页（Tab 3 · Orders）。
struct OrdersListGlassScreen: View {

    private let onSearch: () -> Void
    private let onSelectOrder: (String) -> Void

    private let orderRepository: any OrderRepository

    private let routes: any RouteRepository
    /// T1117：自绘玻璃底栏（挂在 NavigationStack 根内容上）。
    private let customTabBar: AnyView

    @Environment(\.locationProvider) private var locationProvider

    @State private var section: OrdersListSection = .active

    init(
        onSearch: @escaping () -> Void = {},
        onSelectOrder: @escaping (String) -> Void = { _ in },
        orders: any OrderRepository = OrderDetailSampleData.seededRepository,
        routes: any RouteRepository = RouteRepositoryMock.seeded(),
        customTabBar: AnyView = AnyView(EmptyView())
    ) {
        self.onSearch = onSearch
        self.onSelectOrder = onSelectOrder
        self.orderRepository = orders
        self.routes = routes
        self.customTabBar = customTabBar
    }

    private var orders: [OrdersListOrder] {
        // T914：已取消单从 Active 剔除并并入 Completed（`.cancelled`）；静态 Completed 两单保留。
        OrdersListSampleData.orders(in: section, cancelledIds: cancelledIds)
            .map { row in
                // 取消单状态固定 `.cancelled`（不被旧 refreshedStatuses 覆写回 accepted 等）。
                if cancelledIds.contains(row.id) { return row }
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
    }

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
                cancelReason: reason,
                pickup: order.pickup,
                dropoff: order.dropoff
            )
        }
        return TimelineDemoHistory.events(
            for: status,
            orderId: orderId,
            pickup: order.pickup,
            dropoff: order.dropoff
        )
    }

    private func estimatedArrivalText(for orderId: String) -> String? {
        guard let order = OrdersListSampleData.allOrders.first(where: { $0.id == orderId }),
              case .arrivingToday(let at) = order.note else { return nil }
        return at
    }

    private var searchAction: AppScreen<OrdersListContent, EmptyView>.BarAction {
        AppScreen<OrdersListContent, EmptyView>.BarAction(
            symbol: AppIcon.Nav.search,
            accessibilityLabel: OrdersListCopy.search,
            action: onSearch
        )
    }

    /// 本 Tab 内的路由（T345）。
    enum OrdersListRoute: Hashable {
        /// `/orders/<单号>` —— B9 订单详情
        case orderDetail(String)
        /// `/orders/<单号>/timeline` —— B11 状态时间线
        case orderTimeline(String)
        /// `/orders/<单号>/matches` —— 从订单详情进的匹配列表（T424 订单链）
        case orderMatches(String)
        /// `/orders/<单号>/matches/<carrierId>` —— 候选只读详情（T424）。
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
        case savedRoutes
        /// 历史（T480 页）：编辑链 B1「历史」行的落点（T593）。
        case history
    }

    @State private var path: [OrdersListRoute] = []
    @State private var cancellingOrderId: CancelTarget?
    @State private var cancelReason: CancelOrderReason = .planChanged

    @State private var cancelledIds: Set<String> = []

    @State private var cancelledFrom: [String: OrderStatus] = [:]
    @State private var cancelReasons: [String: CancelOrderReason] = [:]

    @State private var refreshedStatuses: [String: OrderStatus] = [:]

    @State private var isCancelling = false

    @State private var cancelError: String?

    @State private var editPlaceDraft: SendPlaceDraft = SendPlaceDraft()
    @State private var editTimeDraft: SendTimeDraft = SendTimeDraft()
    @State private var editParcelDraft: SendParcelDraft = SendParcelDraft()

    // MARK: - 匹配数据（T595，与 HomeView 同口径）
    @State private var matchResult: MatchResult = MatchesSample.filled

    @State private var isLoadingMatches = false

    @State private var hasLoadedMatches = false

    @State private var showMatchRefreshFailed = false

    @ViewBuilder
    private func destination(for route: OrdersListRoute) -> some View {
        switch route {
        case .orderDetail(let id):
            OrderDetailView(
                detail: detail(for: id),
                orders: orderRepository,
                onViewTimeline: { path.append(.orderTimeline(id)) },
                onCancel: { cancellingOrderId = CancelTarget(orderId: id) },
                onCallCarrier: { phone in
                    #if os(iOS)
                    if let url = URL(string: "tel://\(phone)") {
                        UIApplication.shared.open(url)
                    }
                    #endif
                },
                onViewMatches: { path.append(.orderMatches(id)) },
                onEdit: {
                    seedEditDrafts(for: id)
                    path.append(.editParcel(orderId: id))
                }
            )
        case .orderMatches(let orderId):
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
            TimelineView(
                orderId: id,
                cargoSummary: OrdersListSampleData.allOrders.first(where: { $0.id == id })?.cargo,
                events: timelineEvents(for: id),
                estimatedArrival: estimatedArrivalText(for: id)
            )
        case .editParcel(let orderId):
            SendParcelView(
                initial: SendParcelDraft(
                    cargoName: OrderDetailSampleData.detail(for: orderId).cargoName
                ),
            ) { draft in
                editParcelDraft = draft
                path.append(.editPlace(orderId: orderId))
            }
            .id(orderId)
        case .editPlace(let orderId):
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
        case .savedRoutes:
            SavedRoutesLoader(repository: routes)
        case .history:
            HistoryView(orders: OrdersListSampleData.orders(in: .completed))
        }
    }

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

    private func detail(for orderId: String) -> OrderDetail {
        let base = OrderDetailSampleData.detail(for: orderId)
        return cancelledIds.contains(orderId)
            ? OrderDetailSampleData.cancelled(base)
            : base
    }

    private func seedEditDrafts(for orderId: String) {
        let detail = OrderDetailSampleData.detail(for: orderId)
        editPlaceDraft = SendPlaceDraft(pickup: detail.pickupLabel, dropoff: detail.dropoffLabel)
        editParcelDraft = SendParcelDraft(cargoName: detail.cargoName)
        editTimeDraft = SendTimeDraft()
    }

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
        ZStack {
            AppGlassCanvas()
        NavigationStack(path: $path) {
            OrdersGlassScreen(
                title: OrdersListCopy.title,
                subtitle: OrdersListCopy.listSubtitle,
                trailing: {
                    // T863：右上搜索仍保留原回调 onSearch，换玻璃圆钮。
                    AppIconButton(
                        glyph: .search,
                        accessibilityLabel: OrdersListCopy.search,
                        glass: true,
                        action: onSearch
                    )
                },
                content: {
                OrdersListContent(
                    section: section,
                    orders: orders,
                    onSelectSection: { section = $0 },
                    onSelectOrder: { id in path.append(.orderDetail(id)) }
                )
                }
            )
            // T1072：把「本 Tab 是否在根页」传给根页，并在同一处声明底栏显隐
            //（modifier 必须在 environment 注入之内才读得到值）。
            // T1117：底栏在栈根内容上（推入页盖住它）。
            .safeAreaInset(edge: .bottom, spacing: 0) { customTabBar }
            .navigationDestination(for: OrdersListRoute.self) { route in
                // T1072/T1109：推入页统一隐藏底栏（同 Home 的口径；P1 修复后是真隐藏）。
                destination(for: route)
                    .modifier(HidesTabBarOnPush())
            }
            .sheet(item: $cancellingOrderId) { target in
                cancelSheet(for: target.orderId)
            }
            .presentationCornerRadius(AppRadius.sheet)
            .task(id: section) {
                await reloadStatuses()
            }
            .task(id: matchTaskKey) {
                guard isOnMatchesPage, let orderId = pendingMatchOrderId else { return }
                await loadMatches(requestId: orderId, showSkeleton: !hasLoadedMatches)
            }
            .appToast(
                isPresented: $showMatchRefreshFailed,
                message: L10n.text("common.loadFailed"),
                tone: .info
            )
        }
        }
    }

    private var isOnMatchesPage: Bool {
        if case .orderMatches = path.last { return true }
        return false
    }

    private var pendingMatchOrderId: String? {
        if case .orderMatches(let orderId) = path.last { return orderId }
        return nil
    }

    private var matchTaskKey: String {
        guard let last = path.last else { return "root" }
        switch last {
        case .orderMatches(let id): return "orderMatches-\(id)-\(path.count)"
        default: return "idle-\(path.count)"
        }
    }

    /// 查一次匹配（T595，抄 HomeView.loadMatches 同口径）。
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

    private func candidate(withCarrierId id: String) -> MatchCandidate? {
        guard case .candidates(let pool) = matchResult else { return nil }
        return pool.first { $0.carrierId == id }
    }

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

    private func cancelSheet(for orderId: String) -> some View {
        let detail = OrderDetailSampleData.detail(for: orderId)
        // T863：取消确认走原生 sheet chrome —— 系统 drag indicator + NavigationStack
        // inline toolbar 标题（与 AppSheet(glass:) 同构：不手绘抓手/圆角/标题栏）；
        // 内容铺玻璃画布 + pageHorizontal/lg 内距（旧原始 .sheet(item:) 直放 VStack 无内距）。
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(CancelOrderCopy.title)
                    .appGlassType(.t22)
                    .foregroundStyle(AppGlassColor.ink)
                    .accessibilityAddTraits(.isHeader)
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
                        .foregroundStyle(AppGlassColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.xl)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { AppGlassCanvas() }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(AppRadius.sheet)
        .presentationDragIndicator(.visible)
        .onAppear {
            if cancelReason != .default {
                cancelReason = .default
            }
        }
    }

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

// MARK: - 外壳薄包装（T863）

/// 订单列表页公开外壳：常量委托给内部玻璃壳 `OrdersListGlassScreen`
///（后者持有分段状态 / 路由栈 / 仓储，body 以 `AppGlassCanvas` 为底包裹原 `NavigationStack`）。
public struct OrdersListView: View {

    private let onSearch: () -> Void
    private let onSelectOrder: (String) -> Void
    private let orderRepository: any OrderRepository
    private let routes: any RouteRepository
    /// T1117：自绘玻璃底栏（MainTabView 注入）。
    private let customTabBar: AnyView

    public init(
        onSearch: @escaping () -> Void = {},
        onSelectOrder: @escaping (String) -> Void = { _ in },
        orders: any OrderRepository = OrderDetailSampleData.seededRepository,
        routes: any RouteRepository = RouteRepositoryMock.seeded(),
        customTabBar: AnyView = AnyView(EmptyView())
    ) {
        self.onSearch = onSearch
        self.onSelectOrder = onSelectOrder
        self.orderRepository = orders
        self.routes = routes
        self.customTabBar = customTabBar
    }

    public var body: some View {
        OrdersListGlassScreen(
            onSearch: onSearch,
            onSelectOrder: onSelectOrder,
            orders: orderRepository,
            routes: routes,
            customTabBar: customTabBar
        )
    }
}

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
            .background(AppGlassColor.canvas)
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

// MARK: - T920：订单状态胶囊（设计 13，中文 + teal 描边 / 终态中性）

/// 订单列表状态胶囊：进行中（pending/accepted/pickedUp/inTransit）= teal 字 + teal 描边 + soft 底；
/// 终态（delivered/cancelled）= ink2 字 + strip 灰底。纯视觉，文案来自 `OrdersListCopy.statusChipTitle`。
private struct OrdersStatusChip: View {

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
