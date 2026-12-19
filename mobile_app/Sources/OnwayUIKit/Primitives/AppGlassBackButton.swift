// OnwayUIKit —— T869 玻璃重设计 ②b：毛玻璃返回圆钮（44×44）
//
// 设计依据：docs/design/new design/redesign-2026-12-19/README.md §2.5
//   「返回圆钮：44×44 毛玻璃圆；顶部 54」；components/10-nav.png（浅/深自动反相）。
//
// 为什么单独一个原语而不是让页面 `Image(systemName:) + .onTapGesture`：
//   · 原生 `Button` 承载点按（系统按钮语义、读屏朗读、放大字号不吃文字）；
//   · 尺寸/毛玻璃表面集中一处（`AppGlassColor`/`AppGlassLevel`，浅色白玻璃、深色墨绿玻璃自动切）；
//   · 图标走 `AppGlyphView`（现在回退 SF Symbols chevron.left；将来换 iconset 不用改页面）。
//
// additive：新类型，不动旧 `AppScreen` 工具栏返回键的既有外观。

import SwiftUI

public struct AppGlassBackButton: View {

    /// 圆钮边长 44pt（HIG 触控底线）。
    public static let side: CGFloat = AppTouchTarget.minimum
    /// 设计稿：返回圆钮顶部距屏幕顶 54pt（页面/页头按安全区落位时参考此值）。
    public static let topInset: CGFloat = 54

    private let accessibilityLabel: String
    private let glyph: AppGlyph
    private let action: () -> Void

    /// - Parameters:
    ///   - accessibilityLabel: 读屏朗读（调用方给本地化文案，如 "返回"）。
    ///   - glyph: 语义图标，默认 `.back`（chevron.left）。
    ///   - action: 点按回调（页面负责 pop / dismiss）。
    public init(
        accessibilityLabel: String,
        glyph: AppGlyph = .back,
        action: @escaping () -> Void
    ) {
        self.accessibilityLabel = accessibilityLabel
        self.glyph = glyph
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            AppGlyphView(glyph, size: 18, weight: .semibold)
                .foregroundStyle(AppGlassColor.ink)
                .frame(width: Self.side, height: Self.side)
                // L2 强调玻璃（玻璃强档 + 圆 = 44×44 圆钮）；1pt glassBorder 描边 + 内高光。
                .glassSurface(.glassStrong, radius: Self.side / 2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Previews

#Preview("玻璃返回圆钮 · 浅") {
    ZStack {
        AppGlassCanvas()
        AppGlassBackButton(accessibilityLabel: "返回") {}
    }
    .frame(width: 120, height: 120)
}

#Preview("玻璃返回圆钮 · 深") {
    ZStack {
        AppGlassCanvas()
        AppGlassBackButton(accessibilityLabel: "返回") {}
    }
    .frame(width: 120, height: 120)
    .preferredColorScheme(.dark)
}
