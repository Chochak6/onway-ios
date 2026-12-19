import SwiftUI

// MARK: - 选择模型

/// 装卸方式。规格 §3.5.2。
public enum AccessKind: String, Sendable, Equatable, CaseIterable, Codable {
    case side
    case tail

    /// 展示文字。与截图一致：`Side` / `Tail`。
    public var label: String {
        switch self {
        case .side: return "Side"
        case .tail: return "Tail"
        }
    }
}

/// 温控能力。规格 §3.5.2。
public enum TempKind: String, Sendable, Equatable, CaseIterable, Codable {
    case cold
    case frozen
    case ambient

    /// 展示文字。与截图一致：`Cold` / `Frozen` / `Ambient`。
    public var label: String {
        switch self {
        case .cold:    return "Cold"
        case .frozen:  return "Frozen"
        case .ambient: return "Ambient"
        }
    }
}

/// 用户当前选中的车辆配置。受控值（`Binding`），组件不持有状态。
public struct VehicleSelection: Equatable, Sendable {

    /// 车型大类，如 `Small` / `Van` / `Medium`
    public var bodyClass: String
    /// 车长档位，如 `3.8m` / `5.2m`
    public var lengthMeters: String
    /// 车型名，如 `Cold Van`
    public var modelName: String
    public var access: AccessKind
    public var temperature: TempKind

    public init(
        bodyClass: String,
        lengthMeters: String,
        modelName: String = "",
        access: AccessKind = .side,
        temperature: TempKind = .ambient
    ) {
        self.bodyClass = bodyClass
        self.lengthMeters = lengthMeters
        self.modelName = modelName
        self.access = access
        self.temperature = temperature
    }

    /// 摘要 chip 的文字：`Cold Van 4.2m`（p113 实拍）。
    public var summaryText: String {
        modelName.isEmpty ? lengthMeters : "\(modelName) \(lengthMeters)"
    }
}

// MARK: - 清单数据

/// 车型清单。**不在组件内硬编码**（§3.5.2 末句：换车型不该改组件）。
public struct VehicleSpecCatalog: Equatable, Sendable {

    /// 车型大类清单（截图第一行 + 第二行共 10 个）
    public let bodyClasses: [String]
    /// 车长档位清单（截图 `3.8m 5.2m 6.2m 6.8m` + 前面那个 `Light Cargo` 是类型不是档位）
    public let lengthOptions: [String]
    /// 三段容量区间（截图 `3.8-4.3m` / `1.5-2.0t` / `12.3-19.8m³`）
    public let lengthRange: String
    public let loadRange: String
    public let volumeRange: String
    /// 可选车型名清单。空的含义是「清单未到」或「确实没有」，由调用方用 `Loadable` 区分。
    public let modelNames: [String]

    public init(
        bodyClasses: [String],
        lengthOptions: [String],
        lengthRange: String,
        loadRange: String,
        volumeRange: String,
        modelNames: [String] = []
    ) {
        self.bodyClasses = bodyClasses
        self.lengthOptions = lengthOptions
        self.lengthRange = lengthRange
        self.loadRange = loadRange
        self.volumeRange = volumeRange
        self.modelNames = modelNames
    }

    /// 清单是否为空。空态与报错态的分界线（§3.5.4 empty vs error）。
    public var isEmpty: Bool {
        bodyClasses.isEmpty && lengthOptions.isEmpty && modelNames.isEmpty
    }
}

// MARK: - 组件的加载/失败状态

/// 车型清单的加载状态。
public enum VehicleSpecLoadState: Equatable, Sendable {
    /// 清单已到
    case ready(VehicleSpecCatalog)
    /// 清单加载中 → chips 区骨架屏，其余可显示（§3.5.4 loading）
    case loading
    /// 加载失败 → chips 区「加载失败」+ Retry（§3.5.4 error）
    case failed(String)
    /// 清单为空 → 「暂无可用车型」（§3.5.4 empty，**非报错样式**）
    case empty

    /// 清单数据。非 ready 时为 nil。
    public var catalog: VehicleSpecCatalog? {
        if case .ready(let catalog) = self { return catalog }
        return nil
    }

    /// 失败文案。
    public var failureMessage: String? {
        if case .failed(let message) = self { return message }
        return nil
    }
}

// MARK: - 组件

public struct VehicleSpecCard: View {

