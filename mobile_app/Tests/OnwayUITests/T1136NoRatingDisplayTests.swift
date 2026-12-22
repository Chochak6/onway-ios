import XCTest
import SwiftUI
import OnwayUIKit
@testable import OnwayUI

/// T1136：UI 不再显示评分（rating / ★）与准时率（on-time rate）。
///
/// 项目没有评分/准时率机制（用户 2026-12-23 明确要求全部删除），所以这条守的是
/// 「显示点不会回来」：页面文案清单、catalog key 与源码里都不许再出现。
final class T1136NoRatingDisplayTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: packageRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    /// 会被渲染的页面源码（注释先剥掉：注释里提到历史不算显示）。
    private func codeOnly(_ relativePath: String) throws -> String {
        try source(relativePath)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private let pages = [
        "Sources/OnwayUI/Profile/ProfileView.swift",
        "Sources/OnwayUI/Send/CandidateDetailView.swift",
        "Sources/OnwayUI/Carry/OrderProgressView.swift",
        "Sources/OnwayUIKit/Primitives/AppPartyPairRow.swift",
    ]

    func testPagesRenderNoRatingOrOnTimeRate() throws {
        let forbidden = [
            "star.fill", "★",
            "me.stat.rating", "matches.detail.verifiedRating",
            "matches.detail.onTimeRate", "onTimeRate", "verifiedRating",
        ]
        for page in pages {
            let code = try codeOnly(page)
            for token in forbidden {
                XCTAssertFalse(
                    code.contains(token),
                    "\(page) 仍在显示/引用「\(token)」—— 评分与准时率已按用户要求从 UI 删除"
                )
            }
        }
    }

    func testCopyTablesHaveNoRatingStrings() {
        XCTAssertFalse(MeCopy.allKeys.contains("me.stat.rating"))
        let all = CandidateDetailCopy.allStrings.joined(separator: "|").lowercased()
        for token in ["rating", "on time", "on-time", "准时率", "评分"] {
            XCTAssertFalse(all.contains(token), "候选人详情文案仍含「\(token)」：\(all)")
        }
    }

    /// `PartyBrief.ratingText` 只保留 API 兼容（测试样例在 allowed 之外），必须不渲染。
    func testPartyPairRowDoesNotRenderRating() throws {
        let code = try codeOnly("Sources/OnwayUIKit/Primitives/AppPartyPairRow.swift")
        XCTAssertFalse(code.contains("star.fill"), "AppPartyPairRow 不得再画星级")
        XCTAssertFalse(code.contains("party.ratingText"), "AppPartyPairRow 不得再渲染 ratingText")
    }

    func testCatalogHasNoOrphanRatingKeys() throws {
        for (piece, keys) in [
            ("localization/pieces/me.xcstrings", ["me.stat.rating"]),
            ("localization/pieces/send.xcstrings", ["matches.detail.verifiedRating", "matches.detail.onTimeRate"]),
        ] {
            let data = try Data(contentsOf: packageRoot.appendingPathComponent(piece))
            let strings = ((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: Any]) ?? [:]
            for key in keys {
                XCTAssertNil(strings[key], "\(piece) 仍有已删除的 key「\(key)」（G-27 不许 orphan）")
            }
        }
    }
}
