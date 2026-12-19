// OnwayUIKit —— 玻璃重设计 token（T857，additive）
//
// 来源：docs/design/new design/redesign-2026-12-19/README.md §2（视觉规范）与 §3（旧→新映射）。
// 旧 AppColor / AppRadius / AppFont **一个值都没改**：旧页面继续用旧 token，新页面/新控件
// 逐步迁到 AppGlass*。两套并存是刻意的，避免一次打碎既有快照。
//
// ── 旧 token → 新 token 映射（README §3）──────────────────────────────────
//   AppColor.canvas / background   → AppGlassCanvas / AppGlassColor.canvas（#EEF4F4 / #07110F + 光斑）
//   AppColor.surface               → AppGlassLevel.glass（L1）/ .glassStrong（L2）
//   AppColor.border                → AppGlassColor.glassBorder（1pt 白玻璃描边）
//   AppColor.textPrimary           → AppGlassColor.ink
//   AppColor.textSecondary         → AppGlassColor.ink2
//   AppColor.textDisabled          → AppGlassColor.ink3
//   AppColor.primary               → AppGlassColor.teal（同值 #0F766E / #5EEAD4）
//   AppColor.primaryActionFill     → AppGlassColor.btnBg
//   AppColor.primaryActionLabel    → AppGlassColor.btnInk
//   AppColor.primaryContainer      → AppGlassColor.soft / .soft2
//   AppColor.danger/success/progress/info → AppGlassColor.danger/ok/prog/blue
//   AppColor.outline / hairline    → AppGlassColor.strip（分隔/条带）
//   AppRadius.card 24              → AppGlassRadius.card 28
//   AppRadius.sheet 36             → AppGlassRadius.sheet 36
//   AppRadius.input 14             → AppGlassRadius.field 16
//   AppRadius.md/lg                → AppGlassRadius.iconTile 12 / iconButton 14
//   AppFont.display 34             → AppGlassType.t40（页面大标题）/ .t34（步骤页）
//   AppFont.titleLarge 22          → AppGlassType.t22
//   AppFont.headline/title 17      → AppGlassType.t17
//   AppFont.body/subheadline 15    → AppGlassType.t15
//   AppFont.caption/caption2 12/11 → AppGlassType.t13 / .t11
//
// 这里出现 `Font.system(size:)` 是新设计的固定字阶（README §2.4，40/34/22/17/15/13/11），
// 只在 Token 层定义一次；页面层仍受 G-13 约束（不得直接写 Font.system(size:)），只引用 AppGlassType。

import SwiftUI

#if canImport(UIKit)
import UIKit

private func glassDynamic(
    light: UInt32, dark: UInt32,
    lightAlpha: Double = 1, darkAlpha: Double = 1
) -> Color {
    Color(UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        let hex = isDark ? dark : light
        return UIColor(
            red:   CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue:  CGFloat(hex & 0xFF) / 255,
            alpha: CGFloat(isDark ? darkAlpha : lightAlpha)
        )
    })
}
#elseif canImport(AppKit)
import AppKit

/// macOS（`swift test` 宿主）同样需要真实深浅切换，这样新组件的 `_dark` 基线才真在测深色。
private func glassDynamic(
    light: UInt32, dark: UInt32,
    lightAlpha: Double = 1, darkAlpha: Double = 1
) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let hex = isDark ? dark : light
        return NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green:   CGFloat((hex >> 8) & 0xFF) / 255,
            blue:    CGFloat(hex & 0xFF) / 255,
            alpha:   CGFloat(isDark ? darkAlpha : lightAlpha)
        )
    })
}
#else
private func glassDynamic(
    light: UInt32, dark: UInt32,
    lightAlpha: Double = 1, darkAlpha: Double = 1
) -> Color {
    Color(red: Double((light >> 16) & 0xFF) / 255,
          green: Double((light >> 8) & 0xFF) / 255,
          blue: Double(light & 0xFF) / 255,
          opacity: lightAlpha)
}
#endif

/// 玻璃重设计的语义色板（README §2.1）。全部随 UIKit / AppKit 动态外观切换浅/深。
public enum AppGlassColor {

    /// L0 页面基色：浅 `#EEF4F4` / 深 `#07110F`（配合 `AppGlassCanvas` 光斑使用）。
    public static let canvas = glassDynamic(light: 0xEEF4F4, dark: 0x07110F)

