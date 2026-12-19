import SwiftUI

public struct AppGlassBackButton: View {

    /// 圆钮边长 44pt（HIG 触控底线）。
    public static let side: CGFloat = AppTouchTarget.minimum
    /// 设计稿：返回圆钮顶部距屏幕顶 54pt（页面/页头按安全区落位时参考此值）。
    public static let topInset: CGFloat = 54

    private let accessibilityLabel: String
    private let glyph: AppGlyph
    private let action: () -> Void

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
