import XCTest
import SwiftUI
import OnwaySnapshotSupport
import OnwayUIKit
@testable import OnwayUI

/// C4 可接任务列表的快照基线。
///
/// 拍 `CarryAvailableContent` 而不是 `CarryAvailableView`：
/// 外壳套了 `AppScreen`，它的 body 是 `ScrollView`，而 `ImageRenderer`
/// 不布局 scroll content —— 拍外壳会得到一张空图。
///
/// 四态里只拍「正常」与「空」两态。加载态是骨架条、失败态复用
/// `EmptyStateView`，两者都由 `EmptyStateView` 自己的基线覆盖。
final class CarryAvailableSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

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

    private var sampleJobs: [CarryAvailableJob] {
        [
            CarryAvailableJob(
                id: "J-1",
                cargo: "Small parcel · Express",
                spec: "2 kg · 30×20×10 cm",
                payout: "RM 18.00",
                detour: "0.8 km",
                pickup: "Pavilion KL",
                dropoff: "Mid Valley",
                timing: "Pickup in 35 min"
            ),
            CarryAvailableJob(
                id: "J-2",
                cargo: "Documents · Same day",
                spec: "0.5 kg · 30×22×3 cm",
                payout: "RM 12.00",
                detour: "1.2 km",
                pickup: "KL Sentral",
                dropoff: "Bangsar South",
                timing: "Tomorrow morning"
            ),
        ]
    }

    private var route: CarryCurrentRoute {
        CarryCurrentRoute(
            summary: "Pavilion KL → Mid Valley",
            detail: "Departing 14:30 · Perodua Bezza"
        )
    }

    /// 正常态：路线卡 + 两张任务卡。
    ///
    /// 这张图要证明的三件事，肉眼可逐一核对：
    ///   1. 路线卡是淡底整块，右侧「Change」是文字按钮不是填色按钮
    ///   2. 每张任务卡都有「Only X km off your route」—— 设计稿的硬要求
    ///   3. 报价在右上、时间在它下面，不被挤到第二行
    @MainActor
    func testCarryAvailableContent_default() throws {
        let view = stage(
            CarryAvailableContent(
                state: .loaded(route: route, jobs: sampleJobs)
            )
            .frame(width: width)
        )

        try SnapshotHarness.assert(
            view,
            name: "CarryAvailableContent_default",
            size: CGSize(width: width + 32, height: 460)
        )
    }

    @MainActor
    func testCarryAvailableContent_default_dark() throws {
        let view = stage(
            CarryAvailableContent(
                state: .loaded(route: route, jobs: sampleJobs)
            )
            .frame(width: width),
            scheme: .dark
        )

        try SnapshotHarness.assert(
            view,
            name: "CarryAvailableContent_default_dark",
            size: CGSize(width: width + 32, height: 460),
            scheme: .dark
        )
    }

    /// 空态：真的没有顺路的活。
    ///
    /// 这条基线存在的理由是**空态不能长得像失败态**。
    /// 用户看到「没有顺路的活」会关掉页面；看到「加载失败 + 重试」会点重试。
    /// 两者混在一起是最常见的错误。
    @MainActor
    func testCarryAvailableContent_empty() throws {
        let view = stage(
            CarryAvailableContent(
                state: .loaded(route: route, jobs: [])
            )
            .frame(width: width)
        )

        try SnapshotHarness.assert(
            view,
            name: "CarryAvailableContent_empty",
            size: CGSize(width: width + 32, height: 380)
        )
    }
}
