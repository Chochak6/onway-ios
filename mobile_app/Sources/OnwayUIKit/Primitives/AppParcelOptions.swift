import SwiftUI

// MARK: - T774 · 选中淡青底（T767 设计稿 03 帧 `--brand-soft`）

/// 尺寸预设档位。S/M/L 带真实三维（选档写回），XL 无预设（选中直接展开自定义）。
public enum ParcelSizePreset: String, CaseIterable, Sendable, Hashable {
    case small
    case medium
    case large
    case extraLarge

    /// 圆钮上的字母标签。
    public var shortLabel: String {
        switch self {
        case .small: return "S"
        case .medium: return "M"
        case .large: return "L"
        case .extraLarge: return "XL"
        }
    }

    /// 预设三维（cm 字符串）。XL 无预设，返回 nil。
    public var dimensions: (length: String, width: String, height: String)? {
        switch self {
        case .small: return ("30", "20", "10")
        case .medium: return ("40", "30", "20")
        case .large: return ("80", "60", "40")
        case .extraLarge: return nil
        }
    }

    /// 圆钮副标（≤30cm 等）。XL 为 >80cm。
    public var captionKey: String {
        switch self {
        case .small: return "send.parcel.size.small.caption"
        case .medium: return "send.parcel.size.medium.caption"
        case .large: return "send.parcel.size.large.caption"
        case .extraLarge: return "send.parcel.size.extraLarge.caption"
        }
    }
}

/// 重量预设档。lessThanOne 写回 "1"（保整数契约：weightKg 是正整数 kg，
public enum ParcelWeightPreset: String, CaseIterable, Sendable, Hashable {
    case lessThanOne
    case one
    case three
    case five
    case ten

    /// 选档写回的 weightText。
    public var kilogramsText: String {
        switch self {
        case .lessThanOne: return "1"
        case .one: return "1"
        case .three: return "3"
        case .five: return "5"
        case .ten: return "10"
        }
    }

    /// 芯片文案 key。
    public var titleKey: String {
        switch self {
        case .lessThanOne: return "send.parcel.weight.lessThanOne"
        case .one: return "send.parcel.weight.preset1"
        case .three: return "send.parcel.weight.preset3"
        case .five: return "send.parcel.weight.preset5"
        case .ten: return "send.parcel.weight.preset10"
        }
    }
}

/// 包裹选项（Size / Weight / Item type 三段）。
public struct AppParcelOptions: View {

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
    /// Note 输入框焦点（走 `ObservableField` 的自绘/原生两层切换，与 bareInput 同机制）。
    @FocusState private var isNoteFocused: Bool

    // MARK: T732 可选顺序参数（默认 nil = 既有旧序，Carry/旧调用/旧基线零变化）

    /// 三段纵向顺序。`nil` = 旧序 size → weight → kind（Carry 等既有调用保持）；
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

