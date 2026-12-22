import SwiftUI
import OnwayUIKit

// MARK: - T956 · Send 寄件 Parcel 专用选项组件（设计 07）
//
// 来源：`AppParcelOptions`（OnwayUIKit，共用给 Carry 等，未改）。T956 按设计 07 只需两处差异：
//  1. 物品类型胶囊为纯文字（无图标）→ 本副本不传 symbol（并移除 kindSymbol）；
//  2. 数量步进右侧显示「最少 1 件」（`SendParcelCopy.quantityMinimum`，t13 / ink2）。
// 其余（尺寸圆盘、重量胶囊/自定义、其他品名、备注行、验证/错误样式、glass 样式）与 AppParcelOptions 一致。

struct SendParcelOptions: View {

    // MARK: 状态绑定（页面持有，组件只读写）

    @Binding private var preset: ParcelSizePreset?
    @Binding private var lengthText: String
    @Binding private var widthText: String
    @Binding private var heightText: String
    @Binding private var weightText: String
    @Binding private var kindRaw: String
    @Binding private var otherName: String

    // MARK: 错误文案（外部生成，组件只渲染）

    private let lengthError: String?
    private let widthError: String?
    private let heightError: String?
    private let weightError: String?
    private let otherNameError: String?
    private let summaryText: String?

    private let isEnabled: Bool
    private let isRequired: Bool

    private let sizeLabelText: String?
    private let weightLabelText: String?
    private let kindLabelText: String?

    // MARK: T731 可选扩展段（默认 nil：不传就不渲染，旧调用与旧基线零变化）

    private let quantity: Binding<Int>?
    private let note: Binding<String>?
    private let onTapNote: (() -> Void)?
    /// Note 输入框焦点（T956：Send 私有副本改用 public `AppTextField.bareInput` 的 Binding 焦点桥）。
    @State private var isNoteFocused = false

    // MARK: T732 可选顺序参数（默认 nil = 既有旧序，Carry/旧调用/旧基线零变化）

    /// 三段纵向顺序。`nil` = 默认 size → weight → kind（Carry 等既有调用保持）；
    /// 传数组时按数组顺序渲染列出的段，未列出的段按默认顺序追加在后。
    public enum SectionOrder: String, Sendable, Hashable {
        case size, weight, kind
    }

    private let sectionOrder: [SectionOrder]?
    private let kindOrder: [String]?
    private let glass: Bool

    public init(
        preset: Binding<ParcelSizePreset?>,
        lengthText: Binding<String>,
        widthText: Binding<String>,
        heightText: Binding<String>,
        weightText: Binding<String>,
        kindRaw: Binding<String>,
        otherName: Binding<String>,
        lengthError: String? = nil,
        widthError: String? = nil,
        heightError: String? = nil,
        weightError: String? = nil,
        otherNameError: String? = nil,
        summaryText: String? = nil,
        isEnabled: Bool = true,
        isRequired: Bool = true,
        sizeLabel: String? = nil,
        weightLabel: String? = nil,
        kindLabel: String? = nil,
        quantity: Binding<Int>? = nil,
        note: Binding<String>? = nil,
        onTapNote: (() -> Void)? = nil,
        sectionOrder: [SectionOrder]? = nil,
        kindOrder: [String]? = nil,
        glass: Bool = false
    ) {
        _preset = preset
        _lengthText = lengthText
        _widthText = widthText
        _heightText = heightText
        _weightText = weightText
        _kindRaw = kindRaw
        _otherName = otherName
        self.lengthError = lengthError
        self.widthError = widthError
        self.heightError = heightError
        self.weightError = weightError
        self.otherNameError = otherNameError
        self.summaryText = summaryText
        self.isEnabled = isEnabled
        self.isRequired = isRequired
        self.sizeLabelText = sizeLabel
        self.weightLabelText = weightLabel
        self.kindLabelText = kindLabel
        self.quantity = quantity
        self.note = note
        self.onTapNote = onTapNote
        self.sectionOrder = sectionOrder
        self.kindOrder = kindOrder
        self.glass = glass
    }

