import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwayDomain
import OnwayData
import OnwaySnapshotSupport

/// 已保存路线页的像素基线与文案清单（T479）。
///
/// 拍 `SavedRoutesContent`（纯内容层）而不是 `SavedRoutesView`：
/// 外壳里是 `AppScreen`（ScrollView 家族），`ImageRenderer` 没有滚动宿主，
/// 整页渲染出来只剩背景 —— 与 ProfileSnapshotTests 同一约定。
///
/// 两态基线守的不是样例文案本身，是：
/// - 有数据态：一张卡装多行、行间发丝线、图标底托的节奏
/// - 空态：插图 + 标题 + 说明的居中排布
/// - 深色 token（`AppColor.background` / `surface`）
///
/// 尺寸：宽 358 = iPhone 390 减两侧 16pt 页边距，与既有基线一致。
final class SavedRoutesSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    /// 有数据态样例：两条路线（与 seeded() 样例同源口径：KL 市中心出发）。
    private var sampleRoutes: [RouteSummary] {
        // 同步取样例：走 seeded() 具体 Mock（协议补 fetchMyRoutes 前的唯一取数口）。
        let semaphore = DispatchSemaphore(value: 0)
        var result: [RouteSummary] = []
        Task {
            result = (try? await RouteRepositoryMock.seeded().fetchMyRoutes()) ?? []
            semaphore.signal()
        }
        semaphore.wait()
        return result
    }

    // MARK: - 脚手架

    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // MARK: - 有数据态

    @MainActor
    func testSavedRoutesContentDefault() throws {
        try SnapshotHarness.assert(
            stage(SavedRoutesContent(routes: sampleRoutes)),
            name: "SavedRoutesContent_default",
            size: CGSize(width: width, height: 420)
        )
    }

    @MainActor
    func testSavedRoutesContentDark() throws {
        try SnapshotHarness.assert(
            stage(SavedRoutesContent(routes: sampleRoutes)),
            name: "SavedRoutesContent_default_dark",
            size: CGSize(width: width, height: 420),
            scheme: .dark
        )
    }

    // MARK: - 空态

    @MainActor
    func testSavedRoutesContentEmpty() throws {
        try SnapshotHarness.assert(
            stage(SavedRoutesContent(routes: [])),
            name: "SavedRoutesContent_empty",
            size: CGSize(width: width, height: 420)
        )
    }

    @MainActor
    func testSavedRoutesContentEmptyDark() throws {
        try SnapshotHarness.assert(
            stage(SavedRoutesContent(routes: [])),
            name: "SavedRoutesContent_empty_dark",
            size: CGSize(width: width, height: 420),
            scheme: .dark
        )
    }

    // MARK: - 文案清单

    /// 三条 `savedRoutes.*` 必须真的能取到译文（不是 key 原文）。
    func testSavedRoutesCopyKeysResolveToTranslations() {
        for key in ["savedRoutes.title", "savedRoutes.empty.title", "savedRoutes.empty.body"] {
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty, "savedRoutes 文案取到了空串：\(key)")
            XCTAssertNotEqual(text, key, "savedRoutes.* 文案没有译文，界面会显示生 key：\(key)")
        }
    }
}
