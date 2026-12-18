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

    // T763：Sender 专用参数已删（`quantity` / `note` / `onTapNote` / `sectionOrder` /
    // `kindOrder` 及 `SectionOrder` 枚举）—— SendParcel 已改用 `AppInsetGroupedSection`
    // 行 + 三张 sheet，不再经本组件；本组件现在只剩 Carry
    // （`CarryCanCarryView.swift:141`）在用。Carry 迁移留后续卡。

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
        kindLabel: String? = nil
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
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T763：段序写死为 Carry 的旧序（size → weight → kind）—— 原来靠
            // `sectionOrder` 覆盖，只有 SendParcel 传值；参数删后只剩这一种顺序。
            sizeSection
            weightSection
            kindSection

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
                    .foregroundStyle(AppColor.danger)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isRequired ? "\(title) *" : title)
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

            sizeEcho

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
                    .fill(isSelected ? AppColor.primaryContainer : AppColor.segmentTrack)
                    .overlay {
                        if isSelected {
                            Circle()
                                .stroke(AppColor.primary, lineWidth: 1.5)
                        }
                    }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel("\(item.shortLabel) \(L10n.text(item.captionKey))")
    }

    /// 选中回显：预设档回显三维（「M · 40 × 30 × 20 cm」），XL 回显展开说明，未选回显占位说明。
    @ViewBuilder
    private var sizeEcho: some View {
        if let preset, let dimensions = preset.dimensions {
            Text(echoText(for: preset, dimensions: dimensions))
                .font(AppFont.caption)
                .foregroundStyle(AppColor.primary)
                .monospacedDigit()
        } else if preset == .extraLarge {
            Text(L10n.text("send.parcel.size.extraLarge.echo"))
                .font(AppFont.caption)
                .foregroundStyle(AppColor.primary)
        } else {
            Text(L10n.text("send.parcel.size.unselected.echo"))
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textTertiary)
        }
    }

    private func echoText(
        for preset: ParcelSizePreset,
        dimensions: (length: String, width: String, height: String)
    ) -> String {
        let format = L10n.text("send.parcel.size.preset.echo")
        return String(
            format: format,
            preset.shortLabel,
            dimensions.length,
            dimensions.width,
            dimensions.height
        )
    }

    /// XL 自定义三框：与预设回显同行形态（三格 + cm 单位），逐格错误红边由外部 errorMessage 驱动。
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

    private func chipLabel(_ title: String, isSelected: Bool) -> some View {
        Text(title)
            .font(AppFont.subheadline.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(isSelected ? AppColor.primary : AppColor.textSecondary)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
            .background {
                Capsule(style: .continuous)
                    .fill(isSelected ? AppColor.primaryContainer : AppColor.segmentTrack)
                    .overlay {
                        Capsule(style: .continuous)
                            .stroke(
                                isSelected ? AppColor.primary : Color.clear,
                                lineWidth: isSelected ? 1.5 : 0
                            )
                    }
            }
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

    // Carry 的胶囊顺序（documents/parcel/box/fragile/other，T645 起）。
    // T763：原 `kindOrder` 覆盖参数已删（Sender 的 Fragile/Box 换序随参数搬进了
    // `SendParcelItemTypeSheet.optionOrder`）；这里只剩 Carry 这一种顺序。
    private static let kindRaws: [String] = ["documents", "parcel", "box", "fragile", "other"]

    private var kindSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            sectionLabel(kindLabelText ?? L10n.text("send.parcel.itemType.label"), isRequired: isRequired)

            FlowLayout(spacing: AppSpacing.sm) {
                ForEach(Self.kindRaws, id: \.self) { raw in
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
        return Button {
            kindRaw = raw
        } label: {
            chipLabel(L10n.text("send.parcel.kind.\(raw)"), isSelected: isSelected)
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
    private let onDecrease: () -> Void
    private let onIncrease: () -> Void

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
        onDecrease: @escaping () -> Void,
        onIncrease: @escaping () -> Void
    ) {
        self.valueText = valueText
        self.decreaseLabel = decreaseLabel
        self.increaseLabel = increaseLabel
        self.onDecrease = onDecrease
        self.onIncrease = onIncrease
    }

    public var body: some View {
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
