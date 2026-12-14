// OnwayUIKit —— 设计 token：阴影
//
// 来源：docs/design/APPLE-UI-COMPONENTS.html `:root` × dark 表的 --shadow-sm/md（T529 C20）。
//   浅色 sm: 0 1px 2px rgba(0,0,0,0.06), 0 1px 3px rgba(0,0,0,0.04)
//   浅色 md: 0 8px 24px rgba(0,0,0,0.10)
//   深色 sm: 0 1px 2px rgba(0,0,0,0.4)
//   深色 md: 0 12px 32px rgba(0,0,0,0.6)
//
// SwiftUI 的 .shadow 只有单层（color/radius/y），CSS 双层 sm 在此取主层
// radius 折算（2pt 模糊 + 1pt 下移，色 alpha 按规范）。深色纯黑在纯黑画布上
// 不可见，规范深色 alpha 已加深至 0.4/0.6，本令牌按值实现、不另行调制。
//
// 快照稳定性：真·blur 阴影在 ImageRenderer 下采样会漂（AppSegmentedControl
// 实测 0.0213 > 0.02 容差），故浮起分离不得用本令牌硬套小控件——
// 小控件用 hairline 描边表达层级（见 AppSegmentedControl 内注）。
// 本令牌供视觉面足够大、且基线容差已实测的场景（Toast/Search 浮层）。

import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// 阴影档位。颜色随明暗切换（黑，alpha 按 HTML 表）。
public enum AppShadow {

    /// sm 色：浅 rgba(0,0,0,0.06) / 深 rgba(0,0,0,0.4)。
    public static let smColor = shadowColor(lightAlpha: 0.06, darkAlpha: 0.4)

    /// md 色：浅 rgba(0,0,0,0.10) / 深 rgba(0,0,0,0.6)。
    public static let mdColor = shadowColor(lightAlpha: 0.10, darkAlpha: 0.6)

    /// sm 模糊半径（pt）：CSS blur 2px。
    public static let smRadius: CGFloat = 2

    /// sm 下移（pt）：CSS offset-y 1px。
    public static let smOffsetY: CGFloat = 1

    /// md 模糊半径（pt）：浅 blur 24px、深 blur 32px——动态取色同理，
    /// 半径 SwiftUI 无法按明暗切换，取折中 12pt（SwiftUI radius 是高斯
    /// 标准差量级，与 CSS blur 不是同一计量，此处为近似约定值）。
    public static let mdRadius: CGFloat = 12

    /// md 下移（pt）：浅 8px、深 12px，取折中 8pt。
    public static let mdOffsetY: CGFloat = 8

    private static func shadowColor(lightAlpha: Double, darkAlpha: Double) -> Color {
#if canImport(UIKit)
        Color(UIColor { traits in
            let a = traits.userInterfaceStyle == .dark ? darkAlpha : lightAlpha
            return UIColor(red: 0, green: 0, blue: 0, alpha: CGFloat(a))
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(srgbRed: 0, green: 0, blue: 0, alpha: CGFloat(isDark ? darkAlpha : lightAlpha))
        })
#else
        Color.black.opacity(lightAlpha)
#endif
    }
}
