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
        glow(0x14B8A6, alpha: 0.16, radiusX: 260, radiusY: 280,
             center: UnitPoint(x: 0.08, y: 0.78), in: size)
        glow(0x7DD3FC, alpha: 0.30, radiusX: 390, radiusY: 430,
             center: UnitPoint(x: 0.78, y: 0.90), in: size)
        glow(0xA7F3D0, alpha: 0.42, radiusX: 310, radiusY: 360,
             center: UnitPoint(x: 0.02, y: 0.26), in: size)
        glow(0x5EEAD4, alpha: 0.38, radiusX: 340, radiusY: 310,
             center: UnitPoint(x: 0.90, y: 0.02), in: size)
    }

    // MARK: - 深色：3 层低亮光斑

    @ViewBuilder
    private func darkGlows(in size: CGSize) -> some View {
        glow(0x38BDF8, alpha: 0.14, radiusX: 400, radiusY: 440,
             center: UnitPoint(x: 0.80, y: 0.92), in: size)
        glow(0x2DD4BF, alpha: 0.16, radiusX: 320, radiusY: 360,
             center: UnitPoint(x: 0.04, y: 0.30), in: size)
        glow(0x14B8A6, alpha: 0.24, radiusX: 340, radiusY: 320,
             center: UnitPoint(x: 0.88, y: 0.04), in: size)
    }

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
