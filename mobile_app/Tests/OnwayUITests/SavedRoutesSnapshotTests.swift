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

    /// 有数据态样例：两条路线（与种子样例口径：KL 市中心出发）。
    ///
    /// 固定 `now`（T514）：seeded() 默认用运行时刻算两条路线的出发时间，
    /// 基线录于哪天、日期行就印哪天，跨天必红（12-14 录的基线 12-15 就红）。
    /// 传固定基准（2026-12-14 10:00）后出发时间恒为「基准 +1h / +24h」，
    /// 与运行日期无关。app 里的 seeded() 仍用真实时间，产品行为不变。
    private var sampleRoutes: [RouteSummary] {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 14
        components.hour = 10
        components.minute = 0
        guard let now = Calendar(identifier: .gregorian).date(from: components) else {
            XCTFail("样例基准时刻构造失败")
            return []
        }
        let semaphore = DispatchSemaphore(value: 0)
        var result: [RouteSummary] = []
        Task {
            result = (try? await RouteRepositoryMock.seeded(now: now).fetchMyRoutes()) ?? []
            semaphore.signal()
        }
        semaphore.wait()
        return result
    }

    // MARK: - 脚手架

    private func stage<V: View>(_ view: V) -> some View {
        // T867 玻璃重设计：页面底换成 AppGlassCanvas（与 ProfileView 玻璃外壳一致）。
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(AppSpacing.pageHorizontal)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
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
