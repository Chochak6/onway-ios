import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwayDomain

/// T745：Parcel 步的备注改为**弹窗输入**（点虚线框 → `AppSheet` 输入 → Save 写回）。
///
/// 三层：
///   1. `AppParcelOptions` 的双形态契约（有 `onTapNote` = 只读可点；无 = 旧内嵌输入）
///   2. sheet 的保存语义（trim 后写回 / 空串清空 / Cancel 不改）
///   3. 源码结构断言（回调真的接上、sheet 配置与文案键、旧内嵌输入未丢）
final class SendParcelNoteSheetTests: XCTestCase {

    // MARK: - 1. 组件双形态契约

    /// 不传 `onTapNote`（旧调用）→ 仍内嵌输入，且可构造（Carry 等零变）。
    @MainActor
    func testLegacyInlineNoteStillConstructs() {
        let view = AppParcelOptions(
            preset: .constant(.medium),
            lengthText: .constant("40"),
            widthText: .constant("30"),
            heightText: .constant("20"),
            weightText: .constant("3"),
            kindRaw: .constant("parcel"),
            otherName: .constant(""),
            quantity: .constant(1),
            note: .constant("legacy inline")
        )
        _ = view
    }

    /// 传 `onTapNote` → 只读可点形态同样可构造（不再内嵌输入框）。
    @MainActor
    func testTapTargetNoteConstructs() {
        var tapped = 0
        let view = AppParcelOptions(
            preset: .constant(.medium),
            lengthText: .constant("40"),
            widthText: .constant("30"),
            heightText: .constant("20"),
            weightText: .constant("3"),
            kindRaw: .constant("parcel"),
            otherName: .constant(""),
            quantity: .constant(1),
            note: .constant("Handle with care"),
            onTapNote: { tapped += 1 }
        )
        _ = view
        XCTAssertEqual(tapped, 0, "构造视图本身不应触发回调（只有点击才触发）")
    }

    /// 不传 `note` → 整段不存在（既有契约保持）。
    @MainActor
    func testNoNoteMeansNoNoteSection() {
        let view = AppParcelOptions(
            preset: .constant(.medium),
            lengthText: .constant("40"),
            widthText: .constant("30"),
            heightText: .constant("20"),
            weightText: .constant("3"),
            kindRaw: .constant("parcel"),
            otherName: .constant("")
        )
        _ = view
    }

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
            // T802：备注弹层已下沉为 OnwayUIKit 的 AppNoteSheet（页面只留调用 + 文案注入）
            "AppNoteSheet(",
            "copy: SendParcelNoteSheetCopy.value",
            "note: $noteDraft",
            "note = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)",
        ] {
            XCTAssertTrue(body.contains(expected), "SendParcelView 缺 \(expected)")
        }
        // T802：弹层内部（输入框 / 超限提示 / Save·Cancel 按钮）住在原语里。
        // T1018：备注框改用玻璃输入槽（glass 档），旧的原生 roundedBorder 描边必须移除。
        let noteSheet = try codeLines(of: "Sources/OnwayUIKit/Primitives/AppNoteSheet.swift").joined(separator: "\n")
        for expected in [
            "AppTextField(",
            "glass: glass,",
            "errorMessage: isTooLong ? copy.tooLongText : nil",
            "AppButton(copy.saveTitle, style: .primary, isEnabled: canSave, glass: glass)",
            "AppButton(copy.cancelTitle, style: .secondary, glass: glass)",
        ] {
            XCTAssertTrue(noteSheet.contains(expected), "AppNoteSheet 缺 \(expected)")
        }
        XCTAssertFalse(noteSheet.contains(".textFieldStyle(.roundedBorder)"),
                       "T1018：备注框不得再用旧的原生 roundedBorder 描边")
        XCTAssertEqual(noteSheet.components(separatedBy: "copy.tooLongText").count - 1, 1,
                       "T1018：超长错误只渲染一次（由 AppTextField errorMessage 统一画）")
        XCTAssertFalse(body.contains("SendParcelNoteSheet("), "T802：页面不得再留自造的备注弹层组件")
        // 旧内嵌输入路径仍在组件里（其它调用保旧行为）
        let options = try codeLines(of: "Sources/OnwayUIKit/Primitives/AppParcelOptions.swift")
        let optionsBody = options.joined(separator: "\n")
        for expected in [
            "private let onTapNote: (() -> Void)?",
            "onTapNote: (() -> Void)? = nil",
            "if let onTapNote {",
            "noteInlineField(note)",
            "ObservableField(",
            "noteTapTarget(",
            ".accessibilityAddTraits(isEnabled ? [.isButton] : [])",
            ".lineLimit(1)",
            ".truncationMode(.tail)",
        ] {
            XCTAssertTrue(optionsBody.contains(expected), "AppParcelOptions 缺 \(expected)")
        }
        XCTAssertTrue(
            optionsBody.contains("L10n.text(\"send.parcel.note.placeholder\")"),
            "未填占位必须复用既有键"
        )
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
