// OnwayUIKit —— 基础原语：图标 + 文字的可选格子（横向等分）
//
// 规格来源：设计稿 `DesignPreview/Screens/B1ParcelScreen.swift`（「货物类型：4 格等宽图标选择」）
// 与 `docs/design/glass-shots-v2/05-send-parcel.png`。
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么是一个组件，而不是让页面自己画四格
// ─────────────────────────────────────────────────────────────────────────
//
// 页面层（`Sources/OnwayUI/`）门禁禁止 `RoundedRectangle(` —— 它的本意是
// 「容器/圆角不要各页手搓，从组件库取」。这条约束是全站通用的，
// 不该为了某一页松开。
//
// 所以「一格里长什么样」（底色、描边、圆角、内边距）放在这里，
// 页面只负责「选哪一组、选中回写到哪」。这跟 `StatusChip` / `SectionHeader`
// 的分工是同一种：形态在组件里，数据与动作在页面里。
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么用 LazyVGrid 而不是 HStack + frame(maxWidth: .infinity)
// ─────────────────────────────────────────────────────────────────────────
//
// 这是设计稿注释里明确写过的坑，照抄在这里免得下一个人改回去：
//
//   > 用 LazyVGrid 的 4 个等分列，不用 HStack。HStack 会按内容宽度分配，
//   > 长标签（Documents）会把那一格撑窄、其余挤开，四格宽度不一致。
//   > 等宽只能靠显式列定义保证。
//
// 实测确实如此：`Documents` 比 `Box` 宽得多，HStack 下四个格子肉眼可辨地不等宽。
//
// ─────────────────────────────────────────────────────────────────────────
// AX 大字号
// ─────────────────────────────────────────────────────────────────────────
//
// 4 列等分 + AX3 字号必然截断。照 `SectionHeader.shouldStackTrailing` 的同仓先例：
// accessibility 档从 4 列切 2×2（`columns = 2`），让每个格子拿到两倍宽度，
// 而不是缩字号硬塞或让文字截成「Docu…」。
//
// ─────────────────────────────────────────────────────────────────────────
// 选中态必须三处同时变
// ─────────────────────────────────────────────────────────────────────────
//
// 底色（tileFill → primaryContainer）、描边（transparent → primary 35%）、
// 文字与图标色（textSecondary → primary）。
//
// 只改文字颜色是不可接受的：这一行在真实商用 App（Lalamove / Grab / 顺丰）里
// 靠「整格变亮」传达选中，只加粗文字在快速滑动时根本看不出来。

import SwiftUI

/// 可选取格里的一项。
///
/// `Value` 用泛型而不是把 `ParcelKind` 写死：这张卡是「货物类型」，但同一个形态
/// 在 C2（车辆类型）也需要。泛型让组件不被某一页的业务枚举绑住。
public struct AppChoiceTile<Value: Hashable>: Identifiable, Equatable {

    public let value: Value
    /// SF Symbol 名。**必须来自 `AppIcon`**（裸字符串写错不报错，运行时渲染成空白）。
    public let symbol: String
    /// 模板图资源名（T504）：`AppIcon.CargoCustom` 的登记值。非 nil 时**优先**于
    /// `symbol` 渲染自定义图标（二选一、不可同时给），仍走同一个图标槽高度。
    ///
    /// 为什么加这个字段而不是替换 `symbol` 的类型：`symbol` 的既有调用方
    /// （状态、导航、C2 体量芯片）全部走 SF Symbols，改类型会让它们全部被迫
    /// 改签名。加一个可选字段是最小改动 —— 不传（nil）时渲染与旧版逐像素一致。
    public let templateImageName: String?
    /// 已本地化的文案（调用方取好传进来，组件不认识 L10n key）。
    public let label: String

    public var id: Value { value }

    public init(value: Value, symbol: String, label: String, templateImageName: String? = nil) {
        self.value = value
        self.symbol = symbol
        self.label = label
        self.templateImageName = templateImageName
    }
}