            AppStepper(
                valueText: "\(current)",
                decreaseLabel: L10n.text("send.parcel.quantity.decrease"),
                increaseLabel: L10n.text("send.parcel.quantity.increase"),
                glass: glass,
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

                ObservableField(
                    kind: .plain,
                    text: note,
                    placeholder: L10n.text("send.parcel.note.placeholder"),
                    isFocused: $isNoteFocused,
                    isEnabled: isEnabled,
                    font: AppFont.body.weight(.semibold),
                    textColor: isEnabled ? AppColor.primary : AppColor.textDisabled,
                    placeholderColor: isEnabled ? AppColor.primary : AppColor.textDisabled
                )
                .accessibilityLabel(L10n.text("send.parcel.note.label"))
            }
        }
    }

    private func noteTapTarget(_ note: Binding<String>, action: @escaping () -> Void) -> some View {
        let text = note.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let isPlaceholder = text.isEmpty
        return noteChrome {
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
        .contentShape(RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous))
        .onTapGesture {
            guard isEnabled else { return }
            action()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isEnabled ? [.isButton] : [])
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
        return Button {
            selectPreset(item)
        } label: {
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
                .background(AppGlassChipBackground(isSelected: isSelected, isCircular: true))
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
        .buttonStyle(.plain)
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

            FlowLayout(spacing: AppSpacing.sm) {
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
        return Button {
            selectWeightPreset(item)
        } label: {
            chipLabel(L10n.text(item.titleKey), isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(L10n.text(item.titleKey))
    }

    private var customWeightChip: some View {
        Button {
            weightCustomExpanded = true
        } label: {
            chipLabel(L10n.text("send.parcel.weight.custom"), isSelected: isCustomWeight)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCustomWeight ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(L10n.text("send.parcel.weight.custom"))
    }

    private func chipLabel(_ title: String, isSelected: Bool, symbol: String? = nil) -> some View {
        HStack(spacing: AppSpacing.xs) {
            if let symbol {
                if glass {
                    AppGlassGlyph(symbol: symbol, size: 15, weight: .regular)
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
                AppGlassChipBackground(isSelected: isSelected)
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

    private var isCustomWeight: Bool {
        let presetValues = Set(ParcelWeightPreset.allCases.map(\.kilogramsText))
        return !weightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !presetValues.contains(weightText)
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

    // MARK: - Item type

    private static let kindRaws: [String] = ["documents", "parcel", "box", "fragile", "other"]

    private var effectiveKindRaws: [String] {
        kindOrder ?? Self.kindRaws
    }

    private var kindSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            sectionLabel(kindLabelText ?? L10n.text("send.parcel.itemType.label"), isRequired: isRequired)

            FlowLayout(spacing: AppSpacing.sm) {
                ForEach(effectiveKindRaws, id: \.self) { raw in
                    kindChip(raw)
                }
            }

            if kindRaw == "other" {
                otherNameField
            }
        }
    }

    private func kindSymbol(_ raw: String) -> String? {
        switch raw {
        case "documents": return AppIcon.Cargo.documents
        case "parcel": return AppIcon.Cargo.parcel
        case "fragile": return AppIcon.Cargo.fragile
        case "box", "other": return AppIcon.Cargo.box
        default: return nil
        }
    }

    private func kindChip(_ raw: String) -> some View {
        let isSelected = kindRaw == raw
        return Button {
            kindRaw = raw
        } label: {
            chipLabel(L10n.text("send.parcel.kind.\(raw)"), isSelected: isSelected, symbol: kindSymbol(raw))
        }
        .buttonStyle(.plain)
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

// MARK: - 44pt 圆钮步进器（T731 共用）

/// 44pt 圆钮步进器：`−` 值 `+`。
public struct AppStepper: View {

    private let valueText: String
    private let decreaseLabel: String
    private let increaseLabel: String
    private let glass: Bool
    private let onDecrease: () -> Void
    private let onIncrease: () -> Void

    @Environment(\.isEnabled) private var envEnabled

    public init(
        valueText: String,
        decreaseLabel: String,
        increaseLabel: String,
        glass: Bool = false,
        onDecrease: @escaping () -> Void,
        onIncrease: @escaping () -> Void
    ) {
        self.valueText = valueText
        self.decreaseLabel = decreaseLabel
        self.increaseLabel = increaseLabel
        self.glass = glass
        self.onDecrease = onDecrease
        self.onIncrease = onIncrease
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            classicBody
        }
    }

    private var classicBody: some View {
        HStack(spacing: 0) {
            stepButton(symbol: "minus", label: decreaseLabel, action: onDecrease)

            Spacer(minLength: AppSpacing.sm)

            Text(valueText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Spacer(minLength: AppSpacing.sm)

            stepButton(symbol: "plus", label: increaseLabel, action: onIncrease)
        }
    }

    // MARK: - T858 玻璃步进器（additive，仅 glass == true）

    private var glassBody: some View {
        HStack(spacing: 0) {
            glassStepButton(glyph: .minus, label: decreaseLabel, action: onDecrease)

            Spacer(minLength: AppSpacing.sm)

            Text(valueText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Spacer(minLength: AppSpacing.sm)

            glassStepButton(glyph: .plus, label: increaseLabel, action: onIncrease)
        }
    }

    private func glassStepButton(
        glyph: AppGlyph,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            AppGlyphView(glyph, size: 15, weight: .semibold)
                .foregroundStyle(envEnabled ? AppGlassColor.teal : AppGlassColor.ink3)
                .frame(width: AppGlassControlMetrics.stepperButton,
                       height: AppGlassControlMetrics.stepperButton)
                .glassSurface(.soft, radius: AppGlassControlMetrics.stepperButton / 2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func stepButton(
        symbol: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(AppFont.body.weight(.semibold))
                .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                .background {
                    Circle().fill(AppColor.segmentTrack)
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
