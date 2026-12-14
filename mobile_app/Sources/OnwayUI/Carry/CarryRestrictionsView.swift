// OnwayUI —— C3 承运：货物限制与发布
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页做什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 承运流程最后一步：声明「我只接什么货」，然后发布路线。
//
// ─────────────────────────────────────────────────────────────────
// 互斥逻辑（本页唯一真正复杂的部分）
// ─────────────────────────────────────────────────────────────────
// `No restrictions` 与其余三项互斥：
//
//   · 勾上「不限制」  → 其余三项置灰 + 不可勾选，且**已勾上的全部清掉**
//   · 取消「不限制」  → 其余三项恢复可选
//
// 两个方向都要正确。历史上这类逻辑最常见的 bug 是只做了「勾上时禁用」，
// 忘了「取消时恢复」，于是取消之后再也点不动。
//
// 这段逻辑抽在 `CarryRestrictionsDraft` 里，是纯值类型 —— 可以单测，
// 不依赖界面。
//
// 视觉细节一律走 token；本文件不写裸数值与裸字符串。

import SwiftUI
import OnwayUIKit

// MARK: - 限制项

/// 三个具体限制 + 「其他」+ 一个互斥的「不限制」。
///
/// 与后端口径（`docs/backend/10-data-dictionary.md` §5）：`restrictionTags` 只有
/// SMALL_CARGO / COLD_CHAIN / NO_FRAGILE 三值，「不限制」对应空数组而非 tag；
/// 「其他」备注在服务端暂无字段（T415），仅进草稿不提交，不伪造 tags 值。
public enum CarryRestriction: String, CaseIterable, Hashable, Sendable {
    case smallCargo
    case coldChain
    case noFragile
    case other
    case noLimit

    var titleKey: String {
        switch self {
        case .smallCargo: return "carry.restrictions.smallCargo"
        case .coldChain:  return "carry.restrictions.coldChain"
        case .noFragile:  return "carry.restrictions.noFragile"
        case .other:      return "carry.restrictions.other"
        case .noLimit:    return "carry.restrictions.noLimit"
        }
    }

    /// 「不限制」是互斥项，其余三项是普通项。
    var isExclusive: Bool { self == .noLimit }

    /// 普通项（不含「不限制」）。
    static var concrete: [CarryRestriction] {
        allCases.filter { !$0.isExclusive }
    }
}

// MARK: - 草稿

/// C3 的输入状态。
///
/// **所有互斥规则都写在这个值类型里** —— 界面只负责调 `toggle(_:)`，
/// 不需要自己判断「现在能不能点」。
public struct CarryRestrictionsDraft: Equatable, Sendable {

    /// 已选中的项。`.noLimit` 与其余项（含 `.other`）不会同时存在。
    public private(set) var selected: Set<CarryRestriction>
    /// 是否参与拼单。
    public var sharedDelivery: Bool
    /// 「其他」备注原文。仅草稿：服务端 `restrictionTags` 暂无对应字段（字典 §5），不提交。
    public var otherNote: String
    /// 可用容量摘要（上一步带过来的只读回显）。
    public let capacitySummary: String

    public init(
        selected: Set<CarryRestriction> = [],
        sharedDelivery: Bool = true,
        otherNote: String = "",
        capacitySummary: String = ""
    ) {
        self.selected = Self.normalized(selected)
        self.sharedDelivery = sharedDelivery
        // 不限制开启时备注不保留：与「什么都接」矛盾，且切回时不该冒出旧字。
        self.otherNote = selected.contains(.noLimit) ? "" : otherNote
        self.capacitySummary = capacitySummary
    }

    /// 保持「不限制」独占：一旦它出现，其余项全部剔除。
    ///
    /// 为什么在 init 里也归一化：外部可能直接传一个 `[.coldChain, .noLimit]`
    /// 进来（比如从持久化恢复）。不归一化就会造出一个 UI 表达不了的非法态，
    /// 之后无论怎么渲染都不对。
    private static func normalized(_ input: Set<CarryRestriction>) -> Set<CarryRestriction> {
        guard input.contains(.noLimit) else { return input }
        return [.noLimit]
    }

