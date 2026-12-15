// OnwayUI —— B4 寄件：核对与提交
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页做什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 寄件流程第四步（最后一步）：把前三步收的东西摊给用户看一眼，然后提交。
//
// ─────────────────────────────────────────────────────────────────
// SCREENS B4 的两条禁止项（本文件必须守住）
// ─────────────────────────────────────────────────────────────────
//   1. 价格区**只**写 `Suggested price` + `Paid in cash on delivery`
//   2. **不出现** `Pay` / `Checkout` / `Total due` / 任何付款按钮
//
// 这两条是产品底线：Onway 不经手钱，显示一个「立即支付」会让用户以为能在线付。
//
// ─────────────────────────────────────────────────────────────────
// 提交行为
// ─────────────────────────────────────────────────────────────────
// 点 `Submit request` **只调 `onSubmit` 闭包，不发真网络请求** —— 后端还没接。
// 提交中的 loading 由外部状态驱动（`isSubmitting`），本页不自己管网络。
//
// 视觉细节一律走 token；本文件不写裸数值与裸字符串。

import SwiftUI
import OnwayUIKit

// MARK: - 汇总项

/// 复核页的一行「标签 / 值」。
public struct SendReviewItem: Identifiable, Equatable, Sendable {

    public let id: String
    public let label: String
    public let value: String
    /// 行首图标（AppIcon 命名）。复核紧凑行走 AppFormRow.compact（T632），
    /// 图标是该组件的必填槽；组装方按语义传（取件 pin / 送达旗 / 时间钟 / 货物盒），
    /// 默认 parcel 兜底——只为保既有调用（快照/预览）不改签名。
    public let icon: String

    public init(id: String, label: String, value: String, icon: String = AppIcon.Field.parcel) {
        self.id = id
        self.label = label
        self.value = value
        self.icon = icon
    }
}

// MARK: - 草稿

/// B4 的汇总数据。由前三步拼出来，本页只读。
public struct SendReviewDraft: Equatable, Sendable {

    public let route: [SendReviewItem]
    public let when: [SendReviewItem]
    public let cargo: [SendReviewItem]
    /// 寄件人（T632 一屏版双方块）。`nil` = 无数据，整块不渲染（不造数）；
    /// 数据由 HomeView 从现有草稿/详情拼，拼不到就留 nil。
    public let sender: PartyBrief?
    /// 承运方。`nil` = 整块不渲染（口径同 B9/AppPartyPairRow：不画占位）。
    public let carrier: PartyBrief?

    public init(
        route: [SendReviewItem] = [],
        when: [SendReviewItem] = [],
        cargo: [SendReviewItem] = [],
        sender: PartyBrief? = nil,
        carrier: PartyBrief? = nil
    ) {
        self.route = route
        self.when = when
        self.cargo = cargo
        self.sender = sender
        self.carrier = carrier
    }

    /// 三段都空时不该走到这一页 —— 给调用方一个显式判断。
    public var isEmpty: Bool {
        route.isEmpty && when.isEmpty && cargo.isEmpty
    }
}

// MARK: - 文案（唯一来源）

public enum SendReviewCopy {

    public static var title: String { L10n.text("send.review.title") }
    public static var subtitle: String { L10n.text("send.review.subtitle") }

    public static var sectionRoute: String { L10n.text("send.review.sectionRoute") }
    public static var sectionWhen: String { L10n.text("send.review.sectionWhen") }
    public static var sectionCargo: String { L10n.text("send.review.sectionCargo") }

    public static var priceLabel: String { L10n.text("send.review.priceLabel") }
    public static var priceNote: String { L10n.text("send.review.priceNote") }

    public static var submit: String { L10n.text("send.review.submit") }
    public static var submitting: String { L10n.text("send.review.submitting") }
    /// 编辑已有寄件单时的主按钮（T425）。只在 `SendReviewMode.edit` 显示。
    public static var saveChanges: String { L10n.text("send.review.saveChanges") }
}