    private var orderedSections: [SectionOrder] {
        sectionOrder ?? [.size, .weight, .kind]
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            ForEach(orderedSections, id: \.self) { section in
                switch section {
                case .size:   sizeSection
                case .weight: weightSection
                case .kind:   kindSection
                }
            }
            if let quantity {
                quantitySection(quantity)
            }
            if let note {
                noteSection(note)
            }

            if let summaryText, !summaryText.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.warning)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .accessibilityHidden(true)
                    Text(summaryText)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.6)
    }

    // MARK: - 段标题

    private func sectionLabel(_ title: String, isRequired: Bool = true) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppFont.subheadline.weight(.semibold))
                .foregroundStyle(isEnabled ? AppColor.textPrimary : AppColor.textDisabled)
            if isRequired {
                Text("*")
                    .font(AppFont.subheadline.weight(.semibold))
                    .foregroundStyle(AppColor.primary)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isRequired ? "\(title) *" : title)
    }

    // MARK: - Quantity（T731 可选段）

    private func quantitySection(_ quantity: Binding<Int>) -> some View {
        let current = quantity.wrappedValue
        let label = L10n.text("send.parcel.quantity.label")
        return HStack(alignment: .center, spacing: AppSpacing.lg) {
            sectionLabel(label, isRequired: false)

            SendParcelStepper(
                valueText: "\(current)",
                decreaseLabel: L10n.text("send.parcel.quantity.decrease"),
                increaseLabel: L10n.text("send.parcel.quantity.increase"),
                glass: glass,
                decreasesEnabled: current > Self.minQuantity,
                onDecrease: {
                    quantity.wrappedValue = Self.clampedQuantity(quantity.wrappedValue - 1)
                },
                onIncrease: {
                    quantity.wrappedValue = Self.clampedQuantity(quantity.wrappedValue + 1)
                }
            )
            .font(AppFont.body.weight(.bold))
            .disabled(!isEnabled)
            .fixedSize(horizontal: true, vertical: false)
            .padding(AppSpacing.xs)
            .background {
                if glass {
                    Capsule(style: .continuous)
                        .fill(AppGlassLevel.glassStrong.fill)
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(AppGlassColor.glassBorder,
                                              lineWidth: AppGlassControlMetrics.hairline)
                        }
                        .shadow(color: AppGlassLevel.glassStrong.shadowColor,
                                radius: 10, x: 0, y: 4)
                } else {
                    Capsule(style: .continuous)
                        .fill(AppColor.surface)
                        .overlay {
                            Capsule(style: .continuous)
                                .stroke(AppColor.outline, lineWidth: AppStroke.hairline)
                        }
                }
            }

            Text(SendParcelCopy.quantityMinimum)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
        }
    }

    static let minQuantity = 1
    static let maxQuantity = 99

    static func clampedQuantity(_ value: Int) -> Int {
        min(maxQuantity, max(minQuantity, value))
    }

    // MARK: - Note（T731 可选段；T745 支持弹窗输入）

    @ViewBuilder
    private func noteSection(_ note: Binding<String>) -> some View {
        if let onTapNote {
            noteTapTarget(note, action: onTapNote)
        } else {
            noteInlineField(note)
        }
    }

    private func noteInlineField(_ note: Binding<String>) -> some View {
        noteChrome {
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: "text.bubble")
                    .font(AppFont.subheadline)
                    .foregroundStyle(isEnabled ? AppColor.primary : AppColor.textDisabled)
                    .accessibilityHidden(true)

                AppTextField.bareInput(
                    kind: .plain,
                    text: note,
                    placeholder: L10n.text("send.parcel.note.placeholder"),
                    isFocused: $isNoteFocused,
                    isEnabled: isEnabled
                )
                .accessibilityLabel(L10n.text("send.parcel.note.label"))
            }
        }
    }

    private func noteTapTarget(_ note: Binding<String>, action: @escaping () -> Void) -> some View {
        let text = note.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let isPlaceholder = text.isEmpty
        return AppPlainButton(action: {
            guard isEnabled else { return }
            action()
        }) {
            noteChrome {
                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: "text.bubble")
                        .font(AppFont.subheadline)
                        .foregroundStyle(isEnabled ? AppColor.primary : AppColor.textDisabled)
                        .accessibilityHidden(true)

                    Text(isPlaceholder ? L10n.text("send.parcel.note.placeholder") : text)
                        .font(AppFont.subheadline.weight(.semibold))
                        .foregroundStyle(isEnabled ? AppColor.primary : AppColor.textDisabled)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                }
            }
        }
        .accessibilityLabel(noteAccessibilityLabel(isPlaceholder: isPlaceholder, text: text))
    }

    private func noteAccessibilityLabel(isPlaceholder: Bool, text: String) -> String {
        let label = L10n.text("send.parcel.note.label")
        return isPlaceholder ? label : "\(label), \(text)"
    }

    private func noteChrome<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, 11)
            .frame(minHeight: 48)
            .background {
                RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous)
                    .fill(AppColor.surface)
            }
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous)
                    .stroke(
                        AppColor.primary.opacity(isEnabled ? 0.55 : 0.25),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 4])
                    )
            }
    }

    // MARK: - Size

    private var sizeSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            sectionLabel(sizeLabelText ?? L10n.text("send.parcel.size.label"), isRequired: isRequired)

            HStack(spacing: AppSpacing.md) {
                ForEach(ParcelSizePreset.allCases, id: \.self) { item in
                    sizeButton(item)
                }
                Spacer(minLength: 0)
            }

            if preset == .extraLarge {
                customDimensionsFields
            }
        }
    }

    private func sizeButton(_ item: ParcelSizePreset) -> some View {
        let isSelected = preset == item
        return AppPlainButton(action: {
            selectPreset(item)
        }) {
            if glass {
                VStack(spacing: 1) {
                    Text(item.shortLabel)
                        .appGlassType(.t17)
                        .lineLimit(1)
                    Text(L10n.text(item.captionKey))
                        .appGlassType(.t11)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .foregroundStyle(isSelected ? AppGlassColor.teal : AppGlassColor.ink2)
                .frame(width: 64, height: 64)
                .background(SendParcelChipBackground(isSelected: isSelected, isCircular: true))
                .contentShape(Circle())
            } else {
                VStack(spacing: 1) {
                    Text(item.shortLabel)
                        .font(AppFont.body.weight(.bold))
                        .lineLimit(1)
                    Text(L10n.text(item.captionKey))
                        .font(AppFont.captionSmall.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .foregroundStyle(isSelected ? AppColor.primary : AppColor.textSecondary)
                .frame(width: 64, height: 64)
                .background {
                    Circle()
                        .fill(isSelected ? AppColor.primaryContainerSoft : AppColor.segmentTrack)
                        .overlay {
                            if isSelected {
                                Circle()
                                    .strokeBorder(AppColor.primary, lineWidth: 1.5)
                            }
                        }
                }
                .contentShape(Circle())
            }
        }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel("\(L10n.text("send.parcel.size.label")) \(item.shortLabel), \(L10n.text(item.captionKey))")
    }

    private var customDimensionsFields: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.sm) {
                dimensionField(
                    text: $lengthText,
                    placeholder: L10n.text("send.parcel.dimension.length"),
                    errorMessage: lengthError,
                    label: L10n.text("send.parcel.dimension.length")
                )
                dimensionField(
                    text: $widthText,
                    placeholder: L10n.text("send.parcel.dimension.width"),
                    errorMessage: widthError,
                    label: L10n.text("send.parcel.dimension.width")
                )
                dimensionField(
                    text: $heightText,
                    placeholder: L10n.text("send.parcel.dimension.height"),
                    errorMessage: heightError,
                    label: L10n.text("send.parcel.dimension.height")
                )
            }

            let dimensionErrors = [lengthError, widthError, heightError].compactMap { $0 }
            if !dimensionErrors.isEmpty {
                Text(dimensionErrors.joined(separator: " · "))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dimensionField(
        text: Binding<String>,
        placeholder: String,
        errorMessage: String?,
        label: String
    ) -> some View {
        HStack(spacing: AppSpacing.xs) {
            AppTextField.bareInput(
                kind: .decimal,
                text: text,
                placeholder: placeholder,
                errorMessage: errorMessage,
                horizontalPadding: 8
            )
            .monospacedDigit()
            .accessibilityLabel(label)

            Text(L10n.text("send.parcel.unit.cm"))
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    private func selectPreset(_ item: ParcelSizePreset) {
        preset = item
        if let dimensions = item.dimensions {
            lengthText = dimensions.length
            widthText = dimensions.width
            heightText = dimensions.height
        }
    }

    // MARK: - Weight

    private var weightSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                sectionLabel(weightLabelText ?? L10n.text("send.parcel.weight.label"), isRequired: isRequired)
                if isCustomWeight {
                    Text(L10n.text("send.parcel.weight.custom.echo", [weightText]))
                        .font(AppFont.captionSmall.weight(.bold))
                        .foregroundStyle(AppColor.primary)
                }
            }

            SendParcelFlowLayout(spacing: AppSpacing.sm) {
                ForEach(ParcelWeightPreset.allCases, id: \.self) { item in
                    weightChip(item)
                }
                customWeightChip
            }

            if weightCustomExpanded || isCustomWeight || weightError != nil {
                customWeightField
            }

            if isCustomWeight {
                Text(L10n.text("send.parcel.weight.custom.help"))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }
        }
    }

    private func weightChip(_ item: ParcelWeightPreset) -> some View {
        let isSelected = !isCustomWeight && weightText == item.kilogramsText && selectedWeightPreset == item
        return AppPlainButton(action: {
            selectWeightPreset(item)
        }) {
            chipLabel(L10n.text(item.titleKey), isSelected: isSelected)
        }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(L10n.text(item.titleKey))
    }

    private var customWeightChip: some View {
        AppPlainButton(action: {
            enterCustomWeight()
        }) {
            chipLabel(L10n.text("send.parcel.weight.custom"), isSelected: isCustomWeight)
        }
        .accessibilityAddTraits(isCustomWeight ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(L10n.text("send.parcel.weight.custom"))
    }

    private func chipLabel(_ title: String, isSelected: Bool, symbol: String? = nil) -> some View {
        HStack(spacing: AppSpacing.xs) {
            if let symbol {
                if glass {
                    SendParcelGlassGlyph(symbol: symbol, size: 15, weight: .regular)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: symbol)
                        .font(AppFont.subheadline)
                        .accessibilityHidden(true)
                }
            }
            if glass {
                Text(title)
                    .appGlassType(.t15)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .lineLimit(1)
            } else {
                Text(title)
                    .font(
                        isSelected
                            ? AppFont.subheadline.weight(.semibold)
                            : AppFont.subheadline.weight(.medium)
                    )
                    .lineLimit(1)
            }
        }
        .foregroundStyle(
            glass
                ? (isSelected ? AppGlassColor.teal : AppGlassColor.ink2)
                : (isSelected ? AppColor.primary : AppColor.textSecondary)
        )
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .background {
            if glass {
                SendParcelChipBackground(isSelected: isSelected)
            } else {
                Capsule(style: .continuous)
                    .fill(isSelected ? AppColor.primaryContainerSoft : AppColor.segmentTrack)
                    .overlay {
                        if isSelected {
                            Capsule(style: .continuous)
                                .strokeBorder(AppColor.primary, lineWidth: 1.5)
                        }
                    }
            }
        }
        .frame(minHeight: 36)
        .contentShape(Capsule(style: .continuous))
    }

    @ViewBuilder
    private var customWeightField: some View {
        HStack(spacing: AppSpacing.xs) {
            AppTextField.bareInput(
                kind: .decimal,
                text: customWeightBinding,
                placeholder: L10n.text("send.parcel.weight.custom.placeholder"),
                errorMessage: weightError,
                horizontalPadding: 8
            )
            .monospacedDigit()
            .accessibilityLabel(L10n.text("send.parcel.weight.label"))

            Text(L10n.text("send.parcel.unit.kg"))
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityHidden(true)
        }

        if let weightError {
            Text(weightError)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.danger)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 是否为「有效的自定义重量」。T971（P2-2）：非预设之外还必须是合法重量（>0、≤500、十进制字面量）——
    /// 输入 0/abc/500.01 时不把原文当有效值回显（badge「自定义 X kg」/ help 行/「自定义」选中态都随之收起），
    /// 行内错误由 `weightError` 单独显示。
    private var isCustomWeight: Bool {
        let presetValues = Set(ParcelWeightPreset.allCases.map(\.kilogramsText))
        let trimmed = weightText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty
            && !presetValues.contains(trimmed)
            && ParcelValidation.positiveKilograms(trimmed) != nil
    }

    @State private var weightCustomExpanded = false

    @State private var selectedWeightPreset: ParcelWeightPreset?

    private var customWeightBinding: Binding<String> {
        Binding(
            get: { weightText },
            set: { newValue in
                weightText = newValue
                selectedWeightPreset = nil
            }
        )
    }

    private func selectWeightPreset(_ item: ParcelWeightPreset) {
        weightCustomExpanded = false
        selectedWeightPreset = item
        weightText = item.kilogramsText
    }

    /// T956：进入「自定义」时若框里还是预设旧值（如 3），先清空 → 首键即替换，不会拼成 32.5。
    private func enterCustomWeight() {
        weightCustomExpanded = true
        if ParcelWeightPreset.allCases.contains(where: { $0.kilogramsText == weightText }) {
            weightText = ""
        }
        selectedWeightPreset = nil
    }

    // MARK: - Item type

    private static let kindRaws: [String] = ["documents", "parcel", "box", "fragile", "other"]

    private var effectiveKindRaws: [String] {
        kindOrder ?? Self.kindRaws
    }

    private var kindSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            sectionLabel(kindLabelText ?? L10n.text("send.parcel.itemType.label"), isRequired: isRequired)

            SendParcelFlowLayout(spacing: AppSpacing.sm) {
                ForEach(effectiveKindRaws, id: \.self) { raw in
                    kindChip(raw)
                }
            }

            if kindRaw == "other" {
                otherNameField
            }
        }
    }

    private func kindChip(_ raw: String) -> some View {
        let isSelected = kindRaw == raw
        return AppPlainButton(action: {
            kindRaw = raw
        }) {
            chipLabel(L10n.text("send.parcel.kind.\(raw)"), isSelected: isSelected)
        }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(L10n.text("send.parcel.kind.\(raw)"))
    }

    @ViewBuilder
    private var otherNameField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.xs) {
                AppTextField.bareInput(
                    kind: .plain,
                    text: $otherName,
                    placeholder: L10n.text("send.parcel.otherName.placeholder"),
                    errorMessage: otherNameError
                )
                .accessibilityLabel(L10n.text("send.parcel.otherName.label"))
            }

            if let otherNameError {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.warning)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .accessibilityHidden(true)
                    Text(otherNameError)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Send 专用流式布局（复制自 OnwayUIKit FlowLayout，供本文件胶囊换行）