    // MARK: 文字

    /// 正文主字：浅 `#0F172A` / 深 `#F0F7F5`。
    public static let ink = glassDynamic(light: 0x0F172A, dark: 0xF0F7F5)

    /// 次字：浅 `rgba(15,23,42,.56)` / 深 `rgba(230,245,240,.64)`。
    public static let ink2 = glassDynamic(
        light: 0x0F172A, dark: 0xE6F5F0, lightAlpha: 0.56, darkAlpha: 0.64
    )

    /// 弱字 / 占位：浅 `rgba(15,23,42,.35)` / 深 `rgba(230,245,240,.38)`。
    public static let ink3 = glassDynamic(
        light: 0x0F172A, dark: 0xE6F5F0, lightAlpha: 0.35, darkAlpha: 0.38
    )

    // MARK: 品牌青

    /// 品牌青：浅 `#0F766E` / 深 `#5EEAD4`（与旧 `AppColor.primary` 同值）。
    public static let teal = glassDynamic(light: 0x0F766E, dark: 0x5EEAD4)

    /// 亮青（光晕 / 选中）：浅 `#14B8A6` / 深 `#2DD4BF`。
    public static let teal2 = glassDynamic(light: 0x14B8A6, dark: 0x2DD4BF)

    /// 品牌柔底：浅 `rgba(15,118,110,.12)` / 深 `rgba(94,234,212,.16)`。
    public static let soft = glassDynamic(
        light: 0x0F766E, dark: 0x5EEAD4, lightAlpha: 0.12, darkAlpha: 0.16
    )

    /// 更亮柔底（选中 tab / halo）：浅 `rgba(94,234,212,.20)` / 深 `rgba(45,212,191,.14)`。
    public static let soft2 = glassDynamic(
        light: 0x5EEAD4, dark: 0x2DD4BF, lightAlpha: 0.20, darkAlpha: 0.14
    )

    // MARK: 按钮 / 状态

    /// 主按钮底：浅 `#0F172A` / 深 `#EAF7F2`。
    public static let btnBg = glassDynamic(light: 0x0F172A, dark: 0xEAF7F2)

    /// 主按钮字：浅 `#FFFFFF` / 深 `#0B1F1C`。
    public static let btnInk = glassDynamic(light: 0xFFFFFF, dark: 0x0B1F1C)

    /// 禁用底：浅 `rgba(15,23,42,.09)` / 深 `rgba(255,255,255,.08)`。
    public static let disabled = glassDynamic(
        light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.09, darkAlpha: 0.08
    )

    /// 禁用字：浅 `rgba(15,23,42,.32)` / 深 `rgba(255,255,255,.32)`。
    public static let disabledInk = glassDynamic(
        light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.32, darkAlpha: 0.32
    )

    /// 危险：浅 `#B91C1C` / 深 `#F87171`。
    public static let danger = glassDynamic(light: 0xB91C1C, dark: 0xF87171)

    /// 成功：浅 `#15803D` / 深 `#4ADE80`。
    public static let ok = glassDynamic(light: 0x15803D, dark: 0x4ADE80)

    /// 进行中：浅 `#B45309` / 深 `#FBBF24`。
    public static let prog = glassDynamic(light: 0xB45309, dark: 0xFBBF24)

    /// 信息 / 蓝：浅 `#1D4ED8` / 深 `#60A5FA`。
    public static let blue = glassDynamic(light: 0x1D4ED8, dark: 0x60A5FA)

    // MARK: 玻璃边缘 / 分隔

    /// 玻璃描边：浅 `rgba(255,255,255,.80)` / 深 `rgba(255,255,255,.12)`。
    public static let glassBorder = glassDynamic(
        light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.80, darkAlpha: 0.12
    )

    /// 玻璃内高光：浅 `rgba(255,255,255,.92)` / 深 `rgba(255,255,255,.10)`。
    public static let innerHighlight = glassDynamic(
        light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.92, darkAlpha: 0.10
    )

    /// 分隔 / 条带：浅 `rgba(15,23,42,.06)` / 深 `rgba(255,255,255,.07)`。
    public static let strip = glassDynamic(
        light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.07
    )