public struct AppChoiceGrid<Value: Hashable>: View {

    private let tiles: [AppChoiceTile<Value>]
    @Binding private var selection: Value
    /// T858：`true` 时用玻璃 chip（圆形尺寸档/胶囊标签的玻璃变体）；默认 `false` 旧外观不变。
    private let glass: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameters:
    ///   - tiles: 选项。**顺序即视觉顺序**，调用方按产品顺序传。
    ///   - selection: 当前选中项。非可选 —— 这个组件表达的是「单选」，
    ///     「什么都没选」由调用方用 `Optional` 当 `Value` 来表达
    ///     （例如 `Value == ParcelKind?`），而不是让组件内部有第三种状态。
    public init(tiles: [AppChoiceTile<Value>], selection: Binding<Value>, glass: Bool = false) {
        self.tiles = tiles
        self._selection = selection
        self.glass = glass
    }

    public var body: some View {
        LazyVGrid(columns: columns, spacing: AppSpacing.sm) {
            ForEach(tiles) { tile in
                tileView(tile)
            }
        }
    }

    // MARK: - 列数

    /// accessibility 档放两列，其余四列。
    ///
    /// 两列时仍是等分（`.flexible()`），所以 2×2 的四个格子依旧一样宽。
    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: AppSpacing.sm),
            count: Self.columnCount(tileCount: tiles.count, isAccessibilitySize: isAccessibilitySize)
        )
    }

    /// 列数判定。**抽成 `static` 纯函数是为了能被单测钉住。**
    ///
    /// 为什么必须可测：AX 档切 2 列这件事，在快照里**证明不了** ——
    /// `ImageRenderer` 不缩放 Dynamic Type 字号（仓库既有 `AppListRow_ax3.png`
    /// 也渲染成正常字号），所以「AX 下不截断」既拍不出来、也没法肉眼比较。
    /// 那这行判断就成了没人看守的代码，将来有人「顺手改回 4 列」不会有人发现。
    /// 抽出来 + 单测，是这台机器上唯一能守住它的办法。
    static func columnCount(tileCount: Int, isAccessibilitySize: Bool) -> Int {
        guard tileCount > 0 else { return 1 }   // 空数组时 LazyVGrid 至少要 1 列，否则不渲染
        return isAccessibilitySize ? min(2, tileCount) : tileCount
    }

    /// AX 档判定。与 `AppToggle:33` 同一写法。
    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }

    // MARK: - 一格

    @ViewBuilder
    private func tileView(_ tile: AppChoiceTile<Value>) -> some View {
        if glass {
            glassTileView(tile)
        } else {
            classicTileView(tile)
        }
    }

    /// 旧外观：与加 `glass` 参数前逐字一致。
    private func classicTileView(_ tile: AppChoiceTile<Value>) -> some View {
        let isSelected = tile.value == selection

        // 用 `Button` 而不是 `onTapGesture`：这里需要「双击触发、读屏念按钮」
        // 的完整语义。`.buttonStyle(.plain)` 去掉系统默认的按下外观，
        // 视觉全部由下面几行决定。
        return Button {
            selection = tile.value
        } label: {
            VStack(spacing: AppSpacing.xs) {
                // 图标高度写死 24 是为了让四格的图标基线对齐：
                // `doc.text` 与 `shippingbox` 的自然高度不同，不统一会看起来
                // 「文件那一格图标偏小」。
                //
                // 模板图优先（T504）：传了 `templateImageName` 就渲染 Bundle 里的
                // 自定义图标（`alwaysTemplate` 渲染，由整格的 `foregroundStyle`
                // 给色，选中/未选中与 SF Symbol 路径完全同色逻辑）；
                // 没传就走原来的 SF Symbol 路径。两者同槽高、同隐藏方式。
                if let templateImageName = tile.templateImageName {
                    AppIcon.templateImage(named: templateImageName)
                        .frame(height: AppChoiceGrid.iconSlotHeight)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: tile.symbol)
                        .font(AppFont.titleLarge)
                        .frame(height: AppChoiceGrid.iconSlotHeight)
                        .accessibilityHidden(true)
                }

                Text(tile.label)
                    .font(AppFont.caption)
                    // 4 列等分时 `Documents` 会超出，缩到 75% 而不是省略号：
                    // 「Docu…」在选项格里等于没写。
                    .lineLimit(1)
                    .minimumScaleFactor(AppChoiceGrid.labelMinScale)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.sm)
            .padding(.horizontal, AppSpacing.xs)
            .foregroundStyle(isSelected ? AppColor.primary : AppColor.textSecondary)
            .background {
                RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                    .fill(isSelected ? AppColor.primaryContainer : AppColor.tileFill)
            }
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? AppColor.primary.opacity(AppChoiceGrid.selectedBorderOpacity)
                            : AppColor.border,
                        lineWidth: AppStroke.hairline
                    )
            }
            // 整格都是命中区：只让文字可点会让「点在图标上没反应」。
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 读屏：念「标签，已选中 / 未选中」而不是只念标签。
        // `.isSelected` 是标准 trait，VoiceOver 会自动播报「已选中」。
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(tile.label)
    }

    // MARK: - T858 玻璃 chip 变体（additive，仅 glass == true）

    /// 玻璃 chip：未选 L4 软玻璃 + 1pt 玻璃描边（ink2 字/图标）；选中 teal 柔底 + 1.5pt teal 描边 +
    /// teal 字/图标（不靠颜色单独表意：描边粗细与底色同时变化，另有 `.isSelected` 读屏 trait）。
    /// 图标走 AppGlyphView（经 AppGlassGlyph 反查桥；自定义模板图仍优先）。
    private func glassTileView(_ tile: AppChoiceTile<Value>) -> some View {
        let isSelected = tile.value == selection
        return Button {
            selection = tile.value
        } label: {
            VStack(spacing: AppSpacing.xs) {
                if let templateImageName = tile.templateImageName {
                    AppIcon.templateImage(named: templateImageName)
                        .frame(height: AppChoiceGrid.iconSlotHeight)
                        .accessibilityHidden(true)
                } else {
                    AppGlassGlyph(symbol: tile.symbol, size: 22, weight: .medium)
                        .frame(height: AppChoiceGrid.iconSlotHeight)
                        .accessibilityHidden(true)
                }

                Text(tile.label)
                    .appGlassType(.t13)
                    .lineLimit(1)
                    .minimumScaleFactor(AppChoiceGrid.labelMinScale)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.sm)
            .padding(.horizontal, AppSpacing.xs)
            .foregroundStyle(isSelected ? AppGlassColor.teal : AppGlassColor.ink2)
            .background {
                RoundedRectangle(cornerRadius: AppGlassRadius.field, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(AppGlassColor.soft) : AppGlassLevel.soft.fill)
            }
            .overlay {
                RoundedRectangle(cornerRadius: AppGlassRadius.field, style: .continuous)
                    .strokeBorder(
                        isSelected ? AppGlassColor.teal : AppGlassColor.glassBorder,
                        lineWidth: isSelected ? AppGlassControlMetrics.errorBorderWidth
                            : AppGlassControlMetrics.hairline
                    )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(tile.label)
    }

    // MARK: - 常量

    /// 图标槽高度。四格的图标基线靠它对齐。
    ///
    /// 组件层允许具名常量（页面层禁裸数值）：这个值由设计稿
    /// `B1ParcelScreen.swift` 的 `frame(height: 24)` 定，出处写在这里。
    fileprivate static var iconSlotHeight: CGFloat { 24 }

    /// 标签最小缩放。设计稿 `minimumScaleFactor(0.75)`。
    fileprivate static var labelMinScale: CGFloat { 0.75 }

    /// 选中描边的不透明度。设计稿 `accent.opacity(0.35)`。
    fileprivate static var selectedBorderOpacity: Double { 0.35 }
}