/// B4 两种用途（T425）：新建寄件 / 编辑已有寄件单。
///
/// `.edit` 只改主按钮文案（Save changes），仍然只调 `onSubmit` 回调、不发请求——
/// 后端本期没有编辑接口（U-2：`docs/backend/02-delivery-create.md:13` 无
/// `PUT/PATCH /delivery-requests/{id}`，`:232` 定稿本期无编辑接口），
/// 所以保存只是退栈回详情，不写新单号、不建单。
public enum SendReviewMode {
    case create
    case edit
}

// MARK: - 内容层

/// B4 的全部视觉内容。**不含导航与滚动容器**（同一拆法）。
public struct SendReviewContent: View {

    private let draft: SendReviewDraft
    private let suggestedPrice: String

    public init(
        draft: SendReviewDraft,
        suggestedPrice: String
    ) {
        self.draft = draft
        self.suggestedPrice = suggestedPrice
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppStepBar(current: 4, total: 4)

            // 双方块（T632 一屏版）：有 sender 数据才渲染，整块跟随数据走；
            // carrier 为 nil 时组件只画单格（不留空位）。
            if let sender = draft.sender {
                CardContainer {
                    AppPartyPairRow(sender: sender, carrier: draft.carrier)
                }
            }

            if !draft.route.isEmpty {
                section(SendReviewCopy.sectionRoute, items: draft.route)
            }
            if !draft.when.isEmpty {
                section(SendReviewCopy.sectionWhen, items: draft.when)
            }
            if !draft.cargo.isEmpty {
                section(SendReviewCopy.sectionCargo, items: draft.cargo)
            }

            priceBlock
            // 主按钮在外壳 footer（T632，同 B1/footer 口径），不在内容流。
        }
    }

    // MARK: - 分段

    private func section(_ title: String, items: [SendReviewItem]) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)

            CardContainer {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { AppFormDivider() }
                        row(item)
                    }
                }
            }
        }
    }

    /// 复核紧凑行（T632）：走 AppFormRow.compact（44，与 T631 定版同口径）。
    /// 标签在上、值在下——与旧左右排手搓行形态不同，这是定版差异（卡面允许）。
    private func row(_ item: SendReviewItem) -> some View {
        AppFormRow(icon: item.icon, label: item.label, rowHeight: .compact) {
            Text(item.value)
                .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 价格

    /// 价格区（T632 改 dock）：标签在上、金额居中大字。
    /// **只有**建议价 + 现金说明两句（产品底线不变）：label 合成一行
    /// 「Suggested price · Paid in cash on delivery」（T631 dock 基线同拼法）。
    /// 没有按钮、没有 Pay / Checkout。
    private var priceBlock: some View {
        CardContainer {
            AppPriceDock(
                label: "\(SendReviewCopy.priceLabel) · \(SendReviewCopy.priceNote)",
                amountText: suggestedPrice
            )
        }
    }

    // 提交按钮已迁外壳 footer（T632）：文案/loading/disabled 由外壳渲染，
    // 与此处删除前的 submitButton 逐行等价。
}

// MARK: - 外壳

public struct SendReviewView: View {

    private let draft: SendReviewDraft
    private let suggestedPrice: String
    private let isSubmitting: Bool
    private let mode: SendReviewMode
    private let onSubmit: () -> Void

    public init(
        draft: SendReviewDraft,
        suggestedPrice: String,
        isSubmitting: Bool = false,
        mode: SendReviewMode = .create,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.draft = draft
        self.suggestedPrice = suggestedPrice
        self.isSubmitting = isSubmitting
        self.mode = mode
        self.onSubmit = onSubmit
    }

    public var body: some View {
        AppScreen(
            title: SendReviewCopy.title,
            subtitle: SendReviewCopy.subtitle,
            content: {
                SendReviewContent(
                    draft: draft,
                    suggestedPrice: suggestedPrice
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

#Preview("B4 Review") {
    SendReviewView(
        draft: SendReviewDraft(
            route: [
                .init(id: "pickup", label: "Pickup", value: "Subang Jaya"),
                .init(id: "dropoff", label: "Drop-off", value: "Kuala Lumpur"),
            ],
            when: [.init(id: "when", label: "When", value: "Today 15:00")],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Small parcel · 2 kg")]
        ),
        suggestedPrice: "RM 18.00"
    )
}
