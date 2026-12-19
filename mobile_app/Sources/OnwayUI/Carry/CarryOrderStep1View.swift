// OnwayUI —— T864 玻璃重设计 ⑧ · Carrier 4 步下单 · Step 1 of 4「运力」
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页画什么（设计页 `pages/21-carry-step1-capacity`，T864 改版）
// ═══════════════════════════════════════════════════════════════════════════
//
//   玻璃页头（`AppGlassPageHeader`）：返回圆钮 + 「运力」t34 + 「第 1 步，共 4 步」+
//   `AppStepBar(glass: true)`（4 段，第 1 段已达）
//   ├─ 顶部分段（`AppSegmentedControl(glass: true)`）：汽车 / 步行 / 骑行
//   │     · 汽车 = 常规车辆类；步行 = `vehicleType = .walking`；骑行 = `.cycling`
//   │     · 选步行/骑行 → 车型自动落在「小」（映射：小 = 步行 / 骑行 / 摩托车）
//   ├─ 车型 *        → 4 个 76pt 玻璃圆 chip：小 / 中 / 大 / 厢（大字短名 + 小字全名）
//   │                  · 切车型 → 当前车辆类型不在新选项集 → 清空 nil（`selectVehicleSize`）
//   ├─ 车辆类型 *    → 玻璃胶囊 chip（`CarryOrderVehicleType.options(for: size)`）：
//   │                  小=步行/骑行/摩托车；中=轿车/四轮；大=面包车/小厢货；厢=厢货/依维柯
//   │                  + 联动提示：车辆类型随「车型」联动：中型可选轿车 / 四轮。
//   ├─ 可载容量 *    → 4 个玻璃胶囊 chip：<1 kg / 5 kg / 20 kg / 自定义
//   │                  └ 选中「自定义」→ 下方 `AppTextField(glass: true)`（kg）；非法 → 行内红字
//   ├─ 件数          → `AppStepper(glass: true)`（L2 胶囊外框 52pt）+ 右侧虚线「＋ 备注」玻璃钮
//   │                  → `AppSheet(glass: true)` + `AppNoteSheet(glass: true)`（≤500 字）
//   └─ 底部主按钮 `AppButton(glass: true)`「下一步」+ 置灰说明句（`draft.capacityBlocker`）
//
// 校验一律走 `CarryOrderDraft`（T830 骨架 + T864 联系信息/联动扩展）：本文件只把
// `capacityFieldError` / `noteFieldError` / `capacityBlocker` 画出来。文案走 L10n
// （`carry.order.*`）；颜色/字号走 `AppGlassColor` / `AppGlassType`；图标走 `AppGlyphView`。

import SwiftUI
import OnwayUIKit

// MARK: - 顶部「汽车 / 步行 / 骑行」分段（投影自 vehicleType）

private enum CarryVehicleKind: Hashable, CaseIterable {
    case car, walk, cycle

    var title: String {
        switch self {
        case .car:   return CarryOrderCopy.vehicleKindCar
        case .walk:  return CarryOrderVehicleType.walking.title
        case .cycle: return CarryOrderVehicleType.cycling.title
        }
    }
}

// MARK: - 内容层（可离屏快照）

public struct CarryOrderStep1Content: View {

    @Binding private var draft: CarryOrderDraft
    /// 点过「下一步」才露错误（Sender `hasAttemptedNext` 口径）。
    @Binding private var hasAttemptedNext: Bool
    private let onTapNote: () -> Void

    // MARK: 设计稿度量（集中声明，不散落裸数）

    private enum Metrics {
        /// 车型玻璃圆 chip：76pt 圆（设计页 21 `.rchip`）；选中 teal 2pt 环 + soft 柔底。
        static let chipSize: CGFloat = 76
        static let chipStroke: CGFloat = 2
        /// 胶囊 chip：高 44、左右 16、全胶囊；选中 teal 1.5pt 描边。
        static let pillHeight: CGFloat = 44
        static let pillStroke: CGFloat = 1.5
        /// 件数 stepper：L2 玻璃胶囊 52 高（42 圆钮 + 5×2 内边距），宽 132。
        static let stepperWidth: CGFloat = 132
        static let stepperHeight: CGFloat = 52
        /// 虚线备注钮：圆角 16（`AppGlassRadius.field`）、内边距 8×12、虚线 4/4。
        static let noteRadius: CGFloat = AppGlassRadius.field
        static let notePaddingV: CGFloat = 8
        static let notePaddingH: CGFloat = 12
        static let noteDash: CGFloat = 4
        /// 段与段之间的纵向间距（设计页 21 每组字段约 12~20pt）。
        static let sectionGap: CGFloat = 20
        /// 字段标题与控件之间 10pt。
        static let labelGap: CGFloat = 10
        /// 自定义输入框与胶囊行 10pt。
        static let fieldGap: CGFloat = 10
        /// 联动提示与胶囊行 5pt。
        static let hintGap: CGFloat = 5
    }

