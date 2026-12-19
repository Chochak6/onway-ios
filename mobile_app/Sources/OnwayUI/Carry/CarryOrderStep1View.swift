// OnwayUI —— T832 Carrier 下单三步流程 · Step 1 of 3「运力」
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页画什么（设计帧 01-step1 / T825 README §3）
// ═══════════════════════════════════════════════════════════════════════════
//
//   外壳 AppScreen（大标题「运力」+ 副标「第 1 步，共 3 步」）
//   ├─ AppStepBar(current: 1, total: 3)（第 1 段 done）
//   ├─ 说明句「这些信息有助于匹配顺路的寄件请求。」
//   ├─ 车型 *        → 4 个 76pt 圆 chip：小 / 中 / 大 / 厢（下方小字 小型/中型/大型/厢货）
//   ├─ 车辆类型 *    → 5 个胶囊 chip（自动换行）：轿车 / 四轮 / 厢货 / 小厢货 / 摩托车
//   ├─ 可载容量 *    → 4 个胶囊 chip：<1 kg / 5 kg / 20 kg / 自定义
//   │                  └ 选中「自定义」→ 下方 AppTextField（kg 数值）；非法 → 行内红字
//   ├─ 件数          → AppStepper（下限 1）
//   ├─ 虚线备注框     → 点开 AppSheet + AppNoteSheet（≤500 字，与 Sender 复用同一原语）
//   └─ footer：胶囊主按钮「下一步」+ 置灰说明句（`draft.capacityBlocker`）
//
// 校验一律走 `CarryOrderDraft`（T830 骨架）：本文件只把 `capacityFieldError` /
// `noteFieldError` / `capacityBlocker` 画出来。文案走 L10n（`carry.order.*`）。

import SwiftUI
import OnwayUIKit

// MARK: - 内容层（可离屏快照）

public struct CarryOrderStep1Content: View {

    @Binding private var draft: CarryOrderDraft
    /// 点过「下一步」才露错误（Sender `hasAttemptedNext` 口径）。
    @Binding private var hasAttemptedNext: Bool
    private let onTapNote: () -> Void

    // MARK: 设计稿度量（集中声明，不散落裸数）

    private enum Metrics {
        /// 车型圆 chip：76pt 圆，选中 1.5pt 主色描边（设计帧 `.roundchip`）。
        static let chipSize: CGFloat = 76
        static let chipStroke: CGFloat = 1.5
        /// 胶囊 chip：高度下限 44、左右 16、圆角全胶囊；选中 1.5pt 描边。
        static let pillHeight: CGFloat = 44
        static let pillStroke: CGFloat = 1.5
        /// 件数 stepper 外框宽度。
        static let stepperWidth: CGFloat = 132
        /// 虚线备注框：圆角 16、内边距 12/12、虚线 4/4。
        static let noteRadius: CGFloat = 16
        static let notePaddingV: CGFloat = 12
        static let notePaddingH: CGFloat = 12
        static let noteDash: CGFloat = 4
        /// 段与段之间的纵向间距（设计帧每组字段约 20pt）。
        static let sectionGap: CGFloat = 20
        /// 字段标题与控件之间 10pt。
        static let labelGap: CGFloat = 10
        /// 自定义输入框与胶囊行 10pt。
        static let fieldGap: CGFloat = 10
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
            AppStepBar(current: 1, total: 3)

