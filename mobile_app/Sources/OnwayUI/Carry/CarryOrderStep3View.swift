// OnwayUI —— T865 玻璃重设计 ⑨ · Carrier 4 步下单 · Step 4 of 4「核对」
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页画什么（设计页 `pages/25-carry-step4-review`）
// ═══════════════════════════════════════════════════════════════════════════
//
//   外壳 `SendGlassScreen(showsHeader: false)`（玻璃画布 + 隐藏系统导航栏），页内自绘
//   inline 页头：居中「核对」t17/600 + 左侧 44pt 玻璃返回圆钮（`AppGlassBackButton`）
//   ├─ Route thread 四节点：运力（done）— 时间（done）— 联系（done）— 核对（current + soft 光环）
//   ├─ 玻璃地址卡：P（soft2 柔底青字）/ D（teal 实底 btnInk 字）+ 起终点名
//   ├─ 玻璃「路线详情」卡：车型（`四轮 · 中型`）/ 可载容量 / 可带限制 / 出发时间
//   │    + 玻璃分隔线 + 联系人 / 手机号 / 车牌（步行不显示车牌行）
//   ├─ 玻璃「推荐收益」卡：`推荐收益` t13 teal + 大号 RM 20 + 玻璃圆钮 − / +（`AppIconButton(glyph:)`）
//   │    + 小字「线下现金结算 · 建议 RM 20 · 您可以调整金额」
//   └─ footer：玻璃主按钮「发布路线」（发布中 → 「发布中…」兼禁用）+ 前置不全置灰说明句
//
// 校验单纯读 `CarryOrderDraft`（T830 + T864 联系信息）：`isReadyToPublish` / `publishBlocker`；
// 收益 ± 复用 `SendReviewAmount.stepped`（1...999_999，回调整数 RM，由 HomeView 写回 draft）。

import Foundation
import SwiftUI
import OnwayUIKit

// MARK: - 展示文本（纯函数，页面与悬浮卡共用）

enum CarryOrderDisplay {

    static let dash = "—"

    /// 可载容量摘要：预设用本地化档位名（`20 kg`）；合法自定义回显输入 + ` kg`（如 `12 kg`）。
    static func capacityText(_ option: CarryOrderCapacityOption?) -> String {
        guard let option else { return dash }
        switch option {
        case .custom(let raw):
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if option.isValid { return "\(trimmed) kg" }
            return option.title
        default:
            return option.title
        }
    }

    static func vehicleTypeText(_ type: CarryOrderVehicleType?) -> String {
        type?.title ?? dash
    }

    /// 可带限制摘要：「不限制」（是否勾选 noLimit 或未选任何具体项）或具体项标题以 ` · ` 连接。
    static func restrictionsText(_ draft: CarryRestrictionsDraft) -> String {
        let concrete = CarryRestriction.allCases.filter { $0 != .noLimit && draft.isOn($0) }
        if draft.isUnlimited || concrete.isEmpty {
            return L10n.text("carry.restrictions.noLimit")
        }
        return concrete.map { L10n.text($0.titleKey) }.joined(separator: " · ")
    }

    /// 出发时刻：`.exact` 用 exact；`.window` 用最早时刻（窗口起点）。
    static func departureMoment(_ draft: CarryOrderDraft) -> Date? {
        switch draft.timeMode {
        case .exact: return draft.exact
        case .window: return draft.earliest
        }
    }

    /// 日期+时间（本地化模板，如 zh `12月12日 15:00` / en `Dec 12, 3:00 PM`）。
    static func dateTimeText(_ date: Date?) -> String {
        guard let date else { return dash }
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat =
            DateFormatter.dateFormat(fromTemplate: "MMMd jmm", options: 0, locale: Locale.current)
            ?? "MMM d, HH:mm"
        return formatter.string(from: date)
    }