struct SendParcelFlowLayout: Layout {

    var spacing: CGFloat = AppSpacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)

        let height = rows.reduce(CGFloat.zero) { partial, row in
            partial + row.height + (row.index > 0 ? spacing : 0)
        }
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: min(width, maxWidth), height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) {
        let rows = computeRows(maxWidth: bounds.width, subviews: subviews)

        var y = bounds.minY
        for row in rows {
            if row.index > 0 { y += spacing }
            var x = bounds.minX
            for item in row.items {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += row.height
        }
    }

    // MARK: 分行计算

    private struct Item {
        let index: Int
        let size: CGSize
    }

    private struct Row {
        let index: Int
        let items: [Item]
        let width: CGFloat
        let height: CGFloat
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current: [Item] = []
        var currentWidth: CGFloat = 0
        var currentHeight: CGFloat = 0
        var rowIndex = 0

        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)

            let needed = current.isEmpty ? size.width : currentWidth + spacing + size.width
            if needed > maxWidth && !current.isEmpty {
                rows.append(Row(
                    index: rowIndex,
                    items: current,
                    width: currentWidth,
                    height: currentHeight
                ))
                rowIndex += 1
                current = [Item(index: index, size: size)]
                currentWidth = size.width
                currentHeight = size.height
            } else {
                current.append(Item(index: index, size: size))
                currentWidth = needed
                currentHeight = max(currentHeight, size.height)
            }
        }

        if !current.isEmpty {
            rows.append(Row(
                index: rowIndex,
                items: current,
                width: currentWidth,
                height: currentHeight
            ))
        }
        return rows
    }
}

