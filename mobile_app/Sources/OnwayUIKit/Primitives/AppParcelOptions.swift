// OnwayUIKit —— 包裹选项共用组件
//
// 职责（T644，按 T639 v3 定版）：只画 Size / Weight / Item type 三段的选择与输入，
// 不持有业务状态的唯一真源——preset、三个尺寸字符串、weightText、kindRaw、
// otherName 全部由调用方 Binding 持有；T645 在 OnwayUI 层把
// ParcelDimensions ↔ 三个字符串、ParcelKind ↔ rawValue 做适配。
//
// 为什么 kind 收 String 而不是 ParcelKind：ParcelKind 定义在 OnwayUI，
// OnwayUIKit 不能反向依赖页面层（Package.swift 的单向依赖）。rawValue 与
// ParcelKind 的 rawValue 一致（documents/parcel/box/fragile/other），
// 页面层负责双向转换，组件只认字符串。
//
// 为什么错误文案由外部传入：校验是业务口径（尺寸 1–3000cm、重量 1–500kg、
// Other 品名必填），真源在 OnwayUI 的 ParcelValidation + FieldErrorText。
// 组件只负责把 errorMessage 渲染成红边 + 红字行，不在组件内做校验、
// 不拼接汇总——汇总 summaryText 也由外部拼好传入。
//
// 状态对齐 T639 六组中的组件本体部分：聚焦（灰底+品牌边，沿 AppTextField
// bareInput 五态）、输入中/清空、错误、禁用（isEnabled=false 时整组灰字
// 且控件不可点）、选中。键盘顶 Next 与提交中 loading 由页面外壳负责。
//
// T731（Sender v3 定稿）：追加两个**可选**段，默认 nil 不渲染（旧调用与既有基线零变化）：
//   · Quantity：− n + 步进器（1...99），复用本文件 AppStepper；
//   · Note：虚线框备注输入（占位「Add a note (optional)」）。
// 金额步进（Review）也走同一个 AppStepper（44pt 圆钮），不另造第二套视觉。

import SwiftUI

