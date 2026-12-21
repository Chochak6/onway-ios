import XCTest

/// T861 · 寄件三步玻璃化（`SendParcelView` / `SendTimeView` / `SendReviewView`）结构断言。
///
/// 只钉「玻璃化后仍然成立」的结构事实：三页走 `SendGlassScreen`（AppGlassCanvas + ScrollView +
/// AppGlassPageHeader / 玻璃 footer）、控件传 `glass: true`、图标走 `AppGlyphView`、不再写旧 AppColor /
/// Image(systemName:)；交互/校验/文案继续由既有 `SendParcelStructureTests` / `SendReviewTests` 等看守。
final class T861SendGlassTests: XCTestCase {

    private func packageRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: packageRoot().appendingPathComponent(relativePath), encoding: .utf8)
    }

    /// 去整行注释后的代码行（`//`、`///` 行不算代码）。
    private func codeLines(_ relativePath: String) throws -> [String] {
        try source(relativePath)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }

    private let parcel = "Sources/OnwayUI/Send/SendParcelView.swift"
    private let time = "Sources/OnwayUI/Send/SendTimeView.swift"
    private let review = "Sources/OnwayUI/Send/SendReviewView.swift"

    // MARK: - 外壳与页头

    func testSendGlassScaffoldAndPageHeaders() throws {
        let parcelLines = try codeLines(parcel)
        let timeLines = try codeLines(time)
        let reviewLines = try codeLines(review)

        // 共用外壳：画布 + 滚动 + 玻璃页头 + safeAreaInset footer（T840 同款 offset 钉底）。
        XCTAssertTrue(parcelLines.contains { $0.contains("struct SendGlassScreen<Content: View, Footer: View>: View") },
                      "SendGlassScreen 玻璃外壳必须存在")
        XCTAssertTrue(parcelLines.contains { $0.contains("AppGlassCanvas()") }, "玻璃页必须铺 AppGlassCanvas")
        XCTAssertTrue(parcelLines.contains { $0.contains("ScrollView { stack }") }, "内容必须在 ScrollView 里")
        XCTAssertTrue(parcelLines.contains { $0.contains("AppGlassPageHeader(") }, "页头必须走 AppGlassPageHeader")
        XCTAssertTrue(parcelLines.contains { $0.contains(".safeAreaInset(edge: .bottom") }, "footer 必须走 safeAreaInset 让内容避让")
        XCTAssertTrue(parcelLines.contains { $0.contains(".offset(y: footerKeyboardOffset)") }, "T840 口径：footer 视觉钉底")
        XCTAssertTrue(parcelLines.contains { $0.contains(".scrollDismissesKeyboard(.interactively)") }, "下拉收键盘保留")
        XCTAssertFalse(parcelLines.contains { $0.contains(".ignoresSafeArea(.keyboard") }, "根不得忽略键盘（T840）")

        // B1 / B3 用玻璃页头 + 步骤信息（第 1/3、2/3 步）。
        XCTAssertTrue(parcelLines.contains { $0.contains("SendGlassScreen(") }, "SendParcelView 走 SendGlassScreen")
        XCTAssertTrue(parcelLines.contains { $0.contains("step: AppGlassPageStep(current: 1, total: 3)") }, "Step1 是第 1/3 步")
        XCTAssertTrue(timeLines.contains { $0.contains("step: AppGlassPageStep(current: 2, total: 3)") }, "Step2 是第 2/3 步")
        XCTAssertTrue(timeLines.contains { $0.contains("SendGlassScreen(") }, "SendTimeView 走 SendGlassScreen")
        XCTAssertTrue(parcelLines.contains { $0.contains("backLabel: L10n.text(\"map.picker.back\")") }
            || timeLines.contains { $0.contains("backLabel: L10n.text(\"map.picker.back\")") },
                      "返回圆钮读屏走已入库本地化文案")

        // B4：玻璃壳 + 自绘居中 inline 玻璃页头（返回圆钮 + 标题），不是 AppGlassPageHeader 大标题。
        XCTAssertTrue(reviewLines.contains { $0.contains("SendGlassScreen(") }, "SendReviewView 走 SendGlassScreen")
        XCTAssertTrue(reviewLines.contains { $0.contains("showsHeader: false") }, "核对页不用 AppGlassPageHeader")
        XCTAssertTrue(reviewLines.contains { $0.contains("private var reviewInlineHeader: some View") }, "核对页自绘 inline 页头")
        // T1011（用户指令）：左上角返回改用 iOS 原生导航栏返回按钮，不再自绘玻璃圆钮。
        XCTAssertFalse(reviewLines.contains { $0.contains("AppGlassBackButton(") },
                       "inline 页头不得再自绘返回圆钮（改系统原生返回）")

        // 三页都不再走旧 AppScreen 系统 chrome。
        for (name, lines) in [("SendParcelView", parcelLines), ("SendTimeView", timeLines), ("SendReviewView", reviewLines)] {
            XCTAssertFalse(lines.contains { $0.contains("AppScreen(") }, "\(name) 不应再走旧 AppScreen")
        }
    }

    // MARK: - B1 包裹：glass 传参

    func testSendParcelGlassWiring() throws {
        let lines = try codeLines(parcel)
        XCTAssertTrue(lines.contains { $0.contains("SendParcelOptions(") }, "B1 走 Send 专用 SendParcelOptions（T956，AppParcelOptions 的 Send 本地变体）")
        XCTAssertTrue(lines.contains { $0.contains("glass: true") }, "AppParcelOptions / AppButton 必须传 glass: true")
        XCTAssertTrue(lines.contains { $0.contains("AppButton(SendParcelCopy.nextTitle, isEnabled: isNextEnabled, glass: true)") },
                      "B1 footer 主按钮走玻璃 AppButton 且仍接校验")
        XCTAssertTrue(lines.contains { $0.contains("AppGlyphView(.info") }, "B1 禁用提示图标走 AppGlyphView")
        // 段序 / 胶囊序覆盖值保持（组件默认仍旧给其它调用）。
        for token in [
            "quantity: $quantity",
            "note: $note",
            "sectionOrder: [.size, .kind, .weight]",
            "kindOrder: [\"documents\", \"parcel\", \"fragile\", \"box\", \"other\"]",
        ] {
            XCTAssertTrue(lines.contains { $0.contains(token) }, "B1 仍须传 \(token)")
        }
    }

    // MARK: - B3 时间：glass 传参

    func testSendTimeGlassWiring() throws {
        let lines = try codeLines(time)
        // T1028：分段已改原生（无 glass 参数）；日期/按钮等控件仍传 glass: true。
        XCTAssertTrue(lines.contains { $0.contains("glass: true") }, "日期等控件传 glass: true")
        XCTAssertTrue(lines.contains { $0.contains("CardContainer(glass: .glass)") }, "日期卡走玻璃 CardContainer(.glass)")
        // T1028：模式分段改原生 Picker(.segmented)（Hybrid 预览 C），不再是 AppSegmentedControl。
        XCTAssertTrue(lines.contains { $0.contains(".pickerStyle(.segmented)") }, "模式分段仍在（原生）")
        XCTAssertFalse(lines.contains { $0.contains("AppSegmentedControl(") }, "T1028 后不再用自绘分段")
        XCTAssertTrue(lines.contains { $0.contains("AppDatePicker(") }, "日期仍走 AppDatePicker")
        XCTAssertTrue(lines.contains { $0.contains("AppButton(SendTimeCopy.next, style: .primary, isEnabled: isNextEnabled, glass: true)") },
                      "B3 footer「继续」走玻璃 AppButton 且仍接校验")
        // 三个 AppDatePicker（exact / earliest / latest）都必须带 glass: true。
        let datePickerLines = lines.filter { $0.contains("AppDatePicker(") }
        XCTAssertEqual(datePickerLines.count, 3, "exact / earliest / latest 三处 AppDatePicker")
        let glassDateCount = lines.filter { $0.contains("glass: true") }.count
        // T1028：分段改原生后少一处 glass 传参 → CardContainer(1) + pickers(3) + nextButton(1) = 5。
        XCTAssertGreaterThanOrEqual(glassDateCount, 5, "CardContainer(1) + pickers(3) + nextButton(1) 的玻璃传参")
    }

    // MARK: - B4 核对：玻璃卡 / 图标 / 金额

    func testSendReviewGlassWiring() throws {
        let lines = try codeLines(review)
        XCTAssertTrue(lines.contains { $0.contains("private var mainCard: some View") }, "主卡仍在（一张主卡 + 金额卡）")
        XCTAssertTrue(lines.contains { $0.contains("glassSurface(.glass, radius: AppGlassRadius.card)") }, "主卡 / 金额卡走玻璃表面")
        XCTAssertEqual(lines.filter { $0.contains("glassSurface(.glass, radius: AppGlassRadius.card)") }.count, 2,
                       "两张玻璃卡都显式走 glassSurface(.glass, AppGlassRadius.card)")
        XCTAssertTrue(lines.contains { $0.contains("AppKeyValueRow(") }, "Order details 仍走 AppKeyValueRow")
        XCTAssertTrue(lines.contains { $0.contains("glass: true") }, "行值 / 金额圆钮传玻璃参数")
        XCTAssertTrue(lines.filter { $0.contains("AppIconButton(") && $0.contains("glass: true") }.count == 2,
                      "金额 − / + 两枚 AppIconButton 都走 glass: true")
        XCTAssertTrue(lines.contains { $0.contains("AppGlyphView(") }, "核对页图标走 AppGlyphView")
        XCTAssertTrue(lines.contains { $0.contains("AppFont.amountHero") }, "金额大字仍用集中字阶 token")
        XCTAssertTrue(lines.contains { $0.contains(".opacity(amountRM == nil ? 0.4 : 1)") }, "无推荐值圆钮压暗保留")
        XCTAssertTrue(lines.contains { $0.contains("SendReviewCopy.sectionOrder") }
            && lines.contains { $0.contains("SendReviewCopy.sectionAmount") },
                      "卡内小标题仍是 Order details / Recommended amount")
        XCTAssertTrue(lines.contains { $0.contains("AppFont.footnote.weight(.semibold)") }, "卡内小标题 13/600")
    }

    // MARK: - 旧视觉 token 清零

    func testNoLegacyPageColorOrSFSymbolImages() throws {
        for (name, path) in [("SendParcelView", parcel), ("SendTimeView", time), ("SendReviewView", review)] {
            let lines = try codeLines(path)
            XCTAssertFalse(lines.contains { $0.contains("AppColor.") }, "\(name) 不得残留旧 AppColor（玻璃页走 AppGlassColor）")
            XCTAssertFalse(lines.contains { $0.contains("Image(systemName:") }, "\(name) 不得裸 Image(systemName:)（图标走 AppGlyphView / AppKeyValueRow(glass:)）")
        }
    }
}