    // MARK: 补充（设计 CSS --field，供后续输入/日期槽使用）

    /// 输入槽底：浅 `rgba(255,255,255,.66)` / 深 `rgba(255,255,255,.07)`。
    public static let field = glassDynamic(
        light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.66, darkAlpha: 0.07
    )
}

/// 毛玻璃五档（README §2.2）。`AppGlassSurface` / `AppGlassCard` 只读这里的语义属性。
public enum AppGlassLevel: String, CaseIterable, Sendable {
    /// L1 通用玻璃卡 / 地址 tile / 列表组（blur 22 近似）。
    case glass
    /// L2 强调玻璃：浮卡 / 表单槽 / 选中片（blur 26 近似）。
    case glassStrong
    /// L3 浮层：TabBar / 底部 Sheet（blur 28–30 近似）。
    case floating
    /// L4 软玻璃：chip / 圆 chip / 搜索条（blur 12 近似，无重阴影）。
    case soft
    /// L5 实底槽：禁用 / 内嵌小槽 / 灰度条（`strip` 中性半透明，不投影）。
    case solid

    /// 155° 渐变近似：CSS `linear-gradient(155deg, …)` 从右上走到左下。
    private static let gradientStart = UnitPoint(x: 0.90, y: 0.04)
    private static let gradientEnd = UnitPoint(x: 0.10, y: 0.96)

    private static func gradient(_ start: Color, _ end: Color) -> AnyShapeStyle {
        AnyShapeStyle(
            LinearGradient(colors: [start, end], startPoint: gradientStart, endPoint: gradientEnd)
        )
    }

    /// 填充（浅 / 深；玻璃档为半透明线性渐变 ≈ blur 之后的着色，主题切换自动跟随）。
    public var fill: AnyShapeStyle {
        switch self {
        case .glass:
            // 浅：white .74 → .44；深：rgba(38,64,58,.62) → rgba(16,32,30,.54)
            return Self.gradient(
                glassDynamic(light: 0xFFFFFF, dark: 0x26403A, lightAlpha: 0.74, darkAlpha: 0.62),
                glassDynamic(light: 0xFFFFFF, dark: 0x10201E, lightAlpha: 0.44, darkAlpha: 0.54)
            )
        case .glassStrong:
            // 浅：white .90 → .64；深：rgba(46,76,69,.78) → rgba(20,38,35,.68)
            return Self.gradient(
                glassDynamic(light: 0xFFFFFF, dark: 0x2E4C45, lightAlpha: 0.90, darkAlpha: 0.78),
                glassDynamic(light: 0xFFFFFF, dark: 0x142623, lightAlpha: 0.64, darkAlpha: 0.68)
            )
        case .floating:
            // 浅：white .82 → .56；深：rgba(43,72,66,.78) → rgba(18,34,32,.64)
            return Self.gradient(
                glassDynamic(light: 0xFFFFFF, dark: 0x2B4842, lightAlpha: 0.82, darkAlpha: 0.78),
                glassDynamic(light: 0xFFFFFF, dark: 0x122220, lightAlpha: 0.56, darkAlpha: 0.64)
            )
        case .soft:
            // 浅：white .44（README .42–.46 取中值）；深：white .06
            return AnyShapeStyle(
                glassDynamic(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.44, darkAlpha: 0.06)
            )
        case .solid:
            return AnyShapeStyle(AppGlassColor.strip)
        }
    }

    /// 1pt 玻璃描边色；`.solid` 按 README L5 不描边（透明）。
    public var outlineColor: Color {
        self == .solid ? .clear : AppGlassColor.glassBorder
    }

    /// 内高光（顶边亮线渐隐）；`.solid` 不画。
    public var innerHighlightColor: Color {
        switch self {
        case .glass, .glassStrong, .floating:
            return AppGlassColor.innerHighlight
        case .soft:
            return AppGlassColor.innerHighlight.opacity(0.55)
        case .solid:
            return .clear
        }
    }

    /// 阴影色：浅色轻投影；深色只留低透黑（不加浅色重影）；soft/solid 无阴影。
    public var shadowColor: Color {
        switch self {
        case .glass, .glassStrong:
            return glassDynamic(light: 0x0F766E, dark: 0x000000, lightAlpha: 0.10, darkAlpha: 0.22)
        case .floating:
            return glassDynamic(light: 0x0F172A, dark: 0x000000, lightAlpha: 0.14, darkAlpha: 0.34)
        case .soft, .solid:
            return .clear
        }
    }