// MARK: - T774 · 选中淡青底（T767 设计稿 03 帧 `--brand-soft`）
//
// `.sz.on{background:var(--brand-soft)}` / `.cap.on{background:var(--brand-soft)}`：
// 浅 #E6F2F0 / 深 rgba(45,212,191,0.12) —— 直接用主干 token `AppColor.primaryContainerSoft`
// （T773 已合并进主干 ec07c92，值与设计稿同源）。
// 曾因 T773 未合并而在此局部定义同值常量；T773 落地后已删除，避免硬编码颜色触发门禁。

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
/// 现行 positiveKilograms 只接受整数；<1 的精确值在提交时统一记 1kg）。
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
    /// 汇总行（外部拼好，如「还差：尺寸、重量」）。nil 时不渲染。
    private let summaryText: String?

    private let isEnabled: Bool
    /// 三段标题是否带必填星号（T657）。寄件默认 true；承运「可带」段传 false（全部可选）。
    private let isRequired: Bool

    // T645 承运语境文案参数（可选）：nil 时用寄件语境默认键。
    // 承运容量页传 carry.capacity.* 三键（可带尺寸/可带重量/可带物品类型）；
    // kind 五项标签两页共用现有 send.parcel.kind.*，不另造。
    private let sizeLabelText: String?
    private let weightLabelText: String?
    private let kindLabelText: String?

    // MARK: T731 可选扩展段（默认 nil：不传就不渲染，旧调用与旧基线零变化）

    /// Quantity 绑定（1...99；默认 1 由调用方种入）。nil = 不渲染 Quantity 段。
    private let quantity: Binding<Int>?
    /// Note 备注绑定。nil = 不渲染 Note 输入段。
    private let note: Binding<String>?
    /// Note 段的点击回调（T745）。非 nil 时 Note 段渲染成**只读可点**的虚线框
    /// （未填显示占位、已填显示当前文本），点击交给调用方弹 sheet 输入；
    /// nil 时保持 T731 的内嵌输入行为 —— Carry 等旧调用与旧基线零变化。
    private let onTapNote: (() -> Void)?
    /// Note 输入框焦点（走 `ObservableField` 的自绘/原生两层切换，与 bareInput 同机制）。
    @FocusState private var isNoteFocused: Bool

    // MARK: T732 可选顺序参数（默认 nil = 既有旧序，Carry/旧调用/旧基线零变化）

    /// 三段纵向顺序。`nil` = 旧序 size → weight → kind（Carry 等既有调用保持）；
    /// 寄件 v3 定稿 02/11 帧为 Size → Item type → Weight，传 `[.size, .kind, .weight]`。
    public enum SectionOrder: String, Sendable, Hashable {
        case size, weight, kind
    }

    /// 三段纵向顺序覆盖；nil = 旧序。不传时行为与 T731 前逐字一致。
    private let sectionOrder: [SectionOrder]?
    /// Item type 胶囊顺序覆盖（rawValue 列表）；nil = 旧序 documents/parcel/box/fragile/other。
    private let kindOrder: [String]?
    /// T858 玻璃重设计：尺寸圆 chip / 重量与物品类型胶囊 / 数量胶囊走 AppGlass* token；默认 `false` 旧外观不变。
    private let glass: Bool

    /// - Parameters:
    ///   - preset: 当前尺寸档；nil = 未选。s/m/l 选中时三维文本由组件写回预设值；
    ///     extraLarge 选中展开自定义三框，绑同一组 length/width/height。
    ///   - kindRaw: ParcelKind 的 rawValue（documents/parcel/box/fragile/other）。
    ///     适配在 T645 的 OnwayUI 层做。
    ///   - lengthError/widthError/heightError/weightError/otherNameError:
    ///     外部生成的逐字段错误文案；非 nil 时该格（或该段）红边 + 红字行。
    ///   - summaryText: 外部拼好的汇总行；组件不拼接。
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

    /// 实际段序：nil = 既有旧序（size → weight → kind，Carry 等旧调用不变）。
    private var orderedSections: [SectionOrder] {
        sectionOrder ?? [.size, .weight, .kind]
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T732：可选段序。nil 时按旧序 [.size, .weight, .kind] 渲染，与 T731 前逐字同布局。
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

    /// 数量段：左「Quantity」标签 + 右侧胶囊步进器（− n +）。
    /// 不传 `quantity` 时整段不存在（旧调用不渲染）。
    private func quantitySection(_ quantity: Binding<Int>) -> some View {
        let current = quantity.wrappedValue
        let label = L10n.text("send.parcel.quantity.label")
        return HStack(alignment: .center, spacing: AppSpacing.lg) {
            sectionLabel(label, isRequired: false)

            // T758：边界由调用处表达（组件不再收 canDecrease/canIncrease）。
            // 到边界时把对应圆钮 `.disabled`，SwiftUI 自动灰化并挡点击。
            AppStepper(
                valueText: "\(current)",
                decreaseLabel: L10n.text("send.parcel.quantity.decrease"),
                increaseLabel: L10n.text("send.parcel.quantity.increase"),
                glass: glass,
                // 点按回调读绑定的**实时**值（不捕获渲染期快照 `current`）：
                // 连点两下时第一下已写入，第二下必须基于新值再走一步，不能丢步。
                onDecrease: {
                    quantity.wrappedValue = Self.clampedQuantity(quantity.wrappedValue - 1)
                },
                onIncrease: {
                    quantity.wrappedValue = Self.clampedQuantity(quantity.wrappedValue + 1)
                }
            )
            .font(AppFont.body.weight(.bold))
            .disabled(!isEnabled)
            // 胶囊按内容收紧：两个 44pt 圆钮 + 数字，不占满整行（Review 金额步进才铺满）。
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

    /// Quantity 的合法区间（1...99）。
    static let minQuantity = 1
    static let maxQuantity = 99

    /// 步进落值统一夹在 1...99：外部种入 0 / 150 这类越界值时，一次点按就回到合法区间，
    /// 不把越界值继续写回去。
    static func clampedQuantity(_ value: Int) -> Int {
        min(maxQuantity, max(minQuantity, value))
    }

    // MARK: - Note（T731 可选段；T745 支持弹窗输入）

    /// 备注段：虚线圆角框（14pt 圆角 / 1.5pt 虚线 / 约 48 高）+ 气泡图标 + 主色文本。
    ///
    /// 两种形态（由 `onTapNote` 是否传决定，旧调用零变）：
    ///   · **无回调**（T731 旧行为）：内嵌 `ObservableField` 输入，就地打字；
    ///   · **有回调**（T745）：只读可点 —— 未填显示占位、已填显示当前备注文本
    ///     （单行截断），点击整段交给调用方弹 `AppSheet`。输入控件不在这里，
    ///     键盘避让由 sheet 自己负责。
    @ViewBuilder
    private func noteSection(_ note: Binding<String>) -> some View {
        if let onTapNote {
            noteTapTarget(note, action: onTapNote)
        } else {
            noteInlineField(note)
        }
    }

    /// T731 旧形态：内嵌输入（Carry 等不传 `onTapNote` 的调用保持原样）。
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

    /// T745 新形态：只读可点（未填 = 占位；已填 = 当前文本，单行 tail 截断）。
    ///
    /// 为什么单行截断：这一格在表单里固定 ~48 高，备注可能很长；让它换行会把
    /// Weight/Quantity 与下面的 Next 一起往下推，滚动位置随备注长度跳动。
    /// 完整内容在弹窗里看/改，这里只表达「有没有备注、大概写了什么」。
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

    /// 读屏文案：说清「这是什么、现在有没有内容、点了会怎样」。
    private func noteAccessibilityLabel(isPlaceholder: Bool, text: String) -> String {
        let label = L10n.text("send.parcel.note.label")
        return isPlaceholder ? label : "\(label), \(text)"
    }

    /// 虚线框外观（两种形态共用一份，避免两处各画一遍导致圆角/虚线漂移）。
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
                                // T767 `.sz.on{box-shadow:inset 0 0 0 1.5px var(--brand)}` —— 真内描边。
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
        // T774：读屏含「尺寸 + 范围」（如 `Size M, ≤50cm`），不再只有裸字母。
        .accessibilityLabel("\(L10n.text("send.parcel.size.label")) \(item.shortLabel), \(L10n.text(item.captionKey))")
    }

    /// XL 自定义三框：三格 + cm 单位，逐格错误红边由外部 errorMessage 驱动。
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
        // XL 无预设：不写三维，直接展开自定义（同组 Binding 已绑三框）。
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

            // T682：展开条件含 isCustomWeight 本身——返回再进时组件 @State
            // 重置为收起，但值还在（501），展开框必须随值恢复（否则值在
            // HomeView 里、画面却看不见）。等价于 onAppear 按值种入，
            // 且外部改值（回填）时也自愈，不依赖生命周期回调时序。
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

    /// T774：T767 `.cap` 胶囊 —— 高 36 左右、胶囊底、选中 `brand-soft` 底 + 1.5pt 内描边 +
    /// primary 字（选中 600 / 未选 500）；`symbol` 可选（Item type 五枚带 15pt 图标，Weight 不带）。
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

    /// 当前是否为自定义重量：weightText 不在预设值集合内（外部写入任意值即自定义）。
    private var isCustomWeight: Bool {
        let presetValues = Set(ParcelWeightPreset.allCases.map(\.kilogramsText))
        return !weightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !presetValues.contains(weightText)
    }

    /// 展开态独立于 isCustomWeight：点「自定义」芯片展开输入框；选预设档收起。
    @State private var weightCustomExpanded = false

    /// 记住选中的预设档，避免 <1 与 1 同为 "1" 时双高亮。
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

    // 默认旧序（documents/parcel/box/fragile/other，T645 起）——CarryCanCarry 等旧调用不受影响。
    // T732：寄件 v3 定稿 02/11 帧的胶囊顺序是 Documents/Parcel/Fragile/Box/Other，
    // 由 SendParcelView 经可选 `kindOrder` 传入；这里默认值保持旧序、旧基线零变化。
    private static let kindRaws: [String] = ["documents", "parcel", "box", "fragile", "other"]

    /// 当前生效的 Item type 胶囊顺序：`kindOrder` 未传时即旧序。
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

    /// T774：Item type 胶囊左侧图标（T767 03 帧五枚都带图标；Other 与 Box 同为立方体）。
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
///
/// 一处定义、两处使用，不另造第二套视觉：
///   · `AppParcelOptions` 的 Quantity 段（胶囊内紧凑态：`.fixedSize(horizontal: true, vertical: false)`）；
///   · T732 Review 的金额步进（卡片内铺满：不给宽度约束，两圆钮贴边、金额居中）。
///
/// 颜色 / 尺寸只用既有 token：圆底 `AppColor.segmentTrack`、图标 `AppColor.textPrimary`、
/// 禁用 `AppColor.textDisabled`；圆钮边长 44pt（`AppTouchTarget.minimum`，HIG 底线）。
/// 组件不持有值：回调只发事件，值由调用方 Binding 写。
///
/// T732 Review 金额卡用法示例（不给宽度约束 → 铺满卡片：圆钮贴边、金额居中）：
///
///     AppStepper(
///         valueText: "RM 20",                          // 已格式化金额（无推荐值显示 "—"）
///         valueFont: AppFont.display.weight(.bold),    // 大号金额
///         decreaseLabel: L10n.text("send.review.amount.decrease"),
///         increaseLabel: L10n.text("send.review.amount.increase"),
///         canDecrease: amount > 1,
///         canIncrease: amount < 999,
///         isEnabled: suggested != nil,
///         onDecrease: { amount -= 1 },
///         onIncrease: { amount += 1 }
///     )
public struct AppStepper: View {

    private let valueText: String
    private let decreaseLabel: String
    private let increaseLabel: String
    /// T858 玻璃步进器：默认 `false` 旧外观不变。
    private let glass: Bool
    private let onDecrease: () -> Void
    private let onIncrease: () -> Void

    @Environment(\.isEnabled) private var envEnabled

    /// - Parameters:
    ///   - valueText: 中间显示的当前值（已格式化，如 `2` / `RM 20` / `—`）。
    ///     字号由调用处决定（`.font(...)` 挂在 AppStepper 上），组件不再收 `valueFont`。
    ///   - decreaseLabel / increaseLabel: 两个圆钮的无障碍标签（本地化文案由调用方给）。
    ///   - onDecrease / onIncrease: 点按回调。
    ///
    /// **边界与禁用不在本组件收参数**（T753 README #6/#7/#8，T758 删除）：
    ///   · 边界用调用处的 `ClosedRange` 表达（如 `1...99`），越界时调用方不回调；
    ///   · 整组禁用用 `.disabled(...)` 挂在调用处，SwiftUI 自动处理灰态与命中。
    /// 组件只负责「− 值 +」这一排的排版与点按，不再持有业务边界。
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

    /// 旧外观（与加 `glass` 参数前逐字一致）。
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

    /// 玻璃步进器：42pt L4 软玻璃圆钮 + AppGlyphView(.minus/.plus) + 等宽数字值。
    /// 数量外框（52pt 胶囊 L2）由调用处 `AppParcelOptions` 或页面铺；金额卡内直接放在玻璃卡里。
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

    /// 圆钮。禁用/灰化交给调用处的 `.disabled(...)`：
    /// SwiftUI 的 `@Environment(\.isEnabled)` 会让 `Button` 自动降透明度并挡点击，
    /// 组件自己再判一遍等于两套真源（旧实现 `canDecrease && isEnabled` 就是这个病）。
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
