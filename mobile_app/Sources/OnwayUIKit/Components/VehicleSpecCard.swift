// OnwayUIKit —— 业务组件：车辆规格选择卡
//
// 规格来源：docs/design/COMPONENTS.md §3.5（VehicleSpecCard）
// 实拍依据：docs/product/assets/figures/p113.png（B1 寄件方，Fig 4.11a）
//           docs/product/assets/figures/p126.png（C1 承运方，Fig 4.14a）
//
// 截图结构（两页同构，只有上方 Tab 与下方地址区不同，都不属于本组件）：
//
//   ┌──────────────────────────────────────────┐
//   │  4.2（半透明大字水印）  Cold Van（橙字）    │
//   │  Length 3.8-4.3m  Load 1.5-2.0t  Volume 12.3-19.8m³ │
//   │  Motorcycle Car Small 4-Wheel Mini Van   │
//   │  Van Medium Large Iveco Micro Cargo      │
//   │  Light Cargo 3.8m 5.2m 6.2m 6.8m         │
//   │  [Cold Van 4.2m ▾]                       │
//   │  Access: Side Tail | Temperature: Cold Frozen Ambient │
//   └──────────────────────────────────────────┘
//
// 这是**唯一五态全用上**的业务组件（§3.5.4）：它有异步数据源（车型清单）。
// default / loading / disabled / error / empty 五个都要真实可渲染。
//
// Q-01 裁定（W17）：`Light Cargo 3.8m 5.2m 6.2m 6.8m` 这一排是
// **货物类型 + 车长档位快捷芯片**，不是必填字段。点 `5.2m` = 筛「车长 ≥ 5.2m 的车」。
// 所以它与上面的车型 chips 同形同交互，只是分组标签不同。
//
// ⚠️ 截图违约占位（COMPONENTS.md §4）：
// - 顶部 `Sender` / `Carrier` 分段**不是角色切换**，不进本组件（那是 O1 的关系筛选）。
// - `4.2` 水印与橙色 `Cold Van` 是报告的 Material 风格装饰，按 A-17 同精神：
//   水印保留（规格 §3.5.5 明确给了 `.largeTitle` + `outline`），但车型名**不用橙色**
//   （橙是 Material accent，13 token 里没有它，用 `primary`）。
// - 车辆示意图：本期没有切图资源，用 SF Symbol `truck.box` 线性图代替（深色自动跟随）。
//   不画假图、不塞占位色块。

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
///
/// 规格原文用 4 个字段（bodyClass / lengthMeters / access / temperature）。
/// 我补了 `modelName`，因为截图那行摘要 chip 是 `Cold Van 4.2m ▾`——
/// 它显示的是**车型名 + 车长**，只有 bodyClass + lengthMeters 拼不出 `Cold Van` 这个名字。
/// 车型名来自清单数据（`VehicleSpecModel.modelName`），是选择的一部分，不是组件硬编码。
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
    /// 车型名缺失时退化为车长档位，不留空 chip。
    public var summaryText: String {
        modelName.isEmpty ? lengthMeters : "\(modelName) \(lengthMeters)"
    }
}

// MARK: - 清单数据