    /// 「不限制」当前是否开启。
    public var isUnlimited: Bool { selected.contains(.noLimit) }

    /// 某一项现在可不可以点。
    ///
    /// 「不限制」永远可点（它是取消互斥状态的唯一出口）；
    /// 其余项在「不限制」开启时不可点。
    public func isEnabled(_ item: CarryRestriction) -> Bool {
        item.isExclusive || !isUnlimited
    }

    /// 某一项当前是否勾选。
    public func isOn(_ item: CarryRestriction) -> Bool {
        selected.contains(item)
    }

    /// 切换某一项。**互斥规则全在这里**。
    public mutating func toggle(_ item: CarryRestriction) {
        guard isEnabled(item) else { return }

        if item.isExclusive {
            if selected.contains(item) {
                // 取消「不限制」→ 其余项恢复可选（它们本来就是空的）
                selected.remove(item)
            } else {
                // 勾上「不限制」→ 清掉其余全部（含「其他」），只留它一个；备注同步清空
                selected = [item]
                otherNote = ""
            }
            return
        }

        if selected.contains(item) {
            selected.remove(item)
        } else {
            selected.insert(item)
        }
    }

    /// 已选项的数量（用于页面上的计数）。
    public var selectedCount: Int { selected.count }

    /// 提交前的拦截项。空选允许（等于什么都接）；但勾了「其他」必须写清备注，
    /// 只勾不写等于把限制丢了——行内标「请填写其他限制说明」。
    public func validate() -> String? {
        if selected.contains(.other),
           otherNote.trimmingCharacters(in: .whitespaces).isEmpty {
            return CarryRestrictionsCopy.errorOtherNoteRequired
        }
        return nil
    }
}

// MARK: - 文案（唯一来源）

public enum CarryRestrictionsCopy {

    public static var title: String { L10n.text("carry.restrictions.title") }
    public static var subtitle: String { L10n.text("carry.restrictions.subtitle") }

    public static var noLimitHint: String { L10n.text("carry.restrictions.noLimitHint") }
    public static var selectedCount: String { L10n.text("carry.restrictions.selectedCount") }
    public static var sharedDelivery: String {
        L10n.text("carry.restrictions.sharedDelivery")
    }
    public static var capacitySummary: String {
        L10n.text("carry.restrictions.capacitySummary")
    }

    public static var otherNoteLabel: String { L10n.text("carry.restrictions.otherNote.label") }
    public static var otherNotePlaceholder: String {
        L10n.text("carry.restrictions.otherNote.placeholder")
    }
    public static var errorOtherNoteRequired: String {
        L10n.text("carry.restrictions.error.otherNoteRequired")
    }

    public static var publish: String { L10n.text("carry.restrictions.publish") }
    public static var publishing: String { L10n.text("carry.restrictions.publishing") }
}

// MARK: - 内容层

/// C3 的全部视觉内容。**不含导航与滚动容器**（同一拆法）。
public struct CarryRestrictionsContent: View {

    @Binding private var draft: CarryRestrictionsDraft
    private let isPublishing: Bool
    private let onPublish: (CarryRestrictionsDraft) -> Void

    public init(
        draft: Binding<CarryRestrictionsDraft>,
        isPublishing: Bool = false,
        onPublish: @escaping (CarryRestrictionsDraft) -> Void = { _ in }
    ) {
        self._draft = draft
        self.isPublishing = isPublishing
        self.onPublish = onPublish
    }

