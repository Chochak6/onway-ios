// OnwayUIKit —— 基础原语：页面画布底
//
// v3（T515）：回归 Apple 原生纯色背景。删掉旧版的双层青色光斑
// （两个大半径模糊圆 + GeometryReader），body 只剩 `AppColor.canvas`
// 纯色铺满。此前「必须有可采样色差玻璃才显形」的旧说明已随光斑一并删除——
// v3 的卡片面是实心 surface，不再依赖背景采样，故纯色底即可。
//
// 为什么每个页面仍必须铺它：AppScreen 等容器把背景集中在此一处铺，
// 保证 canvas（含底部安全区）全站一致；漏铺的那一页会透出系统默认底。
//
// T869（玻璃重设计 ②b）：加 **additive** 的玻璃入口 `AppBackdrop(glass: true)`
// （以及 `.appBackdrop(glass: true)`）。默认 `glass: false` → 旧 `AppColor.canvas` 纯色底，
// **一字未改**（旧页面 / 旧基线零漂移）；玻璃档渲染 T857 的 `AppGlassCanvas`（薄荷/淡蓝柔光底）。

import SwiftUI

public struct AppBackdrop: View {

    private let glass: Bool

    /// - Parameter glass: T869。默认 `false` = 旧 canvas 纯色底；`true` = `AppGlassCanvas` 玻璃画布。
    public init(glass: Bool = false) {
        self.glass = glass
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            // AppGlassCanvas 自己声明 ignoresSafeArea + accessibilityHidden，直接铺满全屏。
            AppGlassCanvas()
        } else {
            AppColor.canvas
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
    }
}

public extension View {
    /// 铺页面画布底（纯色 canvas）。所有页面必须调用。
    /// - Parameter glass: T869：`true` 时铺 `AppGlassCanvas`（默认 `false` 维持旧纯色底）。
    func appBackdrop(glass: Bool = false) -> some View {
        background(AppBackdrop(glass: glass))
    }
}
