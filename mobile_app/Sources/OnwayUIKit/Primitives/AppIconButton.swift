import SwiftUI

/// 图标圆钮：圆形底 + 细描边 + 居中的 SF Symbol。
public struct AppIconButton: View {

    /// 公开给调用处的变体。目前只有「描边圆钮」一种（T772 设计稿 `.rb`）。
    public enum Style: Sendable {
        /// 44pt 圆 · `primaryBorderSoft` 描边 · `surface` 底 · `primary` 符号（金额 ± 用的就是这档）。
        case outlined
    }

    private let symbol: String
    private let accessibilityLabel: String
    private let style: Style
    private let glass: Bool
    private let glyphOverride: AppGlyph?
    private let action: () -> Void

    @Environment(\.isEnabled) private var envEnabled

    public init(
        symbol: String,
        accessibilityLabel: String,
        style: Style = .outlined,
        glass: Bool = false,
        action: @escaping () -> Void
    ) {
        self.symbol = symbol
        self.accessibilityLabel = accessibilityLabel
        self.style = style
        self.glass = glass
        self.glyphOverride = nil
        self.action = action
    }

    /// T858 玻璃圆钮：语义图标入口（推荐）。默认 `glass: true`，图标走 `AppGlyphView`。
    public init(
        glyph: AppGlyph,
        accessibilityLabel: String,
        glass: Bool = true,
        action: @escaping () -> Void
    ) {
        self.symbol = glyph.symbolName
        self.accessibilityLabel = accessibilityLabel
        self.style = .outlined
        self.glass = glass
        self.glyphOverride = glyph
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            if glass {
                glassIcon
            } else {
                Image(systemName: symbol)
                    .font(AppFont.title.weight(.medium))
                    .foregroundStyle(AppColor.primary)
                    .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                    .background {
                        Circle().fill(AppColor.surface)
                    }
                    .overlay {
                        switch style {
                        case .outlined:
                            Circle().strokeBorder(AppColor.primaryBorderSoft, lineWidth: 1.5)
                        }
                    }
                    .contentShape(Circle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private var glassIcon: some View {
        Group {
            if let glyphOverride {
                AppGlyphView(glyphOverride, size: 20, weight: .semibold)
            } else if let glyph = AppGlyph(symbolName: symbol) {
                AppGlyphView(glyph, size: 20, weight: .semibold)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
            }
        }
        .foregroundStyle(envEnabled ? AppGlassColor.teal : AppGlassColor.ink3)
        .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
        .glassSurface(.glassStrong, radius: AppTouchTarget.minimum / 2)
        .contentShape(Circle())
    }
}
