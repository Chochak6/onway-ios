
import SwiftUI
import OnwayDomain

// MARK: - 视角

/// 这一行数据用哪个视角展示。
public enum OrderRole: Sendable, Equatable, CaseIterable {
    /// 寄件方：看送达地址，金额是支出（无前缀）
    case sender
    /// 承运方：看取件地址，金额是收入（`+` 前缀）
    case carrier
}

// MARK: - 输入模型

/// 订单卡的展示模型。
public struct OrderCardModel: Equatable, Sendable {

    public let orderId: String
    /// 货物类型，如 `Small Cargo`
    public let cargoType: String
    /// 服务类型。**用枚举而不是字符串**，5 值外的写法构造不出来（W17 Q-02）。
    public let serviceType: ServiceType
    /// 状态。**用 6 值枚举而不是字符串**（W4 裁定）。
    public let status: OrderStatus
    /// 有候选但仍是 PENDING。是派生标志，不是状态（W4）。
    public let hasCandidates: Bool
    /// 时间副标，如 `Delivered on Jun 27, 2026 16:22`
    public let subtitle: String
    /// 地址主文案，如 `SS2, Petaling Jaya`
    public let addressTitle: String?
    /// 地址副文案，如 `Selangor`
    public let addressDetail: String?
    /// 金额。寄件方是支出，承运方是收入。
    public let amountRM: Money?

    public init(
        orderId: String,
        cargoType: String,
        serviceType: ServiceType,
        status: OrderStatus,
        hasCandidates: Bool = false,
        subtitle: String,
        addressTitle: String? = nil,
        addressDetail: String? = nil,
        amountRM: Money? = nil
    ) {
        self.orderId = orderId
        self.cargoType = cargoType
        self.serviceType = serviceType
        self.status = status
        self.hasCandidates = hasCandidates
        self.subtitle = subtitle
        self.addressTitle = addressTitle
        self.addressDetail = addressDetail
        self.amountRM = amountRM
    }
}

// MARK: - 展示映射（纯函数，可单测）

extension OrderRole {

    /// 该视角看哪个地址端点。
    public var addressKind: AddressKind {
        switch self {
        case .sender:  return .dropoff
        case .carrier: return .pickup
        }
    }
}

extension OrderCardModel {

    /// 金额文案。
    public func amountText(for role: OrderRole) -> String {
        guard let amountRM else { return Self.placeholder }
        switch role {
        case .sender:  return amountRM.displayString
        case .carrier: return "+ \(amountRM.displayString)"
        }
    }

    /// 地址是否缺失。缺失时整行切换成 placeholder 引导文案。
    public var isAddressMissing: Bool {
        guard let addressTitle, !addressTitle.isEmpty else { return true }
        return false
    }

    /// 地址主文案。缺失时按 §3.4.4 显示占位 `--`。
    public var addressTitleText: String {
        isAddressMissing ? Self.placeholder : (addressTitle ?? "")
    }

    /// 地址副文案。缺失时给空串——副文案本来就可以没有，
    public var addressDetailText: String {
        guard !isAddressMissing, let addressDetail, !addressDetail.isEmpty else { return "" }
        return addressDetail
    }

    /// 地址行状态：有主文案算已填，否则算未填占位样式。
    public var addressRowState: AddressRowState {
        isAddressMissing ? .placeholder : .filled
    }

    /// 数据缺失的占位符（金额与地址共用）。**只在真缺失时用**，不用它表示空状态。
    public static let placeholder = "--"
}

// MARK: - 组件

public struct OrderCard: View {