    @Binding private var selection: VehicleSelection
    private let state: VehicleSpecLoadState
    private let disabledReason: String?
    private let onRetry: () -> Void
    private let onMoreModels: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        selection: Binding<VehicleSelection>,
        state: VehicleSpecLoadState,
        disabledReason: String? = nil,
        onRetry: @escaping () -> Void = {},
        onMoreModels: @escaping () -> Void = {}
    ) {
        self._selection = selection
        self.state = state
        self.disabledReason = disabledReason
        self.onRetry = onRetry
        self.onMoreModels = onMoreModels
    }

    private var isInteractive: Bool { disabledReason == nil }

    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            CardContainer {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    hero
                    specRow
                    chipsSection
                    summaryRow
                    attributeGroups
                }
            }
            .saturation(isInteractive ? 1 : Self.disabledSaturation)

            if let disabledReason {
                Text(disabledReason)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 顶部（水印 + 车辆示意 + 车型名）

    private var hero: some View {
        ZStack {
            if !isAccessibilitySize {
                HStack {
                    Text(watermarkText)
                        .font(AppFont.display)
                        .foregroundStyle(AppColor.outline)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                }
            }

            VStack(spacing: AppSpacing.xs) {
                AppIcon.templateImage(named: AppIcon.VehicleCustom.van)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 37, height: 32)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)

                Text(selectedModelName)
                    .font(AppFont.headline)
                    .foregroundStyle(AppColor.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, isAccessibilitySize ? 0 : AppSpacing.xxl)
        }
    }

    private var watermarkText: String {
        let raw = selection.lengthMeters
        let digits = raw.hasSuffix("m") ? String(raw.dropLast()) : raw
        return digits.isEmpty ? raw : digits
    }

    private var selectedModelName: String {
        if !selection.modelName.isEmpty { return selection.modelName }
        if let first = state.catalog?.modelNames.first { return first }
        return selection.bodyClass.isEmpty ? VehicleSpecCard.unknownModelText : selection.bodyClass
    }

    // MARK: 三栏指标

    @ViewBuilder
    private var specRow: some View {
        let catalog = state.catalog
        let columns: [(String, String)] = [
            (VehicleSpecCard.lengthLabel, catalog?.lengthRange ?? VehicleSpecCard.placeholder),
            (VehicleSpecCard.loadLabel, catalog?.loadRange ?? VehicleSpecCard.placeholder),
            (VehicleSpecCard.volumeLabel, catalog?.volumeRange ?? VehicleSpecCard.placeholder)
        ]

        if isAccessibilitySize {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(columns, id: \.0) { column in
                    specColumn(label: column.0, value: column.1, alignment: .leading)
                }
            }
        } else {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                ForEach(columns, id: \.0) { column in
                    specColumn(label: column.0, value: column.1, alignment: .center)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func specColumn(
        label: String,
        value: String,
        alignment: HorizontalAlignment
    ) -> some View {
        VStack(alignment: alignment, spacing: AppSpacing.xs) {
            Text(label)
                .font(AppFont.captionSmall)
                .foregroundStyle(AppColor.textSecondary)
            Text(value)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value)")
    }

    // MARK: chips 区（五态的分水岭）

    @ViewBuilder
    private var chipsSection: some View {
        switch state {
        case .loading:
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                chipSkeletonRow
                chipSkeletonRow
            }
            .accessibilityLabel("Loading vehicle options")

        case .failed(let message):
            chipsError(message)

        case .empty:
            Text(VehicleSpecCard.emptyText)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

        case .ready(let catalog):
            readyChips(catalog)
        }
    }

    private func readyChips(_ catalog: VehicleSpecCatalog) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            WrappingChipRow(
                options: catalog.bodyClasses,
                selected: selection.bodyClass,
                isEnabled: isInteractive,
                onSelect: { picked in
                    selection.bodyClass = picked
                }
            )

            WrappingChipRow(
                options: catalog.lengthOptions,
                selected: selection.lengthMeters,
                isEnabled: isInteractive,
                onSelect: { picked in
                    selection.lengthMeters = picked
                }
            )

            summaryChip(catalog)
        }
    }

    @ViewBuilder
    private func summaryChip(_ catalog: VehicleSpecCatalog) -> some View {
        if isInteractive && !catalog.modelNames.isEmpty {
            Menu {
                ForEach(catalog.modelNames, id: \.self) { name in
                    Button(name) {
                        selection.modelName = name
                    }
                }
                Divider()
                Button(VehicleSpecCard.moreModelsText, action: onMoreModels)
            } label: {
                summaryChipLabel(showsChevron: false)
            }
            .accessibilityLabel("Selected vehicle \(selection.summaryText)")
        } else {
            summaryChipLabel(showsChevron: isInteractive)
        }
    }

    private func summaryChipLabel(showsChevron: Bool) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(selection.summaryText)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.primary)
                .lineLimit(1)

            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(AppFont.captionSmall)
                    .foregroundStyle(AppColor.primary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, AppSpacing.xs)
        .padding(.horizontal, AppSpacing.sm)
        .background(AppColor.primaryContainer)
        .clipShape(Capsule())
    }

    private var chipSkeletonRow: some View {
        HStack(spacing: AppSpacing.xs) {
            ForEach(0..<4, id: \.self) { _ in
                Capsule()
                    .fill(AppColor.outline)
                    .frame(width: Self.skeletonChipWidth, height: Self.skeletonChipHeight)
            }
        }
        .accessibilityHidden(true)
    }

    private func chipsError(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            Image(systemName: "exclamationmark.triangle")
                .font(AppFont.caption)
                .foregroundStyle(AppColor.danger)
                .accessibilityHidden(true)

            Text(message)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.danger)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: AppSpacing.xs)

            AppButton(VehicleSpecCard.retryText, style: .text, action: onRetry)
                .fixedSize(horizontal: true, vertical: false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(message) \(VehicleSpecCard.retryText)")
    }

    // MARK: 摘要行

    @ViewBuilder
    private var summaryRow: some View {
        if state.catalog == nil {
            Capsule()
                .fill(AppColor.outline)
                .frame(width: Self.skeletonSummaryWidth, height: Self.skeletonChipHeight)
                .accessibilityHidden(true)
        }
    }

    // MARK: Access / Temperature 两组

    @ViewBuilder
    private var attributeGroups: some View {
        let groups = HStack(alignment: .top, spacing: AppSpacing.md) {
            attributeGroup(
                title: VehicleSpecCard.accessLabel,
                options: AccessKind.allCases.map(\.label),
                selected: selection.access.label,
                onSelect: { label in
                    guard let picked = AccessKind.allCases.first(where: { $0.label == label })
                    else { return }
                    selection.access = picked
                }
            )
            attributeGroup(
                title: VehicleSpecCard.temperatureLabel,
                options: TempKind.allCases.map(\.label),
                selected: selection.temperature.label,
                onSelect: { label in
                    guard let picked = TempKind.allCases.first(where: { $0.label == label })
                    else { return }
                    selection.temperature = picked
                }
            )
        }

        if isAccessibilitySize {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                attributeGroup(
                    title: VehicleSpecCard.accessLabel,
                    options: AccessKind.allCases.map(\.label),
                    selected: selection.access.label,
                    onSelect: { label in
                        guard let picked = AccessKind.allCases.first(where: { $0.label == label })
                        else { return }
                        selection.access = picked
                    }
                )
                attributeGroup(
                    title: VehicleSpecCard.temperatureLabel,
                    options: TempKind.allCases.map(\.label),
                    selected: selection.temperature.label,
                    onSelect: { label in
                        guard let picked = TempKind.allCases.first(where: { $0.label == label })
                        else { return }
                        selection.temperature = picked
                    }
                )
            }
        } else {
            groups
        }
    }

    private func attributeGroup(
        title: String,
        options: [String],
        selected: String,
        onSelect: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppFont.captionSmall)
                .foregroundStyle(AppColor.textSecondary)

            WrappingChipRow(
                options: options,
                selected: selected,
                isEnabled: isInteractive,
                onSelect: onSelect
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 常量

    private static let disabledSaturation: Double = 0.45
    private static let skeletonChipWidth: CGFloat = 56
    private static let skeletonChipHeight: CGFloat = 24
    private static let skeletonSummaryWidth: CGFloat = 120

    private static let lengthLabel = "Length"
    private static let loadLabel = "Load"
    private static var volumeLabel: String { L10n.text("vehicle.label.volume") }
    private static var accessLabel: String { L10n.text("vehicle.label.access") }
    private static var temperatureLabel: String { L10n.text("vehicle.label.temperature") }
    private static var retryText: String { L10n.text("common.retry") }
    private static var moreModelsText: String { L10n.text("common.moreModels") }
    private static var emptyText: String { L10n.text("common.noVehicleModels") }
    private static var unknownModelText: String { L10n.text("vehicle.label.model") }
    private static let placeholder = "--"
}

