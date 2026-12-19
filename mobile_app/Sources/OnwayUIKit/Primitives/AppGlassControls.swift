import SwiftUI

// MARK: - 公共常量（玻璃表单控件规格，集中一处）

public enum AppGlassControlMetrics {
    /// 输入槽 / 日期槽 / 分段 / 开关行最小高度（README §2.5、组件板 02/03/12/13）。
    public static let controlHeight: CGFloat = 48
    /// 聚焦柔光环的描边宽度（3pt）。
    public static let focusRingWidth: CGFloat = 3
    /// 聚焦光晕外扩（4pt）。
    public static let focusHaloInset: CGFloat = 4
    /// 错误描边宽度。
    public static let errorBorderWidth: CGFloat = 1.5
    /// 普通玻璃描边宽度（1pt）。
    public static let hairline: CGFloat = 1
    /// 步进器圆钮边长（42pt，组件板 05）。
    public static let stepperButton: CGFloat = 42
    /// 步进器胶囊上下内边距（外框 52 = 42 + 5×2）。
    public static let stepperPadding: CGFloat = 5
    /// 输入水平内边距（README §2.5 / 组件板 02）。
    public static let fieldHorizontalPadding: CGFloat = 14
    /// 开关轨道尺寸（iOS 原生比例 51×31）。
    public static let switchWidth: CGFloat = 51
    public static let switchHeight: CGFloat = 31
    /// 开关滑块直径与内缩。
    public static let switchKnob: CGFloat = 27
    public static let switchKnobInset: CGFloat = 2
}

// MARK: - AppGlyph 从旧 SF Symbol 名反查（新玻璃控件统一走 AppGlyphView 的桥）

public extension AppGlyph {
    init?(symbolName: String) {
        guard let glyph = AppGlyph.allCases.first(where: { $0.symbolName == symbolName }) else {
            return nil
        }
        self = glyph
    }
}

struct AppGlassGlyph: View {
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
        }
    }
}

// MARK: - 玻璃开关（原生 Toggle + 自定义 ToggleStyle）

struct AppGlassSwitchToggleStyle: ToggleStyle {

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(alignment: .center, spacing: AppSpacing.md) {
                configuration.label
                Spacer(minLength: AppSpacing.sm)
                indicator(isOn: configuration.isOn)
            }
            .frame(minHeight: AppGlassControlMetrics.controlHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func indicator(isOn: Bool) -> some View {
        Capsule(style: .continuous)
            .fill(isOn ? AnyShapeStyle(AppGlassColor.teal) : AppGlassLevel.solid.fill)
            .frame(width: AppGlassControlMetrics.switchWidth,
                   height: AppGlassControlMetrics.switchHeight)
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(
                        isOn ? AppGlassColor.teal2.opacity(0.55) : AppGlassColor.glassBorder,
                        lineWidth: AppGlassControlMetrics.hairline
                    )
            }
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(AppGlassColor.innerHighlight)
                    .frame(width: AppGlassControlMetrics.switchKnob,
                           height: AppGlassControlMetrics.switchKnob)
                    .shadow(color: AppGlassLevel.glassStrong.shadowColor,
                            radius: 3, x: 0, y: 1)
                    .padding(AppGlassControlMetrics.switchKnobInset)
            }
            .opacity(1)
            .accessibilityHidden(true)
    }
}

// MARK: - 玻璃 chip / 软胶囊背景（AppChoiceGrid、AppParcelOptions 等共用）

struct AppGlassChipBackground: View {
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

// MARK: - 玻璃焦点环 / 错误边（输入类控件共用）

struct AppGlassFieldBackground: View {
    let isFocused: Bool
    let hasError: Bool
    let isEnabled: Bool
    let radius: CGFloat

    init(isFocused: Bool, hasError: Bool, isEnabled: Bool, radius: CGFloat = AppGlassRadius.field) {
        self.isFocused = isFocused
        self.hasError = hasError
        self.isEnabled = isEnabled
        self.radius = radius
    }

    @ViewBuilder
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        shape
            .fill(isEnabled ? AnyShapeStyle(AppGlassLevel.glassStrong.fill)
                : AnyShapeStyle(AppGlassLevel.solid.fill))
            .overlay {
                shape.strokeBorder(
                    hasError ? AppGlassColor.danger : AppGlassColor.glassBorder,
                    lineWidth: hasError ? AppGlassControlMetrics.errorBorderWidth
                        : AppGlassControlMetrics.hairline
                )
            }
            .overlay {
                if isFocused {
                    shape.strokeBorder(AppGlassColor.teal2.opacity(0.55),
                                       lineWidth: AppGlassControlMetrics.focusRingWidth)
                }
            }
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: radius + AppGlassControlMetrics.focusHaloInset, style: .continuous)
                        .stroke(AppGlassColor.teal2.opacity(0.22),
                                lineWidth: AppGlassControlMetrics.focusHaloInset)
                        .padding(-AppGlassControlMetrics.focusHaloInset)
                }
            }
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}
