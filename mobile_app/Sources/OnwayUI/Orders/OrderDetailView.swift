
import SwiftUI
import OnwayData
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

private let milestoneDotDiameter: CGFloat = 7

public enum OrderDetailCopy {

    public static var routePickup: String { L10n.text("order.detail.route.pickup") }
    public static var routeDeliver: String { L10n.text("order.detail.route.deliver") }
    public static var routeDistance: String { L10n.text("order.detail.route.distance") }
    public static var routeWindow: String { L10n.text("order.detail.route.window") }

    public static var cargoWeight: String { L10n.text("order.detail.cargo.weight") }
    public static var cargoItem: String { L10n.text("order.detail.cargo.item") }

    public static var carrierCall: String { L10n.text("order.detail.carrier.call") }

    public static var priceCash: String { L10n.text("order.detail.price.cash") }
    public static var priceNote: String { L10n.text("order.detail.price.note") }

    public static var actionTimeline: String { L10n.text("order.detail.action.timeline") }
    public static var actionCancel: String { L10n.text("order.detail.action.cancel") }
    /// 「查看匹配」主按钮（T424 订单链）。值 "View matches"（en）/「查看匹配」（zh）。
    public static var actionMatches: String { L10n.text("order.detail.action.matches") }

    public static var actionEdit: String { L10n.text("order.detail.action.edit") }

    /// T920：设计 14 标题下副标「GP-2614 · Small parcel」。
    public static func subtitle(_ orderId: String, _ cargoName: String) -> String {
        L10n.text("order.detail.subtitle", [orderId, cargoName])
    }

    /// T920：设计 14 第三卡「寄件人」/「备注」行标签。
    public static var sender: String { L10n.text("order.detail.sender") }
    public static var remark: String { L10n.text("order.detail.remark") }

    /// 金额缺失时的占位。与 `OrdersListOrder.missingValue` 同一口径。
    public static let missingAmount = "--"

    /// 四个里程碑文案，索引与 `OrderDetail.milestoneIndex` 的 0-3 一一对应。
    public static var milestones: [String] {
        [
            L10n.text("order.detail.milestone.published"),
            L10n.text("order.detail.milestone.accepted"),
            L10n.text("order.detail.milestone.pickedUp"),
            L10n.text("order.detail.milestone.delivered"),
        ]
    }

    /// 状态词。六值一一对应，不写字符串拼接 —— 拼错的 key 会原样显示在界面上。
    public static func statusTitle(_ status: OrderStatus) -> String {
        switch status {
        case .pending:   return L10n.text("order.status.pending")
        case .accepted:  return L10n.text("order.status.accepted")
        case .pickedUp:  return L10n.text("order.status.pickedUp")
        case .inTransit: return L10n.text("order.status.inTransit")
        case .delivered: return L10n.text("order.status.delivered")
        case .cancelled: return L10n.text("order.status.cancelled")
        }
    }

    public static var allStrings: [String] {
        [
            routePickup, routeDeliver, routeDistance, routeWindow,
            cargoWeight, cargoItem,
            carrierCall,
            priceCash, priceNote,
            actionTimeline, actionCancel, actionMatches, actionEdit,
            sender, remark, subtitle("GP-2614", "Small parcel"),
        ] + milestones + OrderStatus.allCases.map(statusTitle)
    }
}

// MARK: - 内容层

public struct OrderDetailContent: View {

    private let detail: OrderDetail
    private let onViewTimeline: () -> Void
    private let onCancel: () -> Void
    private let onCallCarrier: (String) -> Void
    private let onViewMatches: () -> Void
    private let onEdit: () -> Void

