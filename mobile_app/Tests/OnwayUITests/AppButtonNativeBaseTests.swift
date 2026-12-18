import XCTest

/// T800：`AppButton` 的触控与无障碍底座必须是**原生 `Button`**（用户 2026-12-19 硬命令：
/// 「把纯手绘的全部总结起来，将整个项目的 UI 全部用原生提供的组件去修改」）。
///
/// 这条测试锁住三件事，防回退到 DragGesture 手绘：
///   1. 源码（**排除注释**）里不得出现 `DragGesture` / `simultaneousGesture`；
///   2. 必须用原生 `Button` 承载点按，且按下反馈来自 `configuration.isPressed`（原生 ButtonStyle）；
///   3. 禁用态走原生 `.disabled(...)`；无障碍 trait（isButton）不再手写
///      （`accessibilityAddTraits(.isButton)` 由系统 Button 自动给）。
final class AppButtonNativeBaseTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    /// 剥掉 `//` 行注释与 `/* */` 块注释后的源码。
    private func strippedCode() throws -> String {
        let url = packageRoot.appendingPathComponent("Sources/OnwayUIKit/Primitives/AppButton.swift")
        let raw = try String(contentsOf: url, encoding: .utf8)
        var out: [String] = []
        var inBlock = false
        for var line in raw.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if inBlock {
                if let r = line.range(of: "*/") { inBlock = false; line = String(line[r.upperBound...]) }
                else { continue }
            }
            if let r = line.range(of: "/*") {
                let before = String(line[..<r.lowerBound])
                if line.contains("*/") { line = before + String(line[line.range(of: "*/")!.upperBound...]) }
                else { inBlock = true; line = before }
            }
            if let r = line.range(of: "//") { line = String(line[..<r.lowerBound]) }
            out.append(line)
        }
        return out.joined(separator: "\n")
    }

    func testNoDragGestureOrSimultaneousGesture() throws {
        let code = try strippedCode()
        XCTAssertFalse(code.contains("DragGesture"), "T800：AppButton 不得再用 DragGesture 手写点按")
        XCTAssertFalse(code.contains("simultaneousGesture"), "T800：不得再用 simultaneousGesture 挂手势")
        XCTAssertFalse(code.contains("@State private var isPressed"), "T800：不再手写按下态 @State")
    }

    func testUsesNativeButtonAndButtonStyle() throws {
        let code = try strippedCode()
        XCTAssertTrue(code.contains("Button(action: action)"), "T800：用原生 Button 承载点按")
        XCTAssertTrue(code.contains(".buttonStyle("), "T800：按下反馈走原生 ButtonStyle")
        XCTAssertTrue(code.contains("configuration.isPressed"), "T800：按下态来自 ButtonStyle 的 isPressed")
        XCTAssertTrue(code.contains("func makeBody(configuration: Configuration)"),
                      "T800：ButtonStyle 实现 makeBody(configuration:)")
    }

    func testDisabledAndAccessibilityGoThroughSystem() throws {
        let code = try strippedCode()
        XCTAssertTrue(code.contains(".disabled(!effectivelyEnabled)"), "T800：禁用走原生 .disabled")
        XCTAssertFalse(code.contains("accessibilityAddTraits(.isButton)"),
                       "T800：isButton trait 由系统 Button 自动给，不再手写")
        XCTAssertFalse(code.contains(".allowsHitTesting("),
                       "T800：命中由 Button + .disabled 管，不再手写 allowsHitTesting")
        // 只保留文案层面的无障碍补充
        XCTAssertTrue(code.contains(".accessibilityLabel("), "保留加载态/正常态的读屏文案")
        XCTAssertTrue(code.contains(".accessibilityHint("), "保留加载态提示")
    }
}
