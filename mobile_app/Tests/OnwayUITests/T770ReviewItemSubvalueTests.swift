import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayDomain
import OnwayUIKit

/// T770 → T772：Review Order details 按设计稿 `~/.dsh/evidence/T769/review/review-final-light.png`
/// 与 `t769_all.py` 的 `row_item()/row_note()/row_simple()` 1:1 重做：
///   · 每行行首 20pt 图标（cube / 文档 / box / clock）；
///   · Item 副行改 3 个 chip 胶囊（`M` / `3 kg` / `×2`）；
///   · 值回到 17/600，label 13/400 secondary；
///   · Note 可点 `More` 展开；
///   · 金额卡 hero 34/700 + `RM` 20/600 + 44pt 描边圆钮 + 13pt 说明。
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
        XCTAssertEqual(two.chips, ["M", "3 kg", "×2"], "副行 = 3 个 chip 胶囊（设计稿 row_item）")

        let one = SendReviewItemSpec.split(cargo: "Parcel · M · 3 kg", quantity: 1)
        XCTAssertEqual(one.name, "Parcel")
        XCTAssertEqual(one.chips, ["M", "3 kg"], "数量 1 不追加 ×1")

        let noSize = SendReviewItemSpec.split(cargo: "Small parcel · 2 kg", quantity: 1)
        XCTAssertEqual(noSize.name, "Small parcel")
        XCTAssertEqual(noSize.chips, ["2 kg"], "只有重量一段也成一个胶囊")

        let nameOnly = SendReviewItemSpec.split(cargo: "Parcel", quantity: 1)
        XCTAssertEqual(nameOnly.name, "Parcel")
        XCTAssertEqual(nameOnly.chips, [], "无规格段且数量 1 → 无 chip")

        let nameOnlyQty = SendReviewItemSpec.split(cargo: "Parcel", quantity: 3)
        XCTAssertEqual(nameOnlyQty.name, "Parcel")
        XCTAssertEqual(nameOnlyQty.chips, ["×3"], "无规格但有数量 → 只有一个 ×n 胶囊")

        for missing in [nil, "", "   "] as [String?] {
            let r = SendReviewItemSpec.split(cargo: missing, quantity: 2)
            XCTAssertEqual(r.name, "—", "缺货物值用既有占位 —，不编造")
            XCTAssertEqual(r.chips, [])
        }
        let messy = SendReviewItemSpec.split(cargo: "Parcel ·  · 3 kg", quantity: 1)
        XCTAssertEqual(messy.name, "Parcel")
        XCTAssertEqual(messy.chips, ["3 kg"])
    }

    // MARK: - 结构：每行图标 + Item chips + Note 可展开

    func testReviewRowsUseDesignSymbolsChipsAndExpandableNote() throws {
        let body = try codeLines(of: "Sources/OnwayUI/Send/SendReviewView.swift").joined(separator: "\n")
        XCTAssertTrue(body.contains("SendReviewItemSpec.split(cargo: cargoText, quantity: draft.quantity)"),
                      "detailRows 用 SendReviewItemSpec.split 拆 Item")
        XCTAssertTrue(body.contains("symbol: AppIcon.Field.parcel, chips: item.chips"),
                      "Item 行：cube 图标 + chips 胶囊")
        XCTAssertTrue(body.contains("symbol: AppIcon.Cargo.documents)"),
                      "Note 行：文档图标")
        XCTAssertTrue(body.contains("symbol: AppIcon.Cargo.box"),
                      "Send as 行：box 图标")
        XCTAssertTrue(body.contains("symbol: AppIcon.Field.clock"),
                      "Pickup 行：clock 图标")
        XCTAssertTrue(body.contains("symbol: row.symbol,") && body.contains("chips: row.chips"),
                      "AppKeyValueRow 调用处透传 symbol / chips")
        XCTAssertTrue(body.contains(".truncationMode(.tail)"),
                      "尾部省略显式写出")
        // Note 展开：可点 More（T804 起走 `AppPlainButton`，原生 Button + .plain）+ 状态切换
        XCTAssertTrue(body.contains("@State private var isNoteExpanded = false"),
                      "Note 展开态 @State")
        XCTAssertTrue(body.contains("isNoteExpanded.toggle()"),
                      "点击 More/Less 真的切换展开")
        XCTAssertTrue(body.contains("Text(isNoteExpanded ? \"Less\" : \"More\")"),
                      "折叠态 More、展开态 Less")
        XCTAssertTrue(body.contains("AppPlainButton(action: { isNoteExpanded.toggle() })"),
                      "More 可点：原生按钮 AppPlainButton（T804，不再用点击手势伪装）")
        XCTAssertTrue(body.contains(".lineLimit(isNoteExpanded ? nil : 2)"),
                      "展开后取消 2 行 clamp")
        XCTAssertTrue(body.contains(".accessibilityLabel(isNoteExpanded ? \"Less\" : \"More\")"),
                      "More/Less 的读屏文案保留（isButton 语义由原生 Button 给，不再手补）")
    }

    // MARK: - 结构：AppKeyValueRow 新签名（带默认值，旧 16 处零改）

    func testKeyValueRowAddsSymbolAndChipsWithDefaults() throws {
        let kv = try codeLines(of: "Sources/OnwayUIKit/Primitives/AppKeyValueRow.swift").joined(separator: "\n")
        XCTAssertTrue(kv.contains("subvalue: String? = nil"), "旧参数 subvalue 保留默认 nil")
        XCTAssertTrue(kv.contains("label: String,"), "旧参数 label 保留")
        XCTAssertTrue(kv.contains("value: String,"), "旧参数 value 保留")
        // T869：valueTint 改为 `Color? = nil`（additive 玻璃档需要按档取默认色）；
        // 旧档的默认色仍是 AppColor.textPrimary —— 下面这条同时钉住「旧档默认值不变」的语义。
        XCTAssertTrue(kv.contains("valueTint: Color? = nil"), "T869：valueTint 默认 nil（按档解析）")
        XCTAssertTrue(
            kv.contains("valueTint ?? (glass ? AppGlassColor.ink : AppColor.textPrimary)"),
            "旧档（glass=false）的 valueTint 默认值仍是 AppColor.textPrimary；玻璃档为 AppGlassColor.ink"
        )
        XCTAssertTrue(kv.contains("symbol: String? = nil"), "T772 新增 symbol（默认 nil → 旧路径）")
        XCTAssertTrue(kv.contains("chips: [String] = []"), "T772 新增 chips（默认空 → 旧路径）")
        // 设计稿行：20pt 图标 + label 13/400 secondary + 值 17/600
        XCTAssertTrue(kv.contains("Image(systemName: symbol)"), "行首 SF Symbol 图标")
        XCTAssertTrue(kv.contains(".font(AppFont.title)"), "图标 20pt（AppFont.title）")
        XCTAssertTrue(kv.contains(".font(AppFont.footnote)"), "label / chip 13pt footnote")
        XCTAssertTrue(kv.contains(".font(AppFont.headline)"), "值 17/600 headline（回设计稿）")
        XCTAssertTrue(kv.contains("Capsule(style: .continuous).fill(AppColor.segmentTrack)"),
                      "chip 胶囊：999 圆角 + segmentTrack 底")
        XCTAssertTrue(kv.contains(".padding(.horizontal, 9)"), "chip 左右内边距 9（设计稿 padding:0 9px）")
        XCTAssertTrue(kv.contains(".frame(height: 24)"), "chip 高 24（设计稿 height:24px）")
        XCTAssertTrue(kv.contains("HStack(spacing: 6)"), "chip 间距 6（设计稿 gap:6px）")
        // 旧路径保留
        XCTAssertTrue(kv.contains("@Environment(\\.font)"), "T770 环境字体仍在（legacy 路径）")
        XCTAssertTrue(kv.contains("legacySingleValueBody"), "无 symbol 走 T758 单值原路径")
        XCTAssertTrue(kv.contains("subvalueBody"), "无 symbol 有 subvalue 走 T770 副行路径")
        XCTAssertTrue(kv.contains(".accessibilityElement(children: .ignore)"))
        XCTAssertTrue(kv.contains("AppColor.textTertiary"), "副行 tertiary 色")
    }

    // MARK: - 结构：金额卡 hero（T772 第 4 项）

    func testReviewAmountCardUsesHeroAndDesignButtons() throws {
        let body = try codeLines(of: "Sources/OnwayUI/Send/SendReviewView.swift").joined(separator: "\n")
        XCTAssertTrue(body.contains("AppFont.amountHero"), "金额 34/700 hero 字号")
        XCTAssertTrue(body.contains("SendReviewCopy.sectionAmount"), "eyebrow Recommended amount 仍在")
        // T802：页面自造的 AmountStepButton 已下沉为 OnwayUIKit 的 AppIconButton
        // （原生 Button + .buttonStyle(.plain)，不再用 onTapGesture 绕 G-14）。
        XCTAssertTrue(body.contains("AppIconButton(symbol: \"minus\""), "− 圆钮（AppIconButton）")
        XCTAssertTrue(body.contains("AppIconButton(symbol: \"plus\""), "+ 圆钮（AppIconButton）")
        XCTAssertFalse(body.contains("AmountStepButton"), "T802：页面不得再留自造的圆钮组件")
        XCTAssertFalse(body.contains(".onTapGesture(perform: action)"), "T802：圆钮不得用 onTapGesture 伪装按钮")

        // 外观规格（44pt 圆 · primaryBorderSoft 描边 1.5pt · 原生 Button 底座）现在住在原语里。
        let iconButton = try codeLines(of: "Sources/OnwayUIKit/Primitives/AppIconButton.swift").joined(separator: "\n")
        XCTAssertTrue(iconButton.contains("AppColor.primaryBorderSoft"), "44pt 圆钮描边 primaryBorderSoft（--dim）")
        XCTAssertTrue(iconButton.contains("strokeBorder(AppColor.primaryBorderSoft, lineWidth: 1.5)"),
                      "圆钮 1.5pt 描边（设计稿 .rb）")
        XCTAssertTrue(iconButton.contains(".frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)"),
                      "圆钮 44pt 触控目标")
        XCTAssertTrue(iconButton.contains("Button(action: action)"), "T802：圆钮底座是原生 Button")
        XCTAssertTrue(iconButton.contains(".buttonStyle(.plain)"), "T802：原生 Button 用 .plain 样式")
        XCTAssertFalse(iconButton.contains("onTapGesture"), "T802：不许 onTapGesture 伪装按钮")

        XCTAssertTrue(body.contains("AppColor.footnote") == false)
        XCTAssertTrue(body.contains(".font(AppFont.footnote)"), "说明 13pt footnote")
    }

    /// T772 铁律：旧调用零改 —— 非 Review 的其他 15 处 `AppKeyValueRow(` 未动。
    func testLegacyKeyValueRowCallSitesUntouched() throws {
        let sources = packageRoot.appendingPathComponent("Sources")
        var total = 0
        let others = ["Carry/OrderProgressView.swift", "Carry/TaskDetailView.swift",
                      "Orders/OrderDetailView.swift", "Send/CandidateDetailView.swift"]
        for rel in others {
            let text = try String(contentsOf: sources.appendingPathComponent("OnwayUI/" + rel), encoding: .utf8)
            total += text.components(separatedBy: "AppKeyValueRow(").count - 1
        }
        // T960：CandidateDetailView 按设计 11 改为承运人资料自定义卡片（不再用 AppKeyValueRow），
        // 其余三页 14 处保持不变。
        XCTAssertEqual(total, 14, "非 Review 的其它三页 14 处 AppKeyValueRow 调用必须仍在、一处不改")
        let review = try String(contentsOf: sources.appendingPathComponent("OnwayUI/Send/SendReviewView.swift"), encoding: .utf8)
        XCTAssertEqual(review.components(separatedBy: "AppKeyValueRow(").count - 1, 1,
                       "Review 只一处 AppKeyValueRow（Item/Send as/Pickup 共用；Note 走可展开自绘行）")
    }
}
