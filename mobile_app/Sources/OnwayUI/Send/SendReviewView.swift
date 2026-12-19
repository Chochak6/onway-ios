import SwiftUI
import Foundation
import OnwayUIKit
import OnwayDomain

// MARK: - 汇总项

/// 复核页的一行数据（既有类型，T732 新增可选 `detail`）。
public struct SendReviewItem: Identifiable, Equatable, Sendable {

    public let id: String
    public let label: String
    public let value: String
    /// 行首图标（AppIcon 命名）。既有调用不传时默认 parcel（旧行为）。
    public let icon: String
    /// T732 新增：次级说明（Address 卡的区域小字，如 `Bukit Bintang, Kuala Lumpur`）。
    public let detail: String?

    public init(
        id: String,
        label: String,
        value: String,
        icon: String = AppIcon.Field.parcel,
        detail: String? = nil
    ) {
        self.id = id
        self.label = label
        self.value = value
        self.icon = icon
        self.detail = detail
    }
}

// MARK: - 寄件方式（T732）

/// 寄件方式（Sender v3 定稿 01/06 帧的 `Send as Pooled | Charter`；Review Order details 回显）。
public enum SendServiceMode: String, CaseIterable, Hashable, Sendable {
    case pooled
    case charter

    /// 文案 key。
    public var titleKey: String { "send.mode.\(rawValue)" }
    /// 展示文案（`Pooled` / `Charter`）。
    public var title: String { L10n.text(titleKey) }
}

// MARK: - 金额口径（T732）

/// 复核页金额口径（整数 RM）。
public enum SendReviewAmount {

    /// 下限 RM 1（用户可调的最小金额；推荐值也须 ≥ 1 才算有效推荐）。
    public static let minimumRM = 1
    /// 上限（仅防 ± 连点溢出 / 误触的整数保护，不是产品定价上限）。
    public static let maximumRM = 999_999

    /// 当前/推荐金额展示串：`RM 20`；`nil`（无推荐值）= `—`（不编数字）。
    public static func displayText(_ amountRM: Int?) -> String {
        guard let amountRM else { return "—" }
        return "RM \(amountRM)"
    }

    /// 推荐值归一：< 1 或 nil 一律视为「无推荐值」（nil）；超大值夹到 `maximumRM`。
    public static func normalizedRecommendation(_ amountRM: Int?) -> Int? {
        guard let amountRM, amountRM >= minimumRM else { return nil }
        return min(amountRM, maximumRM)
    }

    /// ± 步进 1 RM，夹在 `[minimumRM, maximumRM]`；`nil` / < 1 → `nil`（无推荐值不编数）。
    public static func stepped(_ amountRM: Int?, by delta: Int) -> Int? {
        guard let amountRM, amountRM >= minimumRM else { return nil }
        return min(max(amountRM + delta, minimumRM), maximumRM)
    }

    /// 提交值映射：整数 RM → 既有 `RequestDraft.userOfferedPrice` 的 `Money`（分 = RM × 100）。
    public static func offeredPriceMoney(_ amountRM: Int?) -> Money? {
        guard let amountRM, amountRM >= minimumRM else { return nil }
        return Money(cents: amountRM * 100)
    }
}

// MARK: - 草稿

/// B4 的汇总数据。由前三步拼出来，本页只读。
public struct SendReviewDraft: Equatable, Sendable {

    public let route: [SendReviewItem]
    public let when: [SendReviewItem]
    public let cargo: [SendReviewItem]
    /// 寄件人（既有字段，保留兼容；T732 的 Address 卡改用 route + contact / detail）。
    public let sender: PartyBrief?
    /// 承运方（既有字段，保留兼容；T732 起本页不渲染双方块）。
    public let carrier: PartyBrief?

    // MARK: T732 新增