// MARK: - Send 私有玻璃辅助（复制自 OnwayUIKit AppGlassControls，仅本文件可见）

struct SendParcelGlassGlyph: View {
    private let symbol: String
    private let size: CGFloat
    private let weight: Font.Weight

    init(symbol: String, size: CGFloat, weight: Font.Weight = .medium) {
        self.symbol = symbol
        self.size = size
        self.weight = weight
    }

    var body: some View {
        if let glyph = AppGlyph(symbolName: symbol) {
            AppGlyphView(glyph, size: size, weight: weight)
        } else {
            Image(systemName: symbol)
                .font(.system(size: size, weight: weight))
                // 纯装饰：语义由调用方的文案/无障碍标签承担，避免读屏念出符号名。
                .accessibilityHidden(true)
        }
    }
}

struct SendParcelChipBackground: View {
    let isSelected: Bool
    let isCircular: Bool

    init(isSelected: Bool, isCircular: Bool = false) {
        self.isSelected = isSelected
        self.isCircular = isCircular
    }

    @ViewBuilder
    var body: some View {
        if isCircular {
            Circle()
                .fill(isSelected ? AnyShapeStyle(AppGlassColor.soft) : AppGlassLevel.soft.fill)
                .overlay {
                    Circle()
                        .strokeBorder(
                            isSelected ? AppGlassColor.teal : AppGlassColor.glassBorder,
                            lineWidth: isSelected ? AppGlassControlMetrics.errorBorderWidth
                                : AppGlassControlMetrics.hairline
                        )
                }
        } else {
            Capsule(style: .continuous)
                .fill(isSelected ? AnyShapeStyle(AppGlassColor.soft) : AppGlassLevel.soft.fill)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isSelected ? AppGlassColor.teal : AppGlassColor.glassBorder,
                            lineWidth: isSelected ? AppGlassControlMetrics.errorBorderWidth
                                : AppGlassControlMetrics.hairline
                        )
                }
        }
    }
}

