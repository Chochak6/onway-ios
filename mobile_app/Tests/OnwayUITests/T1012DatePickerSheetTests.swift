import XCTest
import OnwayUIKit

/// T1012：日期/时间选择弹层必须是**系统模态**，不能再是 `.popover`。
///
/// 用户真机（深色）反馈：popover 打开时上沿露出被裁切的底层「最早/最晚」标签、
/// 底部露出底层按钮白边。改法：`AppDatePicker` 用 `.sheet` + 不透明画布 +
/// 原生 toolbar 标题/「完成」+ 系统 `DatePicker`，不用自绘日历/滚轮。
final class T1012DatePickerSheetTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    private func sourceCode() throws -> String {
        try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUIKit/Primitives/AppDatePicker.swift"),
            encoding: .utf8
        )
    }

    /// 只留代码行（去 `//` 行注释），避免注释里提到的 popover 造成假红。
    private func strippedCode() throws -> String {
        try sourceCode()
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// 两处呈现（旧默认槽 + 玻璃槽）都走 `.sheet`，且不再有 popover。
    func testDatePickerPresentsNativeSheetNotPopover() throws {
        let code = try strippedCode()
        XCTAssertEqual(code.components(separatedBy: ".sheet(isPresented: $showPicker)").count - 1, 2,
                       "旧默认槽与玻璃槽都应挂 .sheet(isPresented:)")
        XCTAssertFalse(code.contains(".popover(isPresented:"), "不得再用 popover（底层内容会透出）")
        XCTAssertFalse(code.contains("presentationCompactAdaptation"), "不再强制 popover 适配")
        XCTAssertFalse(code.contains("nativePickerPanel"), "手写面板（固定 356 宽 + 自绘标题）已删除")
    }

    /// 模态是干净的系统形态：撑满、系统抓手、不透明底、原生 toolbar 关闭。
    func testDatePickerSheetUsesNativeChrome() throws {
        let code = try strippedCode()
        for expected in [
            ".presentationDetents([.large])",
            ".presentationDragIndicator(.visible)",
            "NavigationStack {",
            ".navigationTitle(label)",
            "ToolbarItem(placement: .confirmationAction)",
            "AppGlassColor.canvas",
            ".datePickerStyle(.graphical)",
            ".datePickerStyle(.wheel)",
        ] {
            XCTAssertTrue(code.contains(expected), "AppDatePicker 缺 \(expected)")
        }
    }

    /// 「完成」文案必须真的能取到译文（不是 key 原文）。
    func testDoneCopyResolves() throws {
        let text = L10n.text("common.done")
        XCTAssertFalse(text.isEmpty)
        XCTAssertNotEqual(text, "common.done", "common.done 没有译文，界面会显示生 key")
    }
}
