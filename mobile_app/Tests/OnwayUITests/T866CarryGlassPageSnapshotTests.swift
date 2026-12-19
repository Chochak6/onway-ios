import XCTest
import SwiftUI
import OnwayDomain
import OnwaySnapshotSupport
import OnwayUIKit
@testable import OnwayUI

/// T866 · 承运其它三页（设计 27/28/29/30）的玻璃页面基线。
///
/// 公开页面 View 的真实 body 是 `AppGlassCanvas + ScrollView { … }`；`ImageRenderer`
/// 不布局 ScrollView 内容，所以这里渲染同一外壳的内部 `…GlassScreen(scrolling: false)`：
/// 页头、画布、间距与真实页面逐字共用，唯一差别是省掉 ScrollView 容器本身。
/// 真机/模拟器截图另行证明带滚动的实际页面（docs/evidence/T866/）。
///
/// G-16 按公开 View 名核对：本文件给 `CarryAvailableView_*` / `TaskDetailView_*` /
/// `OrderProgressView_*` 各补 default + dark（CarryAvailable 另补空态，对应设计 30）。
final class T866CarryGlassPageSnapshotTests: XCTestCase {

    private let screenWidth: CGFloat = 393

    private func colorSchemeEnvironment<V: View>(_ view: V, scheme: ColorScheme) -> some View {
        view.environment(\.colorScheme, scheme)
    }

    private var route: CarryCurrentRoute {
        CarryCurrentRoute(
            summary: "Pavilion KL → Mid Valley",
            detail: "Departing 14:30 · Perodua Bezza"
        )
    }

    private var jobs: [CarryAvailableJob] {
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

    private func availableScreen(state: CarryAvailableState) -> some View {
        CarryAvailableGlassScreen(
            state: state,
            onRetry: {},
            onChangeRoute: {},
            onSelectJob: { _ in },
            scrolling: false
        )
        .frame(width: screenWidth, height: 680, alignment: .topLeading)
    }

    @MainActor
    func testCarryAvailableViewGlassDefault() throws {
        let view = availableScreen(state: .loaded(route: route, jobs: jobs))
        try SnapshotHarness.assert(view, name: "CarryAvailableView_glassDefault", size: CGSize(width: screenWidth, height: 680))
    }

    @MainActor
    func testCarryAvailableViewGlassDefaultDark() throws {
        let view = colorSchemeEnvironment(availableScreen(state: .loaded(route: route, jobs: jobs)), scheme: .dark)
        try SnapshotHarness.assert(view, name: "CarryAvailableView_glassDefault_dark", size: CGSize(width: screenWidth, height: 680), scheme: .dark)
    }

    /// 设计 30-carry-empty：空态只留居中引导 + 更换路线。
    @MainActor
    func testCarryAvailableViewGlassEmpty() throws {
        let view = availableScreen(state: .loaded(route: route, jobs: []))
        try SnapshotHarness.assert(view, name: "CarryAvailableView_glassEmpty", size: CGSize(width: screenWidth, height: 680))
    }

    @MainActor
    func testCarryAvailableViewGlassEmptyDark() throws {
        let view = colorSchemeEnvironment(availableScreen(state: .loaded(route: route, jobs: [])), scheme: .dark)
        try SnapshotHarness.assert(view, name: "CarryAvailableView_glassEmpty_dark", size: CGSize(width: screenWidth, height: 680), scheme: .dark)
    }

    // MARK: - TaskDetailView（设计 28）

    private func taskDetailScreen() -> some View {
        TaskDetailGlassScreen(
            task: TaskDetailSampleData.task(for: "GP-2614"),
            state: .idle,
            isActionAvailable: true,
            onAccept: {},
            onRetry: {},
            onBackToJobs: {},
            scrolling: false
        )
        .frame(width: screenWidth, height: 820, alignment: .topLeading)
    }

    @MainActor
    func testTaskDetailViewGlassDefault() throws {
        try SnapshotHarness.assert(
            taskDetailScreen(),
            name: "TaskDetailView_glassDefault",
            size: CGSize(width: screenWidth, height: 820)
        )
    }

    @MainActor
    func testTaskDetailViewGlassDefaultDark() throws {
        try SnapshotHarness.assert(
            colorSchemeEnvironment(taskDetailScreen(), scheme: .dark),
            name: "TaskDetailView_glassDefault_dark",
            size: CGSize(width: screenWidth, height: 820),
            scheme: .dark
        )
    }

    // MARK: - OrderProgressView（设计 29）

    private func orderProgressScreen() -> some View {
        OrderProgressGlassScreen(
            job: OrderProgressSampleData.job(for: "GP-2614"),
            isActionAvailable: true,
            onAdvance: { _ in },
            onInvalidAdvance: {},
            onCall: { _ in },
            errorMessage: nil,
            scrolling: false
        )
        .frame(width: screenWidth, height: 880, alignment: .topLeading)
    }

    @MainActor
    func testOrderProgressViewGlassInTransit() throws {
        try SnapshotHarness.assert(
            orderProgressScreen(),
            name: "OrderProgressView_glassInTransit",
            size: CGSize(width: screenWidth, height: 880)
        )
    }

    @MainActor
    func testOrderProgressViewGlassInTransitDark() throws {
        try SnapshotHarness.assert(
            colorSchemeEnvironment(orderProgressScreen(), scheme: .dark),
            name: "OrderProgressView_glassInTransit_dark",
            size: CGSize(width: screenWidth, height: 880),
            scheme: .dark
        )
    }
}