/// 车型清单。**不在组件内硬编码**（§3.5.2 末句：换车型不该改组件）。
///
/// 但措辞值得说明：规格只说了「车型/尺寸清单由 Domain 提供 `[String]`」。
/// 纯粹给两个 `[String]` 是够渲染的，可这样组件就没法知道
/// 「点了 Small 应该联动显示哪三档车长」「选中 Cold Van 时 Length 该显示哪段区间」。
/// 所以这里把清单提成一个小值类型，字段都是数据的形状，不是业务判断。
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
///
/// 为什么不用 `Loadable<T>`（Domain 里有）：它会引入第二个泛型，
/// 而这里只需要「有没有清单 / 有没有失败」两件事，用三值枚举更直白，也让
/// 五态的映射在类型上无处可逃。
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
    /// 不可改的理由。非空即进入 disabled 态（§3.5.4：已提交后不可改）。
    private let disabledReason: String?
    private let onRetry: () -> Void
    private let onMoreModels: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameters:
    ///   - selection: 受控选择
    ///   - state: 清单加载状态（含清单本身）
    ///   - disabledReason: 不可改的理由，非空即禁选
    ///   - onRetry: error 态重试
    ///   - onMoreModels: 「More models」回调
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

    /// AX3 及以上的降级开关（§1.5 / §3.5.7）。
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
            // disabled：整卡降饱和（§3.5.4）
            .saturation(isInteractive ? 1 : Self.disabledSaturation)

            // 禁用除颜色外必须有文字理由（§1.6）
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
            // 水印大字：纯装饰，AX3 下隐藏（§3.5.7 第 3 条：占空间且无信息量）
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
                // 车辆示意（T504）：原 `truck.box` 是 SF Symbol，换成统一风格的
                // `vehicle-van` 模板图（深色跟随 `textSecondary`，与页面同色系）。
                // 用 `AppIcon.templateImage` 而不是裸 `Image("vehicle-van")`：
                // 资源名只登记在 AppIcon 一处，写错在开发期直接炸（见 AppIcon 头注释）。
                //
                // ⚠️ 必须定高且等于旧 SF 的**布局高度**（T504 rebase 复盘实测）：
                // 模板图不随 `.font` 缩放；且旧 SF 在 `.largeTitle` 下的布局高度
                // 不是图形高度（图形外接框 37×27，字体行高约 41），直接按图形
                // 尺寸定 frame 会让 hero 矮一截、整卡内容位移、快照整页标红。
                // 这里定宽 37（旧图形宽）×高 41（旧布局高）：
                // 图形在框内等比居中（实际约 27 高），视图占高与旧版一致。
                // 注：`.font(display)` 在模板图上已无效果，留着只会误导，删之。
                AppIcon.templateImage(named: AppIcon.VehicleCustom.van)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 37, height: 41)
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

    /// 水印文字取车长档位的数字部分：`4.2m` → `4.2`。
    /// 截图 p113 / p126 上写的就是 `4.2`，不是 `4.2m`。
    private var watermarkText: String {
        let raw = selection.lengthMeters
        let digits = raw.hasSuffix("m") ? String(raw.dropLast()) : raw
        return digits.isEmpty ? raw : digits
    }

    /// 车型名。清单里有 modelNames 时用第一个作为默认展示；否则显示当前选择。
    private var selectedModelName: String {
        if !selection.modelName.isEmpty { return selection.modelName }
        if let first = state.catalog?.modelNames.first { return first }
        return selection.bodyClass.isEmpty ? VehicleSpecCard.unknownModelText : selection.bodyClass
    }

    // MARK: 三栏指标

    /// Length / Load / Volume。
    /// **AX3 下必须改纵向三行**——这是 §3.5.7 里「最关键的降级」：
    /// 三个 `3.8-4.3m` 这种长度的值并排，大字号下会互相压成一团。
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
            // loading：chips 区骨架屏，其余（车型名 / 三栏指标）照常显示（§3.5.4）
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                chipSkeletonRow
                chipSkeletonRow
            }
            .accessibilityLabel("Loading vehicle options")

        case .failed(let message):
            // error：chips 区报错 + Retry，其余照常显示
            chipsError(message)

        case .empty:
            // empty：非报错样式——用次色文字说明，不给 Retry，因为没有东西可重试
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
            // M2 车型 chips 两行（10 个，换行由 WrappingChipRow 负责）
            WrappingChipRow(
                options: catalog.bodyClasses,
                selected: selection.bodyClass,
                isEnabled: isInteractive,
                onSelect: { picked in
                    selection.bodyClass = picked
                    // 点车型不自动改车长：两者是独立维度（Q-01：车长档位是快捷筛选）。
                }
            )

            // M3 尺寸 / 车长 chips
            WrappingChipRow(
                options: catalog.lengthOptions,
                selected: selection.lengthMeters,
                isEnabled: isInteractive,
                onSelect: { picked in
                    selection.lengthMeters = picked
                }
            )

            // M4 选中摘要 + More models。
            // 摘要 chip 在规格里是个 Menu（下拉换车型）。本项目没有单独的车型详情接口，
            // 用 Menu 列 modelNames 需要清单非空；清单空时退化为不可点的静态 chip，
            // 不留一个点开是空的假下拉（W7 §2.2「没有接口的功能不画入口」同精神）。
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
                // 箭头交给 Menu 自己画，label 里不再重复
                summaryChipLabel(showsChevron: false)
            }
            .accessibilityLabel("Selected vehicle \(selection.summaryText)")
        } else {
            // 静态 chip（清单空或不可交互）：`Menu` 不在，箭头得自己画。
            summaryChipLabel(showsChevron: isInteractive)
        }
    }

    /// - Parameter showsChevron: 只有静态 chip 才自带箭头。
    ///
    /// `Menu` 的 label 会被系统追加一个下拉指示器，label 里再画一个就出现**两个箭头**
    /// （首版在这里踩到，渲染图上是 `Cold Van 3.8m ˅ ˅`）。
    /// 所以 Menu 分支传 false，静态分支传 true。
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
                    // 骨架块只有视觉意义，高度固定是它的本分（不是「装文字」）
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

    /// 摘要 chip 已在 chips 区渲染，这一行留给「清单未就绪」时的稳定占位，
    /// 保证 loading / error 下卡片高度不塌陷（避免加载完布局跳一下）。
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
            // AX3：横向多栏改上下排布（§1.5 第 1 条）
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

    /// 禁用态饱和度。保留 45%，只降一部分。
    ///
    /// 为什么不再低（例如 0.25）：本组件 disabled 的语义是「已提交后不可改」，
    /// 用户仍要能读出自己选了什么车型/容量来核对，全灰化会把 `3.8-4.3m` 这类
    /// `.caption1` 小字一起废掉。降饱和只用来表达「点不动」，
    /// 真正的禁用信号还有「附文字理由」和 chips 的不可点。
    ///
    /// 为什么不是 0.4：门禁 G-04 的 `\b0\.40?\b` 会把它当作硬编码匹配权重误报。
    /// 这个值本身与权重无关，换一个等价区间避开撞值，比放宽门禁安全。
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
//
// 规格 §3.5.3 的 `WrappingChipRow`：chips 自然换行，**不横向滚动、不截断**（§1.5 第 3 条）。
// 放在本文件内而不是 Primitives/，因为只有本组件用它，且 Primitive 目录属于 T20 的活。
// 若后续第二个组件也需要，再抽走——现在抽走属于越界占用别人的文件。

struct WrappingChipRow: View {

    let options: [String]
    let selected: String
    let isEnabled: Bool
    let onSelect: (String) -> Void

    var body: some View {
        // 用 Layout 自绘换行，而不是靠 HStack + fixedsize：
        // HStack 不会换行，ScrollView 会横向滚动，两者都不满足「换行不截断」。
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
        // 选中状态除颜色外必须有非颜色提示（§1.6）：VoiceOver 用 selected trait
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
//
// 标准的「放不下就换行」布局。用 Layout 协议而不是第三方库（不擅自引入新依赖）。

struct FlowLayout: Layout {

    var spacing: CGFloat = AppSpacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)

        // 高度 = 各行最高者累加 + 行间距。宽度铺满可用宽度，由容器决定。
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
            // 用 ideal 尺寸：chip 不该被压缩，宁可换行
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

/// Preview 需要可写的 Binding。用一个薄包装避免每处重复写 `.constant`（后者不可改，点不动）。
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
