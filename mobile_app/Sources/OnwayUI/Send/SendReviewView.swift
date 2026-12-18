// OnwayUI —— B4 寄件：核对与提交（Sender v3 · Step 3 of 3，T732 重写）
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页做什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 寄件流程第三步（最后一步）：把前三步收的东西摊给用户看一眼，然后提交。
// 定稿帧：~/.dsh/evidence/T740/sender-v3/06-review-step3of3.png、
// 06b-review-amount-adjusted.png。
//
// ─────────────────────────────────────────────────────────────────
// 三张白卡（CardContainer）
// ─────────────────────────────────────────────────────────────────
//   ① Address：P/D 两行（圆标 + 地名 + 区域小字 + 联系人行）。
//      数据来自 `draft.route`：`value` = 地名、`detail` = 区域小字（T732 新增）；
//      联系人 `draft.senderContact`（P）/ `draft.recipientContact`（D）。
//   ② Order details：一张卡内 key-value 行（Item / Note / Send as / Pickup），
//      走既有 `AppKeyValueRow` 的文本边界档（T732 新增可选参数）：
//        · 左标签固定单行不压缩（`fixedSize(horizontal: true, vertical: false)`）；
//        · 右值右对齐自动换行、`lineLimit(3)`、`fixedSize(horizontal: false, vertical: true)`，
//          整卡随内容长高；缺值用「—」占位（不编数字）。
//      Item = `draft.cargo` 首个非空值（`draft.quantity > 1` 时追加「 × n」）；
//      Pickup = `draft.when` 首个非空值；Send as = `draft.serviceMode?.title`；
//      Note = `draft.note`（optional，空/缺 → 「—」）。
//   ③ Recommended amount：大号当前金额 + 左右 44pt「−」「+」圆钮
//      （复用同文件共享的 `AppStepper`：`AppFont.display.weight(.bold)`、铺满父宽使圆钮贴边金额居中）
//      + 小字「Suggested RM xx · You can adjust the amount」/「Paid in cash on delivery」。
//      无推荐值（`recommendedAmount == nil` 或 < RM 1）→ 当前金额显示「—」、步进器整组禁用。
//   底部 `Submit request` 固定在外壳 `AppScreen` 的 footer（T632 既有口径）。
//
// ─────────────────────────────────────────────────────────────────
// 金额口径（T732）
// ─────────────────────────────────────────────────────────────────
//   · 整数 RM，下限 RM 1；默认取 `draft.recommendedAmount`，每次 ± 步进 1 RM。
//   · 提交值复用既有 `RequestDraft.userOfferedPrice`（`Money(cents: RM × 100)`）——
//     本页只经 `onAmountChange` 回传用户所选的整数 RM（nil = 无金额），
//     不新增第二套价格字段、不发真请求（提交仍只调 `onSubmit` 空参闭包）。
//   · 大号金额：`AppStepper` 内置 `.monospacedDigit()` 防 ± 跳动 +
//     `.lineLimit(1)` + `.minimumScaleFactor(0.6)`：RM 1,000+ 位数多时缩字不换行，
//     44pt 圆钮定宽不压缩，金额在中间剩余宽度内居中，不与圆钮重叠。
//
// ─────────────────────────────────────────────────────────────────
// 文本边界（plan §4）
// ─────────────────────────────────────────────────────────────────
//   · 地址地名/区域：`lineLimit(2)` + `.fixedSize(horizontal: false, vertical: true)`；
//     联系人行：`lineLimit(1)` + `.truncationMode(.tail)` + `.layoutPriority(1)`；
//     圆标 28pt 定宽（`AppTile.size` + `.fixedSize()`、`.layoutPriority(0)`）不压缩。
//   · Order details：见 ②（AppKeyValueRow 边界档）。
//   · 整页：走 `AppScreen` 可滚内容槽，footer 由系统安全区固定，SE 375×667 /
//     Dynamic Type 放大下三卡与按钮不被遮挡、无横向溢出。
//
// ─────────────────────────────────────────────────────────────────
// 产品底线（SCREENS B4，本文件必须守住）
// ─────────────────────────────────────────────────────────────────
//   1. 价格区**只**以「推荐金额 / 可调金额 / 送达时现金结算」口径呈现
//   2. **不出现** `Pay` / `Checkout` / `Total due` / 任何付款按钮
//
// 这两条是产品底线：Onway 不经手钱，显示一个「立即支付」会让用户以为能在线付。
// 视觉细节一律走 token；文案一律走 L10n 键；本文件不写裸数值与裸字符串。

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
    /// `nil` / 空 = 不渲染该行；既有调用不传 → nil（旧行为不变）。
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
///
/// 文案键由 T731 落库：`send.mode.pooled` / `send.mode.charter`（`send.mode.label` = Send as）。
/// 定义在 OnwayUI 内，供首页（T733）与 Review 共用同一枚举，不复制第二套。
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
///
/// 提交值复用既有 `RequestDraft.userOfferedPrice`：本页给整数 RM，
/// `offeredPriceMoney(_:)` 映射到既有 `Money`（分 = RM × 100，MYR），不新增第二套价格字段。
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
    /// `nil` / < 1 → nil（不编数字）。
    public static func offeredPriceMoney(_ amountRM: Int?) -> Money? {
        guard let amountRM, amountRM >= minimumRM else { return nil }
        return Money(cents: amountRM * 100)
    }
}

