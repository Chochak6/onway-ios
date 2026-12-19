// OnwayUIKit —— T857 玻璃重设计基座：页面底画布
//
// 纯 SwiftUI 径向渐变（RadialGradient）叠在动态基色上；不用图片、不用第三方模糊、不用
// UIKit 模糊视图。参数逐条取自设计 CSS（README §2.1 / src/html 的 .t-light / .t-dark）：
//   浅：#EEF4F4 + 4 层柔光（右上青、左上薄荷、右下淡蓝、左下青绿）
//   深：#07110F + 3 层低亮光斑（青绿 / 亮青 / 淡蓝）
// 以后页面只需 `.background(AppGlassCanvas())`（或直接作为背景视图），
// `.ignoresSafeArea()` 已由本视图自己声明，铺满整屏包括安全区。

import SwiftUI

public struct AppGlassCanvas: View {

    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                AppGlassColor.canvas
                if colorScheme == .dark {
                    darkGlows(in: proxy.size)
                } else {
                    lightGlows(in: proxy.size)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    // MARK: - 浅色：4 层柔光（自底向上叠，第一层在 CSS 里在最上）

    @ViewBuilder
    private func lightGlows(in size: CGSize) -> some View {
        // 左下：rgba(20,184,166,.16)，260×280 at 8% 78%
        glow(0x14B8A6, alpha: 0.16, radiusX: 260, radiusY: 280,
             center: UnitPoint(x: 0.08, y: 0.78), in: size)
        // 右下：rgba(125,211,252,.30)，390×430 at 78% 90%
        glow(0x7DD3FC, alpha: 0.30, radiusX: 390, radiusY: 430,
             center: UnitPoint(x: 0.78, y: 0.90), in: size)
        // 左上：rgba(167,243,208,.42)，310×360 at 2% 26%
        glow(0xA7F3D0, alpha: 0.42, radiusX: 310, radiusY: 360,
             center: UnitPoint(x: 0.02, y: 0.26), in: size)
        // 右上：rgba(94,234,212,.38)，340×310 at 90% 2%
        glow(0x5EEAD4, alpha: 0.38, radiusX: 340, radiusY: 310,
             center: UnitPoint(x: 0.90, y: 0.02), in: size)
    }

    // MARK: - 深色：3 层低亮光斑

    @ViewBuilder
    private func darkGlows(in size: CGSize) -> some View {
        // 右下：rgba(56,189,248,.14)，400×440 at 80% 92%
        glow(0x38BDF8, alpha: 0.14, radiusX: 400, radiusY: 440,
             center: UnitPoint(x: 0.80, y: 0.92), in: size)
        // 左上：rgba(45,212,191,.16)，320×360 at 4% 30%
        glow(0x2DD4BF, alpha: 0.16, radiusX: 320, radiusY: 360,
             center: UnitPoint(x: 0.04, y: 0.30), in: size)
        // 右上：rgba(20,184,166,.24)，340×320 at 88% 4%
        glow(0x14B8A6, alpha: 0.24, radiusX: 340, radiusY: 320,
             center: UnitPoint(x: 0.88, y: 0.04), in: size)
    }

    /// 一枚 CSS 径向柔光的 SwiftUI 等价物。
    ///
    /// CSS：`radial-gradient(rx ry at cx cy, color, transparent 70%)`。
    /// SwiftUI 的 `RadialGradient` 只画正圆：先以 rx 为半径画正圆到 `rx × 0.70` 处透明，
    /// 再用纵向缩放 `ry / rx` 拉成椭圆，最后 `.position` 到相对画布的 cx/cy。
    private func glow(
        _ rgb: UInt32,
        alpha: Double,
        radiusX: CGFloat,
        radiusY: CGFloat,
        center: UnitPoint,
        in size: CGSize
    ) -> some View {
        let tint = Color(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255,
            opacity: 1
        )
        return RadialGradient(
            gradient: Gradient(stops: [
                .init(color: tint.opacity(alpha), location: 0),
                .init(color: tint.opacity(0), location: 1)
            ]),
            center: .center,
            startRadius: 0,
            endRadius: radiusX * 0.70
        )
        .frame(width: radiusX * 2, height: radiusX * 2)
        .scaleEffect(y: radiusY / radiusX, anchor: .center)
        .position(x: size.width * center.x, y: size.height * center.y)
        .allowsHitTesting(false)
    }
}