    public init(
        detail: OrderDetail,
        onViewTimeline: @escaping () -> Void = {},
        onCancel: @escaping () -> Void = {},
        onCallCarrier: @escaping (String) -> Void = { _ in },
        onViewMatches: @escaping () -> Void = {},
        onEdit: @escaping () -> Void = {}
    ) {
        self.detail = detail
        self.onViewTimeline = onViewTimeline
        self.onCancel = onCancel
        self.onCallCarrier = onCallCarrier
        self.onViewMatches = onViewMatches
        self.onEdit = onEdit
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            statusCard
            detailCard
            senderNoteCard
            actionSection
        }
    }

    // MARK: 1. 状态卡（设计 14：圆角方块托底车辆图标 + 状态 + 下步说明 + 四节点）

    private var statusCard: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                statusBlock
            }
        }
    }

    // MARK: 2. 详情卡（路线 / 货名重量 / 承运人 / 货到付款；设计 14 第二块玻璃卡）

    private var detailCard: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                routeBlock
                sectionDivider
                cargoBlock
                if detail.carrier != nil {
                    sectionDivider
                    carrierBlock
                }
                sectionDivider
                priceBlock
            }
        }
    }

    // MARK: 2b. 寄件人 / 备注卡（设计 14 第三块玻璃卡）

    /// 寄件人为 Orders 层 mock 样例（`OrderSenderSampleData`，Domain 无 sender 字段）；备注读
    /// `detail.itemNote`（GP-2614 样例值由 `OrderDetailSampleData` 提供）。两者都无内容时整卡不出现。
    @ViewBuilder
    private var senderNoteCard: some View {
        let sender = OrderSenderSampleData.senderLine(for: detail.orderId)
        let remark = detail.itemNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if sender != nil || !remark.isEmpty {
            CardContainer(glass: .glass) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    if let sender {
                        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                            Text(OrderDetailCopy.sender)
                                .appGlassType(.t13)
                                .foregroundStyle(AppGlassColor.ink2)
                            Spacer(minLength: AppSpacing.sm)
                            Text(sender)
                                .appGlassType(.t13)
                                .foregroundStyle(AppGlassColor.ink)
                                .multilineTextAlignment(.trailing)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if sender != nil, !remark.isEmpty { sectionDivider }
                    if !remark.isEmpty {
                        AppKeyValueRow(
                            label: OrderDetailCopy.remark,
                            value: remark,
                            glass: true
                        )
                    }
                }
            }
        }
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(AppGlassColor.strip)
            .frame(height: AppStroke.hairline)
    }

    private var statusBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .center, spacing: AppSpacing.md) {
                    ZStack {
                        RoundedRectangle(cornerRadius: AppGlassRadius.iconTile, style: .continuous)
                            .fill(AppGlassColor.soft)
                        AppGlyphView(statusGlyph, size: 22, weight: .semibold)
                            .foregroundStyle(statusTint)
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text(OrderDetailCopy.statusTitle(detail.status))
                            .appGlassType(.t22)
                            .foregroundStyle(AppGlassColor.ink)

                        if let statusText = detail.statusText, !statusText.isEmpty {
                            Text(statusText)
                                .appGlassType(.t13)
                                .foregroundStyle(AppGlassColor.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Spacer(minLength: 0)
                }

                if detail.showsMilestones {
                    milestoneRow
                }
        }
    }

    private var milestoneRow: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(OrderDetailCopy.milestones.enumerated()), id: \.offset) { index, title in
                VStack(spacing: AppSpacing.xs) {
                    Circle()
                        .fill(index <= detail.milestoneIndex ? AppGlassColor.teal : AppGlassColor.soft)
                        .frame(width: milestoneDotDiameter, height: milestoneDotDiameter)

                    Text(title)
                        .font(AppFont.captionSmall)
                        .foregroundStyle(
                            index <= detail.milestoneIndex
                                ? AppGlassColor.ink
                                : AppGlassColor.ink2
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)

                if index < OrderDetailCopy.milestones.count - 1 {
                    Color.clear
                        .frame(width: AppSpacing.md, height: milestoneDotDiameter)
                        .overlay {
                            Rectangle()
                                .fill(
                                    index < detail.milestoneIndex
                                        ? AppGlassColor.teal
                                        : AppGlassColor.strip
                                )
                                .frame(height: AppStroke.hairline)
                        }
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text(
                OrderDetailCopy.milestones[min(detail.milestoneIndex, OrderDetailCopy.milestones.count - 1)]
            )
        )
    }

    /// T863：状态语义图标（同 T866 `OrderProgress` 的六态映射），走 `AppGlyphView`.
    private var statusGlyph: AppGlyph {
        switch detail.status {
        case .pending:   return .clock
        case .accepted:  return .check
        case .pickedUp:  return .parcel
        case .inTransit: return .truck
        case .delivered: return .checkCircle
        case .cancelled: return .close
        }
    }

    private var statusSymbol: String {
        switch detail.status {
        case .pending:   return AppIcon.Field.clock
        case .accepted:  return AppIcon.Field.confirm
        case .pickedUp:  return AppIcon.Field.parcel
        case .inTransit: return AppIcon.Field.truck
        case .delivered: return AppIcon.Field.checkmarkCircle
        case .cancelled: return AppIcon.Nav.close
        }
    }

    private var statusTint: Color {
        detail.status == .cancelled ? AppGlassColor.ink3 : AppGlassColor.teal
    }

    // MARK: 2. 路线

    private var routeBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                AppKeyValueRow(
                    label: OrderDetailCopy.routePickup,
                    value: detail.pickupLabel, glass: true)
                AppKeyValueRow(
                    label: OrderDetailCopy.routeDeliver,
                    value: detail.dropoffLabel, glass: true)

                if let distanceText = detail.distanceText, !distanceText.isEmpty {
                    AppKeyValueRow(
                        label: OrderDetailCopy.routeDistance,
                        value: distanceText, glass: true)
                }

                if let windowText = detail.windowText, !windowText.isEmpty {
                    AppKeyValueRow(
                        label: OrderDetailCopy.routeWindow,
                        value: windowText, glass: true)
                }
        }
    }

    // MARK: 3. 货物（货名 + 重量；服务类型/备注行按设计 14 从本卡移出，备注去第三卡）

    private var cargoBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(detail.cargoName)
                .appGlassType(.t17)
                .foregroundStyle(AppGlassColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            AppKeyValueRow(
                label: OrderDetailCopy.cargoWeight,
                value: detail.weightText,
                glass: true
            )
        }
    }

    // MARK: 4. 承运人

    /// 承运人块。**未接单时整块不出现**（不是显示「待分配」）。
    @ViewBuilder
    private var carrierBlock: some View {
        if let carrier = detail.carrier {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    AppGlyphView(.user, size: 20, weight: .medium)
                        .font(AppFont.title)
                        .foregroundStyle(AppGlassColor.ink2)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text(carrier.displayName)
                            .font(AppFont.body.weight(.medium))
                            .foregroundStyle(AppGlassColor.ink)

                        if let vehicleSummary = carrier.vehicleSummary, !vehicleSummary.isEmpty {
                            Text(vehicleSummary)
                                .font(AppFont.caption)
                                .foregroundStyle(AppGlassColor.ink2)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: AppSpacing.xs)

                    if let phone = carrier.phone, !phone.isEmpty {
                        AppPlainButton(action: { onCallCarrier(phone) }) {
                            Text(OrderDetailCopy.carrierCall)
                                .font(AppFont.subheadline)
                                .foregroundStyle(AppGlassColor.teal)
                                .frame(minHeight: AppTouchTarget.minimum)
                                .contentShape(Rectangle())
                        }
                    }
                }
        }
    }

    // MARK: 5. 价格

    private var priceBlock: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(OrderDetailCopy.priceCash)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink)
                    Text(OrderDetailCopy.priceNote)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AppSpacing.xs)

                Text(detail.totalAmount?.displayString ?? OrderDetailCopy.missingAmount)
                    .appGlassType(.t22)
                    .foregroundStyle(AppGlassColor.ink)
                    .monospacedDigit()
            }
        }

    // MARK: 6. 操作

    /// 动作区（T457 方案 B v2：主操作 + 等宽描边次按钮 + Cancel 居中单列）。
    @ViewBuilder
    private var actionSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            if detail.canViewMatches {
                AppButton(
                    OrderDetailCopy.actionMatches,
                    style: .primary,
                    symbol: AppIcon.Nav.orders,
                    height: 56
                , glass: true) {
                    onViewMatches()
                }
            } else if detail.canViewTimeline {
                AppButton(
                    OrderDetailCopy.actionTimeline,
                    style: .primary,
                    symbol: AppIcon.Field.timeline,
                    height: 56
                , glass: true) {
                    onViewTimeline()
                }
            }

            if detail.canViewMatches, detail.canEdit || detail.canViewTimeline {
                HStack(spacing: AppSpacing.sm) {
                    if detail.canEdit {
                        AppButton(
                            OrderDetailCopy.actionEdit,
                            style: .secondary,
                            symbol: AppIcon.Nav.edit,
                            height: 46,
                            strokeWidth: 1.5
                        , glass: true) {
                            onEdit()
                        }
                    }
                    if detail.canViewTimeline {
                        AppButton(
                            OrderDetailCopy.actionTimeline,
                            style: .secondary,
                            symbol: AppIcon.Field.timeline,
                            height: 46,
                            strokeWidth: 1.5
                        , glass: true) {
                            onViewTimeline()
                        }
                    }
                }
            }

            if detail.canCancel {
                AppButton(OrderDetailCopy.actionCancel, style: .destructive, glass: true) {
                    onCancel()
                }
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
    }
}

