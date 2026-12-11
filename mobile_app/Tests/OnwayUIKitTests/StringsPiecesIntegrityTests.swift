import XCTest
import Foundation
@testable import OnwayUIKit

/// 分片 → 合并的完整性。
///
/// ## 这道测试防的是什么事
///
/// 文案分片（`localization/pieces/*.xcstrings`）解决的是「两张卡改同一个文件」，
/// 但它引入了一个新的失效可能：**某个 key 只在分片里、没被合并进 catalog**。
///
/// 那种情况下界面会显示 key 原文，而：
///   · 编译通过
///   · 其它测试通过
///   · 门禁 G-25 也可能通过（如果它读的同样是没合并的那份）
///
/// 这个失效模式本项目已经踩过两次（C4 的 `carry.available.detour`、
/// C8 的整页 key）。所以这里从**运行时实际能取到的文案**反查，
/// 而不是只比对 JSON：JSON 一致但没进 `.strings` 一样会显示 key。
final class StringsPiecesIntegrityTests: XCTestCase {

    private var repoRoot: URL {
        // Tests/OnwayUIKitTests/X.swift → mobile_app/
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // OnwayUIKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    /// 两个语言的分片集合必须完全一致。
    ///
    /// 少一个翻译不会让编译失败，只会让那个 key 在另一种语言下回落成
    /// 源语言 —— 用户看到一屏中文里夹一句英文，而这不会被任何测试抓到。
    func testPiecesHaveSameKeysAcrossLanguages() throws {
        let dir = repoRoot.appendingPathComponent("localization/pieces")
        let files = try FileManager.default
            .contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "xcstrings" }

        XCTAssertFalse(files.isEmpty, "分片目录里一个 *.xcstrings 都没有")

        for file in files {
            let data = try Data(contentsOf: file)
            let doc = try XCTUnwrap(
                try JSONSerialization.jsonObject(with: data) as? [String: Any]
            )
            let strings = try XCTUnwrap(doc["strings"] as? [String: Any])

            for (key, raw) in strings {
                let entry = try XCTUnwrap(raw as? [String: Any], "\(file.lastPathComponent): \(key) 结构异常")
                let locs = try XCTUnwrap(
                    entry["localizations"] as? [String: Any],
                    "\(file.lastPathComponent): \(key) 没有 localizations"
                )
                XCTAssertNotNil(locs["en"], "\(file.lastPathComponent): \(key) 缺英文")
                XCTAssertNotNil(locs["zh-Hans"], "\(file.lastPathComponent): \(key) 缺中文")
            }
        }
    }

    /// 每个 key 在运行时必须能取到**不是 key 本身**的文案。
    ///
    /// 这是最重要的一条：`NSLocalizedString` 取不到时原样返回 key，
    /// 所以「返回值 == key」就精确等于「界面上会显示 key 原文」。
    func testEveryKeyResolvesToRealText() throws {
        let dir = repoRoot.appendingPathComponent("localization/pieces")
        let files = try FileManager.default
            .contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "xcstrings" }

        var checked = 0
        var unresolved: [String] = []

        for file in files {
            let data = try Data(contentsOf: file)
            let doc = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            let strings = try XCTUnwrap(doc["strings"] as? [String: Any])

            for key in strings.keys {
                checked += 1
                if L10n.text(key) == key {
                    unresolved.append(key)
                }
            }
        }

        XCTAssertGreaterThan(checked, 100, "只检查了 \(checked) 个 key，分片可能没读到")
        XCTAssertTrue(
            unresolved.isEmpty,
            """
            以下 key 在运行时取不到文案，界面会显示 key 原文：\(unresolved.sorted())
            该怎么做：确认 key 在 localization/pieces/*.xcstrings 里，
            然后跑 ./scripts/gen-strings.sh 重新生成 .lproj/*.strings。
            为什么必须挡：编译通过、测试通过、门禁通过，但界面是 key 原文 —— 绿着坏掉。
            """
        )
    }
}