    /// 寄件方联系人行（`姓名 · 电话`，如 `Meng Gzuze · +60 12-345 6789`）；nil / 空串 = 不渲染。
    public let senderContact: String?
    /// 收件方联系人行（`姓名 · 电话`）；nil / 空串 = 不渲染。
    public let recipientContact: String?
    /// 寄件方式（Pooled / Charter）；nil = `Send as` 值显示 `—`。
    public let serviceMode: SendServiceMode?
    /// 数量（1...99，默认 1）：Item 行尾 ` × n`（n > 1 时追加）。
    public let quantity: Int
    /// 备注（optional，默认 nil）：Note 行；nil / 空串 = 值显示 `—`。
    public let note: String?
    /// 推荐金额（整数 RM；nil 或 < 1 = 无推荐值 → 当前金额 `—`、步进器禁用、不编数字）。
    public let recommendedAmount: Int?

    public init(
        route: [SendReviewItem] = [],
        when: [SendReviewItem] = [],
        cargo: [SendReviewItem] = [],
        sender: PartyBrief? = nil,
        carrier: PartyBrief? = nil,
        senderContact: String? = nil,
        recipientContact: String? = nil,
        serviceMode: SendServiceMode? = nil,
        quantity: Int = 1,
        note: String? = nil,
        recommendedAmount: Int? = nil
    ) {
        self.route = route
        self.when = when
        self.cargo = cargo
        self.sender = sender
        self.carrier = carrier
        self.senderContact = senderContact
        self.recipientContact = recipientContact
        self.serviceMode = serviceMode
        self.quantity = min(max(quantity, 1), 99)
        self.note = note
        self.recommendedAmount = SendReviewAmount.normalizedRecommendation(recommendedAmount)
    }

    /// 三段都空时不该走到这一页 —— 给调用方一个显式判断。
    public var isEmpty: Bool {
        route.isEmpty && when.isEmpty && cargo.isEmpty
    }
}

// MARK: - T770：Item 行「主值 + 副行」拆法（方案 A）

/// T770（设计落地 1/N · Review 方案 A「主副两行」）：把 `cargo` 的展示串拆成 **主值 + 规格副行**（设计：`structure-A-main-sub-light.png`）。
public enum SendReviewItemSpec {

    /// `<span class="chp">M</span><span class="chp">3 kg</span><span class="chp">×2</span>`）。
    public static func split(cargo: String?, quantity: Int) -> (name: String, chips: [String]) {
        guard let cargo else { return ("—", []) }
        let trimmed = cargo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("—", []) }

        var parts = trimmed
            .components(separatedBy: " · ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let name = parts.first else { return ("—", []) }
        parts.removeFirst()
        if quantity > 1 { parts.append("×\(quantity)") }
        return (name, parts)
    }
}

// MARK: - 文案（唯一来源）

public enum SendReviewCopy {

    public static var title: String { L10n.text("send.review.title") }
    public static var subtitle: String { L10n.text("send.review.subtitle") }

    public static var sectionAddress: String { L10n.text("send.review.sectionAddress") }
    public static var sectionOrder: String { L10n.text("send.review.sectionOrder") }
    public static var sectionAmount: String { L10n.text("send.review.sectionAmount") }

    public static var item: String { L10n.text("send.review.item") }
    public static var note: String { L10n.text("send.review.note") }
    public static var sendAs: String { L10n.text("send.review.sendAs") }
    public static var pickup: String { L10n.text("send.review.pickup") }

    public static var amountDecrease: String { L10n.text("send.review.amount.decrease") }
    public static var amountIncrease: String { L10n.text("send.review.amount.increase") }
    /// `You can adjust the amount`
    public static var amountAdjust: String { L10n.text("send.review.amount.adjust") }
    /// `Paid in cash on delivery`（T732 新增键；替换旧 priceNote）
    public static var amountCashNote: String { L10n.text("send.review.amount.cashNote") }

    public static var submit: String { L10n.text("send.review.submit") }
    public static var submitting: String { L10n.text("send.review.submitting") }
    /// 编辑已有寄件单时的主按钮（T425）。只在 `SendReviewMode.edit` 显示。
    public static var saveChanges: String { L10n.text("send.review.saveChanges") }
}

/// B4 两种用途（T425）：新建寄件 / 编辑已有寄件单。
public enum SendReviewMode {
    case create
    case edit
}

// MARK: - 内容层

