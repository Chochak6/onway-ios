// OnwayUIKit —— T858 玻璃重设计 ②：表单类控件的共用零件（不是新控件类型）
//
// 设计依据：docs/design/new design/redesign-2026-12-19/README.md §2（token）与
// components/01-buttons、02-text-fields、03-segmented、04-chips、05-stepper、
// 12-date-picker、13-toggle。
//
// 本文件只放「多个表单原语共用的玻璃零件」，每个原语仍然留在自己的文件里，
// 用 `glass: Bool = false` 参数逐处 opt-in —— **默认仍走旧外观**，旧页面/旧快照 0 漂移。
//
// 约束：
//   · 颜色只取 AppGlassColor / AppGlassLevel（T857 token），圆角只取 AppGlassRadius，
//     字阶只取 AppGlassType，不写 hex、不写裸数值色。
//   · 图标统一走 AppGlyphView（AppGlyph 语义 key）；旧 AppIcon 的 SF Symbol 名通过
//     `AppGlyph(symbolName:)` 反查，查不到才回退原符号（目前只用于少数没有语义 key 的旧符号）。
//   · 不新增公开 View 类型，避免另起一套组件体系；开关用原生 `Toggle` + 自定义
//     `ToggleStyle`（系统负责焦点/无障碍/开关语义，外观按玻璃板画）。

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
    /// 既有 `AppIcon.xxx` / 旧 `symbol:` 参数给的是 SF Symbol 名；玻璃控件需要语义 key 才能
    /// 走 `AppGlyphView`（以后换图标只改一处）。查不到时返回 nil，由调用方回退原符号。
    init?(symbolName: String) {
        guard let glyph = AppGlyph.allCases.first(where: { $0.symbolName == symbolName }) else {
            return nil
        }
        self = glyph
    }
}

/// 玻璃控件里的图标：能映射到 `AppGlyph` 一律走 `AppGlyphView`；极少数无对应语义的旧符号
/// 才回退 `Image(systemName:)`（保持旧图标现状，不编造新语义）。internal，不参与 G-16 的 public View 计数。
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

/// 玻璃开关样式：原生 `Toggle` 负责状态与无障碍（读屏仍是 Switch），这里只画轨道与滑块。
///
/// 为什么不用系统 `.switch`：`ImageRenderer` 离屏渲染时系统 switch 是黄条占位符
/// （T801 实测 3.2% 黄，T818 已确认不能给这种图录基线）。自定义 `ToggleStyle` 用纯 SwiftUI
/// 图形绘制，离屏可拍、深浅可验证；交互仍由外层原生 `Toggle` 提供。
struct AppGlassSwitchToggleStyle: ToggleStyle {

    func makeBody(configuration: Configuration) -> some View {
        Button {
            // 原生 Button 的按下/命中/读屏由系统给；ToggleStyle 的职责就是把点击写回绑定。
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

/// 玻璃 chip 底：选中 = teal 柔底 + 1.5pt teal 描边；未选 = L4 软玻璃 + 1pt 玻璃描边。
/// 圆 chip 传 `circle`，胶囊 chip 传 `.capsule`；本函数只返回背景视图，由调用方叠内容。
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

/// 输入槽玻璃背景 + 状态边：常态 L2 glassStrong 定时 1pt 玻璃描边；聚焦 3pt teal 柔光环
/// + 4pt 外扩光晕；错误 danger 边。禁用改用 L5 solid。只画背景/边，不参与命中。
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
                    // 内圈 3pt teal 柔光环。
                    shape.strokeBorder(AppGlassColor.teal2.opacity(0.55),
                                       lineWidth: AppGlassControlMetrics.focusRingWidth)
                }
            }
            .overlay {
                if isFocused {
                    // 4pt 外扩光晕（向外扩，不占布局、不改槽高）。
                    RoundedRectangle(cornerRadius: radius + AppGlassControlMetrics.focusHaloInset, style: .continuous)
                        .stroke(AppGlassColor.teal2.opacity(0.22),
                                lineWidth: AppGlassControlMetrics.focusHaloInset)
                        .padding(-AppGlassControlMetrics.focusHaloInset)
                }
            }
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}
