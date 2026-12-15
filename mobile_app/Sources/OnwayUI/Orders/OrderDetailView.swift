// OnwayUI —— B9 订单详情（M-05-03 / 06 / 07 / 08，`/orders/:orderId`）
//
// 规格来源：
// - DesignPreview/DesignPreview/Screens/B9OrderDetailScreen.swift（98 行）
// - docs/product/MODULES/M-05-管理我的寄件.md
//
// ─────────────────────────────────────────────────────────────────
// 这一页最容易被写错的地方：动作条件散落在页面里
// ─────────────────────────────────────────────────────────────────
//
// 「能不能取消」「能不能看时间线」「进度条走到第几个」**不在这里判断**。
// 它们都在 `OrderDetail` 上：`canCancel` / `canViewTimeline` / `milestoneIndex`。
//
// 为什么强调：如果详情页、列表页、通知入口各自写
// `if status == .pending || status == .accepted`，将来改状态机
// （比如「已取件也能取消」）必然漏改一处 —— 而漏掉的那一处**不会报错**，
// 它只会让用户看到一个本该消失的按钮。判定集中在一处，改一处、测一处。
//
// 所以本文件里**不允许**出现 `status == .pending`、`status == .accepted`
// 这类判断（取消态是否画进度条除外 —— 那不是「能不能做某事」，是画什么）。
//
// ─────────────────────────────────────────────────────────────────
// 空值处理（卡面硬要求）
// ─────────────────────────────────────────────────────────────────
//
//   · `carrier == nil` → 承运人**整块隐藏**，不显示「待分配」占位。
//     占位会让用户以为「正在分配，等一下就好」，而实际是「还没人接」。
//   · `distanceText == nil` → 隐藏该行，不显示 `0 km`（0 是一个假数字）
//   · `itemNote == nil` → 隐藏该行，不显示空串
//   · `statusText == nil` → 不显示副文案那一行（不拿状态名再复述一遍）
//   · `totalAmount == nil` → 显示 `--`（与订单列表同一口径，绝不显示 `RM 0.00`）

import SwiftUI
import OnwayData
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// B9 全部可见文案。集中在一位，便于测试对着清单断言。
///
/// 状态词（Pending / Accepted / …）走 `order.status.*`，
/// 里程碑（Published / Accepted / Picked up / Delivered）走
/// `order.detail.milestone.*` —— 两组词有重叠但**不是同一个概念**：
/// 前者是「这一单现在什么状态」，后者是「进度条的四个刻度」。
/// 合并成一组会让将来改状态词时把进度条也改掉。
/// 进度圆点直径。设计稿（B9）指定 7pt。
///
/// 组件库没有这个尺寸的 token（`AppSpacing` 最小是 4pt，`AppTile` 是另一套），
/// 但页面层**不该出现裸数字**（G-15 的精神）。写成具名常量：
/// 值是设计稿定的，出处写在这里，而不是散在 `frame(width: 7, height: 7)` 里。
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

    /// 「编辑」按钮（T425）。值 "Edit"（en）/「编辑」（zh）。仅 `canEdit`
    /// （PENDING）时渲染，ACCEPTED 后元素不存在（非置灰）。
    public static var actionEdit: String { L10n.text("order.detail.action.edit") }

    /// 金额缺失时的占位。与 `OrdersListOrder.missingValue` 同一口径。
    public static let missingAmount = "--"

    /// 四个里程碑文案，索引与 `OrderDetail.milestoneIndex` 的 0-3 一一对应。
    ///
    /// 用数组而不是在视图里逐个取：顺序就是语义，写成一个常量后
    /// 「第 2 个点是 Picked up」这件事只有一处定义。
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
        ] + milestones + OrderStatus.allCases.map(statusTitle)
    }
}

// MARK: - 内容层

/// B9 的全部视觉内容。**无状态**：只接收 `OrderDetail` 与回调，
/// 因此可以离屏渲染拍基线（`AppScreen` 的 body 是 ScrollView，拍不到）。
public struct OrderDetailContent: View {

    private let detail: OrderDetail
    private let onViewTimeline: () -> Void
    private let onCancel: () -> Void
    private let onCallCarrier: (String) -> Void
    private let onViewMatches: () -> Void
    private let onEdit: () -> Void

