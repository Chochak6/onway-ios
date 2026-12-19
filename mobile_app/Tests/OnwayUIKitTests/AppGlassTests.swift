import XCTest
import SwiftUI
import AppKit
@testable import OnwayUIKit

/// T857：玻璃重设计 token 的数值契约（README §2.3 / §2.4）。
final class AppGlassTokenTests: XCTestCase {

    func testRadiiMatchDesignSpec() {
        XCTAssertEqual(AppGlassRadius.card, 28)
        XCTAssertEqual(AppGlassRadius.sheet, 36)
        XCTAssertEqual(AppGlassRadius.field, 16)
        XCTAssertEqual(AppGlassRadius.iconButton, 14)
        XCTAssertEqual(AppGlassRadius.iconTile, 12)
    }

    func testFiveGlassLevelsExistInOrder() {
        XCTAssertEqual(AppGlassLevel.allCases, [.glass, .glassStrong, .floating, .soft, .solid])
    }

    func testTypographyMetricsMatchDesignSpec() {
        // size / lineHeight / tracking 逐档核对（README §2.4）
        let expected: [(AppGlassType, CGFloat, CGFloat, CGFloat)] = [
            (.t40, 40, 46, -0.8),
            (.t34, 34, 41, -0.4),
            (.t22, 22, 28, -0.2),
            (.t17, 17, 22, 0),
            (.t15, 15, 21, 0),
            (.t13, 13, 18, 0),
            (.t11, 11, 14, 0)
        ]
        for (type, size, lineHeight, tracking) in expected {
            XCTAssertEqual(type.size, size, "\(type) size")
            XCTAssertEqual(type.lineHeight, lineHeight, "\(type) lineHeight")
            XCTAssertEqual(type.tracking, tracking, accuracy: 0.0001, "\(type) tracking")
            XCTAssertGreaterThanOrEqual(type.lineSpacing, 0, "\(type) lineSpacing 不得为负")
        }
    }

    func testTypographyWeightsMatchDesignSpec() {
        XCTAssertEqual(AppGlassType.t40.weight, .bold)
        XCTAssertEqual(AppGlassType.t34.weight, .bold)
        XCTAssertEqual(AppGlassType.t22.weight, .bold)
        XCTAssertEqual(AppGlassType.t17.weight, .semibold)
        XCTAssertEqual(AppGlassType.t15.weight, .regular)
        XCTAssertEqual(AppGlassType.t13.weight, .regular)
        XCTAssertEqual(AppGlassType.t11.weight, .regular)
    }

    func testLevelRadiusAndShadowPolicy() {
        XCTAssertEqual(AppGlassLevel.glass.suggestedRadius, AppGlassRadius.card)
        XCTAssertEqual(AppGlassLevel.glassStrong.suggestedRadius, AppGlassRadius.card)
        XCTAssertEqual(AppGlassLevel.floating.suggestedRadius, AppGlassRadius.sheet)
        XCTAssertEqual(AppGlassLevel.soft.suggestedRadius, AppGlassRadius.field)
        XCTAssertEqual(AppGlassLevel.solid.suggestedRadius, AppGlassRadius.iconTile)
        // L4/L5 无重阴影；L1/L2/L3 有投影
        XCTAssertEqual(AppGlassLevel.soft.shadowRadius, 0)
        XCTAssertEqual(AppGlassLevel.solid.shadowRadius, 0)
        XCTAssertGreaterThan(AppGlassLevel.glass.shadowRadius, 0)
        XCTAssertGreaterThan(AppGlassLevel.floating.shadowRadius, 0)
    }
}

/// T857：AppGlyph 的符号契约（换图前的 SF Symbol 回退表）。
final class AppGlyphTests: XCTestCase {

    func testEveryGlyphHasNonEmptySymbolName() {
        var empty: [String] = []
        for glyph in AppGlyph.allCases {
            if glyph.symbolName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                empty.append(glyph.rawValue)
            }
        }
        XCTAssertTrue(empty.isEmpty, "以下 AppGlyph 的 symbolName 为空：\(empty)")
        XCTAssertGreaterThanOrEqual(AppGlyph.allCases.count, 60, "语义图标目录不应被意外删空")
    }

    func testEveryGlyphSymbolExistsInSystemLibrary() {
        var missing: [String] = []
        for glyph in AppGlyph.allCases {
            if NSImage(systemSymbolName: glyph.symbolName, accessibilityDescription: nil) == nil {
                missing.append("\(glyph.rawValue) → \(glyph.symbolName)")
            }
        }
        XCTAssertTrue(missing.isEmpty, "以下 AppGlyph 的 SF Symbol 在系统中不存在：\(missing)")
    }

    func testCatalogCoversCardSemanticKeys() {
        let required: Set<AppGlyph> = [
            .back, .home, .orders, .me, .map, .swap, .chevronRight, .chevronDown,
            .clock, .truck, .box, .walk, .bike, .motorcycle, .car,
            .pickup, .dropoff, .plus, .minus, .search, .close, .check,
            .warning, .info, .phone, .lock, .user, .star, .pin, .calendar
        ]
        XCTAssertTrue(required.isSubset(of: Set(AppGlyph.allCases)),
                      "缺少卡片点名的语义 key：\(required.subtracting(Set(AppGlyph.allCases)))")
    }

    func testAssetLookupPrefersGlyphPrefixThenBareKey() {
        XCTAssertEqual(AppGlyph.home.assetNames, ["glyph-home", "home"])
        XCTAssertEqual(AppGlyph.chevronRight.assetNames, ["glyph-chevronRight", "chevronRight"])
        XCTAssertEqual(AppGlyph.truck.assetNames.first, "glyph-truck")
        XCTAssertEqual(AppGlyph.walk.assetNames.last, "walk")
    }

    func testEveryGlyphHasUniqueFirstAssetCandidate() {
        let firstNames = AppGlyph.allCases.map { $0.assetNames[0] }
        XCTAssertEqual(Set(firstNames).count, AppGlyph.allCases.count,
                       "glyph- 资源名必须一一对应，不能两个语义抢同一张图")
    }
}
