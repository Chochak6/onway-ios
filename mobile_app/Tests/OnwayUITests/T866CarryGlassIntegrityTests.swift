import XCTest
import Foundation

/// T866 · 承运其它三页玻璃化的结构断言（像素由 Snapshot 测试与模拟器截图看守）。
///
/// 钉住的是快照证明不了、但卡面/门禁要求的东西：
///   1. 三页已从 AppScreen 换成 AppGlassCanvas + AppGlassPageHeader 玻璃壳；
///   2. 页面层不写旧 AppColor/AppFont、不裸 Image(systemName:) / onTapGesture；
///   3. 所有 AppButton 都走 glass: true，CarryAvailable/OrderProgress 保留 AppPlainButton；
///   4. T770 的 AppKeyValueRow 调用预算仍满足（TaskDetail + OrderProgress = 8）；
///   5. OrderProgress 只有一个推进 AppButton，且预检仍走 OrderStateMachine.validate；
///   6. 新页面/内容基线 light + dark 成对存在。
final class T866CarryGlassIntegrityTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func code(_ relative: String) throws -> String {
        let raw = try String(contentsOf: packageRoot.appendingPathComponent(relative), encoding: .utf8)
        return raw
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { line in
                let t = line.trimmingCharacters(in: .whitespaces)
                return !t.hasPrefix("//") && !t.hasPrefix("/*") && !t.hasPrefix("*")
            }
            .joined(separator: "\n")
    }

    private let pages = [
        "Sources/OnwayUI/Carry/CarryAvailableView.swift",
        "Sources/OnwayUI/Carry/TaskDetailView.swift",
        "Sources/OnwayUI/Carry/OrderProgressView.swift",
    ]

    func testThreePagesUseGlassShellAndSemanticGlyphs() throws {
        for file in pages {
            let body = try code(file)
            for token in [
                "AppGlassCanvas()",
                "AppGlassPageHeader(",
                "AppGlassCard(",
                ".appGlassType(",
                "AppGlassColor.",
                "AppGlyphView(",
            ] {
                XCTAssertTrue(body.contains(token), "\(file) 的玻璃页缺少 \(token)")
            }
            // 旧外壳与旧 token 不再出现在页面代码里。
            XCTAssertFalse(body.contains("AppScreen("), "\(file) 不应再套旧的 AppScreen 外壳")
            XCTAssertFalse(body.contains("AppColor."), "\(file) 不应混用旧 AppColor")
            XCTAssertFalse(body.contains("AppFont."), "\(file) 不应混用旧 AppFont")
            XCTAssertFalse(body.contains("Image(systemName:"), "\(file) 图标必须走 AppGlyphView")
            XCTAssertFalse(body.contains("onTapGesture"), "\(file) 不得用 onTapGesture 伪装按钮")
        }
    }

    func testAllButtonsUseGlassEntryPoints() throws {
        for file in pages {
            let body = try code(file)
            // 每一个 AppButton( 调用都必须在同一调用的参数尾部带 glass: true（不允许旧档混进来）。
            var searchRange = body.startIndex..<body.endIndex
            while let hit = body.range(of: "AppButton(", range: searchRange) {
                let tail = body[hit.lowerBound...].prefix(600)
                XCTAssertTrue(tail.contains("glass: true"), "\(file) 的 AppButton 调用未走 glass: true：\(tail.prefix(120))")
                searchRange = hit.upperBound..<body.endIndex
            }
        }
        // T804：原 tap 站点的两页仍调 AppPlainButton（不是删掉交互）。
        XCTAssertTrue(try code(pages[0]).contains("AppPlainButton("), "CarryAvailableView 应保留 AppPlainButton")
        XCTAssertTrue(try code(pages[2]).contains("AppPlainButton("), "OrderProgressView 应保留 AppPlainButton")
    }

    func testLegacyKeyValueRowBudgetPreserved() throws {
        // T770 `testLegacyKeyValueRowCallSitesUntouched` 要求 4 文件合计 15 处；
        // 本卡只准改其中两页，所以 TaskDetail + OrderProgress 必须仍合计 8 处。
        let task = try code(pages[1])
        let progress = try code(pages[2])
        let taskCount = task.components(separatedBy: "AppKeyValueRow(").count - 1
        let progressCount = progress.components(separatedBy: "AppKeyValueRow(").count - 1
        XCTAssertEqual(taskCount, 4, "TaskDetailView 的 AppKeyValueRow 调用数被改动会破坏 T770 预算")
        XCTAssertEqual(progressCount, 4, "OrderProgressView 的 AppKeyValueRow 调用数被改动会破坏 T770 预算")
        XCTAssertEqual(taskCount + progressCount, 8, "两页合计必须仍是 8 处（另两页 7 处 → 总 15）")
        // 两页的调用都走玻璃档（4 + 4 个调用每个都带 glass: true）。
        for (name, body) in [("TaskDetailView", task), ("OrderProgressView", progress)] {
            var range = body.startIndex..<body.endIndex
            var seen = 0
            while let hit = body.range(of: "AppKeyValueRow(", range: range) {
                let tail = body[hit.lowerBound...].prefix(300)
                XCTAssertTrue(tail.contains("glass: true"), "\(name) 的 AppKeyValueRow 调用应走玻璃档")
                seen += 1
                range = hit.upperBound..<body.endIndex
            }
            XCTAssertEqual(seen, 4, "\(name) 应恰好 4 处 AppKeyValueRow 调用")
        }
    }

    func testOrderProgressKeepsSingleAdvanceButtonAndStateMachinePrecheck() throws {
        let body = try code(pages[2])
        let appButtonCalls = body.components(separatedBy: "AppButton(").count - 1
        XCTAssertEqual(appButtonCalls, 1, "进度页只能有一个推进 AppButton（DELIVERED 完成卡不给按钮）")
        XCTAssertTrue(body.contains("OrderStateMachine.validate(from: job.status, to: target)"), "推进前必须本地预检")
        XCTAssertTrue(body.contains("onInvalidAdvance()"), "预检失败必须回调上层刷新")
        XCTAssertTrue(body.contains("onAdvance(target)"), "预检通过才回调推进")
        XCTAssertTrue(body.contains("onCall(phone)"), "有号时的 Call 动作应保留")
        XCTAssertTrue(body.contains("AppGlyphView(.phone"), "Call 图标走 AppGlyphView")
        XCTAssertTrue(body.contains("AppKeyValueRow("), "详情行仍走 UIKit 原语")
    }

    func testGlassPageBaselinesExistInBothThemes() {
        let names = [
            "CarryAvailableView_glassDefault",
            "CarryAvailableView_glassEmpty",
            "TaskDetailView_glassDefault",
            "OrderProgressView_glassInTransit",
        ]
        let dir = packageRoot.appendingPathComponent("Tests/OnwayUIKitTests/__Snapshots__")
        for name in names {
            for suffix in ["png", "env.json"] {
                let light = "\(name).\(suffix)"
                let dark = "\(name)_dark.\(suffix)"
                XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent(light).path), "缺基线 \(light)")
                XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent(dark).path), "缺基线 \(dark)")
            }
        }
    }
}