    public init(
        initial: CarryRestrictionsDraft = CarryRestrictionsDraft(),
        isPublishing: Bool = false,
        onPublish: @escaping (CarryRestrictionsDraft) -> Void = { _ in }
    ) {
        self.init(draft: .constant(initial), isPublishing: isPublishing, onPublish: onPublish)
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T481 四步化：第 4 步复核（限制+发布）。
            AppStepBar(current: 4, total: 4)

            restrictionsList
            countLine
            sharedDeliveryToggle
            capacityLine
            publishButton
        }
    }

    // MARK: - 多选列表

    private var restrictionsList: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(CarryRestriction.allCases.enumerated()), id: \.element) {
                    index, item in
                    if index > 0 { AppFormDivider() }
                    restrictionRow(item)
                    if item == .other && draft.isOn(.other) {
                        otherNoteField
                    }
                }
            }
        }
    }

    /// 「其他」备注：勾选后才出现；不限制开启时整行禁用（勾选随互斥清除，此处不会到达）。
    private var otherNoteField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            AppTextField(
                label: CarryRestrictionsCopy.otherNoteLabel,
                text: $draft.otherNote,
                errorMessage: draft.validate(),
                placeholder: CarryRestrictionsCopy.otherNotePlaceholder
            )
        }
        .padding(.top, AppSpacing.xs)
        .padding(.bottom, AppSpacing.md)
    }

    private func restrictionRow(_ item: CarryRestriction) -> some View {
        let on = draft.isOn(item)
        let enabled = draft.isEnabled(item)
        return Toggle(
            isOn: Binding(
                get: { on },
                set: { _ in draft.toggle(item) }
            )
        ) {
            Text(L10n.text(item.titleKey))
                .font(AppFont.body)
                .foregroundStyle(enabled ? AppColor.textPrimary : AppColor.textDisabled)
        }
        .tint(AppColor.primary)
        .disabled(!enabled)
        .padding(.vertical, AppSpacing.md)
        .accessibilityLabel(L10n.text(item.titleKey))
    }

    // MARK: - 已选计数 / 提示

    private var countLine: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.xs) {
                Text(CarryRestrictionsCopy.selectedCount)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                Text("\(draft.selectedCount)")
                    .font(AppFont.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.textPrimary)
            }
            if draft.isUnlimited {
                Text(CarryRestrictionsCopy.noLimitHint)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }
        }
    }

    // MARK: - 拼单开关

    private var sharedDeliveryToggle: some View {
        CardContainer {
            Toggle(isOn: $draft.sharedDelivery) {
                Text(CarryRestrictionsCopy.sharedDelivery)
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textPrimary)
            }
            .tint(AppColor.primary)
            .padding(.vertical, AppSpacing.sm)
            .accessibilityLabel(CarryRestrictionsCopy.sharedDelivery)
        }
    }

    // MARK: - 容量摘要

    @ViewBuilder
    private var capacityLine: some View {
        if !draft.capacitySummary.isEmpty {
            HStack(spacing: AppSpacing.xs) {
                Text(CarryRestrictionsCopy.capacitySummary)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                Text(draft.capacitySummary)
                    .font(AppFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.textPrimary)
                Spacer()
            }
        }
    }

    // MARK: - 发布

    private var publishButton: some View {
        AppButton(
            isPublishing ? CarryRestrictionsCopy.publishing : CarryRestrictionsCopy.publish,
            style: .primary,
            isLoading: isPublishing
        ) {
            onPublish(draft)
        }
        .disabled(isPublishing || draft.validate() != nil)
    }
}

// MARK: - 外壳

public struct CarryRestrictionsView: View {

    @State private var draft: CarryRestrictionsDraft
    private let isPublishing: Bool
    private let onPublish: (CarryRestrictionsDraft) -> Void

    public init(
        initial: CarryRestrictionsDraft = CarryRestrictionsDraft(),
        isPublishing: Bool = false,
        onPublish: @escaping (CarryRestrictionsDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initial)
        self.isPublishing = isPublishing
        self.onPublish = onPublish
    }

    public var body: some View {
        AppScreen(
            title: CarryRestrictionsCopy.title,
            subtitle: CarryRestrictionsCopy.subtitle
        ) {
            CarryRestrictionsContent(
                draft: $draft,
                isPublishing: isPublishing,
                onPublish: onPublish
            )
        }
    }
}

// MARK: - Previews

#Preview("C3 Restrictions") {
    CarryRestrictionsView()
}

#Preview("C3 Restrictions · 不限制") {
    CarryRestrictionsView(
        initial: CarryRestrictionsDraft(
            selected: [.noLimit],
            capacitySummary: "1.5–2.0t · side door"
        )
    )
}
