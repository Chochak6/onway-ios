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

    // MARK: - 设计稿常量（t769_base.py / t769_review.py，页面内集中，不散落裸数值）

    /// `.rsb{height:35px}` —— 细 Route Thread 总高。
    private static let threadHeight: CGFloat = 35
    /// `.rsb .dot{width:12px;height:12px}` —— 圆点直径。
    private static let threadDot: CGFloat = 12
    /// `.rsb .st{gap:5px}` —— 圆点与标签间距。
    private static let threadDotGap: CGFloat = 5
    /// `.hr{margin:14px 0}` —— 主卡内分隔线上下留白。
    private static let cardSeparatorGap: CGFloat = 14
    /// `.card{padding:16px}` —— 主卡与金额卡内边距。
    private static let cardPadding: CGFloat = 16
    /// `.card{border-radius:16px}` —— 卡片圆角。
    private static let cardRadius: CGFloat = 16
    /// `.drow{padding:4px 0}` —— Order details 行上下留白。
    private static let detailRowGap: CGFloat = 4
    /// `.sectitle{margin-bottom:6px}`。
    private static let sectionTitleGap: CGFloat = 6
    /// `.amtrow{margin-top:6px}`。
    private static let amountRowGap: CGFloat = 6
    /// `.cap{margin-top:8px}`。
    private static let amountCapGap: CGFloat = 8
    /// `.amtcard{margin-top:12px}` —— 卡间距。
    private static let cardGap: CGFloat = 12
    /// `.srow{gap:11px}` / `.drow{gap:10px}` / `.stepper{gap:8px}`。
    private static let addressIconGap: CGFloat = 11
    private static let rowIconGap: CGFloat = 10
    private static let stepperGap: CGFloat = 8
    /// `.dic{width:20px}` / `.badge{width:26px}` / `.vth{height:16px;margin-left:12px}`。
    private static let rowIconWidth: CGFloat = 20
    private static let addressBadgeSize: CGFloat = 26
    private static let addressThreadHeight: CGFloat = 16
    private static let addressThreadInset: CGFloat = 12
    /// `.amt .cur{margin-right:3px}`。
    private static let amountCurrencyGap: CGFloat = 3
    /// `.l3c{margin-top:2px}` / `.more{margin-top:2px}` / `.dchips{margin-top:4px}`。
    private static let lineGap: CGFloat = 2

    // MARK: - Body

    public var body: some View {
        // T778：按设计稿 `~/.dsh/evidence/T769/src/t769_review.py`（`review_inner`）1:1 重排：
        //   `top_chrome` 之后是 `.content` → **细 Route Thread** → **一张主卡**
        //   （地址块 + `.hr` + Order details 都在同一张 `.card` 里）→ **金额卡**（`.card.amtcard`，
        //   `margin-top:12px`）。不再用「3 个段标题 + 3 张独立 AppInsetGroupedSection」——
        //   那是真 iOS 净空 −109pt 的根因（多出约 200pt）。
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

    /// `.rsb`（t769_base.py 逐字）：
    ///   `.rsb{height:35px}`；`.rail{left:16.666%;right:16.666%;top:5px;height:2px;background:var(--brand)}`
    ///   `.st{width:33.333%;display:flex;flex-direction:column;align-items:center;gap:5px}`
    ///   `.dot{width:12px;height:12px;border-radius:50%}`；
    ///   `.cur .dot{background:var(--brand);box-shadow:0 0 0 4px var(--soft)}`；
    ///   `.done .dot{background:var(--brand)}`；`.todo .dot{border:2px solid var(--dim)}`
    ///   `.slab{font-size:13px;line-height:18px;font-weight:500;color:var(--ink3)}`
    ///   `.cur .slab{font-weight:600;color:var(--ink)}`；`.done .slab{color:var(--ink2)}`
    ///
    /// 设计稿 Review 帧（cur=3）从左到右：`Review`(当前) / `Parcel` / `Schedule`
    /// （见 `review-final-light.png`）。文案走已有键：`send.review.title` / `send.parcel.title` / `send.time.title`。
    private var routeThread: some View {
        ZStack(alignment: .top) {
            GeometryReader { proxy in
                let inset = proxy.size.width / 6
                Rectangle()
                    .fill(AppColor.primary)
                    .frame(width: proxy.size.width - inset * 2, height: AppStroke.hairline * 2)
                    .offset(x: inset, y: Self.threadDot / 2 - AppStroke.hairline)
            }
            // T781（设计 T780 裁定：源码顺序对、PNG 错 —— PNG 的 `.rail` 参与 `:nth-of-type`
            // 导致整体错位一格，设计已修并重导出）：三步从左到右 **Parcel → Schedule → Review**，
            // 当前步 Review 在最右（`Step 3 of 3` 语义 / T767 全流程一致 / DESIGN-SYSTEM §8）。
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
                .fill(AppColor.primary)
                .frame(width: Self.threadDot, height: Self.threadDot)
                .background {
                    if state == .current {
                        // `.cur .dot{box-shadow:0 0 0 4px var(--soft)}` → 12 + 4×2 = 20pt 光环
                        Circle()
                            .fill(AppColor.primaryContainer)
                            .frame(width: Self.threadDot + AppSpacing.sm, height: Self.threadDot + AppSpacing.sm)
                    }
                }
                .frame(height: Self.threadDot)
            Text(label)
                .font(AppFont.footnote.weight(state == .current ? .semibold : .medium))
                .foregroundStyle(state == .current ? AppColor.textPrimary : AppColor.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 主卡：地址 + `.hr` + Order details（设计稿 `<section class="card">`）

    /// `.card{background:var(--surface);border-radius:16px;padding:16px}`：
    ///   `addr_block()` + `<div class="hr"></div>`（`.hr{height:1px;background:var(--line);margin:14px 0}`）
    ///   + `details_b()`（卡内 `.sectitle` 「Order details」）。
    private var mainCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            addressBlock
            Rectangle()
                .fill(AppColor.border)
                .frame(height: AppStroke.hairline)
                .padding(.vertical, Self.cardSeparatorGap)
                .accessibilityHidden(true)
            orderDetailsBlock
        }
        .padding(Self.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous).fill(AppColor.surface)
        }
    }

    // MARK: - ① 地址块（卡内，无独立段标题）

    /// `.addr{padding:2px 0}`，两侧 `_srow`，中间 `.vth`。
    private var addressBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(draft.route.enumerated()), id: \.element.id) { index, item in
                if index > 0 { addressThread }
                addressRow(item)
            }
        }
        .padding(.vertical, Self.lineGap)
    }

    /// `.vth{height:16px;margin-left:12px;border-left:2px dotted var(--dim);width:0}`
    private var addressThread: some View {
        Path { path in
            path.move(to: CGPoint(x: 1, y: 0))
            path.addLine(to: CGPoint(x: 1, y: 16))
        }
        .stroke(AppColor.primaryBorderSoft, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.01, 6]))
        .frame(width: 2, height: Self.addressThreadHeight)
        .padding(.leading, Self.addressThreadInset)
        .accessibilityHidden(true)
    }

    /// `.srow{display:flex;align-items:center;gap:11px}`：
    ///   圆标 26pt（`.badge{width:26px;height:26px;font-size:13px;font-weight:700}`；
    ///   `.badge.p{background:var(--soft);color:var(--brand)}`、`.badge.d{background:var(--brand);color:#FFFFFF}`）
    ///   + `.atxt`：`.l1{font-size:17px;font-weight:600;line-height:22px}` 单行省略；
    ///     `.l2{font-size:13px;font-weight:400;line-height:18px;color:var(--ink2)}`；
    ///     `.l3c{margin-top:2px;font-size:13px;line-height:18px;font-weight:400;color:var(--ink2)}` 单行省略。
    private func addressRow(_ item: SendReviewItem) -> some View {
        let isPickup = item.id == "pickup"
        let contact = isPickup ? draft.senderContact : draft.recipientContact

        return HStack(alignment: .center, spacing: Self.addressIconGap) {
            addressBadge(letter: addressLetter(for: item), isPickup: isPickup)
                .fixedSize()
                .layoutPriority(0)

            VStack(alignment: .leading, spacing: 0) {
                Text(item.value)
                    .font(AppFont.headline)                 // 17/600（`.l1`）
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)

                if let region = trimmed(item.detail) {
                    Text(region)
                        .font(AppFont.footnote)             // 13/400 `--ink2`
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }

                if let contact = trimmed(contact) {
                    Text(contact)
                        .font(AppFont.footnote)             // 13/400 `--ink2`
                        .foregroundStyle(AppColor.textSecondary)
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

    /// 圆标字母：pickup → `P`、dropoff → `D`；其它 id 取 label 首字母（不崩）。
    private func addressLetter(for item: SendReviewItem) -> String {
        switch item.id {
        case "pickup": return "P"
        case "dropoff": return "D"
        default: return String(item.label.prefix(1)).uppercased()
        }
    }

    /// 26pt 圆标：P 用 `primaryContainer`（≈`--soft`）+ `primary` 字；D 用 `primary` 实底 + `onPrimary` 字；13/700。
    private func addressBadge(letter: String, isPickup: Bool) -> some View {
        Text(letter)
            .font(AppFont.footnote.weight(.bold))
            .foregroundStyle(isPickup ? AppColor.primary : AppColor.onPrimary)
            .frame(width: Self.addressBadgeSize, height: Self.addressBadgeSize)
            .background {
                Circle().fill(isPickup ? AppColor.primaryContainer : AppColor.primary)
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

    /// T772：Note 展开态（`More ⌄` 可点 → 页内展开全文；再点 `Less ⌃` 收起）。
    @State private var isNoteExpanded = false

    /// `.sectitle{font-size:13px;line-height:18px;font-weight:600;color:var(--ink2);margin-bottom:6px}`
    /// + `.drow{padding:4px 0}` 四行（Item / Note / Send as / Pickup）。
    private var orderDetailsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(SendReviewCopy.sectionOrder)
                .font(AppFont.footnote.weight(.semibold))
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Self.sectionTitleGap)
                .accessibilityAddTraits(.isHeader)

            ForEach(detailRows) { row in
                if row.id == "note" {
                    noteDetailRow(row)
                        .padding(.vertical, Self.detailRowGap)
                } else {
                    // T772（设计稿 T769 review-final）：行首 20pt 图标（`symbol`）+
                    // label 13/400 secondary + 值 17/600 primary 右对齐；Item 值下方 3 个 chip 胶囊。
                    // T778：`.dv:not(.noteval){white-space:nowrap;overflow:hidden;text-overflow:ellipsis}`
                    AppKeyValueRow(
                        label: row.label,
                        value: row.value,
                        subvalue: row.subvalue,
                        symbol: row.symbol,
                        chips: row.chips
                    )
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.vertical, Self.detailRowGap)
                }
            }
        }
    }

    /// T772/T778：Note 行 —— 设计稿 `row_note(collapsed=True)`：
    /// 图标 + label `Note` + 值 17/600 `noteval`、2 行 clamp + 尾部省略；
    /// 长备注（>44 字）右侧出现绿色 `More` + `⌄`（**可点**展开全文，再点 `Less ⌃` 收起）。
    @ViewBuilder
    private func noteDetailRow(_ row: DetailRow) -> some View {
        HStack(alignment: .top, spacing: Self.rowIconGap) {
            Image(systemName: row.symbol ?? AppIcon.Cargo.documents)
                .font(AppFont.title)
                .foregroundStyle(AppColor.textSecondary)
                .frame(width: Self.rowIconWidth, alignment: .center)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Self.lineGap) {
                HStack(alignment: .firstTextBaseline, spacing: Self.rowIconGap) {
                    Text(row.label)
                        .font(AppFont.footnote)
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: Self.rowIconGap)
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
                      symbol: AppIcon.Cargo.documents),
            DetailRow(id: "sendAs", label: SendReviewCopy.sendAs, value: draft.serviceMode?.title ?? "—",
                      symbol: AppIcon.Cargo.box),
            DetailRow(id: "pickup", label: SendReviewCopy.pickup, value: pickupText,
                      symbol: AppIcon.Field.clock),
        ]
    }

    // MARK: - ③ 金额卡（设计稿 `.card.amtcard`，margin-top 12）

    /// `.card` + `.amtcard{margin-top:12px}`：
    ///   `.eyebrow{font-size:13px;line-height:18px;font-weight:600;color:var(--brand)}` 在卡内；
    ///   `.amtrow{display:flex;align-items:center;justify-content:space-between;margin-top:6px}`
    ///   `.amt{font-size:34px;font-weight:700}` + `.cur` 20/600；`.stepper{gap:8px}` + `.rb` 44pt；
    ///   `.cap{font-size:13px;line-height:18px;color:var(--ink2);margin-top:8px}`。
    private var amountCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(SendReviewCopy.sectionAmount)
                .font(AppFont.footnote.weight(.semibold))
                .foregroundStyle(AppColor.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .center, spacing: 0) {
                amountHeroText
                Spacer(minLength: AppSpacing.sm)
                HStack(spacing: Self.stepperGap) {
                    AmountStepButton(symbol: "minus", label: SendReviewCopy.amountDecrease) { adjustAmount(by: -1) }
                    AmountStepButton(symbol: "plus", label: SendReviewCopy.amountIncrease) { adjustAmount(by: 1) }
                }
            }
            .padding(.top, Self.amountRowGap)
            .opacity(amountRM == nil ? 0.4 : 1)

            Text(amountFootnote)
                .font(AppFont.footnote)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Self.amountCapGap)
        }
        .padding(Self.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous).fill(AppColor.surface)
        }
    }

    /// 设计稿 `.amt`：`RM` 20/600 + 数字 34/700；无推荐值 → `—`。
    @ViewBuilder
    private var amountHeroText: some View {
        let text = SendReviewAmount.displayText(amountRM)
        if amountRM != nil, text.hasPrefix("RM ") {
            HStack(alignment: .firstTextBaseline, spacing: Self.amountCurrencyGap) {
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

    /// 金额卡 `.cap` 说明。有推荐值时带 `Suggested RM<n>`（既有口径），无推荐值只剩现金结算句。
    private var amountFootnote: String {
        guard let suggestedLine else { return SendReviewCopy.amountCashNote }
        return "\(SendReviewCopy.amountCashNote) · \(suggestedLine)"
    }

    /// `Suggested RM 20 · You can adjust the amount`（有推荐值才有；调整后仍提示原推荐值）。
    private var suggestedLine: String? {
        guard let recommended = draft.recommendedAmount else { return nil }
        let suggested = L10n.text(
            "send.review.amount.suggested",
            [SendReviewAmount.displayText(recommended)]
        )
        return "\(suggested) · \(SendReviewCopy.amountAdjust)"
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
            // T785：删掉 `Step 3 of 3` 副标题（用户反馈「这个 step 提示就不要了，没必要留着」）。
            // 步骤进度已由顶部 Route Thread 的三个圆点 + 标签表达，文字重复且占一行高度。
            // 无障碍标签（routeThread 的 accessibilityLabel）仍保留完整语义，读屏用户不受影响。
            subtitle: nil,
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
