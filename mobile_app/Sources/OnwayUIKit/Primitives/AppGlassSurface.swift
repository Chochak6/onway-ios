// OnwayUIKit —— T857 玻璃重设计基座：毛玻璃表面修饰器 + 可直接包内容的 AppGlassCard
//
// 设计稿的 background blur 是 web backdrop-filter。SwiftUI 有两条路：
//   1. 原生 Material（.ultraThinMaterial 等）会跟随背后内容实时模糊并随深浅变化；
//   2. 半透明动态色 + 155° 线性渐变（`AppGlassLevel.fill`）是按 token 的静态近似。
// 这里选 **2（半透明渐变 + 描边 + 内高光）** 为主：
//   · 与设计值一一对应（渐变起止 rgba/alpha 都来自 README §2.2），可精确复核；
//   · ImageRenderer 离屏快照对 Material 常出现不稳定/无内容，渐变静态必然可渲染、基线稳定；
//   · SwiftUI 原生、无 UIKit 模糊视图、无第三方依赖，页面层可直接复用。
// 以后若要在真机叠加原生模糊，只需在 `glassSurface` 的 background 里加一层
// `.ultraThinMaterial`（深浅/可读性验证过再换），页面调用点不变。
//
// 用法：
//   Text("…").padding(16).glassSurface()                        // 默认 L1 / card 圆角 28
//   AppGlassCard(.glassStrong) { … }                             // 玻璃卡（默认内边距 16）
//   chip.glassSurface(.soft, radius: AppRadius.capsule)          // 软玻璃胶囊

import SwiftUI

public extension View {
    /// 给任意内容套上毛玻璃表面：填充 + 顶边内高光 + 可选 1pt 玻璃描边 + 圆角裁切 + 轻阴影。
    ///
    /// - Parameters:
    ///   - level: `.glass`（默认 L1 卡片）/ `.glassStrong`（L2）/ `.floating`（L3）/ `.soft`（L4）/ `.solid`（L5）
    ///   - radius: 圆角，默认 `AppGlassRadius.card`（28）；胶囊传 `AppRadius.capsule`，输入槽传 `AppGlassRadius.field`。
    ///   - showsOutline: 是否画 1pt `glassBorder` 描边（默认 true）。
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

/// 实现 `glassSurface` 的 ViewModifier（不是 View，无需单独像素基线；其外观由 AppGlassCard 基线看守）。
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
                    // 内高光：贴边 1pt 自上而下渐隐（对应 CSS inset 0 1px 0 --inner）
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
            // 浅色：青调轻投影；深色：低透黑、无浅色重影；soft/solid 颜色为 clear（无投影）。
            .shadow(
                color: level.shadowColor,
                radius: level.shadowRadius,
                x: 0,
                y: level.shadowOffsetY
            )
    }
}

/// 可直接包内容的毛玻璃卡：内边距 16 默认、撑满可用宽度、左对齐，圆角 28 默认。
///
/// ```swift
/// AppGlassCard { … }                       // L1 玻璃卡
/// AppGlassCard(.glassStrong) { … }         // L2 强调卡
/// AppGlassCard(level: .soft, radius: AppGlassRadius.field, padding: 12) { … }
/// ```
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
