import SwiftUI

/// 可选取格里的一项。
public struct AppChoiceTile<Value: Hashable>: Identifiable, Equatable {

    public let value: Value
    /// SF Symbol 名。**必须来自 `AppIcon`**（裸字符串写错不报错，运行时渲染成空白）。
    public let symbol: String
    /// 模板图资源名（T504）：`AppIcon.CargoCustom` 的登记值。非 nil 时**优先**于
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
    private let glass: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: AppSpacing.sm),
            count: Self.columnCount(tileCount: tiles.count, isAccessibilitySize: isAccessibilitySize)
        )
    }

    static func columnCount(tileCount: Int, isAccessibilitySize: Bool) -> Int {
        guard tileCount > 0 else { return 1 }
        return isAccessibilitySize ? min(2, tileCount) : tileCount
    }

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

    private func classicTileView(_ tile: AppChoiceTile<Value>) -> some View {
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
                    Image(systemName: tile.symbol)
                        .font(AppFont.titleLarge)
                        .frame(height: AppChoiceGrid.iconSlotHeight)
                        .accessibilityHidden(true)
                }

                Text(tile.label)
                    .font(AppFont.caption)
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(tile.label)
    }

    // MARK: - T858 玻璃 chip 变体（additive，仅 glass == true）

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

    fileprivate static var iconSlotHeight: CGFloat { 24 }

    fileprivate static var labelMinScale: CGFloat { 0.75 }

    fileprivate static var selectedBorderOpacity: Double { 0.35 }
}