// MARK: - 草稿

/// B4 的汇总数据。由前三步拼出来，本页只读。
///
/// ── T732 扩展（全部带默认值；旧调用 `SendReviewDraft(route:when:cargo:)` 仍可编译）──
/// 新增字段供首页（T733）装配：`senderContact` / `recipientContact`（联系人行）、
/// `serviceMode`（Send as）、`quantity`（Item 行 `× n`）、`note`（Note 行）、
/// `recommendedAmount`（推荐金额，整数 RM；nil = 无推荐值 → 显示 `—` 且步进器禁用）。
/// `route` / `when` / `cargo` / `sender` / `carrier` 既有字段语义不变。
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

/// T770（设计落地 1/N · Review 方案 A「主副两行」）：把 `cargo` 的展示串拆成
/// **主值 + 规格副行**（设计：`structure-A-main-sub-light.png`）。
///
/// 现状数据：`SendReviewDraft.cargo` 的 value 是 `HomeView.parcelCargoItems()` 用
/// ` · ` 连接好的 `Parcel · M · 3 kg`，数量另存 `draft.quantity`（=2）。本卡不改
/// `HomeView.swift`（不在 allowed），在复核页把展示串拆回两行：
///
///     `Parcel · M · 3 kg` + quantity 2 → 主值 `Parcel`，副行 `M · 3 kg · ×2`
///
///   · 主值 = 首段（品名）；副行 = 其余规格段 + 数量（`quantity > 1` 才加 `×n`），
///     段间用 ` · ` 连接（设计副行 `M · 3 kg · ×2`）；
///   · 没有规格段且数量为 1 → 副行 nil（Item 退回单值行，不硬造空副行）；
///   · 空 / 缺 cargo → 主值占位 `—`、副行 nil（不编数据，T732 口径）。
///
/// 纯展示逻辑，不改 draft、不改金额/数量口径；文案 `—` 为既有缺值占位。
public enum SendReviewItemSpec {

    /// - Returns: 主值（品名）+ `chips`（副行的胶囊数组，T772 设计稿 `row_item()`：
    ///   `<span class="chp">M</span><span class="chp">3 kg</span><span class="chp">×2</span>`）。
    ///   没有规格段且数量为 1 → chips 空数组（Item 退回单值行）。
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