    /// SwiftUI `.shadow(radius:)`；CSS blur 34/40 折半近似（见 `AppShadow` 同一约定）。
    public var shadowRadius: CGFloat {
        switch self {
        case .glass, .glassStrong: return 17
        case .floating: return 20
        case .soft, .solid: return 0
        }
    }

    /// SwiftUI `.shadow(y:)`；与 CSS `0 14px 34px` / `0 18px 40px` 对应。
    public var shadowOffsetY: CGFloat {
        switch self {
        case .glass, .glassStrong: return 14
        case .floating: return 18
        case .soft, .solid: return 0
        }
    }

    /// 圆角建议（调用方仍可显式传 radius：胶囊类传 `AppRadius.capsule`）。
    public var suggestedRadius: CGFloat {
        switch self {
        case .glass, .glassStrong: return AppGlassRadius.card
        case .floating: return AppGlassRadius.sheet
        case .soft: return AppGlassRadius.field
        case .solid: return AppGlassRadius.iconTile
        }
    }
}

/// 新圆角（README §2.3；旧 `AppRadius` 保持原值不动）。
public enum AppGlassRadius {
    /// 玻璃卡 / 地址 tile / 列表组 / 浮卡：28pt
    public static let card: CGFloat = 28
    /// 底部抽屉 / Sheet 顶部：36pt
    public static let sheet: CGFloat = 36
    /// 输入槽 / 日期槽：16pt
    public static let field: CGFloat = 16
    /// 方形图标钮：14pt
    public static let iconButton: CGFloat = 14
    /// 小型图标托：12pt
    public static let iconTile: CGFloat = 12
    // 胶囊仍用现成 `AppRadius.capsule`（9999）；圆 chip 用 Circle / 50%。
}

/// 新字阶（README §2.4）：字号 / 行高 / 字重 / 字距的唯一来源。
public enum AppGlassType: String, CaseIterable, Sendable {
    case t40, t34, t22, t17, t15, t13, t11

    /// 字号（pt）。
    public var size: CGFloat {
        switch self {
        case .t40: return 40
        case .t34: return 34
        case .t22: return 22
        case .t17: return 17
        case .t15: return 15
        case .t13: return 13
        case .t11: return 11
        }
    }

    /// 设计行高（pt），供布局/行距使用。
    public var lineHeight: CGFloat {
        switch self {
        case .t40: return 46
        case .t34: return 41
        case .t22: return 28
        case .t17: return 22
        case .t15: return 21
        case .t13: return 18
        case .t11: return 14
        }
    }

    /// 字重：t40/t34/t22 = bold(700)，t17 = semibold(600)，其余 regular(400)。
    public var weight: Font.Weight {
        switch self {
        case .t40, .t34, .t22: return .bold
        case .t17: return .semibold
        case .t15, .t13, .t11: return .regular
        }
    }

    /// 字距（pt）：t40 −0.8 / t34 −0.4 / t22 −0.2，其余 0。
    public var tracking: CGFloat {
        switch self {
        case .t40: return -0.8
        case .t34: return -0.4
        case .t22: return -0.2
        case .t17, .t15, .t13, .t11: return 0
        }
    }

    /// SwiftUI 字体（固定字号；在 Token 层唯一集中定义）。
    public var font: Font {
        .system(size: size, weight: weight)
    }

    /// 额外行距近似：SwiftUI 无 CSS `line-height` 的精确接口，按系统默认行高 ≈ 1.2×字号
    /// 折算 `lineSpacing = max(0, lineHeight - 1.2×size)`；单行文本不受影响。
    public var lineSpacing: CGFloat {
        max(0, lineHeight - size * 1.2)
    }
}

public extension View {
    /// 一步套用新字阶：字体 + 字距 + 行距（未来页面/控件统一入口，不写裸 `Font.system(size:)`）。
    func appGlassType(_ type: AppGlassType) -> some View {
        self
            .font(type.font)
            .tracking(type.tracking)
            .lineSpacing(type.lineSpacing)
    }
}
