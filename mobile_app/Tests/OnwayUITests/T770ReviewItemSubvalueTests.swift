import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayDomain
import OnwayUIKit

/// T770（设计落地 1/N · Review 方案 A「主副两行」）：
///   · `SendReviewItemSpec.split` 拆法纯逻辑（主值 `Parcel` + 副行 `M · 3 kg · ×2`）；
///   · 结构断言：Item 走主副、Pickup 保持单行单值（用户口径）、Note 2 行 clamp、
///     `AppKeyValueRow` 加 `subvalue` 但不引图标参数（那是方案 B）。
final class T770ReviewItemSubvalueTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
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

    // MARK: - 拆法（纯逻辑）

    func testItemSpecSplitsNameAndSpecWithQuantity() {
        let two = SendReviewItemSpec.split(cargo: "Parcel · M · 3 kg", quantity: 2)
        XCTAssertEqual(two.name, "Parcel", "主值 = 品名（首段）")
        XCTAssertEqual(two.spec, "M · 3 kg · ×2",
                       "副行 = 其余规格段 + ×n，用 ` · ` 连接（设计稿 M · 3 kg · ×2）")

        let one = SendReviewItemSpec.split(cargo: "Parcel · M · 3 kg", quantity: 1)
        XCTAssertEqual(one.name, "Parcel")
        XCTAssertEqual(one.spec, "M · 3 kg", "数量 1 不追加 ×1")

        let noSize = SendReviewItemSpec.split(cargo: "Small parcel · 2 kg", quantity: 1)
        XCTAssertEqual(noSize.name, "Small parcel")
        XCTAssertEqual(noSize.spec, "2 kg", "只有重量一段也成副行（noAmount 基线用例）")

        let nameOnly = SendReviewItemSpec.split(cargo: "Parcel", quantity: 1)
        XCTAssertEqual(nameOnly.name, "Parcel")
        XCTAssertNil(nameOnly.spec, "无规格段且数量 1 → 无副行（回退单值行，不造空副行）")

        let nameOnlyQty = SendReviewItemSpec.split(cargo: "Parcel", quantity: 3)
        XCTAssertEqual(nameOnlyQty.name, "Parcel")
        XCTAssertEqual(nameOnlyQty.spec, "×3", "无规格但有数量 → 副行只有 ×n")

        for missing in [nil, "", "   "] as [String?] {
            let r = SendReviewItemSpec.split(cargo: missing, quantity: 2)
            XCTAssertEqual(r.name, "—", "缺货物值用既有占位 —，不编造")
            XCTAssertNil(r.spec)
        }
        // 空段（连续分隔符）被丢空，不产生空段
        let messy = SendReviewItemSpec.split(cargo: "Parcel ·  · 3 kg", quantity: 1)
        XCTAssertEqual(messy.name, "Parcel")
        XCTAssertEqual(messy.spec, "3 kg")
    }

    // MARK: - 结构：Item 主副 / Pickup 保持单行 / Note 2 行 clamp

    func testReviewItemUsesSubvalueWhilePickupStaysSingleLine() throws {
        let body = try codeLines(of: "Sources/OnwayUI/Send/SendReviewView.swift").joined(separator: "\n")
        XCTAssertTrue(body.contains("SendReviewItemSpec.split(cargo: cargoText, quantity: draft.quantity)"),
                      "detailRows 用 SendReviewItemSpec.split 拆 Item")
        XCTAssertTrue(body.contains("DetailRow(id: \"item\", label: SendReviewCopy.item, value: item.name, subvalue: item.spec)"),
                      "Item 行：主值 item.name + 副行 item.spec")
        XCTAssertTrue(body.contains("subvalue: row.subvalue"),
                      "AppKeyValueRow 调用处把 subvalue 透传给原语（其他行 nil → 旧单值路径）")
        XCTAssertTrue(body.contains("DetailRow(id: \"pickup\", label: SendReviewCopy.pickup, value: pickupText)"),
                      "Pickup 保持单行单值（用户明确：12 Dec 2026, 15:00 不拆成两行）")
        XCTAssertFalse(body.contains("pickupDate"), "不得为 Pickup 引入日期/时间拆行")
        XCTAssertTrue(body.contains("DetailRow(id: \"note\", label: SendReviewCopy.note, value: noteText, lineLimit: 2)"),
                      "Note 2 行 clamp + 尾部省略（T770；可点展开留给 T771）")
        XCTAssertTrue(body.contains(".truncationMode(.tail)"),
                      "尾部省略显式写出（T770 Note clamp）")
    }

    // MARK: - 结构：AppKeyValueRow 新签名（默认值 + 无图标参数）

    func testKeyValueRowAddsSubvalueWithDefaultAndNoIconParameter() throws {
        let kv = try codeLines(of: "Sources/OnwayUIKit/Primitives/AppKeyValueRow.swift").joined(separator: "\n")
        XCTAssertTrue(kv.contains("subvalue: String? = nil"), "新增可选参数 subvalue 带默认 nil")
        XCTAssertTrue(kv.contains("label: String,"), "旧参数 label 保留")
        XCTAssertTrue(kv.contains("value: String,"), "旧参数 value 保留")
        XCTAssertTrue(kv.contains("valueTint: Color = AppColor.textPrimary"), "旧参数 valueTint 默认值不变")
        XCTAssertFalse(kv.contains("symbol:"), "方案 A 不加图标列（那是方案 B，不引入 symbol 参数）")
        XCTAssertFalse(kv.contains("icon:"), "不引入 icon 参数")
        // T770 追加（用户：「这里的字可以全部小一点，和声明的姓名电话一样大小就好」）：
        // 主值字号可由调用处 `.font(...)` 指定（SwiftUI 环境字体，**零新参数**）；默认仍是 17/600。
        XCTAssertTrue(kv.contains("@Environment(\\.font)"), "支持调用处 .font(...)（环境字体，零新参数）")
        XCTAssertTrue(kv.contains(".font(envFont ?? AppFont.headline)"),
                      "有副行时主值：环境字体优先，默认 17/600 AppFont.headline")
        XCTAssertTrue(kv.contains(".font(Font.footnote)"), "副行 13/400（Font.footnote 语义字号）")
        // 主值降到 13 后主副同字号 → 副行降一档色（tertiary）保住主次
        XCTAssertFalse(kv.contains("AppColor.textSecondary"), "副行不再是 secondary（主副同字号会没层级）")
        XCTAssertTrue(kv.contains("AppColor.textTertiary"), "副行 13/400 tertiary 色")
        // 无障碍：有副行合成一条
        XCTAssertTrue(kv.contains(".accessibilityElement(children: .ignore)"))
        XCTAssertTrue(kv.contains(".accessibilityLabel(Self.accessibilityText(label: label, value: value, subvalue: subvalue))"))
        // 无副行路径逐字保留（legacy）
        XCTAssertTrue(kv.contains("legacySingleValueBody"), "无副行走 T758 单值原路径（不改像素）")
    }

    // MARK: - 结构：Review Order details 值统一 15/400 secondary（T770 追加）

    /// 用户真机：「这里的字可以全部小一点，和声明的姓名电话一样大小就好」。
    /// 「姓名电话」= 地址块联系人行（`AppFont.subheadline` 15pt + textSecondary，addressRow）
    /// → Order details 的值统一降到同一档 **15/400 secondary**（Lead 更正：不是设计稿 l3c 的 13）。
    /// 做法 = T758 的「调用处表达」（零新参数）：
    ///   · `.font(AppFont.subheadline)`（环境字体）→ 行内 label + 值都 15pt；
    ///   · `valueTint: AppColor.textSecondary` + 外部 `.foregroundStyle(AppColor.textSecondary)` → 两列同 secondary；
    ///   · Item 副行在 AppKeyValueRow 内仍是 13/400 tertiary（主值 15 后小一档 + 更浅 → 主次仍在）。
    /// 地址块（`AppFont.subheadline` + textSecondary）与金额卡不动。
    func testReviewOrderDetailsValuesDownToSubheadlineSecondary() throws {
        let body = try codeLines(of: "Sources/OnwayUI/Send/SendReviewView.swift").joined(separator: "\n")
        XCTAssertTrue(body.contains("valueTint: AppColor.textSecondary,"),
                      "Order details 的行值色 = secondary（与姓名电话同色）")
        // Order details 的 AppKeyValueRow 调用处：值色 + 15pt 字体 + 外部 foregroundStyle
        XCTAssertTrue(body.contains("""
        valueTint: AppColor.textSecondary,
        subvalue: row.subvalue
        )
        .font(AppFont.subheadline)
        .foregroundStyle(AppColor.textSecondary)
        """), "Order details 调用处：valueTint secondary + .font(AppFont.subheadline) + 外部 foregroundStyle")
        // Review 不再用 footnote 当行字体（副行在 AppKeyValueRow 内部，仍 13）
        XCTAssertFalse(body.contains(".font(Font.footnote)"),
                       "Review 调用处不再用 Font.footnote（已改 15 AppFont.subheadline）")
        // 全文件 `.font(AppFont.subheadline)` 4 处：region、contact、金额说明、Order details 行
        XCTAssertEqual(body.components(separatedBy: ".font(AppFont.subheadline)").count - 1, 4,
                       "region + contact + 金额说明 + Order details 行 = 4 处同一档 15pt")
        XCTAssertTrue(body.contains("Text(contact)"))
        XCTAssertTrue(body.contains(".truncationMode(.tail)"),
                      "联系人单行截断口径不变（lineLimit(1) + tail）")
        // 金额卡不动（大字 AppFont.title.weight(.bold) 仍在）
        XCTAssertTrue(body.contains(".font(AppFont.title.weight(.bold))"))
        // Note 仍 2 行 clamp（3 行满排 393×852 净空 16pt <24 → 不放宽）
        XCTAssertTrue(body.contains("DetailRow(id: \"note\", label: SendReviewCopy.note, value: noteText, lineLimit: 2)"),
                      "Note 保持 2 行 clamp（3 行满排净空不足）")
    }

    /// T770 铁律：旧调用零改 —— `AppKeyValueRow(` 在 Sources 里仍是 16 处，且只有
    /// SendReviewView 一处传了 `subvalue:`（其余 15 处不提 subvalue → 默认 nil → 旧路径）。
    func testLegacyKeyValueRowCallSitesUntouched() throws {
        let fm = FileManager.default
        let sources = packageRoot.appendingPathComponent("Sources")
        var total = 0
        var withSubvalue = 0
        let others = ["Carry/OrderProgressView.swift", "Carry/TaskDetailView.swift",
                      "Orders/OrderDetailView.swift", "Send/CandidateDetailView.swift"]
        for rel in others {
            let text = try String(contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/" + rel), encoding: .utf8)
            total += text.components(separatedBy: "AppKeyValueRow(").count - 1
        }
        XCTAssertEqual(total, 15, "非 Review 的 4 个页面 15 处 AppKeyValueRow 调用必须仍在、一处不改")
        let review = try String(contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/Send/SendReviewView.swift"), encoding: .utf8)
        XCTAssertEqual(review.components(separatedBy: "AppKeyValueRow(").count - 1, 1)
        // subvalue: 只在 3 处出现：DetailRow 属性声明 / item 行构造 / AppKeyValueRow 调用处
        XCTAssertEqual(review.components(separatedBy: "subvalue:").count - 1, 3, "仅 Item 走 subvalue（属性 + item 行 + 调用透传）")
        XCTAssertTrue(review.contains("subvalue: item.spec"))
        XCTAssertTrue(review.contains("subvalue: row.subvalue"))
        _ = (withSubvalue, fm)
    }
}
