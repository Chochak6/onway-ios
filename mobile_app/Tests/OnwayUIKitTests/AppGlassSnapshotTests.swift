import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// T857：玻璃重设计基座的新组件 default + dark 快照。
///
/// G-16：每个 public View 至少 2 张基线 ——
///   · `AppGlassCanvas`：画布浅/深各一张
///   · `AppGlassCard`：五档（glass / glassStrong / floating / soft / solid）各浅/深
///   · `AppGlyphView`：浅/深各一张（SF Symbol 回退现状）
/// 旧组件/旧页面基线不在此文件，0 改动。
final class AppGlassSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    // MARK: - AppGlassCanvas

    @MainActor
    func testAppGlassCanvasDefault() throws {
        try SnapshotHarness.assert(
            AppGlassCanvas(),
            name: "AppGlassCanvas_default",
            size: CGSize(width: width, height: 230)
        )
    }

    @MainActor
    func testAppGlassCanvasDark() throws {
        try SnapshotHarness.assert(
            AppGlassCanvas(),
            name: "AppGlassCanvas_default_dark",
            size: CGSize(width: width, height: 230),
            scheme: .dark
        )
    }

    // MARK: - AppGlassCard

    private func cardStage(_ level: AppGlassLevel) -> some View {
        ZStack {
            AppGlassCanvas()
            AppGlassCard(level) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Glass · \(level.rawValue)")
                        .appGlassType(.t17)
                        .foregroundStyle(AppGlassColor.ink)
                    Text("柔和玻璃卡片 · 28pt")
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @MainActor
    private func assertCard(
        _ level: AppGlassLevel,
        name: String,
        scheme: ColorScheme = .light
    ) throws {
        try SnapshotHarness.assert(
            cardStage(level),
            name: name,
            size: CGSize(width: width, height: 168),
            scheme: scheme
        )
    }

    @MainActor
    func testAppGlassCardGlass() throws {
        try assertCard(.glass, name: "AppGlassCard_glass")
        try assertCard(.glass, name: "AppGlassCard_glass_dark", scheme: .dark)
    }

    @MainActor
    func testAppGlassCardGlassStrong() throws {
        try assertCard(.glassStrong, name: "AppGlassCard_glassStrong")
        try assertCard(.glassStrong, name: "AppGlassCard_glassStrong_dark", scheme: .dark)
    }

    @MainActor
    func testAppGlassCardFloating() throws {
        try assertCard(.floating, name: "AppGlassCard_floating")
        try assertCard(.floating, name: "AppGlassCard_floating_dark", scheme: .dark)
    }

    @MainActor
    func testAppGlassCardSoft() throws {
        try assertCard(.soft, name: "AppGlassCard_soft")
        try assertCard(.soft, name: "AppGlassCard_soft_dark", scheme: .dark)
    }

    @MainActor
    func testAppGlassCardSolid() throws {
        try assertCard(.solid, name: "AppGlassCard_solid")
        try assertCard(.solid, name: "AppGlassCard_solid_dark", scheme: .dark)
    }

    // MARK: - AppGlyphView（当前 SF Symbols 回退现状）

    private func glyphStage() -> some View {
        ZStack {
            AppGlassCanvas()
            AppGlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        ForEach(
                            [AppGlyph.home, .send, .orders, .me, .clock, .truck, .walk, .bike],
                            id: \.self
                        ) { glyph in
                            AppGlyphView(glyph, size: 22)
                        }
                    }
                    .foregroundStyle(AppGlassColor.teal)
                    HStack(spacing: 14) {
                        ForEach(
                            [AppGlyph.map, .swap, .search, .plus, .warning, .info, .phone, .user],
                            id: \.self
                        ) { glyph in
                            AppGlyphView(glyph, size: 18)
                        }
                    }
                    .foregroundStyle(AppGlassColor.ink)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @MainActor
    func testAppGlyphViewDefault() throws {
        try SnapshotHarness.assert(
            glyphStage(),
            name: "AppGlyphView_default",
            size: CGSize(width: width, height: 200)
        )
    }

    @MainActor
    func testAppGlyphViewDark() throws {
        try SnapshotHarness.assert(
            glyphStage(),
            name: "AppGlyphView_default_dark",
            size: CGSize(width: width, height: 200),
            scheme: .dark
        )
    }
}