// MARK: - 外壳

/// B9 页面外壳。套 `AppScreen`（大标题 = 订单号 + 返回），视觉全在内容层。
public struct OrderDetailView: View {

    @State private var detail: OrderDetail
    /// 详情刷新失败的可见标记（T1128 / 审计 P2-3）。
    /// 用页面已有的 AppBanner 形态，不新造弹窗；成功后自动消失。
    @State private var showsRefreshFailed = false

    private let orders: (any OrderRepository)?

    private let initialDetail: OrderDetail

    private let onViewTimeline: () -> Void
    private let onCancel: () -> Void
    private let onCallCarrier: (String) -> Void
    private let onViewMatches: () -> Void
    private let onEdit: () -> Void

    public init(
        detail: OrderDetail,
        orders: (any OrderRepository)? = nil,
        onViewTimeline: @escaping () -> Void = {},
        onCancel: @escaping () -> Void = {},
        onCallCarrier: @escaping (String) -> Void = { _ in },
        onViewMatches: @escaping () -> Void = {},
        onEdit: @escaping () -> Void = {}
    ) {
        _detail = State(initialValue: detail)
        self.initialDetail = detail
        self.orders = orders
        self.onViewTimeline = onViewTimeline
        self.onCancel = onCancel
        self.onCallCarrier = onCallCarrier
        self.onViewMatches = onViewMatches
        self.onEdit = onEdit
    }

