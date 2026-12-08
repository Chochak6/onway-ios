// OnwayUIKit —— 业务组件：订单摘要卡
//
// 规格来源：docs/design/COMPONENTS.md §3.4（OrderCard）
// 实拍依据：docs/product/assets/figures/p122.png（寄件方视角，Fig 4.13b）
//           docs/product/assets/figures/p133.png（承运方视角，Fig 4.15b）
//
// 同一张卡在两处实拍里的差别只有两处，都在本组件内用 `role` 一个参数解决：
// - 金额：寄件方 `RM 194.90`，承运方 `+ RM 168.00`
// - 地址行：寄件方看 D（Drop-off，货要送到哪），承运方看 P（Pickup，货要在哪取）
//
// ⚠️ 截图里的三处违约，一律不照抄（COMPONENTS.md §4 / SCREENS.md §4.1）：
// 1. `Completed` → 状态由 StatusChip 的 `OrderStatus` 枚举决定，`completed` 构造不出来。
//    本组件不认识任何状态字符串，只把枚举透传给 StatusChip。
// 2. `In Service` → 同样不出现。6 值里没有它，按 `IN_TRANSIT` 处理。
// 3. p133 的 `Active` 是订单 Tab 的**分组名**，不是状态（§4.1）。它是 `OrderGroup`，
//    只出现在 Tab 标签上，**不进本组件、更不进 StatusChip**。
// 4. 顶部 `Sender` / `Carrier` 分段不是角色切换（一人一号两工作流），
//    它对应 O1 的关系筛选 `OrderRelationship`。本组件的 `role` 只是「这一行数据用哪个视角展示」，
//    不提供任何切换 UI。
//
// 五态（规格 §3.4.4）：
// - default  完整展示，整卡可点
// - loading  N/A —— 列表加载用 AppList 骨架屏，单卡没有独立 loading
// - disabled N/A —— 订单卡恒可点（只读详情）
// - error    数据缺失时该卡显示占位 `--`，**不整卡报错**（见 OrderCardModel 的可选字段）
// - empty    N/A —— 空列表由 EmptyStateView 承担

import SwiftUI
import OnwayDomain

// MARK: - 视角

/// 这一行数据用哪个视角展示。
///
/// 与「角色切换」无关：订单归属由服务端决定，客户端不切身份（W1 §3）。
/// 命名沿用规格 §3.4.2 的 `OrderRole`。
public enum OrderRole: Sendable, Equatable, CaseIterable {
    /// 寄件方：看送达地址，金额是支出（无前缀）
    case sender
    /// 承运方：看取件地址，金额是收入（`+` 前缀）
    case carrier
}

// MARK: - 输入模型

/// 订单卡的展示模型。
///
/// **为什么不叫 `OrderSummary`**：`OnwayDomain` 已有同名的实体类型（orderId / status /
/// suggestedPrice …），本模块 import 了 Domain，同名会造成模块内二义。
/// 本类型是**视图投影**——它带 cargoType / serviceType / 地址文案这些 Domain 实体里没有的
/// 展示字段，两者职责不同，故不同名。
///
/// 金额与地址字段是**可选**的：规格 §3.4.4 的 error 态要求「数据缺失时显示占位 `--`，
/// 不整卡报错」。用 Optional 表达「字段缺失」，而不是用空字符串或 0 表达——后者无法区分
/// 「确实是 0」与「没拿到」。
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
    ///
    /// 寄件方关心货**送到哪**（D），承运方关心货**在哪取**（P）。
    /// 这与 p122 / p133 实拍一致：左侧圆标在寄件方是 D、在承运方是 P。
    public var addressKind: AddressKind {
        switch self {
        case .sender:  return .dropoff
        case .carrier: return .pickup
        }
    }
}

extension OrderCardModel {

    /// 金额文案。
    ///
    /// - 寄件方：`RM 194.90`
    /// - 承运方：`+ RM 168.00`（p133 实拍带 `+`，表示这是收入）
    /// - 缺失：`--`（§3.4.4 error 态占位，不显示 `RM 0.00` 那种假值）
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
    ///
    /// 为什么不用 `AddressInputRow` 的 placeholder 引导语（`Enter unloading address`）：
    /// 那是 **B2/C1 可编辑表单**的 empty 态写法；订单卡里地址是只读的，
    /// 写「Enter ...」会给出一个点不动的假入口（W7 §2.2 无入口不画）。
    /// 规格对本组件的要求就是占位 `--`，与金额口径一致。
    public var addressTitleText: String {
        isAddressMissing ? Self.placeholder : (addressTitle ?? "")
    }

