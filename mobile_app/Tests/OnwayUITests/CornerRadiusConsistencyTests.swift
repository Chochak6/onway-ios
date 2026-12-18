import XCTest

/// T795：圆角一致性门禁。
///
/// 用户要求「所有弹窗类型、还有卡片类型的圆角，都统一成苹果原生有弧度的连续圆角（`.continuous`）」。
/// 两条机器可查的规则：
///   1. `Sources/` 里每处 `RoundedRectangle(cornerRadius:` **必须**带 `style: .continuous`
///      —— 漏掉就走系统默认 `.circular`，观感立刻变成 Android 味；
///   2. **不得**出现硬编码的 `.presentationCornerRadius(<数字>)` —— 抽屉圆角只能写
///      原生修饰符 + `AppRadius.sheet` 数值 token（T795 用户要求：不造自定义包装 API）。
///
/// 注释行（`//` 开头）不计入 —— 文档里举例说明 `.circular` 是允许的。
final class CornerRadiusConsistencyTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    /// 递归收集 `Sources/` 下所有 `.swift`。
    private func sourceFiles() throws -> [URL] {
        let root = packageRoot.appendingPathComponent("Sources")
        var out: [URL] = []
        let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = e?.nextObject() as? URL {
            if url.pathExtension == "swift" { out.append(url) }
        }
        return out
    }

    /// 去掉行注释后逐行返回（行内 `//` 之后也截掉；不处理块注释里的引号场景，够用）。
    private func codeLines(of url: URL) throws -> [String] {
        try String(contentsOf: url, encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { raw -> String in
                let line = String(raw)
                guard let r = line.range(of: "//") else { return line }
                return String(line[line.startIndex..<r.lowerBound])
            }
    }

    func testEveryRoundedRectangleUsesContinuousStyle() throws {
        var offenders: [String] = []
        for file in try sourceFiles() {
            for (index, line) in try codeLines(of: file).enumerated() {
                guard line.contains("RoundedRectangle(cornerRadius:") else { continue }
                guard !line.contains("style: .continuous") else { continue }
                offenders.append("\(file.lastPathComponent):\(index + 1)  \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        XCTAssertTrue(
            offenders.isEmpty,
            "以下 RoundedRectangle 缺 `style: .continuous`（会渲染成 Android 观感的 .circular）：\n"
                + offenders.joined(separator: "\n")
        )
    }

    func testNoHardcodedPresentationCornerRadius() throws {
        var offenders: [String] = []
        for file in try sourceFiles() {
            for (index, line) in try codeLines(of: file).enumerated() {
                guard line.contains(".presentationCornerRadius(") else { continue }
                // 允许的唯一写法：原生 `.presentationCornerRadius(AppRadius.sheet)`
                guard !line.contains("AppRadius.sheet") else { continue }
                offenders.append("\(file.lastPathComponent):\(index + 1)  \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        XCTAssertTrue(
            offenders.isEmpty,
            "抽屉圆角不得硬编码数字，必须写 `.presentationCornerRadius(AppRadius.sheet)`：\n"
                + offenders.joined(separator: "\n")
        )
    }

    /// 语义 token 的位阶关系：sheet(36) > card(24) > button/input(14) > md(10) > sm(8)。
    func testRadiusTokenOrdering() throws {
        let body = try codeLines(of: packageRoot.appendingPathComponent("Sources/OnwayUIKit/Tokens/AppSpacing.swift"))
            .joined(separator: "\n")
        XCTAssertTrue(body.contains("public static let sheet: CGFloat = 36"), "T795：新增 sheet = 36")
        XCTAssertTrue(body.contains("public static let card: CGFloat = 24"), "T795：card 升到 24")
    }
}