    // 三张卡的分区标题（T731 落库）
    public static var sectionAddress: String { L10n.text("send.review.sectionAddress") }
    public static var sectionOrder: String { L10n.text("send.review.sectionOrder") }
    public static var sectionAmount: String { L10n.text("send.review.sectionAmount") }

    // Order details 行标签
    public static var item: String { L10n.text("send.review.item") }
    public static var note: String { L10n.text("send.review.note") }
    public static var sendAs: String { L10n.text("send.review.sendAs") }
    public static var pickup: String { L10n.text("send.review.pickup") }

    // 金额卡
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
///
/// `.edit` 只改主按钮文案（Save changes），仍然只调 `onSubmit` 回调、不发请求——
/// 后端本期没有编辑接口（U-2），所以保存只是退栈回详情，不写新单号、不建单。
public enum SendReviewMode {
    case create
    case edit
}

// MARK: - 内容层

/// B4 的全部视觉内容。**不含导航与滚动容器**（同一拆法）。
public struct SendReviewContent: View {

    private let draft: SendReviewDraft
    /// 旧版调用兼容参数（T632 起传 `suggestedPrice`）。T732 起金额取 `draft.recommendedAmount`，
    /// 此参数不再参与渲染，仅为不破坏旧调用 `SendReviewContent(draft:suggestedPrice:)` 保留。
    private let suggestedPrice: String
    /// T732：用户调整后的当前金额（整数 RM）回传；nil = 无推荐值。
    /// T733 用来写既有 `RequestDraft.userOfferedPrice`（见 `SendReviewAmount.offeredPriceMoney`）。
    private let onAmountChange: ((Int?) -> Void)?

    /// 当前金额（整数 RM）。`nil` = 无推荐值 → 显示 `—`、步进器整组禁用。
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

    // MARK: - Body

    public var body: some View {
        // T747：一屏化。段间距 24→16、标题降到 15pt、地址行内距 12→8、
        // 金额卡上下留白收紧 —— 信息一项没少，只是把「呼吸距」压到商业 App 的紧凑档。
        // 数值都走既有 token（AppSpacing.lg/sm），不写裸数值。
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // 三步流程第 3 步：三格全亮（T732；T731 已把 subtitle 改 Step 3 of 3）。
            AppStepBar(current: 3, total: 3)
            addressSection
            orderDetailsSection
            amountSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { onAmountChange?(amountRM) }
    }

    // MARK: - ① Address

