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
