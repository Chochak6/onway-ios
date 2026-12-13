// OnwayUIKit —— 基础原语：可采样背景
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么每个页面都必须铺它
// ═══════════════════════════════════════════════════════════════════════════
//
// iOS 26 的 `glassEffect` 是**折射**，不是半透明。它需要背后有可采样的颜色差
// 才显形。纯白底上放一块玻璃，渲染出来就是一个白色圆角矩形——
// 看起来和普通卡片一模一样，用户会说「这不是玻璃效果」。
//
// 所以背景必须是「单色相 + 两个大半径光斑」：
//   · 单色相（青，与 primary 同源）——背景不参与信息表达，不能抢戏
//   · 亮色 12% / 暗色 16% 不透明度 —— 能看出一点温度，但说不出是什么颜色
//   · blur 110–120，从左上到右下斜排
//
// 为什么是 1 个色相而不是 3 个：曾经用过青 + 橙 + 蓝三斑，效果是背景自己在
// 表达，与「颜色不承担区分职责」直接冲突。现在只有青。

import SwiftUI

public struct AppBackdrop: View {

    @Environment(\.colorScheme) private var scheme

    public init() {}

    public var body: some View {
        ZStack {
            AppColor.canvas

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                // v2.0 玻璃降级：12%/16% → 8%/10%。
                // 光斑保留（全去掉背景会变成死板单色），但弱到「不抢视线」——
                // 用户报「玻璃感太重」，而光斑正是让卡片透出花底的那一层。
                let strength: Double = scheme == .dark ? 0.10 : 0.08

                ZStack {
                    // 主斑：左上，最大
                    Circle()
                        .fill(AppColor.primary.opacity(strength))
                        .frame(width: w * 1.15)
                        .blur(radius: 140)
                        .offset(x: -w * 0.34, y: -h * 0.26)

                    // 副斑：右下，同色相
                    Circle()
                        .fill(AppColor.primary.opacity(strength * 0.8))
                        .frame(width: w * 0.95)
                        .blur(radius: 150)
                        .offset(x: w * 0.30, y: h * 0.30)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

public extension View {
    /// 铺上可采样底。所有页面必须调用，否则玻璃会退化。
    func appBackdrop() -> some View {
        background(AppBackdrop())
    }
}
