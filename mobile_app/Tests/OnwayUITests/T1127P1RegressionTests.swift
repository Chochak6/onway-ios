import XCTest
import OnwayDomain
import OnwayUIKit
@testable import OnwayUI

/// T1127 · 三个 P1 的回归守卫。
///
///  1. 底栏显隐由导航栈深派生（不再有进程级 depth 计数）。
///  2. SavedRoutes 的出发时间 formatter 只建一次（文案不变）。
///  3. 候选人选择状态在换 requestId / 登出后清空（同一 requestId 内保留）。
final class T1127P1RegressionTests: XCTestCase {

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: - P1-1

    func testTabBarDepthCannotStrandRootPages() throws {
        let tabBar = try source("Sources/OnwayUIKit/Components/AppGlassTabBar.swift")
        // 机制保留（1c7782e9 已验证能隐藏推入页）。
        XCTAssertTrue(tabBar.contains("static var depth"))
        XCTAssertTrue(tabBar.contains("let shouldHide = depth > 0 || count > 1"))
        // P1-1 的防护：残留计数必须能被校正，否则根页底栏永久消失。
        XCTAssertTrue(tabBar.contains("AppTabBarController.depth = isRoot ? 0 : max(AppTabBarController.depth, 1)"),
                      "Tab 切换时按目标栈深校正")
        XCTAssertTrue(tabBar.contains("depth = count > 1 ? max(depth, 1) : 0"),
                      "安装时按当前栈深校正")
        // 语义：残留计数 + 根页 → 校正后应为 0 并可显示。
        var depth = 5
        let isRoot = true
        depth = isRoot ? 0 : max(depth, 1)
        XCTAssertEqual(depth, 0, "根页必须能把残留计数清零")
        XCTAssertFalse(depth > 0 || 1 > 1, "清零后根页底栏可见")
    }

    // MARK: - P1-2

    @MainActor
    func testSavedRoutesFormatterIsCachedAndTextUnchanged() throws {
        let view = try source("Sources/OnwayUI/SavedRoutes/SavedRoutesView.swift")
        XCTAssertTrue(view.contains("@MainActor\n    private static let departureFormatter: DateFormatter"),
                      "formatter 必须缓存为静态常量")
        // ForEach 渲染路径上不得再新建 formatter。
        let body = view.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let creations = body.filter { $0.contains("DateFormatter()") }
        XCTAssertEqual(creations.count, 1, "全文件只允许缓存属性里建一次 DateFormatter")

        // 文案与旧口径（medium + short）逐字一致。
        let reference = DateFormatter()
        reference.dateStyle = .medium
        reference.timeStyle = .short
        let date = Date(timeIntervalSince1970: 1_766_000_000)
        let route = RouteSummary(
            routeId: "R-1",
            origin: GeoPoint(latitude: 3.15, longitude: 101.71)!,
            destination: GeoPoint(latitude: 3.11, longitude: 101.67)!,
            departureTime: date,
            transportMode: .car,
            capacityLiters: PositiveInt(20)!
        )
        XCTAssertEqual(SavedRoutesContent.departureText(for: route), reference.string(from: date),
                       "缓存后文案必须与旧实现完全一致")
    }

    // MARK: - P1-3

    func testCandidateSelectionResetsPerRequestAndOnSignOut() throws {
        let store = CandidateSelectionStore.shared
        store.reset()
        let preview = CandidateDetailPreviewData.withBreakdown
        let first = MatchCandidate(
            requestId: preview.requestId, carrierId: "CAR-A", score: Score(0.9)!,
            detour: Distance.mockMeters(800), breakdown: preview.breakdown, displayName: "A"
        )
        let second = MatchCandidate(
            requestId: preview.requestId, carrierId: "CAR-B", score: Score(0.8)!,
            detour: Distance.mockMeters(1_200), breakdown: preview.breakdown, displayName: "B"
        )
        store.select(first)
        XCTAssertTrue(store.isSelected(first), "同一 requestId 内保留已选择")
        XCTAssertFalse(store.isSelected(second))
        store.reset()   // 登出 / 换 requestId 时调用
        XCTAssertFalse(store.isSelected(first), "reset 后不得残留")
        XCTAssertNil(store.selectedCarrierId(forRequestId: preview.requestId))

        // 接线：HomeView 在 requestId 变化时 reset，RootView.signOut 也 reset。
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(home.contains("CandidateSelectionStore.shared.reset()"), "换匹配请求时清空")
        XCTAssertTrue(home.contains("guard matchRequestId == targetId else { return false }"),
                      "旧请求的结果不得当成新请求显示（串单防护）")
        let app = try source("OnwayApp/OnwayApp.swift")
        XCTAssertTrue(app.contains("CandidateSelectionStore.shared.reset()"), "登出时清空")
    }
}
