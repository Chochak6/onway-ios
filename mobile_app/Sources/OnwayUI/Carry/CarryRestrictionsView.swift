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

// MARK: - 复核摘要（T558）

/// 第 4 步复核区展示的关键信息：**只读**，由装配层从路线草稿传进来。
///
/// 为什么在这里定义而不是复用 `CarryRouteDraft`：
/// 复核区只需要「展示用的几行字」，不需要草稿的编辑能力与校验逻辑。
/// 传一个窄类型进来，视图就不会误以为它能改路线 —— 这也让快照测试
/// 可以只构造这几行字，不用凑一份完整草稿。
///
/// 各字段为 `nil` 表示该步还没填（例如用户直接从流程里跳过）：
/// 那时**整行不渲染**，不显示占位符冒充「已填」。
public struct CarryPublishSummary: Equatable, Sendable {

    public let origin: String?
    public let destination: String?
    public let departure: String?
    public let arrival: String?
    public let capacity: String?
    /// 「可带」摘要行（T659）：第 2 步草稿的已填项拼串；全空 = nil（整行不渲染）。
    public let canCarry: String?

    public init(
        origin: String? = nil,
        destination: String? = nil,
        departure: String? = nil,
        arrival: String? = nil,
        capacity: String? = nil,
        canCarry: String? = nil
    ) {
        self.origin = origin
        self.destination = destination
        self.departure = departure
        self.arrival = arrival
        self.capacity = capacity
        self.canCarry = canCarry
    }

    /// 六条全空 = 没有可复核的内容，整块不渲染。
    var isEmpty: Bool {
        [origin, destination, departure, arrival, capacity, canCarry]
            .allSatisfy { $0?.isEmpty ?? true }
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
    /// 发布人本人显示名（T632 双方块 Sender 格）。
    public static var youLabel: String { L10n.text("carry.restrictions.you") }
    public static var publishing: String { L10n.text("carry.restrictions.publishing") }

    // MARK: 复核区与成功反馈（T558）

    /// 复核区标题：复用承运首页的「发布路线」标题（同一件事的同一个说法）。
    public static var reviewTitle: String { L10n.text("carry.home.publishRouteTitle") }

    /// 各行的标签一律复用路线页已定稿的键，不新造同义词。
    public static var originLabel: String { L10n.text("carry.route.origin.label") }
    public static var destinationLabel: String { L10n.text("carry.route.destination.label") }
    public static var departureLabel: String { L10n.text("carry.route.departure.label") }
    public static var arrivalLabel: String { L10n.text("carry.route.arrival.label") }

    /// 「已发布」成功反馈：复用订单时间线里同语义的既有键（Published / 已发布），
    /// 不新增 key —— 同一状态全站只应该有一个说法。
    public static var published: String { L10n.text("order.detail.milestone.published") }

    /// 「可带」复核行标签（T659）：第 2 步草稿的声明摘要，复用第 2 步页标题键
    /// `carry.canCarry.title`（What can you carry? / 你能带什么？）——
    /// 与内容行（尺寸/重量/物品拼串）区分，不与「可用容量」混用。
    public static var canCarryLabel: String { L10n.text("carry.canCarry.title") }
}

// MARK: - 内容层

/// C3 的全部视觉内容。**不含导航与滚动容器**（同一拆法）。
public struct CarryRestrictionsContent: View {

    @Binding private var draft: CarryRestrictionsDraft
    private let isPublishing: Bool
    private let summary: CarryPublishSummary?
    /// 复核双方块（T632）：发布人本人（标 You）与承运方。
    /// sender = nil 整块不渲染；carrier = nil 只画单格（不留空位）。
    private let sender: PartyBrief?
    private let carrier: PartyBrief?

    /// 发布失败提示（T579）：装配层回填，非 nil 时留页展示错误横幅。
    /// 成功横幅只在成功后出现；失败不锁死按钮，用户改完可再点重试。
    private let publishErrorMessage: String?
    private let onPublish: (CarryRestrictionsDraft) -> Void