    public init(
        draft: Binding<CarryOrderDraft>,
        hasAttemptedNext: Binding<Bool> = .constant(false),
        onTapNote: @escaping () -> Void = {}
    ) {
        self._draft = draft
        self._hasAttemptedNext = hasAttemptedNext
        self.onTapNote = onTapNote
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            kindControl

            VStack(alignment: .leading, spacing: Metrics.sectionGap) {
                vehicleSizeSection
                vehicleTypeSection
                capacitySection
                parcelCountRow
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 顶部分段：汽车 / 步行 / 骑行

    /// 分段选中态由 `draft.vehicleType` 投影：步行 → `.walk`，骑行 → `.cycle`，其余（含未选）→ `.car`。
    private var selectedKind: CarryVehicleKind {
        switch draft.vehicleType {
        case .walking: return .walk
        case .cycling: return .cycle
        default:      return .car
        }
    }

    private var kindControl: some View {
        AppSegmentedControl(
            options: CarryVehicleKind.allCases.map {
                AppSegmentedControl<CarryVehicleKind>.Option(id: $0, label: $0.title)
            },
            selection: selectedKind,
            glass: true,
            onSelect: selectKind
        )
    }

    /// 选「汽车 / 步行 / 骑行」：
    ///   · 步行 / 骑行 → 车型落在「小」（映射表：小 = 步行 / 骑行 / 摩托车），车辆类型设为对应值；
    ///   · 汽车 → 若当前是步行/骑行则清空车辆类型，由用户在「小」的可选集（含摩托车）里重选。
    private func selectKind(_ kind: CarryVehicleKind) {
        switch kind {
        case .walk:
            draft.vehicleSize = .small
            draft.vehicleType = .walking
        case .cycle:
            draft.vehicleSize = .small
            draft.vehicleType = .cycling
        case .car:
            if draft.vehicleType == .walking || draft.vehicleType == .cycling {
                draft.vehicleType = nil
            }
        }
    }

    // MARK: - 车型（4 玻璃圆 chip）

    private var vehicleSizeSection: some View {
        VStack(alignment: .leading, spacing: Metrics.labelGap) {
            fieldLabel(CarryOrderCopy.vehicleSizeLabel)

            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: AppSpacing.sm),
                    count: CarryOrderVehicleSize.allCases.count
                ),
                spacing: AppSpacing.md
            ) {
                ForEach(CarryOrderVehicleSize.allCases, id: \.self) { size in
                    sizeChip(size)
                }
            }
        }
    }

    private func sizeChip(_ size: CarryOrderVehicleSize) -> some View {
        let selected = draft.vehicleSize == size
        return AppPlainButton(action: { draft.selectVehicleSize(size) }) {
            VStack(spacing: AppSpacing.xs) {
                Text(size.shortTitle)
                    .appGlassType(.t22)
                    .foregroundStyle(selected ? AppGlassColor.teal : AppGlassColor.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(size.title)
                    .appGlassType(.t11)
                    .foregroundStyle(selected ? AppGlassColor.teal : AppGlassColor.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: Metrics.chipSize, height: Metrics.chipSize)
            .background {
                Circle().fill(
                    selected
                        ? AnyShapeStyle(AppGlassColor.soft)
                        : AppGlassLevel.soft.fill
                )
            }
            .overlay {
                Circle().strokeBorder(
                    selected ? AppGlassColor.teal : AppGlassColor.glassBorder,
                    lineWidth: selected ? Metrics.chipStroke : AppGlassControlMetrics.hairline
                )
            }
            .shadow(
                color: selected ? AppGlassColor.teal2.opacity(0.30) : .clear,
                radius: 12, x: 0, y: 4
            )
            .contentShape(Circle())
        }
        .accessibilityLabel(size.title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: - 车辆类型（玻璃胶囊，按车型联动 + 提示）

    private var vehicleTypeSection: some View {
        VStack(alignment: .leading, spacing: Metrics.labelGap) {
            fieldLabel(CarryOrderCopy.vehicleTypeLabel)

            if let size = draft.vehicleSize {
                let options = CarryOrderVehicleType.options(for: size)
                CarryOrderFlowLayout(spacing: AppSpacing.sm, rowSpacing: AppSpacing.sm) {
                    ForEach(options, id: \.self) { type in
                        pill(
                            title: type.title,
                            selected: draft.vehicleType == type,
                            action: { draft.vehicleType = type }
                        )
                    }
                }
                Text(linkedHint(size: size, options: options))
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Metrics.hintGap)
            } else {
                // 还没选车型：不替用户乱列类型，提示先选车型（T864 新增 L10n key）。
                Text(L10n.text("carry.order.vehicleType.pickSizeFirst"))
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 「车辆类型随『车型』联动：中型可选轿车 / 四轮。」（模板 `carry.order.vehicleType.linkedHint`）。
    private func linkedHint(size: CarryOrderVehicleSize, options: [CarryOrderVehicleType]) -> String {
        L10n.text(
            "carry.order.vehicleType.linkedHint",
            [size.title, options.map(\.title).joined(separator: " / ")]
        )
    }

    // MARK: - 可载容量（4 玻璃胶囊 + 自定义玻璃输入）

    private var capacitySection: some View {
        VStack(alignment: .leading, spacing: Metrics.labelGap) {
            fieldLabel(CarryOrderCopy.capacityLabel)

            CarryOrderFlowLayout(spacing: AppSpacing.sm, rowSpacing: AppSpacing.sm) {
                ForEach(CarryOrderCapacityOption.presets, id: \.self) { option in
                    pill(
                        title: option.title,
                        selected: isCapacitySelected(option),
                        action: { selectCapacity(option) }
                    )
                }
                pill(
                    title: customCapacityTitle,
                    selected: isCustomCapacitySelected,
                    action: { selectCapacity(.custom("")) }
                )
            }

            if isCustomCapacitySelected {
                AppTextField(
                    label: L10n.text("carry.order.capacity.customLabel"),
                    text: customCapacityBinding,
                    kind: .decimal,
                    placeholder: L10n.text("carry.order.capacity.customPlaceholder"),
                    glass: true,
                    errorMessage: capacityErrorText
                )
                .padding(.top, Metrics.fieldGap)
            }
        }
    }

    private var isCustomCapacitySelected: Bool {
        if case .custom = draft.capacity { return true }
        return false
    }

    private var customCapacityTitle: String {
        L10n.text("carry.order.capacity.custom")
    }

    private func isCapacitySelected(_ option: CarryOrderCapacityOption) -> Bool {
        draft.capacity == option
    }

    private func selectCapacity(_ option: CarryOrderCapacityOption) {
        switch option {
        case .custom:
            // 已在自定义态 → 保留用户输入；否则开一个空的自定义输入。
            if isCustomCapacitySelected { return }
            draft.capacity = .custom("")
        default:
            draft.capacity = option
        }
    }

    /// 自定义输入框绑定。非自定义态 get 返回空串（此时输入框不渲染）。
    private var customCapacityBinding: Binding<String> {
        Binding(
            get: {
                if case .custom(let raw)? = draft.capacity { return raw }
                return ""
            },
            set: { draft.capacity = .custom($0) }
        )
    }

    /// 行内容量错误：自定义且非法时。空白输入尚未动手不报；非空即报（Sender weight 同口径）。
    private var capacityErrorText: String? {
        guard let error = draft.capacityFieldError else { return nil }
        let raw = draft.capacity?.customInput?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard hasAttemptedNext || !raw.isEmpty else { return nil }
        return L10n.text(error.messageKey)
    }

    // MARK: - 件数（玻璃 stepper ≥ 1）+ 虚线「＋ 备注」玻璃钮

    private var parcelCountRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(alignment: .center, spacing: AppSpacing.md) {
                Text(CarryOrderCopy.parcelCountLabel)
                    .appGlassType(.t17)
                    .foregroundStyle(AppGlassColor.ink)
                    .fixedSize(horizontal: true, vertical: false)

                AppStepper(
                    valueText: "\(draft.parcelCount)",
                    decreaseLabel: CarryOrderCopy.countDecrease,
                    increaseLabel: CarryOrderCopy.countIncrease,
                    glass: true,
                    onDecrease: {
                        guard draft.parcelCount > CarryOrderDraft.minimumParcelCount else { return }
                        draft.parcelCount -= 1
                    },
                    onIncrease: { draft.parcelCount += 1 }
                )
                .appGlassType(.t17)
                .foregroundStyle(AppGlassColor.ink)
                .frame(width: Metrics.stepperWidth)
                .frame(height: Metrics.stepperHeight)
                .glassSurface(.glassStrong, radius: AppRadius.capsule)

                Spacer(minLength: AppSpacing.sm)

                noteButton
            }

            if let message = noteErrorText {
                inlineError(message)
            }
        }
    }

    /// 虚线备注钮（设计页 21 件数行右侧「＋ 备注」）：空 → 「＋ 备注」；已填 → 「备注 · 内容」单行。
    private var noteButton: some View {
        AppPlainButton(action: onTapNote) {
            HStack(spacing: AppSpacing.xs) {
                if trimmedNote.isEmpty {
                    AppGlyphView(.plus, size: 14, weight: .semibold)
                        .foregroundStyle(AppGlassColor.teal)
                        .accessibilityHidden(true)
                    Text(CarryOrderCopy.noteLabel)
                        .appGlassType(.t13)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.teal)
                } else {
                    Text(CarryOrderCopy.noteLabel)
                        .appGlassType(.t13)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.teal)
                    Text(trimmedNote)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .padding(.vertical, Metrics.notePaddingV)
            .padding(.horizontal, Metrics.notePaddingH)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.noteRadius, style: .continuous)
                    .strokeBorder(
                        AppGlassColor.teal,
                        style: StrokeStyle(
                            lineWidth: AppGlassControlMetrics.hairline,
                            dash: [Metrics.noteDash, Metrics.noteDash]
                        )
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: Metrics.noteRadius, style: .continuous))
        }
        .accessibilityLabel(
            trimmedNote.isEmpty
                ? CarryOrderCopy.notePlaceholder
                : "\(CarryOrderCopy.noteLabel), \(trimmedNote)"
        )
    }

    private var trimmedNote: String {
        draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var noteErrorText: String? {
        guard let error = draft.noteFieldError else { return nil }
        guard hasAttemptedNext || !trimmedNote.isEmpty else { return nil }
        return L10n.text(error.messageKey)
    }

    // MARK: - 公用小件

    /// 字段标题（设计页 21：小号灰字 + 必填星号）。
    private func fieldLabel(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            Text(title)
                .appGlassType(.t13)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink2)
            Text("*")
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    /// 玻璃胶囊 chip（车辆类型 / 可载容量共用）：高 44、左右 16、全胶囊。
    /// 选中：`soft` 柔底 + teal 1.5pt 描边 + teal 半粗字；未选：`soft` 玻璃底 + glassBorder 1pt + ink 字。
    private func pill(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        AppPlainButton(action: action) {
            Text(title)
                .appGlassType(.t15)
                .fontWeight(selected ? .semibold : .regular)
                .foregroundStyle(selected ? AppGlassColor.teal : AppGlassColor.ink)
                .lineLimit(1)
                .padding(.horizontal, AppSpacing.lg)
                .frame(minHeight: Metrics.pillHeight)
                .background {
                    if selected {
                        Capsule().fill(AppGlassColor.soft)
                    } else {
                        Capsule().fill(AppGlassLevel.soft.fill)
                    }
                }
                .overlay {
                    Capsule().strokeBorder(
                        selected ? AppGlassColor.teal : AppGlassColor.glassBorder,
                        lineWidth: selected ? Metrics.pillStroke : AppGlassControlMetrics.hairline
                    )
                }
                .contentShape(Capsule())
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func inlineError(_ message: String) -> some View {
        Text(message)
            .appGlassType(.t13)
            .foregroundStyle(AppGlassColor.danger)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 自换行胶囊布局（车辆类型 / 容量：自动折行，AX 大字号也不截断）

private struct CarryOrderFlowLayout: Layout {

    let spacing: CGFloat
    let rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widestRow: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += rowHeight + rowSpacing
                widestRow = max(widestRow, x - spacing)
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        widestRow = max(widestRow, max(0, x - spacing))
        let width = maxWidth.isFinite ? maxWidth : widestRow
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += rowHeight + rowSpacing
                x = 0
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
                proposal: ProposedViewSize(size)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - 页面外壳（T864 玻璃页：AppGlassCanvas + AppGlassPageHeader + 底部主按钮 + 备注抽屉）

public struct CarryOrderStep1View: View {

    private let onNext: (CarryOrderDraft) -> Void

    @State private var draft: CarryOrderDraft
    @State private var hasAttemptedNext = false
    @State private var isNoteSheetPresented = false
    @State private var noteDraft = ""

    @Environment(\.dismiss) private var dismiss

    public init(
        initial: CarryOrderDraft = CarryOrderDraft(),
        onNext: @escaping (CarryOrderDraft) -> Void = { _ in }
    ) {
        self.onNext = onNext
        self._draft = State(initialValue: initial)
    }

    /// 与按钮启用态同源：校验不过直接禁用（T830 `capacityBlocker`）。
    private var isNextEnabled: Bool {
        draft.isCapacityStepValid
    }

    public var body: some View {
        ZStack {
            AppGlassCanvas()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: CarryOrderCopy.step1Title,
                        subtitle: CarryOrderCopy.step1Subtitle,
                        step: AppGlassPageStep(current: 1, total: 4),
                        backLabel: CarryOrderCopy.back,
                        onBack: { dismiss() }
                    )

                    CarryOrderStep1Content(
                        draft: $draft,
                        hasAttemptedNext: $hasAttemptedNext,
                        onTapNote: {
                            noteDraft = draft.note
                            isNoteSheetPresented = true
                        }
                    )
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.xs)
                .padding(.bottom, AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CarryOrderStep1Footer(
                    isNextEnabled: isNextEnabled,
                    blockerMessage: draft.capacityBlocker.map { L10n.text($0.messageKey) },
                    onNext: submitNext
                )
            }
        }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .appSheet(
            isPresented: $isNoteSheetPresented,
            config: AppSheetConfig(
                title: L10n.text("carry.order.note.sheetTitle"),
                detents: [.medium, .large],
                showsCloseButton: false,
                glass: true
            ),
            onClose: {
                // 下滑关闭等同取消：丢弃编辑副本，不动 draft.note。
                isNoteSheetPresented = false
            }
        ) {
            AppNoteSheet(
                copy: Self.noteSheetCopy,
                note: $noteDraft,
                onSave: {
                    // 与 Sender 同一口径：trim 后写回；空串保存 = 清空备注。
                    draft.note = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    isNoteSheetPresented = false
                },
                onCancel: {
                    isNoteSheetPresented = false
                },
                glass: true
            )
        }
        .modifier(HidesTabBarOnPush())
    }

    /// 「下一步」：首次点按才让行内错误显形（`hasAttemptedNext`）；校验不过不回调。
    private func submitNext() {
        hasAttemptedNext = true
        guard isNextEnabled else { return }
        onNext(draft)
    }

    /// 备注弹层文案（`AppNoteSheet` 只认注入的 copy，不认页面文案命名空间）。
    private static var noteSheetCopy: AppNoteSheetCopy {
        AppNoteSheetCopy(
            subtitle: L10n.text("carry.order.note.sheetSubtitle"),
            fieldLabel: CarryOrderCopy.noteLabel,
            placeholder: CarryOrderCopy.notePlaceholder,
            tooLongText: CarryOrderCopy.noteTooLong,
            saveTitle: L10n.text("send.contact.save"),
            cancelTitle: L10n.text("send.parcel.note.cancel")
        )
    }
}

// MARK: - 底部固定条（internal：既有页面用，也让快照能用「扁平整页构图」拍出与真页一致的底栏）

/// 底部主按钮 `AppButton(glass: true)` + 置灰说明句 + 顶部淡出（避免滚动内容贴字）。
///
/// 独立成 internal（非 public）子视图：`CarryOrderStep1View` 用 `safeAreaInset` 钉住它；
/// `CarryOrderFlowSnapshotTests` 截图时把「页头 + 内容层 + 本底栏」放进同一 VStack
/// 出整页静态基线（ImageRenderer 不布局 ScrollView 内容，直接拍外壳只剩画布）。
struct CarryOrderStep1Footer: View {

    let isNextEnabled: Bool
    let blockerMessage: String?
    let onNext: () -> Void

    var body: some View {
        VStack(alignment: .center, spacing: AppSpacing.sm) {
            AppButton(CarryOrderCopy.next, style: .primary, isEnabled: isNextEnabled, glass: true) {
                onNext()
            }
            if let blockerMessage {
                Text(blockerMessage)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xs)
        .background {
            LinearGradient(
                colors: [
                    AppGlassColor.canvas.opacity(0),
                    AppGlassColor.canvas.opacity(0.92),
                    AppGlassColor.canvas
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }
}