// MARK: - T956 · Send 数量步进器（AppStepper 本地变体：min=1 时减号 disabled/置灰）

/// 与 UIKit `AppStepper` 同外观（glass 圆钮 + 胶囊壳），增加 `decreasesEnabled`：
/// 数量到最小值 1 时减号置灰（ink3）且不可点；加号照常。页层按钮走 `AppPlainButton`（G-14）。
private struct SendParcelStepper: View {

    let valueText: String
    let decreaseLabel: String
    let increaseLabel: String
    let glass: Bool
    let decreasesEnabled: Bool
    let onDecrease: () -> Void
    let onIncrease: () -> Void

    @Environment(\.isEnabled) private var envEnabled

    var body: some View {
        if glass {
            glassBody
        } else {
            classicBody
        }
    }

    private var glassBody: some View {
        HStack(spacing: 0) {
            glassStepButton(glyph: .minus, label: decreaseLabel, disabled: !decreasesEnabled || !envEnabled, action: onDecrease)

            Spacer(minLength: AppSpacing.sm)

            Text(valueText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Spacer(minLength: AppSpacing.sm)

            glassStepButton(glyph: .plus, label: increaseLabel, disabled: !envEnabled, action: onIncrease)
        }
    }

    private var classicBody: some View {
        HStack(spacing: 0) {
            classicStepButton(symbol: "minus", label: decreaseLabel, disabled: !decreasesEnabled || !envEnabled, action: onDecrease)

            Spacer(minLength: AppSpacing.sm)

            Text(valueText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Spacer(minLength: AppSpacing.sm)

            classicStepButton(symbol: "plus", label: increaseLabel, disabled: !envEnabled, action: onIncrease)
        }
    }

    private func glassStepButton(
        glyph: AppGlyph,
        label: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        AppPlainButton(action: { if !disabled { action() } }) {
            AppGlyphView(glyph, size: 15, weight: .semibold)
                .foregroundStyle(disabled ? AppGlassColor.ink3 : AppGlassColor.teal)
                .frame(width: AppGlassControlMetrics.stepperButton,
                       height: AppGlassControlMetrics.stepperButton)
                .glassSurface(.soft, radius: AppGlassControlMetrics.stepperButton / 2)
                .contentShape(Circle())
        }
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    private func classicStepButton(
        symbol: String,
        label: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        AppPlainButton(action: { if !disabled { action() } }) {
            Image(systemName: symbol)
                .font(AppFont.body.weight(.semibold))
                .foregroundStyle(disabled ? AppColor.textDisabled : AppColor.primary)
                // 按钮语义由下面的 .accessibilityLabel(label) 提供，图标本身不单独朗读。
                .accessibilityHidden(true)
                .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                .background {
                    Circle().fill(AppColor.segmentTrack)
                }
                .contentShape(Circle())
        }
        .disabled(disabled)
        .accessibilityLabel(label)
    }
}