    /// 本页是否已经成功发布过（T558）。
    ///
    /// 与 `isPublishing` 分工不同：
    /// - `isPublishing` 由**装配层**控制（请求在飞），它 disable 按钮；
    /// - `publishSucceeded` 是**本页自己的**结果态，用来把「发布成功」这件事
    ///   显示出来，而不是闪回上一页当作什么都没发生。
    ///
    /// 一旦成功就**不再接受点击**（按钮换成禁用态 + 横幅），
    /// 这是连点防护的第二道闸：即使装配层没来得及把 `isPublishing` 置真，
    /// 这里也已经拦住第二次。
    /// 成功态的外部绑定（可选）。
    ///
    /// 默认 `nil` → 用本页自己的 `@State`。允许外部注入有两个真实用途：
    /// · 快照/预览要拍「已发布」这一态，必须能直接构造；
    /// · 装配层若将来在返回重进时想恢复「刚发布过」的提示，也有地方接。
    private let externalSucceeded: Binding<Bool>?

    @State private var internalSucceeded = false

    /// 当前是否已发布成功：优先外部绑定，否则用内部状态。
    private var publishSucceeded: Bool {
        externalSucceeded?.wrappedValue ?? internalSucceeded
    }

    private func markSucceeded() {
        if let externalSucceeded {
            externalSucceeded.wrappedValue = true
        } else {
            internalSucceeded = true
        }
    }

    public init(
        draft: Binding<CarryRestrictionsDraft>,
        isPublishing: Bool = false,
        summary: CarryPublishSummary? = nil,
        publishSucceeded: Binding<Bool>? = nil,
        errorMessage: String? = nil,
        sender: PartyBrief? = nil,
        carrier: PartyBrief? = nil,
        onPublish: @escaping (CarryRestrictionsDraft) -> Void = { _ in }
    ) {
        self._draft = draft
        self.isPublishing = isPublishing
        self.summary = summary
        self.publishErrorMessage = errorMessage
        self.externalSucceeded = publishSucceeded
        self.sender = sender
        self.carrier = carrier
        self.onPublish = onPublish
    }

    public init(
        initial: CarryRestrictionsDraft = CarryRestrictionsDraft(),
        isPublishing: Bool = false,
        summary: CarryPublishSummary? = nil,
        publishSucceeded: Binding<Bool>? = nil,
        errorMessage: String? = nil,
        sender: PartyBrief? = nil,
        carrier: PartyBrief? = nil,
        onPublish: @escaping (CarryRestrictionsDraft) -> Void = { _ in }
    ) {
        self.init(
            draft: .constant(initial),
            isPublishing: isPublishing,
            summary: summary,
            publishSucceeded: publishSucceeded,
            errorMessage: errorMessage,
            sender: sender,
            carrier: carrier,
            onPublish: onPublish
        )
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // 五步化（T659）：复核是承运第 5 步（原四步尾步顺延）。
            AppStepBar(current: 5, total: 5)

            partyBlock
            reviewSection
            restrictionsList
            countLine
            sharedDeliveryToggle
            capacityLine
            successBanner
            errorBanner
            publishButton
        }
    }

    // MARK: - 双方块（T632 一屏版）

    /// 发布人 + 承运方同行块。有 sender 才渲染；carrier 缺省只画单格。
    /// 独立于 summary 判空（复核卡为空时本人块仍在）。
    @ViewBuilder
    private var partyBlock: some View {
        if let sender {
            CardContainer {
                AppPartyPairRow(sender: sender, carrier: carrier)
            }
        }
    }

    // MARK: - 复核区（T558）