/// B4 的全部视觉内容。**不含导航与滚动容器**（同一拆法）。
public struct SendReviewContent: View {

    private let draft: SendReviewDraft
    private let suggestedPrice: String
    private let onAmountChange: ((Int?) -> Void)?

    @State private var amountRM: Int?

    public init(
        draft: SendReviewDraft,
        suggestedPrice: String = "—",
        onAmountChange: ((Int?) -> Void)? = nil
    ) {
        self.draft = draft
        self.suggestedPrice = suggestedPrice
        self.onAmountChange = onAmountChange
        _amountRM = State(initialValue: draft.recommendedAmount)
    }

    // MARK: - 设计稿常量（t769_base.py / t769_review.py，页面内集中，不散落裸数值）

    private static let threadHeight: CGFloat = 35
    private static let threadDot: CGFloat = 12
    private static let threadDotGap: CGFloat = 5
    private static let cardSeparatorGap: CGFloat = 14
    private static let cardPadding: CGFloat = 16
    private static let detailRowGap: CGFloat = 4
    private static let sectionTitleGap: CGFloat = 6
    private static let amountRowGap: CGFloat = 6
    private static let amountCapGap: CGFloat = 8
    private static let cardGap: CGFloat = 12
    private static let addressIconGap: CGFloat = 11
    private static let rowIconGap: CGFloat = 10
    private static let stepperGap: CGFloat = 8
    private static let rowIconWidth: CGFloat = 20
    private static let addressBadgeSize: CGFloat = 26
    private static let addressThreadHeight: CGFloat = 16
    private static let addressThreadInset: CGFloat = 12
    private static let amountCurrencyGap: CGFloat = 3
    private static let lineGap: CGFloat = 2

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: Self.cardGap) {
            routeThread
            mainCard
            amountCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { onAmountChange?(amountRM) }
    }

    // MARK: - 顶部：细 Route Thread（设计稿 `.rsb`，替换 T731 的 AppStepBar 粗胶囊）

    private enum StepState { case done, current }

    private var routeThread: some View {
        ZStack(alignment: .top) {
            GeometryReader { proxy in
                let inset = proxy.size.width / 6
                Rectangle()
                    .fill(AppGlassColor.teal)
                    .frame(width: proxy.size.width - inset * 2, height: AppStroke.hairline * 2)
                    .offset(x: inset, y: Self.threadDot / 2 - AppStroke.hairline)
            }
            HStack(spacing: 0) {
                routeStep(label: SendParcelCopy.title, state: .done)
                routeStep(label: SendTimeCopy.title, state: .done)
                routeStep(label: SendReviewCopy.title, state: .current)
            }
        }
        .frame(height: Self.threadHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(SendReviewCopy.subtitle) · \(SendParcelCopy.title) → \(SendTimeCopy.title) → \(SendReviewCopy.title)")
    }

    private func routeStep(label: String, state: StepState) -> some View {
        VStack(spacing: Self.threadDotGap) {
            Circle()
                .fill(AppGlassColor.teal)
                .frame(width: Self.threadDot, height: Self.threadDot)
                .background {
                    if state == .current {
                        Circle()
                            .fill(AppGlassColor.soft)
                            .frame(width: Self.threadDot + AppSpacing.sm, height: Self.threadDot + AppSpacing.sm)
                    }
                }
                .frame(height: Self.threadDot)
            Text(label)
                .font(AppFont.footnote.weight(state == .current ? .semibold : .medium))
                .foregroundStyle(state == .current ? AppGlassColor.ink : AppGlassColor.ink2)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 主卡：地址 + `.hr` + Order details（设计稿 `<section class="card">`）

    private var mainCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            addressBlock
            Rectangle()
                .fill(AppGlassColor.strip)
                .frame(height: AppStroke.hairline)
                .padding(.vertical, Self.cardSeparatorGap)
                .accessibilityHidden(true)
            orderDetailsBlock
        }
        .padding(Self.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    // MARK: - ① 地址块（卡内，无独立段标题）

    private var addressBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(draft.route.enumerated()), id: \.element.id) { index, item in
                if index > 0 { addressThread }
                addressRow(item)
            }
        }
        .padding(.vertical, Self.lineGap)
    }

    private var addressThread: some View {
        Path { path in
            path.move(to: CGPoint(x: 1, y: 0))
            path.addLine(to: CGPoint(x: 1, y: 16))
        }
        .stroke(AppGlassColor.teal2, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.01, 6]))
        .frame(width: 2, height: Self.addressThreadHeight)
        .padding(.leading, Self.addressThreadInset)
        .accessibilityHidden(true)
    }

    private func addressRow(_ item: SendReviewItem) -> some View {
        let isPickup = item.id == "pickup"
        let contact = isPickup ? draft.senderContact : draft.recipientContact

        return HStack(alignment: .center, spacing: Self.addressIconGap) {
            addressBadge(letter: addressLetter(for: item), isPickup: isPickup)
                .fixedSize()
                .layoutPriority(0)

            VStack(alignment: .leading, spacing: 0) {
                Text(item.value)
                    .font(AppFont.headline)
                    .foregroundStyle(AppGlassColor.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)

                if let region = trimmed(item.detail) {
                    Text(region)
                        .font(AppFont.footnote)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }

                if let contact = trimmed(contact) {
                    Text(contact)
                        .font(AppFont.footnote)
                        .foregroundStyle(AppGlassColor.ink2)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)
                        .padding(.top, Self.lineGap)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }

    private func addressLetter(for item: SendReviewItem) -> String {
        switch item.id {
        case "pickup": return "P"
        case "dropoff": return "D"
        default: return String(item.label.prefix(1)).uppercased()
        }
    }

    private func addressBadge(letter: String, isPickup: Bool) -> some View {
        Text(letter)
            .font(AppGlassType.t13.font.weight(.bold))
            .foregroundStyle(isPickup ? AppGlassColor.teal : AppGlassColor.btnInk)
            .frame(width: Self.addressBadgeSize, height: Self.addressBadgeSize)
            .background {
                Circle().fill(isPickup ? AppGlassColor.soft : AppGlassColor.teal)
            }
            .accessibilityHidden(true)
    }

    // MARK: - ② Order details（卡内：`.sectitle` + 4 行 `.drow{padding:4px 0}`）

    private struct DetailRow: Identifiable {
        let id: String
        let label: String
        let value: String
        /// T770（方案 A）：副行文字（T772 起 Review 只有 Item 用 chips；保留 subvalue 兼容）。
        var subvalue: String? = nil
        /// T772（设计稿 `row_item`）：行首 20pt 图标（`AppIcon.Field.*`）。
        var symbol: String? = nil
        /// T772（设计稿 `.dchips`）：Item 副行的胶囊数组（`M` / `3 kg` / `×2`）。
        var chips: [String] = []
    }

    @State private var isNoteExpanded = false

    private var orderDetailsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(SendReviewCopy.sectionOrder)
                .font(AppFont.footnote.weight(.semibold))
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Self.sectionTitleGap)
                .accessibilityAddTraits(.isHeader)

            ForEach(detailRows) { row in
                if row.id == "note" {
                    noteDetailRow(row)
                        .padding(.vertical, Self.detailRowGap)
                } else {
                    AppKeyValueRow(
                        label: row.label,
                        value: row.value,
                        subvalue: row.subvalue,
                        symbol: row.symbol,
                        chips: row.chips,
                        glass: true
                    )
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.vertical, Self.detailRowGap)
                }
            }
        }
    }

    /// T772/T778：Note 行 —— 设计稿 `row_note(collapsed=True)`： 图标 + label `Note` + 值 17/600 `noteval`、2 行 clamp + 尾部省略；…
    @ViewBuilder
    private func noteDetailRow(_ row: DetailRow) -> some View {
        HStack(alignment: .top, spacing: Self.rowIconGap) {
            AppGlyphView(row.id == "note" ? .note : .documents, size: 20)
                .foregroundStyle(AppGlassColor.ink2)
                .frame(width: Self.rowIconWidth, alignment: .center)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Self.lineGap) {
                HStack(alignment: .firstTextBaseline, spacing: Self.rowIconGap) {
                    Text(row.label)
                        .font(AppFont.footnote)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: Self.rowIconGap)
                    Text(row.value)
                        .font(AppFont.headline)
                        .foregroundStyle(AppGlassColor.ink)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .lineLimit(isNoteExpanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if row.value.count > 44 {
                    HStack {
                        Spacer(minLength: 0)
                        AppPlainButton(action: { isNoteExpanded.toggle() }) {
                            VStack(spacing: -1) {
                                Text(isNoteExpanded ? "Less" : "More")
                                    .font(AppFont.footnote.weight(.semibold))
                                AppGlyphView(isNoteExpanded ? .chevronUp : .chevronDown, size: 11, weight: .semibold)
                            }
                            .foregroundStyle(AppGlassColor.teal)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(isNoteExpanded ? "Less" : "More")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var detailRows: [DetailRow] {
        let cargoText = draft.cargo
            .map(\.value)
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        let item = SendReviewItemSpec.split(cargo: cargoText, quantity: draft.quantity)

        let noteText = trimmed(draft.note) ?? "—"

        let pickupText = draft.when
            .map(\.value)
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? "—"

        return [
            DetailRow(id: "item", label: SendReviewCopy.item, value: item.name,
                      symbol: AppIcon.Field.parcel, chips: item.chips),
            DetailRow(id: "note", label: SendReviewCopy.note, value: noteText,
                      symbol: AppIcon.Cargo.documents),
            DetailRow(id: "sendAs", label: SendReviewCopy.sendAs, value: draft.serviceMode?.title ?? "—",
                      symbol: AppIcon.Cargo.box),
            DetailRow(id: "pickup", label: SendReviewCopy.pickup, value: pickupText,
                      symbol: AppIcon.Field.clock),
        ]
    }

    // MARK: - ③ 金额卡（设计稿 `.card.amtcard`，margin-top 12）

    private var amountCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(SendReviewCopy.sectionAmount)
                .font(AppFont.footnote.weight(.semibold))
                .foregroundStyle(AppGlassColor.teal)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .center, spacing: 0) {
                amountHeroText
                Spacer(minLength: AppSpacing.sm)
                HStack(spacing: Self.stepperGap) {
                    AppIconButton(symbol: "minus", accessibilityLabel: SendReviewCopy.amountDecrease, glass: true) { adjustAmount(by: -1) }
                    AppIconButton(symbol: "plus", accessibilityLabel: SendReviewCopy.amountIncrease, glass: true) { adjustAmount(by: 1) }
                }
            }
            .padding(.top, Self.amountRowGap)
            .opacity(amountRM == nil ? 0.4 : 1)

            Text(amountFootnote)
                .font(AppFont.footnote)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Self.amountCapGap)
        }
        .padding(Self.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    /// 设计稿 `.amt`：`RM` 20/600 + 数字 34/700；无推荐值 → `—`。
    @ViewBuilder
    private var amountHeroText: some View {
        let text = SendReviewAmount.displayText(amountRM)
        if amountRM != nil, text.hasPrefix("RM ") {
            HStack(alignment: .firstTextBaseline, spacing: Self.amountCurrencyGap) {
                Text("RM")
                    .font(AppFont.title.weight(.semibold))
                    .foregroundStyle(AppGlassColor.ink)
                Text(String(text.dropFirst(3)))
                    .font(AppFont.amountHero)
                    .foregroundStyle(AppGlassColor.ink)
                    .monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        } else {
            Text(text)
                .font(AppFont.amountHero)
                .foregroundStyle(AppGlassColor.ink)
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    private var amountFootnote: String {
        guard let suggestedLine else { return SendReviewCopy.amountCashNote }
        return "\(SendReviewCopy.amountCashNote) · \(suggestedLine)"
    }

    private var suggestedLine: String? {
        guard let recommended = draft.recommendedAmount else { return nil }
        let suggested = L10n.text(
            "send.review.amount.suggested",
            [SendReviewAmount.displayText(recommended)]
        )
        return "\(suggested) · \(SendReviewCopy.amountAdjust)"
    }

    private func adjustAmount(by delta: Int) {
        guard let next = SendReviewAmount.stepped(amountRM, by: delta), next != amountRM else { return }
        amountRM = next
        onAmountChange?(next)
    }

    // MARK: - 小工具

    private func trimmed(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

// MARK: - 外壳

public struct SendReviewView: View {

    private let draft: SendReviewDraft
    private let suggestedPrice: String
    private let isSubmitting: Bool
    private let mode: SendReviewMode
    private let titleDisplayMode: AppScreenTitleDisplayMode
    private let onAmountChange: ((Int?) -> Void)?
    private let onSubmit: () -> Void

    @Environment(\.dismiss) private var dismiss

    public init(
        draft: SendReviewDraft,
        suggestedPrice: String = "—",
        isSubmitting: Bool = false,
        mode: SendReviewMode = .create,
        titleDisplayMode: AppScreenTitleDisplayMode = .large,
        onAmountChange: ((Int?) -> Void)? = nil,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.draft = draft
        self.suggestedPrice = suggestedPrice
        self.isSubmitting = isSubmitting
        self.mode = mode
        self.titleDisplayMode = titleDisplayMode
        self.onAmountChange = onAmountChange
        self.onSubmit = onSubmit
    }

    private var reviewInlineHeader: some View {
        ZStack {
            Text(SendReviewCopy.title)
                .appGlassType(.t17)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                AppGlassBackButton(
                    accessibilityLabel: L10n.text("map.picker.back"),
                    action: { dismiss() }
                )
                Spacer(minLength: 0)
            }
        }
    }

    public var body: some View {
        SendGlassScreen(
            title: SendReviewCopy.title,
            backLabel: L10n.text("map.picker.back"),
            showsHeader: false,
            content: {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    reviewInlineHeader
                    SendReviewContent(
                        draft: draft,
                        suggestedPrice: suggestedPrice,
                        onAmountChange: onAmountChange
                    )
                }
            },
            footer: {
                AppButton(
                    isSubmitting ? SendReviewCopy.submitting
                        : (mode == .edit ? SendReviewCopy.saveChanges : SendReviewCopy.submit),
                    style: .primary,
                    isLoading: isSubmitting,
                    glass: true
                ) {
                    onSubmit()
                }
                .disabled(isSubmitting)
            }
        )
    }
}

// MARK: - Previews

#Preview("B4 Review · spec 06") {
    SendReviewView(
        draft: SendReviewDraft(
            route: [
                .init(
                    id: "pickup", label: "Pickup", value: "Pavilion Kuala Lumpur",
                    icon: AppIcon.Field.pickup, detail: "Bukit Bintang, Kuala Lumpur"
                ),
                .init(
                    id: "dropoff", label: "Drop-off", value: "Mid Valley Megamall",
                    icon: AppIcon.Field.dropoff, detail: "Lingkaran Syed Putra, Kuala Lumpur"
                ),
            ],
            when: [.init(id: "when", label: "When", value: "12 Dec 2026, 15:00", icon: AppIcon.Field.clock)],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Parcel · M · 3 kg", icon: AppIcon.Field.parcel)],
            senderContact: "Meng Gzuze · +60 12-345 6789",
            recipientContact: "Amir Rahman · +60 12-987 6543",
            serviceMode: .pooled,
            quantity: 2,
            note: "Handle with care — glass inside",
            recommendedAmount: 20
        ),
        suggestedPrice: "RM 20"
    )
}

#Preview("B4 Review · no recommended amount") {
    SendReviewView(
        draft: SendReviewDraft(
            route: [
                .init(id: "pickup", label: "Pickup", value: "Subang Jaya", icon: AppIcon.Field.pickup),
                .init(id: "dropoff", label: "Drop-off", value: "Kuala Lumpur", icon: AppIcon.Field.dropoff),
            ],
            when: [.init(id: "when", label: "When", value: "12 Dec 2026, 15:00", icon: AppIcon.Field.clock)],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Small parcel · 2 kg", icon: AppIcon.Field.parcel)]
        ),
        suggestedPrice: "—"
    )
}
