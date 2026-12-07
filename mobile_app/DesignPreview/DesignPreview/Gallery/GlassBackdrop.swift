import SwiftUI

/// 全局背景：Liquid Glass 需要可采样的内容才显形。
/// 纯白/纯灰底会让玻璃退化成一块白卡片（看起来像普通圆角矩形）。
/// 这里用系统语义色构成的柔和渐变，深浅色自适应，不使用 hex。
struct GlassBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            // 底色层
            Rectangle()
                .fill(.background)

            // 三个柔光斑：给玻璃提供可采样的色差
            // 用系统色 + 极低不透明度，深浅色自动适配，不写 hex
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(scheme == .dark ? 0.34 : 0.22))
                        .frame(width: geo.size.width * 0.95)
                        .blur(radius: 90)
                        .offset(x: -geo.size.width * 0.22,
                                y: -geo.size.height * 0.30)

                    Circle()
                        .fill(Color.orange.opacity(scheme == .dark ? 0.26 : 0.18))
                        .frame(width: geo.size.width * 0.80)
                        .blur(radius: 100)
                        .offset(x: geo.size.width * 0.30,
                                y: -geo.size.height * 0.05)

                    Circle()
                        .fill(Color.teal.opacity(scheme == .dark ? 0.30 : 0.16))
                        .frame(width: geo.size.width * 0.85)
                        .blur(radius: 110)
                        .offset(x: -geo.size.width * 0.10,
                                y: geo.size.height * 0.32)
                }
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// 给任意页面铺上 Glass 背景，供玻璃效果采样
    func glassBackdrop() -> some View {
        self.background(GlassBackdrop())
    }
}