    /// 发布前能看清「我要发的是什么」：起终点、时间窗、容量。
    ///
    /// 只用 `AppListRow` 展示，**不加任何输入控件** —— 这一步是复核，
    /// 不是编辑；要改就回上一步。`summary` 为 nil 或五条全空时整块不渲染，
    /// 不铺一堆「—」占位冒充有数据。
    @ViewBuilder
    private var reviewSection: some View {
        if let summary, !summary.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                SectionHeader(CarryRestrictionsCopy.reviewTitle)

                CardContainer {
                    VStack(alignment: .leading, spacing: 0) {
                        reviewRow(
                            symbol: AppIcon.Field.saved,
                            label: CarryRestrictionsCopy.originLabel,
                            value: summary.origin
                        )
                        AppFormDivider()
                        reviewRow(
                            symbol: AppIcon.Field.saved,
                            label: CarryRestrictionsCopy.destinationLabel,
                            value: summary.destination
                        )
                        AppFormDivider()
                        reviewRow(
                            symbol: AppIcon.Field.timeline,
                            label: CarryRestrictionsCopy.departureLabel,
                            value: summary.departure
                        )
                        AppFormDivider()
                        reviewRow(
                            symbol: AppIcon.Field.timeline,
                            label: CarryRestrictionsCopy.arrivalLabel,
                            value: summary.arrival
                        )
                        AppFormDivider()
                        reviewRow(
                            symbol: AppIcon.Field.money,
                            label: CarryRestrictionsCopy.capacitySummary,
                            value: summary.capacity
                        )
                        AppFormDivider()
                        reviewRow(
                            symbol: AppIcon.Field.saved,
                            label: CarryRestrictionsCopy.canCarryLabel,
                            value: summary.canCarry
                        )
                    }
                }
            }
        }
    }

    /// 一行复核信息。`value` 为空时**该行不渲染**：宁可少一行，
    /// 也不显示空值让用户以为「这里本来就是空的」。
    @ViewBuilder
    private func reviewRow(symbol: String, label: String, value: String?) -> some View {
        if let value, !value.isEmpty {
            AppListRow(symbol: symbol, title: label, value: value)
                .padding(.vertical, AppSpacing.sm)
        }
    }

    // MARK: - 成功反馈（T558）

    /// 发布成功后的可见横幅。
    ///
    /// 这一块是本卡的核心：「点了 Publish 页面闪回」是用户以为没成功、
    /// 于是反复点的根因。成功之后必须**有东西留在屏幕上**说成功。
    @ViewBuilder
    private var successBanner: some View {
        if publishSucceeded {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(AppColor.success)
                Text(CarryRestrictionsCopy.published)
                    .font(AppFont.callout)
                    .foregroundStyle(AppColor.textPrimary)
                Spacer()
            }
            .padding(AppSpacing.md)
            .background(AppColor.successBg, in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - 失败反馈（T579）

    /// 发布失败横幅：留页展示原因，按钮保持可用可重试。
    ///
    /// 与成功横幅互斥显示（失败时不显示成功）。文案由装配层回填具体原因
    /// （坐标缺失 / 无效时间 / 发布失败等），本层只负责把字显示出来。
    @ViewBuilder
    private var errorBanner: some View {
        if let message = publishErrorMessage, !message.isEmpty {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(AppColor.danger)
                Text(message)
                    .font(AppFont.callout)
                    .foregroundStyle(AppColor.textPrimary)
                Spacer()
            }
            .padding(AppSpacing.md)
            .background(AppColor.dangerBg, in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
            .accessibilityElement(children: .combine)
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
            // T758：`errorMessage` 参数已删（README #16），错误改由调用处渲染 ——
            // 文案来源不变（`draft.validate()`），仍显示在字段正下方，不会被静默。
            AppTextField(
                label: CarryRestrictionsCopy.otherNoteLabel,
                text: $draft.otherNote,
                placeholder: CarryRestrictionsCopy.otherNotePlaceholder
            )
            if let error = draft.validate() {
                Text(error)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
            // 连点防护（T558 第二道闸）：已经成功过就不再触发。
            // 第一道闸是下面的 .disabled —— 但 `isPublishing` 由装配层异步置真，
            // 两次点击可能都落在它变真之前，所以这里必须再挡一次。
            guard !publishSucceeded, !isPublishing else { return }
            // 不在这里先置成功：真发布是异步的，乐观置位后失败就锁死按钮了。
            // 成败由装配层回填（publishSucceeded 绑定 / errorMessage）。
            onPublish(draft)
        }
        .disabled(publishSucceeded || isPublishing || draft.validate() != nil)
    }
}

// MARK: - 外壳

public struct CarryRestrictionsView: View {

    @State private var draft: CarryRestrictionsDraft
    private let isPublishing: Bool
    private let summary: CarryPublishSummary?
    private let publishSucceededBinding: Binding<Bool>?
    private let publishErrorMessage: String?
    private let sender: PartyBrief?
    private let carrier: PartyBrief?
    private let onPublish: (CarryRestrictionsDraft) -> Void

    public init(
        initial: CarryRestrictionsDraft = CarryRestrictionsDraft(),
        isPublishing: Bool = false,
        summary: CarryPublishSummary? = nil,
        publishSucceeded: Binding<Bool>? = nil,
        errorMessage: String? = nil,
        sender: PartyBrief? = nil,
        carrier: PartyBrief? = nil,
        onPublish: @escaping (CarryRestrictionsDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initial)
        self.isPublishing = isPublishing
        self.summary = summary
        self.publishSucceededBinding = publishSucceeded
        self.publishErrorMessage = errorMessage
        self.sender = sender
        self.carrier = carrier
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
                summary: summary,
                publishSucceeded: publishSucceededBinding,
                errorMessage: publishErrorMessage,
                sender: sender,
                carrier: carrier,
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
