// OnwayUITests —— 承运首页（Carry Tab）的像素基线
//
// 看守的是「这一页渲染出来长什么样」：六层结构是否齐全、层级与间距是否与
// 设计图一致、深色下是否仍然可读。设计图基准：
//   docs/design/glass-shots-v2/14-carry-home.png
//   源码 DesignPreview/DesignPreview/Screens/CarryHomeScreen.swift
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么拍 `CarryHomeContent` 而不是 `CarryHomeView`
// ─────────────────────────────────────────────────────────────────────────
// `CarryHomeView` 的 body 是 `AppScreen`，而 AppScreen 的 body 是 `ScrollView`；
// `ImageRenderer` 不布局 scroll content —— 整页拍出来只剩背景，一张纯色图。
// 所以基线只能挂在不含滚动/导航容器的内容层上。
//
// 这也是基线名必须是 `CarryHomeContent_*` 的原因：门禁 G-16 按
// 「公开 View 的视图名前缀」匹配基线（`grep -cE "^${v}[_\.]"`），
// 外壳 `CarryHomeView` 会因 body 里出现 AppScreen 被结构性豁免，
// 而 `CarryHomeContent` 必须自己有 2 张。若把基线命名成 `CarryHome_*`，
// G-16 会报 "CarryHomeContent(0张)" —— 这个坑已经踩过一次。
//
// ─────────────────────────────────────────────────────────────────────────
// 画布尺寸的取舍
// ─────────────────────────────────────────────────────────────────────────
// 宽取 358（iPhone 内容区 390 − 两侧 16pt 页边距，与 SnapshotCoverageTests 一致）。
// 高给 1000（T456）：四段骨架 = 主动作卡 + In progress 路线行 + 顺路逐单行(x3) + 收益尾行，
// 720 会裁掉收益尾行（实测被裁），尾行必须有像素看守。
// **宁可给高不要给矮** —— 高度不足会把内容裁掉，然后被误读成布局回归。
//
// 首录：UPDATE_SNAPSHOTS=1 swift test --filter CarryHomeSnapshotTests
// 录完必须打开 PNG 对照设计图确认形态，不能只看测试绿。

import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

final class CarryHomeSnapshotTests: XCTestCase {

    // MARK: - 脚手架

    private let snapshotWidth: CGFloat = 358
    private let snapshotHeight: CGFloat = 1000

    /// 给被测视图套上页面底色与横向页边距。
    ///
    /// 为什么必须套 `AppColor.background`：不套的话画布是透明的，
    /// 深色基线在透明底上肉眼分不出深色到底生效没有。
    ///
    /// 为什么不用 `AppBackdrop`：它是 iOS 26 的玻璃折射材质，
    /// 在 macOS 快照宿主上会退化成 material，与真机不一致。
    /// 内容层基线只看布局与配色，铺纯底色即可（与 `HomeContent` 的做法一致）。
    private func stage<V: View>(
        _ view: V,
        scheme: ColorScheme = .light
    ) -> some View {
        view
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
            .environment(\.colorScheme, scheme)
    }

    // MARK: - 基线

    /// 默认态：六层必须齐全。
    ///
    /// 这条图要证明的四段骨架齐全（T456，与寄件首页同骨架）：
    ///   1. 主动作卡 `Publish a route` 常驻在最上
    ///   2. `In progress` 区：路线行进行（起终点 / 时间·车型 / 容量+品类 / 行内 Edit）
    ///   3. 顺路任务区：逐单行（状态胶囊 + 单号 + 起终点 + Mark as delivered）
    ///   4. 收益尾行：`This month` + 金额 + 本月汇总（一行，无单独大卡）
    @MainActor
    func testDefault() throws {
        try SnapshotHarness.assert(
            stage(CarryHomeContent()),
            name: "CarryHomeContent_default",
            size: CGSize(width: snapshotWidth, height: snapshotHeight)
        )
    }

    /// 深色态。
    ///
    /// 单独一张而不是只拍默认态：本页有两处依赖动态色关系 ——
    /// 顺路卡的 `primaryContainer` 淡染底、tinted 按钮的淡底深字。
    /// 两者在深色下都会反转，不拍就没人看守（历史上主按钮深色变纯白块
    /// 就是靠基线抓出来的）。
    @MainActor
    func testDefaultDark() throws {
        try SnapshotHarness.assert(
            stage(CarryHomeContent(), scheme: .dark),
            name: "CarryHomeContent_default_dark",
            size: CGSize(width: snapshotWidth, height: snapshotHeight)
        )
    }
}
