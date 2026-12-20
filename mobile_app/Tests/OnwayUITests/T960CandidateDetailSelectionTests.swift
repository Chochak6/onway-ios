import XCTest
import SwiftUI
import OnwayDomain
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// T960：候选人详情「选择这位承运人」本地状态、反馈与列表回写。
final class T960CandidateDetailSelectionTests: XCTestCase {

    override func tearDown() {
        CandidateSelectionStore.shared.reset()
        super.tearDown()
    }

    @MainActor
    func testSelectStoresPerRequestSelection() {
        let store = CandidateSelectionStore.shared
        store.reset()
        let a = CandidateDetailPreviewData.withBreakdown
        let b = CandidateDetailPreviewData.alternate
        XCTAssertFalse(store.isSelected(a))
        store.select(a)
        XCTAssertTrue(store.isSelected(a))
        XCTAssertEqual(store.selectedCarrierId(forRequestId: a.requestId), a.carrierId)
        // 换一个 requestId 的候选不受影响
        XCTAssertFalse(store.isSelected(b))
    }

    @MainActor
    func testSelectingAnotherCandidateReplacesPreviousForSameRequest() {
        let store = CandidateSelectionStore.shared
        store.reset()
        let first = CandidateDetailPreviewData.withBreakdown
        let second = makeSameRequestOtherCarrier()
        store.select(first)
        XCTAssertTrue(store.isSelected(first))
        store.select(second)
        XCTAssertFalse(store.isSelected(first))
        XCTAssertTrue(store.isSelected(second))
        XCTAssertEqual(store.selectedCarrierId(forRequestId: first.requestId), second.carrierId)
    }

    @MainActor
    func testSelectedCTAChangesPagePixelsAndMatchesContentShowsBadge() throws {
        let store = CandidateSelectionStore.shared
        store.reset()
        let candidate = CandidateDetailPreviewData.withBreakdown
        let size = CGSize(width: 393, height: 852)

        let pool = MatchResult.candidates([candidate])
        let matchesBefore = try XCTUnwrap(SnapshotHarness.render(stage(MatchesContent(result: pool)), size: size))
        let before = try XCTUnwrap(SnapshotHarness.render(stage(CandidateDetailContent(candidate: candidate)), size: size))
        store.select(candidate)
        let after = try XCTUnwrap(SnapshotHarness.render(stage(CandidateDetailContent(candidate: candidate, isSelected: true)), size: size))
        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(before, after),
            0.001,
            "选择后按钮/确认提示必须可见变化"
        )

        // 返回匹配列表：同一 store 下 MatchesContent 的该候选出现「已选择」徽章。
        let matchesWith = try XCTUnwrap(SnapshotHarness.render(stage(MatchesContent(result: pool)), size: size))
        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(matchesBefore, matchesWith),
            0.0001,
            "返回匹配列表后该候选应显示「已选择 · 等待确认」"
        )
    }

    private func stage<V: View>(_ view: V) -> some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func makeSameRequestOtherCarrier() -> MatchCandidate {
        let source = CandidateDetailPreviewData.withBreakdown
        let score = Score(0.8)!
        let detour = Distance.mockMeters(1_000)
        return MatchCandidate(
            requestId: source.requestId,
            carrierId: "CAR-OTHER",
            score: score,
            detour: detour,
            breakdown: source.breakdown,
            displayName: "Daniel Tan",
            vehicleModel: "Van 2.8t",
            plateNumber: "BMA 2210",
            matchPercent: 80,
            price: Money(cents: 17_500),
            etaMinutes: 26
        )
    }
}