    public var body: some View {
        OrdersGlassScreen(
            title: detail.orderId,
            subtitle: OrderDetailCopy.subtitle(detail.orderId, detail.cargoName),
            showsBack: true,
            content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if showsRefreshFailed {
                    AppBanner(
                        model: AppBannerModel(
                            symbol: AppIcon.Field.warning,
                            message: L10n.text("common.loadFailed"),
                            tint: AppColor.danger
                        )
                    )
                    .accessibilityLabel(L10n.text("common.loadFailed"))
                }
                OrderDetailContent(
                    detail: detail,
                    onViewTimeline: onViewTimeline,
                    onCancel: onCancel,
                    onCallCarrier: onCallCarrier,
                    onViewMatches: onViewMatches,
                    onEdit: onEdit
                )
            }
            }
        )
        .task(id: detail.orderId) {
            await reloadStatus()
        }
        .onChange(of: initialDetail) { _, newValue in
            detail = newValue
        }
    }

    private func reloadStatus() async {
        guard let orders else { return }
        let fresh: OrderSummary
        do {
            fresh = try await orders.fetchOrderDetail(id: detail.orderId)
            showsRefreshFailed = false
        } catch {
            // T1128（审计 P2-3）：失败不再静默；保留旧详情并给可重试的提示。
            showsRefreshFailed = true
            return
        }
        guard fresh.status != detail.status else { return }
        detail = OrderDetail(
            orderId: detail.orderId,
            status: fresh.status,
            statusText: nil,
            pickupLabel: detail.pickupLabel,
            dropoffLabel: detail.dropoffLabel,
            distanceText: detail.distanceText,
            windowText: detail.windowText,
            cargoName: detail.cargoName,
            serviceType: detail.serviceType,
            weightText: detail.weightText,
            itemNote: detail.itemNote,
            carrier: detail.carrier,
            totalAmount: detail.totalAmount
        )
    }
}

// MARK: - Previews


