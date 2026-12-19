import XCTest
import SwiftUI
import OnwayDomain
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// T862（玻璃重设计 ⑥ 匹配）：`CandidateCard` 玻璃档（`glass: true`）的快照。
///
/// 旧档（`glass: false`，默认）基线在 `ComplexBusinessCardTests` 里，本卡一张未动；
/// 这里是 additive 新档自己的 default / dark / 各状态基线，舞台统一铺 `AppGlassCanvas`
/// （与 MatchesView 的玻璃页面底一致）。
final class T862GlassMatchesSnapshotTests: XCTestCase {

    private let width: CGFloat = 393

    private func money(_ cents: Int) -> Money {
        guard let value = Money(cents: cents) else {
            preconditionFailure("test data must be constructible")
        }
        return value
    }

    private func candidate(
        matchPercent: Int = 96,
        isRequesting: Bool = false,
        disabledReason: String? = nil,
        requestErrorMessage: String? = nil
    ) -> CandidateSummary {
        CandidateSummary(
            userId: "u-glass",
            displayName: "Arif Rahman",
            initials: "AR",
            vehicleModel: "Cold Van",
            plateNumber: "WQK 8184",
            matchPercent: matchPercent,
            priceRM: money(18_900),
            etaMinutes: 18,
            isRequesting: isRequesting,
            disabledReason: disabledReason,
            requestErrorMessage: requestErrorMessage
        )
    }

    /// 玻璃舞台：AppGlassCanvas 画布 + 水平页边距 20 + 顶部 16（与 T869 玻璃舞台同口径）。
    private func stage<V: View>(_ view: V, scheme: ColorScheme = .light) -> some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .environment(\.colorScheme, scheme)
    }

    @MainActor
    func testGlassCandidateDefault() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(candidate: candidate(), glass: true) {}),
            name: "T862_CandidateCard_glass_default",
            size: CGSize(width: width, height: 190)
        )
    }

    @MainActor
    func testGlassCandidateDark() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(candidate: candidate(), glass: true) {}, scheme: .dark),
            name: "T862_CandidateCard_glass_default_dark",
            size: CGSize(width: width, height: 190),
            scheme: .dark
        )
    }

    @MainActor
    func testGlassCandidateLowMatch() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(candidate: candidate(matchPercent: 78), glass: true) {}),
            name: "T862_CandidateCard_glass_lowMatch",
            size: CGSize(width: width, height: 190)
        )
    }

    @MainActor
    func testGlassCandidateLoading() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(candidate: candidate(isRequesting: true), glass: true) {}),
            name: "T862_CandidateCard_glass_loading",
            size: CGSize(width: width, height: 190)
        )
    }

    @MainActor
    func testGlassCandidateDisabled() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(
                candidate: candidate(disabledReason: "Time window does not match"),
                glass: true
            ) {}),
            name: "T862_CandidateCard_glass_disabled",
            size: CGSize(width: width, height: 260)
        )
    }

    @MainActor
    func testGlassCandidateError() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(
                candidate: candidate(requestErrorMessage: "Could not send request. Check your connection."),
                glass: true,
                onRequest: {},
                onRetry: {}
            )),
            name: "T862_CandidateCard_glass_error",
            size: CGSize(width: width, height: 280)
        )
    }

    @MainActor
    func testGlassCandidateAX3() throws {
        try SnapshotHarness.assert(
            ZStack(alignment: .top) {
                AppGlassCanvas()
                CandidateCard(candidate: candidate(), glass: true) {}
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.lg)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .environment(\.dynamicTypeSize, .accessibility3),
            name: "T862_CandidateCard_glass_default_ax3",
            size: CGSize(width: width, height: 420),
            dynamicTypeSize: .accessibility3
        )
    }
}