    /// 仅时刻（本地化模板，24 小时/12 小时随地区）。
    static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat =
            DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: Locale.current)
            ?? "HH:mm"
        return formatter.string(from: date)
    }

    /// 起终点一行：`起点 → 终点`（空值回退到本流程占位名，不编地名）。
    static func routeLine(origin: String, destination: String) -> String {
        let from = trimmed(origin) ?? L10n.text("carry.order.home.originPlaceholder")
        let to = trimmed(destination) ?? L10n.text("carry.order.home.destinationPlaceholder")
        return "\(from) → \(to)"
    }

    /// 核对页「车型」展示：`车辆类型 · 车型档`（如 `四轮 · 中型`；设计页 25）。
    static func vehicleSummaryText(type: CarryOrderVehicleType?, size: CarryOrderVehicleSize?) -> String {
        let parts = [type?.title, size?.title].compactMap { $0 }
        return parts.isEmpty ? dash : parts.joined(separator: " · ")
    }

    private static func trimToNil(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func trimmed(_ raw: String) -> String? { trimToNil(raw) }
}

// MARK: - 内容层（可离屏快照）

public struct CarryOrderStep3Content: View {

    private let draft: CarryOrderDraft
    private let onAmountChange: ((Int) -> Void)?

    // 设计稿度量（`pages/25-carry-step4-review`，集中声明）
    private enum Metrics {
        static let threadHeight: CGFloat = 35
        static let threadDot: CGFloat = 12
        static let threadDotGap: CGFloat = 5
        static let threadHalo: CGFloat = 6
        static let cardGap: CGFloat = 12
        static let detailRowGap: CGFloat = 12
        static let badgeSize: CGFloat = 30
        static let addressRowGap: CGFloat = 10
        static let amountTopGap: CGFloat = 6
        static let amountCapGap: CGFloat = 8
        static let amountCurrencyGap: CGFloat = 3
        static let stepperGap: CGFloat = 8
    }

    public init(
        draft: CarryOrderDraft,
        onAmountChange: ((Int) -> Void)? = nil
    ) {
        self.draft = draft
        self.onAmountChange = onAmountChange
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Metrics.cardGap) {
            routeThread
            addressCard
            routeDetailsCard
            amountCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Route thread：运力 → 时间 → 联系 → 核对（前三 done，核对 current + halo）

    private enum StepState { case done, current }

    /// 四节点（等分排列；圆心在 width/8、3/8、5/8、7/8，连线缩进 width/8）。
    private var threadLabels: [String] {
        [CarryOrderCopy.step1Title, CarryOrderCopy.step2Title, CarryOrderCopy.threadContact, CarryOrderCopy.step4Title]
    }

    private var routeThread: some View {
        ZStack(alignment: .top) {
            GeometryReader { proxy in
                let inset = proxy.size.width / CGFloat(threadLabels.count * 2)
                Rectangle()
                    .fill(AppGlassColor.teal)
                    .frame(width: proxy.size.width - inset * 2, height: AppStroke.hairline * 2)
                    .offset(x: inset, y: Metrics.threadDot / 2 - AppStroke.hairline)
            }
            HStack(spacing: 0) {
                ForEach(Array(threadLabels.enumerated()), id: \.offset) { index, label in
                    routeStep(
                        label: label,
                        state: index == threadLabels.count - 1 ? .current : .done
                    )
                }
            }
        }
        .frame(height: Metrics.threadHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(CarryOrderCopy.step4Subtitle) · " + threadLabels.joined(separator: " → ")
        )
    }

    private func routeStep(label: String, state: StepState) -> some View {
        VStack(spacing: Metrics.threadDotGap) {
            Circle()
                .fill(AppGlassColor.teal)
                .frame(width: Metrics.threadDot, height: Metrics.threadDot)
                .background {
                    if state == .current {
                        // halo：`0 0 0 4px var(--soft)` → 在 12pt 点外圈 6pt `soft` 光环。
                        Circle()
                            .fill(AppGlassColor.soft)
                            .frame(
                                width: Metrics.threadDot + Metrics.threadHalo * 2,
                                height: Metrics.threadDot + Metrics.threadHalo * 2
                            )
                    }
                }
                .frame(height: Metrics.threadDot)
            Text(label)
                .appGlassType(.t13)
                .fontWeight(state == .current ? .semibold : .regular)
                .foregroundStyle(state == .current ? AppGlassColor.ink : AppGlassColor.ink2)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 玻璃地址卡（P / D）

    private var addressCard: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: Metrics.addressRowGap) {
                addressRow(
                    badge: CarryOrderCopy.originMark,
                    isOrigin: true,
                    name: draft.origin,
                    placeholder: L10n.text("carry.order.home.originPlaceholder")
                )
                addressRow(
                    badge: CarryOrderCopy.destinationMark,
                    isOrigin: false,
                    name: draft.destination,
                    placeholder: L10n.text("carry.order.home.destinationPlaceholder")
                )
            }
        }
    }