#Preview("B9 · 运输中（有承运人）") {
    NavigationStack {
        OrderDetailContent(
            detail: OrderDetail(
                orderId: "GP-2614",
                status: .inTransit,
                statusText: "Arriving today, 16:20",
                pickupLabel: "Pavilion KL",
                dropoffLabel: "Mid Valley Megamall",
                distanceText: "12.4 km",
                windowText: "Today 14:00–18:00",
                cargoName: "Small parcel",
                serviceType: "Express",
                weightText: "2 kg",
                itemNote: "Birthday gift",
                carrier: CarrierBrief(
                    userId: "U-2",
                    displayName: "Aiman R.",
                    vehicleSummary: "Perodua Bezza · 4.9",
                    phone: "01112345678"
                ),
                totalAmount: Money(cents: 1800)
            )
        )
    }
}

#Preview("B9 · 待接单（无承运人）") {
    NavigationStack {
        OrderDetailContent(
            detail: OrderDetail(
                orderId: "GP-2603",
                status: .pending,
                statusText: "2 matches found",
                pickupLabel: "Pavilion KL",
                dropoffLabel: "Mid Valley Megamall",
                cargoName: "Small parcel",
                serviceType: "Open Bid",
                weightText: "1.2 kg"
            )
        )
    }
}
// MARK: - 单号 → 详情装配（T345）
public enum OrderDetailSampleData {

    /// 按单号装配详情。
    public static func detail(for orderId: String) -> OrderDetail {
        guard let order = OrdersListSampleData.allOrders.first(where: { $0.id == orderId }) else {
            return OrderDetail(
                orderId: orderId,
                status: .pending,
                pickupLabel: "",
                dropoffLabel: "",
                cargoName: "",
                serviceType: "",
                weightText: ""
            )
        }
        return OrderDetail(
            orderId: order.id,
            status: order.status,
            statusText: order.note.text,
            pickupLabel: order.pickup,
            dropoffLabel: order.dropoff,
            cargoName: order.cargo,
            serviceType: serviceTypeText(order.serviceType),
            weightText: order.weight,
            itemNote: order.id == "GP-2614" ? L10n.text("order.detail.sample.remark") : nil,
            totalAmount: order.amount
        )
    }

    private static func serviceTypeText(_ type: ServiceType) -> String {
        _ = type
        return ""
    }

    public static func cancelled(_ detail: OrderDetail) -> OrderDetail {
        OrderDetail(
            orderId: detail.orderId,
            status: .cancelled,
            statusText: nil,
            pickupLabel: detail.pickupLabel,
            dropoffLabel: detail.dropoffLabel,
            distanceText: detail.distanceText,
            windowText: detail.windowText,
            cargoName: detail.cargoName,
            serviceType: detail.serviceType,
            weightText: detail.weightText,
            itemNote: detail.itemNote,
            carrier: detail.carrier,
            totalAmount: detail.totalAmount
        )
    }

    /// 与样例单号对齐的仓储种子（T425）。
    public static var seededRepository: any OrderRepository {
        OrderRepositoryMock(
            orders: OrdersListSampleData.allOrders.map { order in
                OrderSummary(
                    orderId: order.id,
                    requestId: order.id,
                    status: seededStatus(for: order),
                    hasCandidates: order.hasCandidates,
                    carrierId: order.id == "GP-2614" ? "U-a1b2c3d4" : nil,
                    senderId: "U-a1b2c3d4",
                    createdAt: Date(),
                    suggestedPrice: order.amount
                )
            }
        )
    }

    private static func seededStatus(for order: OrdersListOrder) -> OrderStatus {
        #if DEBUG
        if order.id == "GP-2614", let requested = UITestProgressStatus.requested {
            return requested
        }
        #endif
        return order.status
    }
}

// MARK: - 取消抽屉的目标（T345）
/// 取消抽屉要取消哪一单。
struct CancelTarget: Identifiable, Equatable {
    let orderId: String
    var id: String { orderId }
}

// MARK: - T920：设计 14 第三卡「寄件人」样例数据（mock，不改 OnwayDomain 模型）

/// `OrderDetail` 无寄件人字段；设计 14 的「寄件人 · 电话」按 lead 裁决在 Orders 层以 **mock 样例** 展示
///（GP-2614 → 设计帧寄件人；其它订单无样例 → 不显示，避免编造）。仅演示用，不进入任何生产数据链路。
public enum OrderSenderSampleData {
    public static func senderLine(for orderId: String) -> String? {
        switch orderId {
        case "GP-2614": return L10n.text("order.detail.sample.sender")
        default: return nil
        }
    }
}