    /// - Parameters:
    ///   - detail: 已经算好动作判定的订单详情
    ///   - onViewTimeline: 「查看进度」
    ///   - onCancel: 「取消订单」。是否显示按钮由 `detail.canCancel` 决定，
    ///     本层不另判
    ///   - onCallCarrier: 「致电承运方」，参数是电话号
    ///   - onViewMatches: 「查看匹配」。是否显示由 `detail.canViewMatches`
    ///     决定（仅 PENDING），本层不另判
    ///   - onEdit: 「编辑」（T425）。是否显示由 `detail.canEdit` 决定
    ///     （仅 PENDING），本层不另判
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
            infoCard
            actionSection
        }
    }

    // MARK: 1. 状态头 + 里程碑

    /// 信息卡（T457）：把原来的 5 张卡（状态 / 路线 / 货物 / 承运人 / 价格）
    /// 收进一张卡，段间用发丝线分隔。
    ///
    /// 为什么只做「装进一张卡」而不重写各段内容：四段里程碑进度条与货物信息
    /// （品名 / 重量 / 服务类型签）都要保留（主 Agent 已明确「不删功能」），
    /// 各段的判定与文案都是既有资产 —— 重写只会把已核对过的语义再赌一遍。
    /// 合并后页面纵向只剩「信息卡 + 动作区」两块，卡片间隙从 4 处降到 1 处。
    ///
    /// 承运人段仍由 `carrierCard` 内部判 `detail.carrier` 是否存在
    /// （未接单整块不出现，不画「待分配」占位）。
    private var infoCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                // 状态区（含里程碑进度条）内部已是 CardContainer；
                // 为了不双层描边，这里直接把它的内容层取出来铺平。
                statusBlock

                sectionDivider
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

    /// 卡内发丝线。
    ///
    /// 用 `AppStroke.hairline` 而不是 `Divider()`：后者粗细/颜色由系统定，
    /// 深浅模式下观感不受控（`OrderProgressView` 已踩过同一条）。
    /// 不用 `AppFormDivider`：它左缩进 28pt 是给 `AppListRow` 的 28pt 图标底托对齐用的，
    /// 本卡的行是 12pt 小图标 + 6pt 间距，套过来线会从字中间穿过去。
    private var sectionDivider: some View {
        Rectangle()
            .fill(AppColor.border)
            .frame(height: AppStroke.hairline)
    }

    /// 状态段内容（不含卡片外壳——外层 `infoCard` 已提供）。
    private var statusBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    Image(systemName: statusSymbol)
                        .font(AppFont.title)
                        .foregroundStyle(statusTint)
                        // 图标是状态词的重复，读屏不需要再念一遍符号名
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text(OrderDetailCopy.statusTitle(detail.status))
                            .font(AppFont.title)
                            .foregroundStyle(AppColor.textPrimary)

                        // 副文案由服务端给（`Arriving today, 16:20`）。
                        // nil 时**不显示**——不拿状态名再复述一遍，那是废话。
                        if let statusText = detail.statusText, !statusText.isEmpty {
                            Text(statusText)
                                .font(AppFont.subheadline)
                                .foregroundStyle(AppColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Spacer(minLength: 0)
                }

                // 取消的订单不画进度条：它没有走过四个里程碑，
                // 画出来会让人以为「停在 Published」而不是「已取消」。
                // 「取消态不画进度条」由 `OrderDetail.showsMilestones` 表达，
                // 页面里不再出现任何状态判断 —— 否则「页面不许判状态」这条约定
                // 就在这一行破了口子（改状态机时这里会被漏掉，且不报错）。
                if detail.showsMilestones {
                    milestoneRow
                }
        }
    }

    /// 四个里程碑 + 连接线。已完成的实心，未到的是空底。
    ///
    /// 判定只有 `index <= detail.milestoneIndex` 一处 —— 不在这里
    /// 重新按 status 推一遍（`inTransit` 与 `pickedUp` 都停在 2，
    /// 那是 `OrderDetail.milestoneIndex` 的既定语义）。
    private var milestoneRow: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(OrderDetailCopy.milestones.enumerated()), id: \.offset) { index, title in
                VStack(spacing: AppSpacing.xs) {
                    Circle()
                        .fill(index <= detail.milestoneIndex ? AppColor.primary : AppColor.tileFill)
                        .frame(width: milestoneDotDiameter, height: milestoneDotDiameter)

                    Text(title)
                        .font(AppFont.captionSmall)
                        .foregroundStyle(
                            index <= detail.milestoneIndex
                                ? AppColor.textPrimary
                                : AppColor.textSecondary
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)

                // 连接线（设计稿有）：两点之间一根发丝线。
                //
                // 粗细走 `AppStroke.hairline`，**不写裸数值** —— 门禁 G-15 会拦
                // `.frame(height: 1)`，而 4pt（`AppSpacing` 最小值）会比 7pt 的圆点
                // 还粗，看起来像一排方块。这个 token 是这一轮为此补进组件库的。
                //
                // 颜色规则：这段区间两侧的里程碑都已完成才算实线，
                // 否则是灰色的未完成引导线。纯装饰，语义已由圆点表达，读屏跳过。
                if index < OrderDetailCopy.milestones.count - 1 {
                    // 外层 `frame(height:)` 撑到与圆点同高，内层 1pt 线在中间 ——
                    // 这样连接线与圆点中心严格对齐，不靠 padding 手调。
                    Color.clear
                        .frame(width: AppSpacing.md, height: milestoneDotDiameter)
                        .overlay {
                            Rectangle()
                                .fill(
                                    index < detail.milestoneIndex
                                        ? AppColor.primary
                                        : AppColor.border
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

    /// 状态图标。
    ///
    /// 全部取自 `AppIcon` —— 裸 SF Symbol 字符串写错不报错、运行时渲染成空白，
    /// 本项目已为此踩过两次。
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
        detail.status == .cancelled ? AppColor.textDisabled : AppColor.primary
    }

    // MARK: 2. 路线

    /// 路线段内容（不含卡片外壳）。
    private var routeBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                AppKeyValueRow(
                    label: OrderDetailCopy.routePickup,
                    value: detail.pickupLabel,
                    symbol: AppIcon.Field.pickup
                )
                AppKeyValueRow(
                    label: OrderDetailCopy.routeDeliver,
                    value: detail.dropoffLabel,
                    symbol: AppIcon.Field.dropoff
                )

                // 距离算不出来就整行不显示。显示 `0 km` 是假数据，
                // 而且会让用户以为「就在旁边」。
                if let distanceText = detail.distanceText, !distanceText.isEmpty {
                    AppKeyValueRow(
                        label: OrderDetailCopy.routeDistance,
                        value: distanceText,
                        symbol: AppIcon.Field.distance
                    )
                }

                if let windowText = detail.windowText, !windowText.isEmpty {
                    AppKeyValueRow(
                        label: OrderDetailCopy.routeWindow,
                        value: windowText,
                        symbol: AppIcon.Field.clock
                    )
                }
        }
    }

    // MARK: 3. 货物

    /// 货物段内容（不含卡片外壳）。
    private var cargoBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(detail.cargoName)
                        .font(AppFont.body.weight(.medium))
                        .foregroundStyle(AppColor.textPrimary)

                    Spacer(minLength: AppSpacing.xs)

                    // 服务类型标签。`OrderDetail.serviceType` 是已格式化的字符串
                    // （不是 `ServiceType` 枚举），所以这里只做视觉标签，不做枚举分支。
                    if !detail.serviceType.isEmpty {
                        // 文字色必须是 `primary`（品牌青），**不是** `primaryActionFill`。
                        //
                        // `primaryActionFill` 是「填充」色：浅色 #0F172A / 深色 #1F2937，
                        // 压在 `primaryContainer` 上时浅色可读、深色是深灰字压深绿底
                        // （#0B3B36），对比度约 1.1:1 —— 字基本消失。
                        // 组件库 `AppButton.swift` 的 `.tinted` 注释写明了正确搭配：
                        // 「`primaryContainer` 淡青底 + `primary` 文字」。
                        Text(detail.serviceType)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.primary)
                            .padding(.horizontal, AppSpacing.sm)
                            .padding(.vertical, AppSpacing.xs)
                            .background {
                                RoundedRectangle(cornerRadius: AppRadius.capsule, style: .continuous)
                                    .fill(AppColor.primaryContainer)
                            }
                    }
                }

                AppKeyValueRow(
                    label: OrderDetailCopy.cargoWeight,
                    value: detail.weightText,
                    symbol: AppIcon.Field.weight
                )

                // 物品备注没有就不显示这一行，不显示空串。
                if let itemNote = detail.itemNote, !itemNote.isEmpty {
                    AppKeyValueRow(
                        label: OrderDetailCopy.cargoItem,
                        value: itemNote,
                        symbol: AppIcon.Field.parcel
                    )
                }
        }
    }

    // MARK: 4. 承运人

    /// 承运人块。**未接单时整块不出现**（不是显示「待分配」）。
    ///
    /// 为什么这条重要：占位文字会让用户以为「系统正在分配，等一会儿就有」，
    /// 而实际语义是「还没有人选这一单」。两种处境的下一步完全不同 ——
    /// 前者该等，后者该改价或撤回。
    @ViewBuilder
    private var carrierBlock: some View {
        if let carrier = detail.carrier {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Image(systemName: AppIcon.Field.person)
                        .font(AppFont.title)
                        .foregroundStyle(AppColor.textSecondary)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text(carrier.displayName)
                            .font(AppFont.body.weight(.medium))
                            .foregroundStyle(AppColor.textPrimary)

                        if let vehicleSummary = carrier.vehicleSummary, !vehicleSummary.isEmpty {
                            Text(vehicleSummary)
                                .font(AppFont.caption)
                                .foregroundStyle(AppColor.textSecondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: AppSpacing.xs)

                    // 电话只在已接单后由服务端下发（见 `CarrierBrief.phone` 的注释）。
                    // 没有号码时**不画按钮** —— 画一个点了没反应的「致电」比没有更糟。
                    if let phone = carrier.phone, !phone.isEmpty {
                        Text(OrderDetailCopy.carrierCall)
                            .font(AppFont.subheadline)
                            .foregroundStyle(AppColor.primaryActionFill)
                            .frame(minHeight: AppTouchTarget.minimum)
                            .contentShape(Rectangle())
                            .onTapGesture { onCallCarrier(phone) }
                            .accessibilityAddTraits(.isButton)
                    }
                }
        }
    }

    // MARK: 5. 价格

    /// 价格段内容（不含卡片外壳）。
    private var priceBlock: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(OrderDetailCopy.priceCash)
                        .font(AppFont.subheadline.weight(.medium))
                        .foregroundStyle(AppColor.textPrimary)
                    Text(OrderDetailCopy.priceNote)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AppSpacing.xs)

                // 未定价显示 `--`，**不显示 `RM 0.00`** ——
                // 后者会被读成「这单免费」。与订单列表同一口径。
                Text(detail.totalAmount?.displayString ?? OrderDetailCopy.missingAmount)
                    .font(AppFont.monoDigits)
                    .foregroundStyle(AppColor.textPrimary)
            }
        }

    // MARK: 6. 操作

    /// 动作区（T457 方案 B v2：主操作 + 等宽描边次按钮 + Cancel 居中单列）。
    ///
    /// - PENDING（`canViewMatches`）：`View matches` 全宽实心主按钮是**唯一主操作**；
    ///   其下一行 `Edit`（仅 `canEdit`，未命中则该元素不存在、非置灰）
    ///   与 `View timeline` **等宽并排**为描边次按钮。
    /// - 无匹配（`canViewMatches == false`，即 ACCEPTED 与终态）：
    ///   `View timeline` 升为全宽实心主按钮；`Edit` 不渲染。
    /// - `Cancel order`（仅 `canCancel`）：**单独一行、居中、无底红字**，
    ///   不与其它按钮同排、不同宽 —— 破坏性动作单独成行才不会被误按。
    ///
    /// 判定只读 `detail` 的四个计算属性（`canViewMatches` / `canViewTimeline` /
    /// `canEdit` / `canCancel`）—— 页面不自己判状态，改状态机时只有一处要改。
    /// 次要按钮走 `.secondary`（描边）、取消走 `.destructive`（无底红字），
    /// 都是既有六档，不私拼颜色；按钮自带 52pt 最小高度，命中区高于 44pt 下限。
    @ViewBuilder
    private var actionSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            // 主操作：有匹配看匹配（PENDING），否则看时间线（ACCEPTED 起）。
            // 两个分支互斥，任一时刻只有一个实心主按钮。
            if detail.canViewMatches {
                AppButton(
                    OrderDetailCopy.actionMatches,
                    style: .primary,
                    symbol: AppIcon.Nav.orders,
                    height: 56
                ) {
                    onViewMatches()
                }
            } else if detail.canViewTimeline {
                AppButton(
                    OrderDetailCopy.actionTimeline,
                    style: .primary,
                    symbol: AppIcon.Field.timeline,
                    height: 56
                ) {
                    onViewTimeline()
                }
            }

            // 次操作行：仅 PENDING 有（主按钮已是 matches，时间线在这一态降级）。
            // 两个按钮**等宽并排**：用 `HStack` + 两侧 `frame(maxWidth: .infinity)`
            // 平分宽度；只有一个时（Edit 不存在）它自己就占满整行。
            if detail.canViewMatches, detail.canEdit || detail.canViewTimeline {
                HStack(spacing: AppSpacing.sm) {
                    if detail.canEdit {
                        AppButton(
                            OrderDetailCopy.actionEdit,
                            style: .secondary,
                            symbol: AppIcon.Nav.edit,
                            height: 46,
                            strokeWidth: 1.5
                        ) {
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
                        ) {
                            onViewTimeline()
                        }
                    }
                }
            }

            // 破坏性动作单独一行、居中、无底红字：与上方按钮不同排也不同宽，
            // 避免手指从主按钮滑下来误触。`.destructive` 语义正是
            // 「次要入口里的危险动作」（可逆性高于真正的红块主操作）。
            if detail.canCancel {
                AppButton(OrderDetailCopy.actionCancel, style: .destructive) {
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

    /// 当前展示的详情（T428）。
    ///
    /// 进页时经仓储 `fetchOrderDetail` 重拉一次状态（卡面第 4 条）：
    /// 寄件方在司机接单后下次进本页即见 ACCEPTED、匹配入口消失。
    /// 重拉只刷新**状态**（仓储回的是 `OrderSummary`，承运人姓名/电话
    /// 不在其中，保持传入值的 `carrier` 打底）；
    /// 重拉失败保留传入值，不白屏、不假翻转。
    /// `@State` 住在外壳层，内容层（`OrderDetailContent`）仍无状态，
    /// 基线渲染不受影响。
    @State private var detail: OrderDetail

    /// 进页重拉的仓储。`nil` = 只用传入值（预览/既有测试零改动）。
    private let orders: (any OrderRepository)?

    /// 宿主传入的详情（T536）。
    ///
    /// **为什么还要存一份**：`detail` 是 `@State`，init 之后宿主再传新值
    /// （取消成功后 `detail(for:)` 的 cancelled 覆写）会被 @State 吞掉——
    /// 这正是 T509 Bug1「取消后原页仍 Accepted、Cancel 按钮还在」的根因：
    /// `reloadStatus` 本想靠仓储把新状态拉回来，但两栈的种子仓储是各自
    /// 独立的 Mock 实例，拉回的还是旧状态，守卫提前返回。
    /// body 里 `.onChange(of: initialDetail)` 把宿主的新值同步进 `@State`。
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
        // **不自带 NavigationStack**（T345）。
        //
        // 原来这里是 `NavigationStack { AppScreen(...) }` —— 那是「本页是某个栈的根」
        // 的写法。但本页不是根：它由 `HomeView` / `OrdersListView` 各自那一栈 push 进来，
        // 父栈已经提供了栈祖先。再套一层会在页面上出现**第二个返回键与第二层标题**。
        //
        // 与 `SendParcelView`（同样被 HomeView push）的写法对齐：被 push 的页面
        // 不自己套栈，`AppScreen` 的 `.navigationTitle` 与 `.toolbar` 由父栈满足。
        //
        // ⚠️ **返回键参数也一并删了，这半句才真正成立**（T345 返工，评审在模拟器上
        // 拍到左上角**两个一模一样的返回箭头**）。
        // 原来的注释说「与 SendParcelView 对齐」，代码却还传着「显示返回键」那个开关 ——
        // `AppScreen:174` 于是自己画一个，页面又被 push 进父栈、系统再画一个。
        // 三个既有的被 push 页面（`SendParcelView` / `SendPlaceView` / `CarryRouteView`）
        // 里那个开关出现次数都是 **0**。
        AppScreen(
            title: detail.orderId
        ) {
            OrderDetailContent(
                detail: detail,
                onViewTimeline: onViewTimeline,
                onCancel: onCancel,
                onCallCarrier: onCallCarrier,
                onViewMatches: onViewMatches,
                onEdit: onEdit
            )
        }
        // 进页重拉（T428，卡面第 4 条）：本期无推送，靠进页重拉感知
        // 对方状态变化（司机接单后寄件方进本页即见 ACCEPTED）。
        // 只刷状态：仓储回 `OrderSummary.status`，其余字段（承运人
        // 姓名/车型/电话、里程碑文案）保持传入值打底——详情接口补
        // `CarrierBrief` 字段是后续卡的事，本卡不扩 Domain 协议。
        // 失败保留原值：不白屏、不假翻转（重拉失败最坏是下次进页再试）。
        .task(id: detail.orderId) {
            await reloadStatus()
        }
        // 宿主传入值变化时同步进 @State（T536）：宿主取消成功后把单号记进
        // `cancelledIds`，`detail(for:)` 下一次求值给出 cancelled 覆写——
        // 没有这一行，@State 副本会把覆写吞掉，原页永远停在 Accepted。
        // `reloadStatus` 的本地刷新与此不冲突：它改的是仓储拉回的新状态，
        // 宿主输入不变时本回调不触发。
        .onChange(of: initialDetail) { _, newValue in
            detail = newValue
        }
    }

    /// 进页重拉状态（T428）。
    ///
    /// 时间线事件（第 6 条反向推进）同样靠进页重拉，但历史事件要
    /// 专门的接口（仓储现状只有 `fetchOrderDetail` 回状态），
    /// 本期时间线保持传入值，PR 正文写明，不假装已刷新。
    private func reloadStatus() async {
        guard let orders else { return }
        guard let fresh = try? await orders.fetchOrderDetail(id: detail.orderId) else { return }
        guard fresh.status != detail.status else { return }
        detail = OrderDetail(
            orderId: detail.orderId,
            status: fresh.status,
            // 状态变了，旧副文案（如「2 matches found」）在新状态下是假话。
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

// 样例数据直接写在 #Preview 块里：
//   1. 不往 `OrderDetail` 上加扩展 —— 那是 OnwayDomain 的类型，本卡边界只允许新建页面文件；
//   2. `#Preview` 块不参与「文案不许写死」的 lint（它不进 App 包），
//      所以样例值可以就地把英文写好看。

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
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么需要这一层
// ─────────────────────────────────────────────────────────────────────────
//
// 两个入口给过来的都是**单号**（`onSelectOrder(order.id)`），而
// `OrderDetailView` 要的是 `OrderDetail`。中间这一步原来不存在。
//
// `OrderRepository.fetchOrderDetail` 在 UI 层的协议实现里是
// `fatalError("... not implemented. See T174.")`，所以拿不到真详情。
//
// ─────────────────────────────────────────────────────────────────────────
// 只用真的有的字段，派生不出来的一律留 nil
// ─────────────────────────────────────────────────────────────────────────
//
// 详情**从被点的那条样例订单派生**（`OrdersListSampleData`）：
//
//   orderId / status / pickup / dropoff / cargoName / weightText / totalAmount  ← 原样
//   statusText ← `OrdersListNote.text`（列表副标题，已本地化，同一个事实只有一处真源）
//   distanceText / windowText / itemNote / carrier ← **nil**（列表数据里没有）
//
// 宁可少显示一行，也不填假值：用户点的是 GP-2614，详情里就必须是 GP-2614 的
// 地址与货物。编一份「看起来很像」的详情比留空白更糟 —— 那是伪造事实。
public enum OrderDetailSampleData {

    /// 按单号装配详情。
    ///
    /// 找不到单号时返回一份**只有单号是真实**的骨架（地址/货物为空串）。
    /// 为什么不返回 `Optional`：`OrderDetailView` 的 `detail` 是必填参数
    /// （它收的是「已经算好动作判定的详情」），没有「没有详情」这一态。
    /// 空串在界面上表现为空行，用户仍能看出点进了哪一单，也不会看到假地址。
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
            totalAmount: order.amount
        )
    }

    /// 服务类型的显示名。**现在恒为空串**，`OrderDetailContent` 因此隐藏该标签
    /// （它的判据是 `!detail.serviceType.isEmpty`）。
    ///
    /// 理由：`ServiceType` 在 Domain 里只有 rawValue（`EXPRESS` / `SAME_DAY` …），
    /// 没有显示名、也没有对应 L10n key。写死 `"Express"` 会违反 G-13（界面文案
    /// 必须走 L10n），而补 key 要动 `localization/pieces/orders.xcstrings` ——
    /// 不在本卡边界内。所以选「不显示」，而不是「显示一个没本地化的英文」。
    ///
    /// 补 4 个 key 之后这里换成 `L10n.text(...)` 即可，调用方不用改。
    private static func serviceTypeText(_ type: ServiceType) -> String {
        _ = type
        return ""
    }

    /// 详情的取消态覆写（T425）。仓储取消成功后把详情状态改成 `CANCELLED`：
    /// 其余字段原样保留，`statusText` 置 `nil`（旧副文案如「2 matches found」
    /// 在已取消态下是假话）。`canEdit` / `canCancel` / `canViewMatches`
    /// 都随状态变为 false，按钮自然消失——不另写一份「已取消」分支。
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
    ///
    /// 详情数据源是 `OrdersListSampleData`（GP-2603 等），而
    /// `AppDependencies.orders` 的 Mock 种子是 GP-SEED-1..6，单号对不上、
    /// 直接调会 `notFound`。本卡又不能改 `OnwayApp.swift` /
    /// `AppDependencies.swift`（不在 allowed），所以两栈的 `orders` 默认值
    /// 用这份按 `allOrders` 映射 `OrderSummary` 建的 Mock：
    ///   · `senderId` 全填 Mock 默认 `currentUserId`（`U-a1b2c3d4`），
    ///     保证 GP-2603（pending）/ GP-2609（accepted）可取消；
    ///   · GP-2614（inTransit）等非 pending/accepted 状态进仓储后
    ///     由 Mock 的状态守卫抛 `.conflict`，失败留抽屉显错——这正是
    ///     Lead 定的「失败显错可重试」路径，不是本地假成功。
    ///
    /// 局限（如实记录）：这是页面自带的默认仓储，不是 `AppDependencies`
    /// 的全局唯一入口；后端接上后应改为从根注入全局 `orders`，
    /// 两栈删掉各自的种子实例。`createdAt` 这里取当前时间——只有状态
    /// 与归属参与取消判定，时间不影响行为。
    public static var seededRepository: any OrderRepository {
        OrderRepositoryMock(
            orders: OrdersListSampleData.allOrders.map { order in
                OrderSummary(
                    orderId: order.id,
                    requestId: order.id,
                    // T591 DEBUG 接缝与 HomeView.progressJob 同参同步：仅
                    // GP-2614 按 `-uitest-progress-status` 改初态，其余订单与
                    // 无参默认状态不变。Release 下 requested 不存在，回落样例态。
                    status: seededStatus(for: order),
                    hasCandidates: order.hasCandidates,
                    // T591：只给进度页样例单 GP-2614 补种子演示归属，令其在
                    // 默认 Mock 仓储里能走完真推进（Mock 以 currentUserId
                    // 校验承运归属，nil 必 forbidden）。仅种子演示数据，
                    // 后端接线时整份 seededRepository 删除。
                    carrierId: order.id == "GP-2614" ? "U-a1b2c3d4" : nil,
                    senderId: "U-a1b2c3d4",
                    createdAt: Date(),
                    suggestedPrice: order.amount
                )
            }
        )
    }

    /// 种子订单初态（T591）：DEBUG 参数只改 GP-2614，其余原样。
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
//
// `.sheet(item:)` 要求 `Identifiable`，而 `String` 不是。为它写 retroactive
// conformance（`extension String: Identifiable`）会影响整个 App，且 stdlib 类型
// 上加协议一致性是明确不推荐的做法。所以包一层只带单号的小类型。
//
// 用 `struct` 而不是把单号塞进 `@State var isCancelling: Bool` + 另一个
// `String` 变量：两个状态要同时改，漏改一个就会出现「抽屉开着但单号是上一单的」。
/// 取消抽屉要取消哪一单。
struct CancelTarget: Identifiable, Equatable {
    let orderId: String
    var id: String { orderId }
}