    private func addressRow(badge: String, isOrigin: Bool, name: String, placeholder: String) -> some View {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(alignment: .center, spacing: Metrics.addressRowGap) {
            Text(badge)
                .appGlassType(.t13)
                .fontWeight(.bold)
                .foregroundStyle(isOrigin ? AppGlassColor.teal : AppGlassColor.btnInk)
                .frame(width: Metrics.badgeSize, height: Metrics.badgeSize)
                .background {
                    Circle().fill(isOrigin ? AppGlassColor.soft2 : AppGlassColor.teal)
                }
                .accessibilityHidden(true)
            Text(trimmedName.isEmpty ? placeholder : trimmedName)
                .appGlassType(.t15)
                .foregroundStyle(trimmedName.isEmpty ? AppGlassColor.ink3 : AppGlassColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 玻璃「路线详情」卡（含联系信息三行）

    private var routeDetailsCard: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: Metrics.detailRowGap) {
                Text(CarryOrderCopy.routeDetailsSection)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .accessibilityAddTraits(.isHeader)

                detailRow(
                    label: CarryOrderCopy.vehicleSizeLabel,
                    value: CarryOrderDisplay.vehicleSummaryText(
                        type: draft.vehicleType,
                        size: draft.vehicleSize
                    )
                )
                detailRow(
                    label: CarryOrderCopy.capacityLabel,
                    value: CarryOrderDisplay.capacityText(draft.capacity)
                )
                detailRow(
                    label: CarryOrderCopy.restrictionsLabel,
                    value: CarryOrderDisplay.restrictionsText(draft.restrictions)
                )
                detailRow(
                    label: CarryOrderCopy.departureTimeLabel,
                    value: CarryOrderDisplay.dateTimeText(CarryOrderDisplay.departureMoment(draft))
                )

                AppFormDivider(glass: true)

                detailRow(
                    label: CarryOrderCopy.contactPersonLabel,
                    value: trimmedOrDash(draft.contactName)
                )
                detailRow(
                    label: CarryOrderCopy.contactPhoneLabel,
                    value: trimmedOrDash(draft.contactPhone)
                )
                if draft.vehicleType != .walking {
                    detailRow(
                        label: CarryOrderCopy.plateShortLabel,
                        value: trimmedOrDash(draft.plateNumber)
                    )
                }
            }
        }
    }

    private func trimmedOrDash(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? CarryOrderDisplay.dash : value
    }

    /// 一行详情（玻璃档）：左标签 t15/ink2 + 右值 t17/ink（等宽不换行，窄屏缩字）。
    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(label)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
                .lineLimit(1)
            Spacer(minLength: AppSpacing.sm)
            Text(value)
                .appGlassType(.t17)
                .foregroundStyle(AppGlassColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label), \(value)")
    }

    // MARK: - 玻璃「推荐收益」卡

    private var amountCard: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: 0) {
                Text(CarryOrderCopy.offeredPriceLabel)
                    .appGlassType(.t13)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.teal)
                    .accessibilityAddTraits(.isHeader)

                HStack(alignment: .center, spacing: 0) {
                    amountHeroText
                    Spacer(minLength: AppSpacing.sm)
                    HStack(spacing: Metrics.stepperGap) {
                        AppIconButton(
                            glyph: .minus,
                            accessibilityLabel: SendReviewCopy.amountDecrease
                        ) { adjustAmount(by: -1) }
                        AppIconButton(
                            glyph: .plus,
                            accessibilityLabel: SendReviewCopy.amountIncrease
                        ) { adjustAmount(by: 1) }
                    }
                }
                .padding(.top, Metrics.amountTopGap)

                Text(amountFootnote)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Metrics.amountCapGap)
            }
        }
    }

    /// 大号 `RM` + 数字（设计页 25 `.amt`：RM 22/600、数字 34/700，等宽防跳动）。
    private var amountHeroText: some View {
        let text = SendReviewAmount.displayText(draft.offeredPriceRM)
        return HStack(alignment: .firstTextBaseline, spacing: Metrics.amountCurrencyGap) {
            Text("RM")
                .appGlassType(.t22)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink)
            Text(text.hasPrefix("RM ") ? String(text.dropFirst(3)) : text)
                .appGlassType(.t34)
                .foregroundStyle(AppGlassColor.ink)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    /// 「线下现金结算 · 建议 RM 20 · 您可以调整金额」（复用 Sender 三条既有文案键，不自造）。
    private var amountFootnote: String {
        let suggested = L10n.text(
            "send.review.amount.suggested",
            [SendReviewAmount.displayText(CarryOrderDraft.recommendedOfferedPriceRM)]
        )
        return "\(SendReviewCopy.amountCashNote) · \(suggested) · \(SendReviewCopy.amountAdjust)"
    }

    /// ± 步进 1 RM（夹在 `SendReviewAmount.minimumRM...maximumRM`）；回调由 HomeView 写回 draft。
    private func adjustAmount(by delta: Int) {
        guard let next = SendReviewAmount.stepped(draft.offeredPriceRM, by: delta),
              next != draft.offeredPriceRM else { return }
        onAmountChange?(next)
    }
}