    private var addressSection: some View {
        // T760：改成 inset-grouped 语汇（T753 帧3）—— 分组标题在上、圆角分组在下，
        // 组内每行一个地址。容器是 `AppInsetGroupedSection`（不是系统 `List`：
        // ImageRenderer 渲染 List 会整屏退化成黄底占位图，基线就成假网）。
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            sectionTitle(SendReviewCopy.sectionAddress)
            AppInsetGroupedSection {
                ForEach(Array(draft.route.enumerated()), id: \.element.id) { index, item in
                    AppInsetGroupedRow(isFirst: index == 0) {
                        addressRow(item)
                    }
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            // T747：段标题 20pt → 15pt。它只是分组标签（Address / Order details /
            // Recommended amount），压小后仍与正文有层级差（正文 17pt semibold），
            // 但每段省约 5pt 行高，三段合计省出可见量。
            .font(AppFont.subheadline.weight(.semibold))
            .foregroundStyle(AppColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// 一侧地址行：圆标（P 浅底主色字 / D 实底反白字）+ 地名 + 区域小字 + 联系人行。
    ///
    /// 文本边界（plan §4.1）：地名/区域 `lineLimit(2)` + 纵向 `fixedSize`；
    /// 联系人行 `lineLimit(1)` + `.truncationMode(.tail)` + `.layoutPriority(1)`；
    /// 圆标定宽 28pt（`AppTile.size`）`.fixedSize()`、`.layoutPriority(0)` 不被文本压缩。
    private func addressRow(_ item: SendReviewItem) -> some View {
        let isPickup = item.id == "pickup"
        let contact = isPickup ? draft.senderContact : draft.recipientContact

        return HStack(alignment: .top, spacing: AppSpacing.md) {
            addressBadge(letter: addressLetter(for: item), isPickup: isPickup)
                .fixedSize()
                .layoutPriority(0)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(item.value)
                    .font(AppFont.title.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)

                if let region = trimmed(item.detail) {
                    Text(region)
                        .font(AppFont.subheadline)
                        .foregroundStyle(AppColor.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }

                if let contact = trimmed(contact) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                        Image(systemName: AppIcon.Field.person)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .accessibilityHidden(true)
                        Text(contact)
                            .font(AppFont.subheadline)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .layoutPriority(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }

    /// 圆标字母：pickup → `P`、dropoff → `D`；其它 id 取 label 首字母（不崩）。
    private func addressLetter(for item: SendReviewItem) -> String {
        switch item.id {
        case "pickup": return "P"
        case "dropoff": return "D"
        default: return String(item.label.prefix(1)).uppercased()
        }
    }

    /// 28pt 圆标：P 用 `primaryContainer` 浅底 + `primary` 字；D 用 `primary` 实底 + `onPrimary` 字（定稿 06）。
    private func addressBadge(letter: String, isPickup: Bool) -> some View {
        Text(letter)
            .font(AppFont.subheadline.weight(.semibold))
            .foregroundStyle(isPickup ? AppColor.primary : AppColor.onPrimary)
            .frame(width: AppTile.size, height: AppTile.size)
            .background {
                Circle().fill(isPickup ? AppColor.primaryContainer : AppColor.primary)
            }
            .accessibilityHidden(true)
    }

    // MARK: - ② Order details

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
        /// 行内值行数上限：Note 2 行 clamp；其余沿用 §4 的 3 行。
        var lineLimit: Int = 3
    }

    /// T772：Note 展开态（`More ⌄` 可点 → 页内展开全文；再点 `Less ⌃` 收起）。
    @State private var isNoteExpanded = false

    private var orderDetailsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            sectionTitle(SendReviewCopy.sectionOrder)
            AppInsetGroupedSection {
                ForEach(Array(detailRows.enumerated()), id: \.element.id) { index, row in
                    // 分隔线由 `AppInsetGroupedRow` 统一画（首行不画、左内缩 16pt）。
                    AppInsetGroupedRow(isFirst: index == 0) {
                        if row.id == "note" {
                            noteDetailRow(row)
                        } else {
                            // T772（设计稿 T769 review-final）：
                            //   行首 20pt 图标（`symbol`）+ label 13/400 secondary +
                            //   值 17/600 primary 右对齐；Item 值下方 3 个 chip 胶囊。
                            AppKeyValueRow(
                                label: row.label,
                                value: row.value,
                                subvalue: row.subvalue,
                                symbol: row.symbol,
                                chips: row.chips
                            )
                            .lineLimit(row.lineLimit)
                            .truncationMode(.tail)
                        }
                    }
                }
            }
        }
    }

    /// T772：Note 行 —— 设计稿 `row_note(collapsed=True)`：
    /// 图标 + label `Note` + 值 17/600、2 行 clamp + 尾部省略；
    /// 超 2 行时右侧出现绿色 `More` + `⌄`（**可点**展开全文，再点 `Less ⌃` 收起）。
    @ViewBuilder
    private func noteDetailRow(_ row: DetailRow) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: row.symbol ?? AppIcon.Cargo.documents)
                .font(AppFont.title)
                .foregroundStyle(AppColor.textSecondary)
                .frame(width: 20, alignment: .center)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(row.label)
                        .font(AppFont.footnote)
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: AppSpacing.sm)
                    Text(row.value)
                        .font(AppFont.headline)
                        .foregroundStyle(AppColor.textPrimary)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .lineLimit(isNoteExpanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if row.value.count > 44 {
                    HStack {
                        Spacer(minLength: 0)
                        VStack(spacing: -1) {
                            Text(isNoteExpanded ? "Less" : "More")
                                .font(AppFont.footnote.weight(.semibold))
                            Image(systemName: isNoteExpanded ? "chevron.up" : "chevron.down")
                                .font(AppFont.captionSmall.weight(.semibold))
                        }
                        .foregroundStyle(AppColor.primary)
                        .contentShape(Rectangle())
                        .onTapGesture { isNoteExpanded.toggle() }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(isNoteExpanded ? "Less" : "More")
                        .accessibilityAddTraits(.isButton)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Order details 四行值：缺值一律「—」占位（不编造数据）。
    ///
    /// T770（方案 A）：Item 拆成主值（`Parcel`）+ 副行（`M · 3 kg · ×2`），不再把
    /// 品名/尺寸/重量/数量用 `·` 拼成一行；Pickup / Send as 仍单值（用户明确：
    /// Pickup 时间保持单行 `12 Dec 2026, 15:00`，不拆主副）。Note 2 行 clamp。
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
            // T772：按设计稿 `row_*()` 的顺序与图标：cube / 文档 / box / clock。
            DetailRow(id: "item", label: SendReviewCopy.item, value: item.name,
                      symbol: AppIcon.Field.parcel, chips: item.chips),
            DetailRow(id: "note", label: SendReviewCopy.note, value: noteText,
                      symbol: AppIcon.Cargo.documents, lineLimit: 2),
            DetailRow(id: "sendAs", label: SendReviewCopy.sendAs, value: draft.serviceMode?.title ?? "—",
                      symbol: AppIcon.Cargo.box),
            DetailRow(id: "pickup", label: SendReviewCopy.pickup, value: pickupText,
                      symbol: AppIcon.Field.clock),
        ]
    }

    // MARK: - ③ Recommended amount

    private var amountSection: some View {
        // T772：按设计稿 T769 `review-final-light.png` / `.card amtcard` 金额卡：
        //   · 一张白卡（`.card`：radius 16 · padding 16；实测底为 #FFFFFF，不是淡青 `--soft`）
        //   · eyebrow `Recommended amount` 13/600 primary
        //   · hero 金额：`RM` 20/600 + 数字 34/700（`AppFont.amountHero`）；右侧 44pt 圆钮 − +
        //   · 底部说明 13/400 secondary（`Paid in cash on delivery · …`）
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(SendReviewCopy.sectionAmount)
                .font(AppFont.footnote.weight(.semibold))
                .foregroundStyle(AppColor.primary)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                amountHeroText
                Spacer(minLength: AppSpacing.sm)
                AmountStepButton(symbol: "minus", label: SendReviewCopy.amountDecrease) { adjustAmount(by: -1) }
                AmountStepButton(symbol: "plus", label: SendReviewCopy.amountIncrease) { adjustAmount(by: 1) }
            }
            .opacity(amountRM == nil ? 0.4 : 1)
            Text(amountFootnote)
                .font(AppFont.footnote)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AppColor.surface)
        }
    }

