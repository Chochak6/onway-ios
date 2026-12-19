import SwiftUI

public extension View {
    func glassSurface(
        _ level: AppGlassLevel = .glass,
        radius: CGFloat = AppGlassRadius.card,
        showsOutline: Bool = true
    ) -> some View {
        modifier(
            AppGlassSurfaceModifier(level: level, radius: radius, showsOutline: showsOutline)
        )
    }
}

private struct AppGlassSurfaceModifier: ViewModifier {

    let level: AppGlassLevel
    let radius: CGFloat
    let showsOutline: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                shape
                    .fill(level.fill)
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [
                                    level.innerHighlightColor,
                                    level.innerHighlightColor.opacity(0)
                                ],
                                startPoint: .top,
                                endPoint: UnitPoint(x: 0.5, y: 0.55)
                            ),
                            lineWidth: AppStroke.hairline
                        )
                    }
            }
            .clipShape(shape)
            .overlay {
                if showsOutline {
                    shape.strokeBorder(level.outlineColor, lineWidth: AppStroke.hairline)
                }
            }
            .shadow(
                color: level.shadowColor,
                radius: level.shadowRadius,
                x: 0,
                y: level.shadowOffsetY
            )
    }
}

/// 可直接包内容的毛玻璃卡：内边距 16 默认、撑满可用宽度、左对齐，圆角 28 默认。
public struct AppGlassCard<Content: View>: View {

    private let level: AppGlassLevel
    private let radius: CGFloat
    private let padding: CGFloat
    private let content: Content

    public init(
        level: AppGlassLevel = .glass,
        radius: CGFloat = AppGlassRadius.card,
        padding: CGFloat = AppSpacing.cardPadding,
        @ViewBuilder content: () -> Content
    ) {
        self.level = level
        self.radius = radius
        self.padding = padding
        self.content = content()
    }

    /// 位置参数简写：`AppGlassCard(.glassStrong) { … }`。
    public init(
        _ level: AppGlassLevel,
        radius: CGFloat = AppGlassRadius.card,
        padding: CGFloat = AppSpacing.cardPadding,
        @ViewBuilder content: () -> Content
    ) {
        self.init(level: level, radius: radius, padding: padding, content: content)
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(level, radius: radius)
    }
}
