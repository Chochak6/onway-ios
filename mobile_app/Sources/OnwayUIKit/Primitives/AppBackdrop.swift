// OnwayUIKit —— 基础原语：页面画布底
//
// v3（T515）：回归 Apple 原生纯色背景。删掉旧版的双层青色光斑
// （两个大半径模糊圆 + GeometryReader），body 只剩 `AppColor.canvas`
// 纯色铺满。此前「必须有可采样色差玻璃才显形」的旧说明已随光斑一并删除——
// v3 的卡片面是实心 surface，不再依赖背景采样，故纯色底即可。
//
// 为什么每个页面仍必须铺它：AppScreen 等容器把背景集中在此一处铺，
// 保证 canvas（含底部安全区）全站一致；漏铺的那一页会透出系统默认底。

import SwiftUI

public struct AppBackdrop: View {

    public init() {}

    public var body: some View {
        AppColor.canvas
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

public extension View {
    /// 铺页面画布底（纯色 canvas）。所有页面必须调用。
    func appBackdrop() -> some View {
        background(AppBackdrop())
    }
}