// MARK: - 页面外壳（SendGlassScreen 玻璃壳 / 居中 inline 页头 / 底部发布按钮）

public struct CarryOrderStep3View: View {

    private let draft: CarryOrderDraft
    private let isPublishing: Bool
    private let onAmountChange: ((Int) -> Void)?
    private let onSubmit: () -> Void

    @Environment(\.dismiss) private var dismiss

    public init(
        draft: CarryOrderDraft,
        isPublishing: Bool = false,
        onAmountChange: ((Int) -> Void)? = nil,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.draft = draft
        self.isPublishing = isPublishing
        self.onAmountChange = onAmountChange
        self.onSubmit = onSubmit
    }

    /// 与按钮启用态同源：前置全过才可发布（T830 + T864 `isReadyToPublish` 含联系信息）；
    /// 发布中禁用防连点。
    private var canSubmit: Bool {
        draft.isReadyToPublish && !isPublishing
    }

    public var body: some View {
        SendGlassScreen(
            title: CarryOrderCopy.step4Title,
            backLabel: CarryOrderCopy.back,
            showsHeader: false,
            content: {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    CarryOrderReviewInlineHeader(onBack: { dismiss() })
                    CarryOrderStep3Content(draft: draft, onAmountChange: onAmountChange)
                }
            },
            footer: {
                CarryOrderStep3Footer(
                    draft: draft,
                    isPublishing: isPublishing,
                    onSubmit: onSubmit
                )
            }
        )
        .modifier(HidesTabBarOnPush())
    }
}

// MARK: - 页内 inline 页头 / 底栏（internal：生产用 + 整页扁平构图快照复用）

/// 玻璃页居中 inline 页头：左侧 44pt 毛玻璃返回圆钮 + 居中标题「核对」（设计页 25；
/// 同 `SendReviewView` T861 口径）。不传 `AppGlassPageHeader`（那是左对齐大标题 + step bar）。
struct CarryOrderReviewInlineHeader: View {
    let onBack: () -> Void

    var body: some View {
        ZStack {
            Text(CarryOrderCopy.step4Title)
                .appGlassType(.t17)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                AppGlassBackButton(
                    accessibilityLabel: CarryOrderCopy.back,
                    action: onBack
                )
                Spacer(minLength: 0)
            }
        }
    }
}

/// 底栏：玻璃主按钮「发布路线」（发布中 → 「发布中…」兼禁用）+ 前置不全置灰说明句。
struct CarryOrderStep3Footer: View {
    let draft: CarryOrderDraft
    let isPublishing: Bool
    let onSubmit: () -> Void

    private var canSubmit: Bool {
        draft.isReadyToPublish && !isPublishing
    }

    var body: some View {
        VStack(alignment: .center, spacing: AppSpacing.sm) {
            AppButton(
                isPublishing ? CarryOrderCopy.publishing : CarryOrderCopy.publish,
                style: .primary,
                isEnabled: canSubmit,
                glass: true
            ) {
                guard canSubmit else { return }
                onSubmit()
            }
            if let blocker = draft.publishBlocker, !isPublishing {
                Text(L10n.text(blocker.messageKey))
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