    /// 设计稿 `.amt`：`RM` 20/600 + 数字 34/700；无推荐值 → `—`。
    @ViewBuilder
    private var amountHeroText: some View {
        let text = SendReviewAmount.displayText(amountRM)
        if amountRM != nil, text.hasPrefix("RM ") {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("RM")
                    .font(AppFont.title.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                Text(String(text.dropFirst(3)))
                    .font(AppFont.amountHero)
                    .foregroundStyle(AppColor.textPrimary)
                    .monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        } else {
            Text(text)
                .font(AppFont.amountHero)
                .foregroundStyle(AppColor.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    /// T770（净空）：金额卡下方的一行说明 —— 两句用 ` · ` 连接成**同一个 Text**。
    ///
    /// 顺序按设计稿 T769 `review-final-light.png`：`Paid in cash on delivery · You can adjust.`
    /// → 固定句 `amountCashNote` 在前，动态 `suggestedLine`（含 RM 金额）在后。
    /// 无推荐值（`suggestedLine == nil`）→ 只剩固定句（不编造 Suggested，T732 口径）。
    private var amountFootnote: String {
        guard let suggestedLine else { return SendReviewCopy.amountCashNote }
        return "\(SendReviewCopy.amountCashNote) · \(suggestedLine)"
    }

    /// 小字第一行：`Suggested RM 20 · You can adjust the amount`（有推荐值才有；参考 06b 调整后仍提示原推荐值）。
    /// 无推荐值 → 不显示（不编造 Suggested 数字），只保留现金结算说明。
    private var suggestedLine: String? {
        guard let recommended = draft.recommendedAmount else { return nil }
        let suggested = L10n.text(
            "send.review.amount.suggested",
            [SendReviewAmount.displayText(recommended)]
        )
        return "\(suggested) · \(SendReviewCopy.amountAdjust)"
    }

    /// − 圆钮可用条件：有金额且高于下限 RM 1。
    private var canDecreaseAmount: Bool {
        guard let amountRM else { return false }
        return amountRM > SendReviewAmount.minimumRM
    }

    /// + 圆钮可用条件：有金额且未到防溢出上限。
    private var canIncreaseAmount: Bool {
        guard let amountRM else { return false }
        return amountRM < SendReviewAmount.maximumRM
    }

    /// ± 步进 1 RM（整数），夹在 1...maximumRM；无金额（无推荐值）时不动、不编数。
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
    /// T747：标题形态。Review 要一屏看完，调用方传 `.inline` 省掉展开态大标题；
    /// 默认 `.large` 保持既有调用与预览不变。
    ///
    /// 用 `AppScreenTitleDisplayMode`（文件级枚举，与 `AppScreen.TitleDisplayMode` 同型），
    /// 不自造第二套同义枚举。
    private let titleDisplayMode: AppScreenTitleDisplayMode
    /// T732：金额变动回传（整数 RM；nil = 无推荐值）。默认 nil 不影响旧调用。
    private let onAmountChange: ((Int?) -> Void)?
    private let onSubmit: () -> Void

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

    public var body: some View {
        AppScreen(
            title: SendReviewCopy.title,
            subtitle: SendReviewCopy.subtitle,
            titleDisplayMode: titleDisplayMode,
            content: {
                SendReviewContent(
                    draft: draft,
                    suggestedPrice: suggestedPrice,
                    onAmountChange: onAmountChange
                )
            },
            footer: {
                // ── 主按钮固定在底栏（T632，照 B1 #215 范例）──
                AppButton(
                    isSubmitting ? SendReviewCopy.submitting
                        : (mode == .edit ? SendReviewCopy.saveChanges : SendReviewCopy.submit),
                    style: .primary,
                    isLoading: isSubmitting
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


// MARK: - T772 金额步进圆钮（设计稿 `.rb`：44pt 圆 · 1.5pt `primaryBorderSoft` 描边 · surface 底 · primary 符号）

/// 页面层不能写裸 `Button(`（G-14）→ 用 `onTapGesture` + button 无障碍特征。
/// 无推荐值时 `adjustAmount` 内部 `stepped` 返回 nil → 不会改金额（视觉透明度由调用处压暗）。
private struct AmountStepButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Image(systemName: symbol)
            .font(AppFont.title.weight(.medium))
            .foregroundStyle(AppColor.primary)
            .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
            .background { Circle().fill(AppColor.surface) }
            .overlay { Circle().strokeBorder(AppColor.primaryBorderSoft, lineWidth: 1.5) }
            .contentShape(Circle())
            .onTapGesture(perform: action)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
    }
}
