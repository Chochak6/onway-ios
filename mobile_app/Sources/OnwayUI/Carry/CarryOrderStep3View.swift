// OnwayUI —— T832 Carrier 下单三步流程 · Step 3 of 3「核对」
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页画什么（设计帧 03-step3 / T825 README §3 / interaction-spec §5、§6）
// ═══════════════════════════════════════════════════════════════════════════
//
//   外壳 AppScreen（inline 标题「核对」，同 Sender Review）
//   ├─ Route thread 三节点（不用 StepBar）：车型（done）── 时间（done）── 核对（current + 4pt halo）
//   ├─ 地址卡（白卡）：起（soft 徽章）/ 终（brand 徽章）+ 起终点名
//   ├─ 路线详情卡：「路线详情」小标 + 车型（值 + 车型小标）/ 可载容量 / 可带限制 / 出发时间
//   ├─ 推荐收益卡：「推荐收益」小标（brand）+ 大号 RM 20 + 44pt − / + 圆钮（`AppIconButton`）
//   │                  + 小字「线下现金结算 · 建议 RM 20 · 您可以调整金额」
//   └─ footer：胶囊主按钮「发布路线」（发布中 → 「发布中…」兼禁用）+ 前置不全的置灰说明句
//
// 校验单纯读 `CarryOrderDraft`（T830）：`isReadyToPublish` / `publishBlocker`；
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

    private static func trimmed(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

// MARK: - 内容层（可离屏快照）

public struct CarryOrderStep3Content: View {

    private let draft: CarryOrderDraft
    private let onAmountChange: ((Int) -> Void)?

    // 设计稿度量（`~/.dsh/evidence/T825` 03-step3 帧 / Sender Review 同源，集中声明）
    private enum Metrics {
        static let threadHeight: CGFloat = 35
        static let threadDot: CGFloat = 12
        static let threadDotGap: CGFloat = 5
        static let cardGap: CGFloat = 12
        static let rowGap: CGFloat = 8
        static let detailRowGap: CGFloat = 14
        static let badgeSize: CGFloat = 28
        static let addressRowGap: CGFloat = 12
        static let miniBadgeHeight: CGFloat = 26
        static let miniBadgeRadius: CGFloat = 8
        static let miniBadgePaddingH: CGFloat = 10
        static let amountTopGap: CGFloat = 6
        static let amountCapGap: CGFloat = 8
        static let amountCurrencyGap: CGFloat = 3
        static let stepperGap: CGFloat = 8
        static let amountHeroSize: CGFloat = 34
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

    // MARK: - Route thread：车型 → 时间 → 核对（前二 done，核对 current + halo）

    private enum StepState { case done, current }

    private var routeThread: some View {
        ZStack(alignment: .top) {
            GeometryReader { proxy in
                let inset = proxy.size.width / 6
                Rectangle()
                    .fill(AppColor.primary)
                    .frame(width: proxy.size.width - inset * 2, height: AppStroke.hairline * 2)
                    .offset(x: inset, y: Metrics.threadDot / 2 - AppStroke.hairline)
            }
            HStack(spacing: 0) {
                routeStep(label: CarryOrderCopy.vehicleSizeLabel, state: .done)
                routeStep(label: CarryOrderCopy.step2Title, state: .done)
                routeStep(label: CarryOrderCopy.step3Title, state: .current)
            }
        }
        .frame(height: Metrics.threadHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(CarryOrderCopy.step3Subtitle) · \(CarryOrderCopy.vehicleSizeLabel) → \(CarryOrderCopy.step2Title) → \(CarryOrderCopy.step3Title)"
        )
    }

    private func routeStep(label: String, state: StepState) -> some View {
        VStack(spacing: Metrics.threadDotGap) {
            Circle()
                .fill(AppColor.primary)
                .frame(width: Metrics.threadDot, height: Metrics.threadDot)
                .background {
                    if state == .current {
                        // `.cur .dot{box-shadow:0 0 0 4px var(--soft)}`：12 + 4×2 = 20pt 光环
                        Circle()
                            .fill(AppColor.primaryContainer)
                            .frame(width: Metrics.threadDot + AppSpacing.sm, height: Metrics.threadDot + AppSpacing.sm)
                    }
                }
                .frame(height: Metrics.threadDot)
            Text(label)
                .font(AppFont.footnote.weight(state == .current ? .semibold : .medium))
                .foregroundStyle(state == .current ? AppColor.textPrimary : AppColor.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 地址卡（起 / 终）

    private var addressCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: Metrics.addressRowGap) {
                addressRow(
                    badge: L10n.text("carry.order.home.originBadge"),
                    isOrigin: true,
                    name: draft.origin,
                    placeholder: L10n.text("carry.order.home.originPlaceholder")
                )
                addressRow(
                    badge: L10n.text("carry.order.home.destinationBadge"),
                    isOrigin: false,
                    name: draft.destination,
                    placeholder: L10n.text("carry.order.home.destinationPlaceholder")
                )
            }
        }
    }

    private func addressRow(badge: String, isOrigin: Bool, name: String, placeholder: String) -> some View {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(alignment: .center, spacing: AppSpacing.md) {
            Text(badge)
                .font(AppFont.footnote.weight(.bold))
                .foregroundStyle(isOrigin ? AppColor.primary : AppColor.onPrimary)
                .frame(width: Metrics.badgeSize, height: Metrics.badgeSize)
                .background {
                    Circle().fill(isOrigin ? AppColor.primaryContainerSoft : AppColor.primary)
                }
                .accessibilityHidden(true)
            Text(trimmedName.isEmpty ? placeholder : trimmedName)
                .font(AppFont.title.weight(.semibold))
                .foregroundStyle(trimmedName.isEmpty ? AppColor.textTertiary : AppColor.textPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 路线详情卡

    private var routeDetailsCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: Metrics.detailRowGap) {
                Text(CarryOrderCopy.routeDetailsSection)
                    .font(AppFont.footnote)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityAddTraits(.isHeader)

                detailRow(
                    label: CarryOrderCopy.vehicleSizeLabel,
                    value: CarryOrderDisplay.vehicleTypeText(draft.vehicleType),
                    badge: draft.vehicleSize?.title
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
            }
        }
    }

    /// 一行详情：左标签（body / textPrimary）+ 右值（body / textPrimary，可带 26pt 小标）。
    private func detailRow(label: String, value: String, badge: String? = nil) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppFont.body)
                .foregroundStyle(AppColor.textPrimary)
                .lineLimit(1)
            Spacer(minLength: AppSpacing.sm)
            Text(value)
                .font(AppFont.body)
                .foregroundStyle(AppColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let badge {
                Text(badge)
                    .font(AppFont.footnote)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, Metrics.miniBadgePaddingH)
                    .frame(minHeight: Metrics.miniBadgeHeight)
                    .background {
                        RoundedRectangle(cornerRadius: Metrics.miniBadgeRadius, style: .continuous)
                            .fill(AppColor.tileFill)
                    }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(badge.map { "\(label), \(value), \($0)" } ?? "\(label), \(value)")
    }

    // MARK: - 推荐收益卡

    private var amountCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 0) {
                Text(CarryOrderCopy.offeredPriceLabel)
                    .font(AppFont.footnote.weight(.semibold))
                    .foregroundStyle(AppColor.primary)
                    .accessibilityAddTraits(.isHeader)

                HStack(alignment: .center, spacing: 0) {
                    amountHeroText
                    Spacer(minLength: AppSpacing.sm)
                    HStack(spacing: Metrics.stepperGap) {
                        AppIconButton(
                            symbol: "minus",
                            accessibilityLabel: SendReviewCopy.amountDecrease
                        ) { adjustAmount(by: -1) }
                        AppIconButton(
                            symbol: "plus",
                            accessibilityLabel: SendReviewCopy.amountIncrease
                        ) { adjustAmount(by: 1) }
                    }
                }
                .padding(.top, Metrics.amountTopGap)

                Text(amountFootnote)
                    .font(AppFont.footnote)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Metrics.amountCapGap)
            }
        }
    }

    /// 大号 `RM` + 数字（同 Sender Review `.amt`：RM 20/600、数字 34/700，等宽防跳动）。
    private var amountHeroText: some View {
        let text = SendReviewAmount.displayText(draft.offeredPriceRM)
        return HStack(alignment: .firstTextBaseline, spacing: Metrics.amountCurrencyGap) {
            Text("RM")
                .font(AppFont.title.weight(.semibold))
                .foregroundStyle(AppColor.textPrimary)
            Text(text.hasPrefix("RM ") ? String(text.dropFirst(3)) : text)
                .font(AppFont.amountHero)
                .foregroundStyle(AppColor.textPrimary)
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

// MARK: - 页面外壳（inline 标题 / 底部发布按钮 / 导航）

public struct CarryOrderStep3View: View {

    private let draft: CarryOrderDraft
    private let isPublishing: Bool
    private let onAmountChange: ((Int) -> Void)?
    private let onSubmit: () -> Void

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

    /// 与按钮启用态同源：前置全过才可发布（T830 `isReadyToPublish`）；发布中禁用防连点。
    private var canSubmit: Bool {
        draft.isReadyToPublish && !isPublishing
    }

    public var body: some View {
        AppScreen(
            title: CarryOrderCopy.step3Title,
            subtitle: nil,
            titleDisplayMode: .inline,
            content: {
                CarryOrderStep3Content(draft: draft, onAmountChange: onAmountChange)
            },
            footer: {
                VStack(alignment: .center, spacing: AppSpacing.sm) {
                    AppButton(
                        isPublishing ? CarryOrderCopy.publishing : CarryOrderCopy.publish,
                        style: .primary,
                        isEnabled: canSubmit
                    ) {
                        guard canSubmit else { return }
                        onSubmit()
                    }
                    if let blocker = draft.publishBlocker, !isPublishing {
                        Text(L10n.text(blocker.messageKey))
                            .font(AppFont.footnote)
                            .foregroundStyle(AppColor.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        )
        .modifier(HidesTabBarOnPush())
    }
}