    private let model: OrderCardModel
    private let role: OrderRole
    private let onTap: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        model: OrderCardModel,
        role: OrderRole = .sender,
        onTap: @escaping () -> Void
    ) {
        self.model = model
        self.role = role
        self.onTap = onTap
    }

    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }

    public var body: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                titleRow
                subtitle
                addressRow
                amountRow
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Open order details", onTap)
        .accessibilityLabel(accessibilityCardLabel)
    }

    // MARK: 标题行

    @ViewBuilder
    private var titleRow: some View {
        if isAccessibilitySize {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                titleText
                HStack(spacing: AppSpacing.sm) {
                    StatusChip(status: model.status, hasCandidates: model.hasCandidates)
                    chevron
                }
            }
        } else {
            HStack(spacing: AppSpacing.sm) {
                titleText
                Spacer(minLength: AppSpacing.xs)
                StatusChip(status: model.status, hasCandidates: model.hasCandidates)
                chevron
            }
        }
    }

    @ViewBuilder
    private var titleText: some View {
        if isAccessibilitySize {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(model.cargoType)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppGlassColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                ServiceTypeBadge(model.serviceType)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text(model.cargoType)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppGlassColor.ink)
                    .lineLimit(1)
                Text("·")
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppGlassColor.ink2)
                    .accessibilityHidden(true)
                ServiceTypeBadge(model.serviceType)
            }
        }
    }

    private var chevron: some View {
        AppGlyphView(.chevronRight, size: 12, weight: .regular)
            .font(AppFont.caption)
            .foregroundStyle(AppGlassColor.ink2)
            .accessibilityHidden(true)
    }

    // MARK: 副标

    private var subtitle: some View {
        Text(model.subtitle)
            .font(AppFont.caption)
            .foregroundStyle(AppGlassColor.ink2)
            .lineLimit(isAccessibilitySize ? 3 : 1)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 地址行

    private var addressRow: some View {
        AddressInputRow(
            kind: role.addressKind,
            title: model.addressTitleText,
            subtitle: model.addressDetailText,
            state: model.addressRowState
        )
    }

    // MARK: 金额

    private var amountRow: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(model.amountText(for: role))
                .font(AppFont.headline.monospacedDigit())
                .foregroundStyle(AppGlassColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 无障碍

    private var accessibilityCardLabel: String {
        var parts: [String] = [
            model.cargoType,
            model.serviceType.accessibilityName,
            model.status.accessibilityName,
            model.subtitle
        ]
        if !model.isAddressMissing {
            parts.append(
                role == .sender
                    ? "Drop-off \(model.addressTitleText)"
                    : "Pickup \(model.addressTitleText)"
            )
        }
        if model.amountRM != nil {
            parts.append(model.amountText(for: role))
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - 读屏用的状态与类型名

extension OrderStatus {

    /// 读屏念法。与 StatusChip 的视觉文案保持一致（W4 六值）。
    public var accessibilityName: String {
        switch self {
        case .pending:   return "Pending"
        case .accepted:  return "Accepted"
        case .pickedUp:  return "Picked up"
        case .inTransit: return "In transit"
        case .delivered: return "Delivered"
        case .cancelled: return "Cancelled"
        }
    }
}

extension ServiceType {

    /// 读屏念法。与 ServiceTypeBadge 的视觉文案保持一致（W17 Q-02 五值）。
    public var accessibilityName: String {
        switch self {
        case .express:   return "Express"
        case .sameDay:   return "Same Day"
        case .scheduled: return "Scheduled"
        case .openBid:   return "Open Bid"
        case .priority:  return "Priority"
        }
    }
}

// MARK: - Previews（规格 §3.4.8 基线清单，每态一个）

private enum OrderCardPreviewData {

    static let delivered = OrderCardModel(
        orderId: "o-1",
        cargoType: "Small Cargo",
        serviceType: .express,
        status: .delivered,
        subtitle: "Delivered on Jun 27, 2026 16:22",
        addressTitle: "Pavilion KL, Bukit Bintang",
        addressDetail: "Kuala Lumpur",
        amountRM: Money(cents: 19_490)
    )

    static let pending = OrderCardModel(
        orderId: "o-2",
        cargoType: "Mini Van",
        serviceType: .sameDay,
        status: .pending,
        hasCandidates: true,
        subtitle: "Waiting for carrier confirmation",
        addressTitle: "Taman Mount Austin",
        addressDetail: "Johor Bahru",
        amountRM: Money(cents: 8_640)
    )

    static let inTransit = OrderCardModel(
        orderId: "o-3",
        cargoType: "Medium Cargo",
        serviceType: .scheduled,
        status: .inTransit,
        subtitle: "Driver en route · ETA 24 min",
        addressTitle: "Setia Alam, Shah Alam",
        addressDetail: "Selangor",
        amountRM: Money(cents: 13_860)
    )

    static let cancelled = OrderCardModel(
        orderId: "o-4",
        cargoType: "Cold Van 4.2m",
        serviceType: .express,
        status: .cancelled,
        subtitle: "Cancelled on Jun 07, 2026 19:50",
        addressTitle: "SS2, Petaling Jaya",
        addressDetail: "Selangor",
        amountRM: Money(cents: 22_218)
    )

    static let missingData = OrderCardModel(
        orderId: "o-5",
        cargoType: "Small Cargo",
        serviceType: .openBid,
        status: .accepted,
        subtitle: "Order accepted",
        addressTitle: nil,
        addressDetail: nil,
        amountRM: nil
    )
}

private struct OrderCardPreviewStage<Content: View>: View {
    let content: Content
    var colorScheme: ColorScheme = .light
    var typeSize: DynamicTypeSize = .large

    init(
        colorScheme: ColorScheme = .light,
        typeSize: DynamicTypeSize = .large,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
        self.colorScheme = colorScheme
        self.typeSize = typeSize
    }

    var body: some View {
        content
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppGlassColor.canvas)
            .preferredColorScheme(colorScheme)
            .environment(\.dynamicTypeSize, typeSize)
    }
}

#Preview("Sender · Delivered") {
    OrderCardPreviewStage {
        OrderCard(model: OrderCardPreviewData.delivered, role: .sender) {}
    }
}

#Preview("Sender · Pending（含 hasCandidates）") {
    OrderCardPreviewStage {
        OrderCard(model: OrderCardPreviewData.pending, role: .sender) {}
    }
}

#Preview("Carrier · Delivered（+ RM 前缀）") {
    OrderCardPreviewStage {
        OrderCard(model: OrderCardPreviewData.delivered, role: .carrier) {}
    }
}

#Preview("Sender · In transit") {
    OrderCardPreviewStage {
        OrderCard(model: OrderCardPreviewData.inTransit, role: .sender) {}
    }
}

#Preview("Sender · Cancelled") {
    OrderCardPreviewStage {
        OrderCard(model: OrderCardPreviewData.cancelled, role: .sender) {}
    }
}

#Preview("Error（数据缺失显示 --）") {
    OrderCardPreviewStage {
        OrderCard(model: OrderCardPreviewData.missingData, role: .sender) {}
    }
}

#Preview("Dark") {
    OrderCardPreviewStage(colorScheme: .dark) {
        VStack(spacing: AppSpacing.sm) {
            OrderCard(model: OrderCardPreviewData.delivered, role: .sender) {}
            OrderCard(model: OrderCardPreviewData.inTransit, role: .sender) {}
            OrderCard(model: OrderCardPreviewData.delivered, role: .carrier) {}
        }
    }
}

#Preview("AX3（标题两行 / 金额独立成行）") {
    OrderCardPreviewStage(typeSize: .accessibility3) {
        VStack(spacing: AppSpacing.sm) {
            OrderCard(model: OrderCardPreviewData.delivered, role: .sender) {}
            OrderCard(model: OrderCardPreviewData.pending, role: .carrier) {}
        }
    }
}
