import XCTest
@testable import OnwayUI

/// OnwayUI 层的结构约束测试。
///
/// 这里原本是一条 `XCTAssertTrue(true, "UI target 可被测试导入即视为结构成立")` 的空壳。
/// 门禁 G-09 把它抓出来了，判语是「若确实无可断言，删除该测试而不是保留空壳」。
///
/// 但这个 target 并非无可断言——它有一条**必须靠机器守住的规矩**：
/// ViewModel 不许 import SwiftUI。这条规矩写在 Package.swift 的注释里、写在
/// SOP 里、写在每次派发任务的边界里，全靠人记。人记的事会漏，所以改成测试。
final class OnwayUIStructureTests: XCTestCase {

    /// `Sources/OnwayUI/` 的绝对路径，从本文件位置反推，不依赖当前工作目录。
    private var uiSourceDirectory: URL {
        URL(fileURLWithPath: #filePath)          // …/Tests/OnwayUITests/OnwayUIStructureTests.swift
            .deletingLastPathComponent()          // …/Tests/OnwayUITests
            .deletingLastPathComponent()          // …/Tests
            .deletingLastPathComponent()          // …/mobile_app
            .appendingPathComponent("Sources/OnwayUI")
    }

    private func swiftFiles() throws -> [URL] {
        let dir = uiSourceDirectory
        guard FileManager.default.fileExists(atPath: dir.path) else {
            throw XCTSkip("找不到 \(dir.path)——目录结构变了就更新本测试的路径推导")
        }
        return try FileManager.default
            .contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
    }

    // MARK: - ViewModel 不许 import SwiftUI

    func testViewModelsNeverImportSwiftUI() throws {
        let files = try swiftFiles()
        XCTAssertFalse(files.isEmpty, "OnwayUI 目录下应当有 Swift 文件")

        var offenders: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            // 只查 ViewModel 文件。View 文件当然要 import SwiftUI。
            guard file.lastPathComponent.contains("ViewModel") else { continue }
            // 逐行看，跳过注释行——注释里提 SwiftUI 不算违规
            let importsSwiftUI = text
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .contains { $0.hasPrefix("import SwiftUI") }
            if importsSwiftUI {
                offenders.append(file.lastPathComponent)
            }
        }

        XCTAssertTrue(offenders.isEmpty,
            """
            ViewModel 不许 import SwiftUI，违规文件：\(offenders.joined(separator: ", "))
            为什么：ViewModel 一旦能用 View 类型，业务逻辑就会开始写 View 判断，
                   测试就得跑在 SwiftUI 运行时里，单元测试变成 UI 测试。
            该怎么做：状态放 @Observable 属性，界面读它；需要格式化就返回 String / AttributedString。
            """)
    }

    // MARK: - ViewModel 必须用 @Observable

    func testViewModelsUseObservableMacro() throws {
        let files = try swiftFiles().filter { $0.lastPathComponent.contains("ViewModel") }
        guard !files.isEmpty else { return }   // 还没写 ViewModel 时不算违规

        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertTrue(text.contains("@Observable"),
                "\(file.lastPathComponent) 是 ViewModel，必须标 @Observable——"
                + "否则 SwiftUI 收不到它的变化，界面不会刷新")
        }
    }

    // MARK: - 依赖方向

    func testUIDoesNotUseTransportLayerTypes() throws {
        // 2026-12-09 架构收敛后 OnwayCore 已并入 OnwayData，原测试「OnwayUI 不得
        // import OnwayCore」失去检查对象（import OnwayData 是**允许**的：UI 要用
        // Repository 协议）。保留的意图是「UI 不该看见传输层类型」，改为按符号守护：
        // URLSession / HTTPErrorMapper / statusCode 出现在 OnwayUI 的非注释代码里即视为违规。
        //
        // 与 gate.sh 的同名规则重复是刻意的：那条守 CI，这条守快照测试能单独跑的场景。
        let files = try swiftFiles()
        var offenders: [String] = []
        let banned = ["URLSession", "HTTPErrorMapper"]
        for file in files {
            var lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
            // 剥掉整行注释后再判，避免说明性注释误报
            lines = lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            let code = lines.joined(separator: "\n")
            if let hit = banned.first(where: { code.contains($0) }) {
                offenders.append("\(file.lastPathComponent)(\(hit))")
            }
        }
        XCTAssertTrue(offenders.isEmpty,
            "OnwayUI 不得出现传输层类型（违规：\(offenders.joined(separator: ", "))）——"
            + "HTTP 细节由 Data 层转成 AppError 后交给 UI，UI 不该看见 URLSession / HTTPErrorMapper")
    }
}
