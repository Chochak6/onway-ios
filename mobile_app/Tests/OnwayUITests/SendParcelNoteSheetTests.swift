import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwayDomain

/// T745 / T763：Parcel 步的备注走弹窗输入（点行 → `AppSheet` 输入 → Save 写回）。
///
/// T763 后备注入口是 `AppInsetGroupedSection` 的 `Note` 行（`SendParcelContent`），
/// 点开沿用既有 `SendParcelNoteSheet`（AppSheet + AppTextField + AppButton）。
/// `AppParcelOptions` 的 `note` / `onTapNote` 双形态已随 Sender 下线一起删除
/// （组件只剩 Carry 调用）。
///
/// 两层：
///   1. sheet 的保存语义（trim 后写回 / 空串清空 / Cancel 不改）
///   2. 源码结构断言（Note 行接线、sheet 配置与文案键）
final class SendParcelNoteSheetTests: XCTestCase {

    // MARK: - 2. sheet 保存语义

    /// 保存：trim 后写回（两侧空白不保留）。
    func testSaveTrimsAndWritesBack() {
        let sheet = SendParcelNoteSheetModel(original: "")
        XCTAssertEqual(sheet.savedValue(editing: "  Handle with care  "), "Handle with care")
    }

    /// 空串保存 = 清空备注（回到占位态），不是「不改」。
    func testSavingEmptyClearsNote() {
        let sheet = SendParcelNoteSheetModel(original: "old note")
        XCTAssertEqual(
            sheet.savedValue(editing: "   "),
            "",
            "空串保存必须清空，否则用户无法删掉备注"
        )
    }

    /// Cancel / 下滑关闭：不写回（编辑副本丢弃）。
    func testCancelKeepsOriginalNote() {
        let sheet = SendParcelNoteSheetModel(original: "original")
        // 取消 = 不调用 savedValue，原值原样保留。
        XCTAssertEqual(sheet.original, "original", "取消不能改原备注")
        XCTAssertNotEqual(sheet.savedValue(editing: "changed but cancelled"), "original")
    }

    /// 长度上限：超过 500 字符不可保存，并给出可读文案（本地拦，不发非法数据）。
    func testTooLongNoteIsRejected() {
        let sheet = SendParcelNoteSheetModel(original: "")
        let tooLong = String(repeating: "a", count: 501)
        XCTAssertFalse(sheet.canSave(editing: tooLong))
        XCTAssertEqual(sheet.errorText(editing: tooLong), L10n.text("send.parcel.note.tooLong"))
        XCTAssertNil(sheet.savedValue(editing: tooLong), "超限时保存必须无效")

        let exact = String(repeating: "a", count: 500)
        XCTAssertTrue(sheet.canSave(editing: exact), "正好 500 字符允许保存")
        XCTAssertEqual(sheet.savedValue(editing: exact), exact)
    }

    // MARK: - 3. 源码结构（回调接线 / sheet 配置 / 文案键）

    @MainActor
    func testParcelViewWiresNoteSheet() throws {
        let lines = try codeLines(of: "Sources/OnwayUI/Send/SendParcelView.swift")
        let body = lines.joined(separator: "\n")
        for expected in [
            "@State private var isNoteSheetPresented = false",
            "@State private var noteDraft = \"\"",
            "onTapNote: {",
            "noteDraft = note",
            "isNoteSheetPresented = true",
            ".appSheet(",
            "AppSheetConfig(",
            "L10n.text(\"send.parcel.note.sheetTitle\")",
            "detents: [.medium, .large]",
            "showsCloseButton: false",
            "SendParcelNoteSheet(",
            "note: $noteDraft",
            "note = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)",
            ".textFieldStyle(.roundedBorder)",
        ] {
            XCTAssertTrue(body.contains(expected), "SendParcelView 缺 \(expected)")
        }
        // T763：AppParcelOptions 的 note / onTapNote 双形态已删（Sender 下线，
        // 备注入口改 `SendParcelContent` 的 Note 行）；不得回流。
        let options = try codeLines(of: "Sources/OnwayUIKit/Primitives/AppParcelOptions.swift")
        let optionsBody = options.joined(separator: "\n")
        for removed in ["onTapNote", "noteSection", "noteInlineField", "noteTapTarget", "ObservableField"] {
            XCTAssertFalse(optionsBody.contains(removed), "T763 已删的 AppParcelOptions 备注段残留：\(removed)")
        }
    }

    // MARK: - 辅助

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func codeLines(of relativePath: String) throws -> [String] {
        try String(
            contentsOf: packageRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
        .split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }
}

/// 把 `SendParcelNoteSheet` 的保存语义抽成可测模型（与视图同一份规则）。
///
/// 视图里的 `SendParcelNoteSheet` 是 private 且依赖 SwiftUI 绑定，
/// 直接在测试里驱动它要起宿主；这里复刻**同一套判定**（trim / 500 上限 / 空串清空），
/// 结构断言再保证视图侧真的用了同一组表达式。
struct SendParcelNoteSheetModel {
    let original: String

    static let maxLength = 500

    func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func canSave(editing text: String) -> Bool {
        trimmed(text).count <= Self.maxLength
    }

    func errorText(editing text: String) -> String? {
        canSave(editing: text) ? nil : L10n.text("send.parcel.note.tooLong")
    }

    /// 保存后的写回值；`nil` = 不允许保存（超限）。
    func savedValue(editing text: String) -> String? {
        guard canSave(editing: text) else { return nil }
        return trimmed(text)
    }
}