            Text(CarryOrderCopy.step1Caption)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: Metrics.sectionGap) {
                vehicleSizeSection
                vehicleTypeSection
                capacitySection
                parcelCountRow
                noteBox
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 车型（4 圆 chip）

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
        return AppPlainButton(action: { draft.vehicleSize = size }) {
            VStack(spacing: AppSpacing.xs) {
                Text(size.shortTitle)
                    .font(AppFont.title.weight(.semibold))
                    .foregroundStyle(selected ? AppColor.primary : AppColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(size.title)
                    .font(AppFont.footnote)
                    .foregroundStyle(selected ? AppColor.primary : AppColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: Metrics.chipSize, height: Metrics.chipSize)
            .background {
                Circle().fill(selected ? AppColor.primaryContainer : AppColor.tileFill)
            }
            .overlay {
                Circle().strokeBorder(
                    selected ? AppColor.primary : Color.clear,
                    lineWidth: Metrics.chipStroke
                )
            }
            .contentShape(Circle())
        }
        .accessibilityLabel(size.title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: - 车辆类型（5 胶囊，自动换行）

    private var vehicleTypeSection: some View {
        VStack(alignment: .leading, spacing: Metrics.labelGap) {
            fieldLabel(CarryOrderCopy.vehicleTypeLabel)

            CarryOrderFlowLayout(spacing: AppSpacing.sm, rowSpacing: AppSpacing.sm) {
                ForEach(CarryOrderVehicleType.allCases, id: \.self) { type in
                    pill(
                        title: type.title,
                        selected: draft.vehicleType == type,
                        action: { draft.vehicleType = type }
                    )
                }
            }
        }
    }

    // MARK: - 可载容量（4 胶囊 + 自定义输入）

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
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    AppTextField(
                        label: L10n.text("carry.order.capacity.customLabel"),
                        text: customCapacityBinding,
                        kind: .decimal,
                        placeholder: L10n.text("carry.order.capacity.customPlaceholder")
                    )
                    if let message = capacityErrorText {
                        inlineError(message)
                    }
                }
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

    // MARK: - 件数（stepper ≥ 1）

    private var parcelCountRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            Text(CarryOrderCopy.parcelCountLabel)
                .font(AppFont.body)
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: true, vertical: false)

            AppStepper(
                valueText: "\(draft.parcelCount)",
                decreaseLabel: CarryOrderCopy.countDecrease,
                increaseLabel: CarryOrderCopy.countIncrease,
                onDecrease: {
                    guard draft.parcelCount > CarryOrderDraft.minimumParcelCount else { return }
                    draft.parcelCount -= 1
                },
                onIncrease: { draft.parcelCount += 1 }
            )
            .font(AppFont.headline.weight(.semibold))
            .foregroundStyle(AppColor.textPrimary)
            .frame(width: Metrics.stepperWidth)
            .padding(.horizontal, AppSpacing.xs)
            .padding(.vertical, AppSpacing.xs)
            .background {
                Capsule().fill(AppColor.surface)
            }
            .overlay {
                Capsule().strokeBorder(AppColor.border, lineWidth: AppStroke.hairline)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - 虚线备注框（点开 AppNoteSheet）

    private var noteBox: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            AppPlainButton(action: onTapNote) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    if trimmedNote.isEmpty {
                        Image(systemName: "plus")
                            .font(AppFont.subheadline.weight(.semibold))
                            .foregroundStyle(AppColor.primary)
                            .accessibilityHidden(true)
                        Text(CarryOrderCopy.notePlaceholder)
                            .font(AppFont.subheadline.weight(.semibold))
                            .foregroundStyle(AppColor.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(CarryOrderCopy.noteLabel)
                            .font(AppFont.subheadline.weight(.semibold))
                            .foregroundStyle(AppColor.primary)
                            .accessibilityHidden(true)
                        Text(trimmedNote)
                            .font(AppFont.subheadline)
                            .foregroundStyle(AppColor.textPrimary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, Metrics.notePaddingV)
                .padding(.horizontal, Metrics.notePaddingH)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    RoundedRectangle(cornerRadius: Metrics.noteRadius, style: .continuous)
                        .fill(AppColor.surface)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: Metrics.noteRadius, style: .continuous)
                        .strokeBorder(
                            AppColor.primaryBorderSoft,
                            style: StrokeStyle(
                                lineWidth: AppStroke.hairline,
                                dash: [Metrics.noteDash, Metrics.noteDash]
                            )
                        )
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel(
                trimmedNote.isEmpty
                    ? CarryOrderCopy.notePlaceholder
                    : "\(CarryOrderCopy.noteLabel), \(trimmedNote)"
            )

            if let message = noteErrorText {
                inlineError(message)
            }
        }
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

    /// 字段标题（设计帧粗体 17pt + 必填星号）。
    private func fieldLabel(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)
            Text("*")
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    /// 胶囊 chip（车辆类型 / 可载容量共用）：高 44、左右 16、全胶囊。
    private func pill(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        AppPlainButton(action: action) {
            Text(title)
                .font(selected ? AppFont.body.weight(.semibold) : AppFont.body)
                .foregroundStyle(selected ? AppColor.primary : AppColor.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, AppSpacing.lg)
                .frame(minHeight: Metrics.pillHeight)
                .background {
                    Capsule().fill(selected ? AppColor.primaryContainer : AppColor.tileFill)
                }
                .overlay {
                    Capsule().strokeBorder(
                        selected ? AppColor.primary : Color.clear,
                        lineWidth: Metrics.pillStroke
                    )
                }
                .contentShape(Capsule())
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func inlineError(_ message: String) -> some View {
        Text(message)
            .font(AppFont.caption)
            .foregroundStyle(AppColor.danger)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 自换行胶囊布局（车辆类型 5 项：4 + 1 换行，AX 大字号也能自动折行）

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

// MARK: - 页面外壳（只套 AppScreen / 导航 / 底部主按钮 / 备注抽屉）

public struct CarryOrderStep1View: View {

    private let onNext: (CarryOrderDraft) -> Void

    @State private var draft: CarryOrderDraft
    @State private var hasAttemptedNext = false
    @State private var isNoteSheetPresented = false
    @State private var noteDraft = ""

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
        AppScreen(
            title: CarryOrderCopy.step1Title,
            subtitle: CarryOrderCopy.step1Subtitle,
            content: {
                CarryOrderStep1Content(
                    draft: $draft,
                    hasAttemptedNext: $hasAttemptedNext,
                    onTapNote: {
                        noteDraft = draft.note
                        isNoteSheetPresented = true
                    }
                )
            },
            footer: {
                VStack(alignment: .center, spacing: AppSpacing.sm) {
                    AppButton(CarryOrderCopy.next, style: .primary, isEnabled: isNextEnabled) {
                        hasAttemptedNext = true
                        guard isNextEnabled else { return }
                        onNext(draft)
                    }
                    if let blocker = draft.capacityBlocker {
                        Text(L10n.text(blocker.messageKey))
                            .font(AppFont.footnote)
                            .foregroundStyle(AppColor.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        )
        .appSheet(
            isPresented: $isNoteSheetPresented,
            config: AppSheetConfig(
                title: L10n.text("carry.order.note.sheetTitle"),
                detents: [.medium, .large],
                showsCloseButton: false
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
                }
            )
        }
        .modifier(HidesTabBarOnPush())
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