// MARK: - 可换行 chip 行

struct WrappingChipRow: View {

    let options: [String]
    let selected: String
    let isEnabled: Bool
    let onSelect: (String) -> Void

    var body: some View {
        FlowLayout(spacing: AppSpacing.xs) {
            ForEach(options, id: \.self) { option in
                chip(option)
            }
        }
    }

    private func chip(_ option: String) -> some View {
        let isSelected = option == selected
        return Button {
            onSelect(option)
        } label: {
            Text(option)
                .font(AppFont.caption)
                .foregroundStyle(chipTextColor(isSelected: isSelected))
                .padding(.vertical, AppSpacing.xs)
                .padding(.horizontal, AppSpacing.sm)
                .background(chipBackground(isSelected: isSelected))
                .clipShape(Capsule())
                .overlay {
                    if !isSelected {
                        Capsule().stroke(AppColor.outline, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(option)
    }

    private func chipTextColor(isSelected: Bool) -> Color {
        guard isEnabled else { return AppColor.textDisabled }
        return isSelected ? AppColor.primary : AppColor.textPrimary
    }

    private func chipBackground(isSelected: Bool) -> Color {
        isSelected ? AppColor.primaryContainer : AppColor.surface
    }
}

// MARK: - 流式布局

struct FlowLayout: Layout {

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

// MARK: - Previews（规格 §3.5.8 基线清单，每态一个）

private enum VehicleSpecPreviewData {

    static let catalog = VehicleSpecCatalog(
        bodyClasses: [
            "Motorcycle", "Car", "Small", "4-Wheel", "Mini Van",
            "Van", "Medium", "Large", "Iveco", "Micro Cargo"
        ],
        lengthOptions: ["Light Cargo", "3.8m", "5.2m", "6.2m", "6.8m"],
        lengthRange: "3.8-4.3m",
        loadRange: "1.5-2.0t",
        volumeRange: "12.3-19.8m³",
        modelNames: ["Cold Van 4.2m", "Cold Van 5.2m", "Dry Van 6.2m"]
    )

    static let selection = VehicleSelection(
        bodyClass: "Small",
        lengthMeters: "3.8m",
        modelName: "Cold Van",
        access: .side,
        temperature: .cold
    )

    static func state(_ value: VehicleSpecLoadState) -> VehicleSpecLoadState { value }
}

private struct VehicleSpecPreviewStage: View {

    let state: VehicleSpecLoadState
    var initial: VehicleSelection = VehicleSpecPreviewData.selection
    var colorScheme: ColorScheme = .light
    var typeSize: DynamicTypeSize = .large
    var disabledReason: String?

    @State private var selection: VehicleSelection

    init(
        state: VehicleSpecLoadState,
        initial: VehicleSelection = VehicleSpecPreviewData.selection,
        colorScheme: ColorScheme = .light,
        typeSize: DynamicTypeSize = .large,
        disabledReason: String? = nil
    ) {
        self.state = state
        self.initial = initial
        self.colorScheme = colorScheme
        self.typeSize = typeSize
        self.disabledReason = disabledReason
        self._selection = State(initialValue: initial)
    }

    var body: some View {
        ScrollView {
            VehicleSpecCard(
                selection: $selection,
                state: state,
                disabledReason: disabledReason
            )
            .padding(AppSpacing.pageHorizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.background)
        .preferredColorScheme(colorScheme)
        .environment(\.dynamicTypeSize, typeSize)
    }
}

#Preview("Default（p113 状态）") {
    VehicleSpecPreviewStage(state: .ready(VehicleSpecPreviewData.catalog))
}

#Preview("Loading（chips 骨架）") {
    VehicleSpecPreviewStage(state: .loading)
}

#Preview("Disabled（附理由）") {
    VehicleSpecPreviewStage(
        state: .ready(VehicleSpecPreviewData.catalog),
        disabledReason: "Cannot change after the request is submitted"
    )
}

#Preview("Error（加载失败 + Retry）") {
    VehicleSpecPreviewStage(state: .failed("Could not load vehicle options."))
}

#Preview("Empty（无可用车型，非报错样式）") {
    VehicleSpecPreviewStage(state: .empty)
}

#Preview("Dark") {
    VehicleSpecPreviewStage(
        state: .ready(VehicleSpecPreviewData.catalog),
        colorScheme: .dark
    )
}

#Preview("AX3（三栏改三行 / 水印隐藏）") {
    VehicleSpecPreviewStage(
        state: .ready(VehicleSpecPreviewData.catalog),
        typeSize: .accessibility3
    )
}
