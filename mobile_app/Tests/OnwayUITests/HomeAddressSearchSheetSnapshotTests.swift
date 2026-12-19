import XCTest
import SwiftUI
import OnwayUIKit
@testable import OnwayUI
import OnwaySnapshotSupport

/// T842 · 新 View `HomeAddressSearchSheet` 的 default / dark 快照与结构断言。
///
/// 只拍 idle 态（未输入的引导句）：纯 SwiftUI 文本 + Choose on map 行，离屏可拍。
/// results 态在 ScrollView 里（ImageRenderer 不布局 scroll content），交给单测结构
/// 断言与模拟器实测截图看守，不挂假基线。
final class HomeAddressSearchSheetSnapshotTests: XCTestCase {

    private let canvas = CGSize(width: 393, height: 520)

    private func copy() -> HomeAddressSearchCopy {
        HomeAddressSearchCopy(
            title: "Edit pickup address",
            searchPlaceholder: "Search for an address",
            chooseOnMapTitle: "Choose on map",
            emptyPrompt: "Search for an address or choose it on the map.",
            loadingText: "Searching…",
            noResultsText: "No matching places found.",
            failedText: "Search failed. Please try again.",
            retryText: "Retry",
            closeLabel: "Close",
            clearLabel: "Clear"
        )
    }

    @MainActor
    private func sheet() -> HomeAddressSearchSheet {
        HomeAddressSearchSheet(
            copy: copy(),
            onPick: { _ in },
            onChooseOnMap: {},
            onCancel: {}
        )
    }

    @MainActor
    func testHomeAddressSearchSheetIdleDefault() throws {
        try SnapshotHarness.assert(
            sheet(),
            name: "HomeAddressSearchSheet_idle",
            size: canvas
        )
    }

    @MainActor
    func testHomeAddressSearchSheetIdleDark() throws {
        try SnapshotHarness.assert(
            sheet(),
            name: "HomeAddressSearchSheet_idle_dark",
            size: canvas,
            scheme: .dark
        )
    }

    // MARK: - 结构

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func strippedSource() throws -> String {
        let url = packageRoot.appendingPathComponent("Sources/OnwayUI/Home/HomeAddressSearchSheet.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { line in
                let t = line.trimmingCharacters(in: .whitespaces)
                return !t.hasPrefix("//") && !t.hasPrefix("/*") && !t.hasPrefix("*")
            }
            .joined(separator: "\n")
    }

    func testHomeAddressSearchSheetUsesExistingPrimitivesOnly() throws {
        let source = try strippedSource()

        for expected in [
            // 复用既有搜索状态机 / 解析链路，不重写 completer
            "@StateObject private var model = AppSearchModel()",
            "model.resolve(suggestion) {",
            "onPick(result)",
            // 原语：按钮用 AppPlainButton / AppButton，输入框用 AppTextField.bareInput
            "AppPlainButton(action: onCancel)",
            "AppPlainButton(action: onChooseOnMap)",
            "AppPlainButton(action: { pick(suggestion) })",
            "AppButton(copy.retryText, style: .secondary, glass: true)",
            "AppTextField.bareInput(",
            "showsClearButton: true",
            "isFocused: Binding(",
            // 四个状态均有分支（idle / searching / noResult / failed / results）
            "case .idle:", "case .searching:", "case .noResult:", "case .failed:",
            "case .results:",
            // T792 候选行 64pt + 两行截断
            "minHeight: 64, maxHeight: 64",
            ".lineLimit(1)",
            "suggestion.title", "suggestion.subtitle",
        ] {
            XCTAssertTrue(source.contains(expected), "HomeAddressSearchSheet 缺 \(expected)")
        }

        let sanitized = source
            .replacingOccurrences(of: "AppPlainButton(", with: "")
            .replacingOccurrences(of: "AppButton(", with: "")
        XCTAssertFalse(source.contains("onTapGesture"), "不得用 onTapGesture 伪装按钮（G-14）")
        XCTAssertFalse(sanitized.contains("Button("), "不得裸 Button(（用 AppPlainButton/AppButton）")
        XCTAssertFalse(source.contains("typedText"), "地址回填不提供手打兜底（必须解析到真实地点）")

        // RoundedRectangle 必须显式带 style: .continuous。
        for line in source.split(separator: "\n").map(String.init) {
            if line.contains("RoundedRectangle(cornerRadius:") {
                XCTAssertTrue(line.contains("style: .continuous"), "缺 style: .continuous：\(line)")
            }
        }
    }
}
