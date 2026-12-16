// OnwayUI —— 承运② 可带什么（五步化拆步，T658）
//
// 这一页做什么
// ─────────────────────────────────────────────────────────────────
// 承运向导第 2 步（T654 定版 §2）：承运方声明「我能带什么」——
// 可带尺寸 / 可带重量 / 可带物品类型三段，走共用组件
// `AppParcelOptions`（T644/T639 定版）。与寄件 B1 同组件、异语境：
// 段标题走承运三键（carry.capacity.*Label）、全部可选（isRequired=false，
// 无星号），页首一句说明「告诉买家你能带什么，可跳过」。
//
// 可空过（T658）：三段全空也放行 Next——口径沿 `CarryCapacityDraft.
// validateCanCarry()`（原 `validate()` 的可带部分，T657 拆出时保留真源）：
// 未填不挡，已填非法挡（尺寸逐项 1–3000cm、重量 1–500kg、Other 必填品名）。
// 字段级红边由本层按同一真源生成（没点过 Next 且该格为空时不露，
// 与寄件 B1 的 `dimensionErrorText` 同规则）。
//
// 草稿不新建：复用 `CarryCapacityDraft` 的 carry* 七字段
// （preset/length/width/height/weight/kindRaw/otherName），页间经
// HomeView 的 `carryCapacity` @State 经 Binding 直连透传（T678 修）：
// 字段变更即写回，返回再进不丢草稿（原 @State 本地副本只在点 Next 时
// 写回，返回 pop 丢 501，终检 T677 真机逮到）。
//
// 结构与 C2 选车页同拆法（Content 不含导航/滚动，壳只套 AppScreen+footer）：
// Content 可离屏拍基线，壳负责步条 2/5 与底栏主按钮。

import SwiftUI
import OnwayUIKit

// MARK: - 文案（唯一来源）

public enum CarryCanCarryCopy {

    /// 页标题（可带页）。新键 `carry.canCarry.title`（T658 三处同步）。
    public static var title: String { L10n.text("carry.canCarry.title") }
    /// 页首说明一句：可选语境，告诉用户可跳过。
    public static var hint: String { L10n.text("carry.canCarry.hint") }

    /// 段标题复用 C2 承运三键（可带尺寸/可带重量/可带物品类型），不另造键。
    public static var sizeLabel: String { CarryCapacityCopy.carrySizeLabel }
    public static var weightLabel: String { CarryCapacityCopy.carryWeightLabel }
    public static var itemTypeLabel: String { CarryCapacityCopy.carryItemTypeLabel }

    /// 主按钮文案与选车页同键（Continue），不另造第二套。
    public static var next: String { CarryCapacityCopy.next }
}

// MARK: - 内容层

/// 可带页全部视觉内容。**不含导航与滚动容器**（与 `CarryCapacityContent` 同拆法）。
public struct CarryCanCarryContent: View {

    @Binding private var draft: CarryCapacityDraft
    /// 点过 Next 才露错误（外壳持有，T609）：footer 按钮写它、本层错误读它。
    @Binding private var didAttemptSubmit: Bool

    public init(
        draft: Binding<CarryCapacityDraft>,
        didAttemptSubmit: Binding<Bool> = .constant(false)
    ) {
        self._draft = draft
        self._didAttemptSubmit = didAttemptSubmit
    }

    /// 离屏基线/预览用：值草稿（Constant 绑定，不可编辑，但可渲染）。
    public init(
        initial: CarryCapacityDraft = CarryCapacityDraft()
    ) {
        self.init(draft: .constant(initial))
    }

    // MARK: 子字段绑定（草稿只有七个 carry* 字段，绑定直达成员）

    private var presetBinding: Binding<ParcelSizePreset?> {
        Binding(get: { draft.carryPreset }, set: { draft.carryPreset = $0 })
    }

    private var lengthBinding: Binding<String> {
        Binding(get: { draft.carryLength }, set: { draft.carryLength = $0 })
    }

    private var widthBinding: Binding<String> {
        Binding(get: { draft.carryWidth }, set: { draft.carryWidth = $0 })
    }

    private var heightBinding: Binding<String> {
        Binding(get: { draft.carryHeight }, set: { draft.carryHeight = $0 })
    }

    private var weightBinding: Binding<String> {
        Binding(get: { draft.carryWeight }, set: { draft.carryWeight = $0 })
    }