    /// 地址副文案。缺失时给空串——副文案本来就可以没有，
    /// 两行都填东西会让读屏重复念一遍。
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

    /// - Parameters:
    ///   - model: 展示模型
    ///   - role: 视角（影响金额前缀与地址端点）
    ///   - onTap: 整卡点击，进详情
    public init(
        model: OrderCardModel,
        role: OrderRole = .sender,
        onTap: @escaping () -> Void
    ) {
        self.model = model
        self.role = role
        self.onTap = onTap
    }

    /// AX3 及以上的降级开关（§1.5 / §3.4.7）。
    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }

    public var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                titleRow
                subtitle
                addressRow
                amountRow
            }
        }
        // 整卡可点的两条底线：无障碍可点 + 视觉可点（否则只有右上一个 chevron 是死的线索）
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
            // AX3：三段挤压改两行——第一行标题，第二行状态胶囊 + chevron（§3.4.7 第 1 条）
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

    /// `Small Cargo · Express`。
    ///
    /// 服务类型**复用 `ServiceTypeBadge`**，不在本组件重画一遍——同一视觉元素两处各画一次
    /// 是 §5.3 打回项 10。代价是它与货物类型字号不同（badge 是 `.caption1`，标题是 `.subheadline`），
    /// 这是规格内部的口径：§3.2 把「服务类型长什么样」的归属明确给了 ServiceTypeBadge。
    /// §3.2.7 要求 AX3 下两者上下两行，所以 AX3 分支里拆成两行而不是继续连写。
    @ViewBuilder
    private var titleText: some View {
        if isAccessibilitySize {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(model.cargoType)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                ServiceTypeBadge(model.serviceType)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                // 标题允许截断（§1.2 明确把「卡片副标题」列为可截断的少数项之一）
                Text(model.cargoType)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(1)
                Text("·")
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
                ServiceTypeBadge(model.serviceType)
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(AppFont.caption)
            .foregroundStyle(AppColor.textSecondary)
            // 纯装饰：整卡已经是 button，读屏再念一次箭头是噪音
            .accessibilityHidden(true)
    }

    // MARK: 副标

    private var subtitle: some View {
        Text(model.subtitle)
            .font(AppFont.caption)
            .foregroundStyle(AppColor.textSecondary)
            // 副标允许截断（§1.2 允许的少数项之一），但 AX3 下要给两行空间
            .lineLimit(isAccessibilitySize ? 3 : 1)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 地址行

    /// 只读地址行：`onTap` 传 nil，不显示 chevron、不响应点击——点击整卡才是进详情（§3.6）。
    private var addressRow: some View {
        AddressInputRow(
            kind: role.addressKind,
            title: model.addressTitleText,
            subtitle: model.addressDetailText,
            state: model.addressRowState
        )
    }

    // MARK: 金额

    /// 金额始终在地址行下方独立一行、右对齐（§3.4.3）。
    /// AX3 下本来就是这个位置，不需要额外分支——这一点与 CandidateCard 不同。
    private var amountRow: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(model.amountText(for: role))
                .font(AppFont.headline.monospacedDigit())
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 无障碍

    /// 合并朗读：货物 + 服务 + 状态 + 时间 + 地址 + 金额，一次听完。
    /// 状态与金额都带文字，不靠颜色表意（DESIGN-SYSTEM §6.4）。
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
//
// 状态与类型的**可读名**只在这里出现一次。
// 为什么不能直接用 `status.rawValue`：那是 `DELIVERED` / `SAME_DAY`，
// 读屏念出来是缩写词而非人话；而 StatusChip 的显示文案在它自己的私有函数里，
// 本组件拿不到。这里只做读屏口径，不影响任何视觉。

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

    /// error 态：金额与地址都缺失，卡片显示占位，不整卡报错。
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
            .background(AppColor.background)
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