    private var kindRawBinding: Binding<String> {
        Binding(get: { draft.carryKindRaw }, set: { draft.carryKindRaw = $0 })
    }

    private var otherNameBinding: Binding<String> {
        Binding(get: { draft.carryOtherName }, set: { draft.carryOtherName = $0 })
    }

    // MARK: 字段级错误（同寄件 B1 口径：没点过 Next 且该格为空时不露）

    private func dimensionErrorText(_ raw: String, label: String) -> String? {
        guard didAttemptSubmit || !raw.trimmingCharacters(in: .whitespaces).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.dimensionError(raw, label: label) else { return nil }
        return FieldErrorText.text(for: error)
    }

    private var weightErrorText: String? {
        guard didAttemptSubmit || !draft.carryWeight.trimmingCharacters(in: .whitespaces).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.weightError(draft.carryWeight) else { return nil }
        return FieldErrorText.text(for: error)
    }

    private var otherNameErrorText: String? {
        let trimmed = draft.carryOtherName.trimmingCharacters(in: .whitespaces)
        guard didAttemptSubmit || !trimmed.isEmpty else { return nil }
        guard let error = ParcelValidation.otherNameError(draft.carryOtherName, kind: .other) else {
            return nil
        }
        return FieldErrorText.text(for: error)
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // 五步化（T654）：第 2 步可带，步条 2/5。
            AppStepBar(current: 2, total: 5)

            // 页首说明一句（可选语境）：全空可过、填了才校验。
            Text(CarryCanCarryCopy.hint)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            AppParcelOptions(
                preset: presetBinding,
                lengthText: lengthBinding,
                widthText: widthBinding,
                heightText: heightBinding,
                weightText: weightBinding,
                kindRaw: kindRawBinding,
                otherName: otherNameBinding,
                lengthError: dimensionErrorText(draft.carryLength, label: SendParcelCopy.lengthLabel),
                widthError: dimensionErrorText(draft.carryWidth, label: SendParcelCopy.widthLabel),
                heightError: dimensionErrorText(draft.carryHeight, label: SendParcelCopy.heightLabel),
                weightError: weightErrorText,
                otherNameError: otherNameErrorText,
                isRequired: false,
                sizeLabel: CarryCanCarryCopy.sizeLabel,
                weightLabel: CarryCanCarryCopy.weightLabel,
                kindLabel: CarryCanCarryCopy.itemTypeLabel
            )

            // Next 在外壳 footer（T609），不在内容流。
        }
    }
}

// MARK: - 外壳

/// 可带页外壳。只套 `AppScreen` 与底栏按钮，视觉全在 `CarryCanCarryContent`。
public struct CarryCanCarryView: View {

    /// 草稿直连 HomeView 的 `carryCapacity`（T678 修法 B）：字段变更即写回，
    /// 不经本地副本——返回再进、连续 pop 都不丢（对齐 B1 草稿透传口径）。
    /// 旧口径（@State 本地 + Next 才写回）已删：返回按返回键不触发 onNext。
    @Binding private var draft: CarryCapacityDraft
    /// 点过 Next 才露错误。外壳持有（T609）：footer 按钮写它、内容层错误读它。
    @State private var didAttemptSubmit = false
    private let onNext: () -> Void

    public init(
        draft: Binding<CarryCapacityDraft>,
        onNext: @escaping () -> Void = {}
    ) {
        self._draft = draft
        self.onNext = onNext
    }

    /// 与按钮启用态同源：可带段全可选——全空放行，已填非法禁用。
    /// 只看可带段（`validateCanCarry`），不连带选车段型号（型号在第 1 步已拦）。
    private var isNextEnabled: Bool {
        draft.validateCanCarry() == nil
    }

    public var body: some View {
        AppScreen(
            title: CarryCanCarryCopy.title,
            content: {
                CarryCanCarryContent(draft: $draft, didAttemptSubmit: $didAttemptSubmit)
            },
            footer: {
                // ── 主按钮固定在底栏（T609，照 C2 范例）──
                AppButton(CarryCanCarryCopy.next, style: .primary, isEnabled: isNextEnabled) {
                    didAttemptSubmit = true
                    // 双保险：即使有人把按钮的 isEnabled 接错，也不会在非法状态下前进。
                    guard isNextEnabled else { return }
                    onNext()
                }
            }
        )
    }
}
