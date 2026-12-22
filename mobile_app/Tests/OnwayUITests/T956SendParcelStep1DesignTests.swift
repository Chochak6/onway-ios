import XCTest
@testable import OnwayDomain
@testable import OnwayUI
@testable import OnwayUIKit

/// T956（设计 07 · T950 P2）：寄件 Parcel Step1 三处对齐
/// 1) 进度条下不再渲染说明行（设计：进度条后直接「尺寸 *」）；
/// 2) 物品类型胶囊纯文字、无图标；
/// 3) 数量步进右侧显示「最少 1 件」。
/// 实现：AppParcelOptions（OnwayUIKit，共用 Carry 等）不动；Send 层新增本地变体 `SendParcelOptions`。
final class T956SendParcelStep1DesignTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: packageRoot.appendingPathComponent(path), encoding: .utf8)
    }

    func testCaptionLineRemovedFromParcelPage() throws {
        let page = try source("Sources/OnwayUI/Send/SendParcelView.swift")
        XCTAssertFalse(page.contains("Text(SendParcelCopy.caption)"),
                       "T956：设计 07 进度条后直接「尺寸 *」，不得再渲染说明行")
        XCTAssertTrue(page.contains("SendParcelOptions("),
                      "T956：Parcel 主表走 Send 本地 SendParcelOptions 变体")
        // 旧 key/常量保留（不删已有 L10n key，兼容 History/其它引用），但只作为定义存在、不再被视图使用。
        XCTAssertTrue(page.contains("public static var caption: String { L10n.text(\"send.parcel.caption\") }"),
                      "旧 caption 常量保留供兼容（不强制删除 key）")
    }

    func testKindChipsAreTextOnlyWithoutIcons() throws {
        let options = try source("Sources/OnwayUI/Send/SendParcelOptions.swift")
        XCTAssertTrue(options.contains("chipLabel(L10n.text(\"send.parcel.kind.\\(raw)\"), isSelected: isSelected)"),
                      "T956：物品类型胶囊必须纯文字（chipLabel 不传 symbol）")
        XCTAssertFalse(options.contains("symbol: kindSymbol(raw)"),
                       "T956：不得再为物品类型胶囊传图标 symbol")
        XCTAssertFalse(options.contains("private func kindSymbol"),
                       "T956：Send 变体不再需要 kindSymbol 映射")
        XCTAssertFalse(options.contains("AppIcon.Cargo."),
                       "T956：Send Parcel 物品类型不得出现 Cargo 图标")
        // 共用 AppParcelOptions（OnwayUIKit）保持原样，另一模块/其它调用方不受影响。
        let shared = try source("Sources/OnwayUIKit/Primitives/AppParcelOptions.swift")
        XCTAssertTrue(shared.contains("private func kindSymbol"),
                      "共用 AppParcelOptions 不应被改动（Carry 等仍用原组件）")
        XCTAssertTrue(shared.contains("symbol: kindSymbol(raw)"),
                      "共用 AppParcelOptions 的原有带图标胶囊保持")
    }

    func testQuantityStepperShowsMinimumOneHint() throws {
        let options = try source("Sources/OnwayUI/Send/SendParcelOptions.swift")
        let lines = options.components(separatedBy: "\n")
        guard let qStart = lines.firstIndex(where: { $0.contains("private func quantitySection") }),
              let qEnd = lines.firstIndex(where: { $0.contains("static let minQuantity") }),
              qEnd > qStart else {
            return XCTFail("找不到 quantitySection 切片")
        }
        let slice = lines[qStart..<qEnd].joined(separator: "\n")
        XCTAssertTrue(slice.contains("Text(SendParcelCopy.quantityMinimum)"),
                      "T956：数量步进右侧必须渲染「最少 1 件」说明")
        XCTAssertTrue(slice.contains(".appGlassType(.t13)"),
                      "T956：说明按设计字阶 t13")
        XCTAssertTrue(slice.contains(".foregroundStyle(AppGlassColor.ink2)"),
                      "T956：说明按设计颜色 ink2（浅深自适应）")
        XCTAssertTrue(slice.contains("Spacer(minLength: 0)"),
                      "T956：说明紧跟步进左侧对齐（不推右）")
        let minimum = SendParcelCopy.quantityMinimum
        XCTAssertFalse(minimum.isEmpty, "send.parcel.quantity.minimum 必须解析出文案")
        XCTAssertFalse(minimum.contains("send.parcel."), "不得回显 key 原文")
        XCTAssertEqual(minimum, L10n.text("send.parcel.quantity.minimum"))
        // 设计原文（zh-Hans catalog）核对：最少 1 件（不因英文 snapshot locale 而变）。
        let xc = try source("localization/pieces/send.xcstrings")
        XCTAssertTrue(xc.contains("\"send.parcel.quantity.minimum\""))
        XCTAssertTrue(xc.contains("最少 1 件"), "zh-Hans 译文必须是设计原文「最少 1 件」")
        XCTAssertTrue(xc.contains("Minimum 1 item"), "en 译文存在")
    }

    func testSendVariantStaysLocalToSendModule() throws {
        // 只改 OnwayUI/Send：UIKit 的 AppParcelOptions 与其它页面零改动（Send 变体只被 SendParcelView 使用）。
        let page = try source("Sources/OnwayUI/Send/SendParcelView.swift")
        XCTAssertTrue(page.contains("SendParcelOptions("), "SendParcelView 使用 Send 变体")
        let options = try source("Sources/OnwayUI/Send/SendParcelOptions.swift")
        XCTAssertTrue(options.contains("struct SendParcelOptions: View"), "Send 变体在 Send 目录内定义")
        XCTAssertFalse(options.contains("struct AppParcelOptions"), "不得重定义/遮蔽 UIKit 共用 AppParcelOptions")
    }

    // MARK: - T956 追加 3 项（T955 同轮 07 实测）

    func testWeightAcceptsPositiveDecimals() throws {
        // 1.5 / 2.5 / 3.0 有效；0 / 负值 / 非数字 / 超上限无效。
        for raw in ["1.5", "2.5", "3.0", "0.5", "500"] {
            XCTAssertNotNil(ParcelValidation.positiveKilograms(raw), "T956：正小数重量应合法：\(raw)")
        }
        for raw in ["0", "0.0", "-1", "-1.5", "abc", "", "500.01"] {
            XCTAssertNil(ParcelValidation.positiveKilograms(raw), "T956：非法重量应拒绝：\(raw)")
        }
        for raw in ["1.5", "2.5", "3.0", "0.5", "5"] {
            XCTAssertNil(ParcelValidation.weightError(raw), "T956：小数重量不应报错：\(raw)")
        }
        XCTAssertEqual(ParcelValidation.weightError("0")?.code, .tooShort)
        // T971：负数不是十进制字面量 → invalidFormat（tooShort 只给 0）。
        XCTAssertEqual(ParcelValidation.weightError("-1.5")?.code, .invalidFormat)
        XCTAssertEqual(ParcelValidation.weightError("500.01")?.code, .tooLong)
        XCTAssertEqual(ParcelValidation.weightError("abc")?.code, .invalidFormat)
        // 尺寸仍只接受整数（不被本次重量改动带偏）。
        XCTAssertNil(ParcelValidation.positiveCentimetres("2.5"), "T956：尺寸仍为整数语义")
        // 步进/草稿可用性走同一校验。
        XCTAssertTrue(ParcelValidation.isStepValid(
            dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
            weight: "2.5"
        ), "T956：尺寸合法 + 小数重量 2.5 → Step1 可继续")
        XCTAssertFalse(ParcelValidation.isStepValid(
            dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
            weight: "0"
        ), "T956：重量 0 仍禁用 Next")
    }

    func testCustomWeightPrefillClearsPresetAndQuantityDecrementDisabled() throws {
        let options = try source("Sources/OnwayUI/Send/SendParcelOptions.swift")
        // ② 点「自定义」若当前是预设值 → 清空输入框（不把旧值 3 留在框里变 32.5）。
        guard let customStart = options.range(of: "private var customWeightChip: some View {")?.lowerBound,
              let enterStart = options.range(of: "private func enterCustomWeight() {")?.lowerBound,
              let enterEnd = options.range(of: "private func selectWeightPreset", options: [], range: enterStart..<options.endIndex)?.lowerBound
                ?? options.range(of: "private static let kindRaws", options: [], range: enterStart..<options.endIndex)?.lowerBound
        else { return XCTFail("找不到 customWeightChip/enterCustomWeight 切片") }
        let customChipSlice = options[customStart..<enterStart]
        XCTAssertTrue(customChipSlice.contains("enterCustomWeight()"), "自定义 chip 必须走 enterCustomWeight()")
        let enterSlice = options[enterStart..<enterEnd]
        XCTAssertTrue(enterSlice.contains("weightCustomExpanded = true"))
        XCTAssertTrue(enterSlice.contains("ParcelWeightPreset.allCases.contains(where: { $0.kilogramsText == weightText })"),
                      "仅在当前值是预设旧值时清空")
        XCTAssertTrue(enterSlice.contains("weightText = \"\""), "清空预填 → 空框首键即替换，不拼接旧值")
        XCTAssertTrue(enterSlice.contains("selectedWeightPreset = nil"))
        XCTAssertTrue(options.contains("kind: .decimal"), "自定义重量输入用 decimal 键盘（支持小数点）")
        // ③ 数量=1 时减号 disabled/置灰；加号正常；触盒分发仍走 AppStepper 等价组件。
        guard let qStart = options.range(of: "private func quantitySection")?.lowerBound,
              let qEnd = options.range(of: "static let minQuantity", options: [], range: qStart..<options.endIndex)?.lowerBound
        else { return XCTFail("找不到 quantitySection 切片") }
        let qSlice = options[qStart..<qEnd]
        XCTAssertTrue(qSlice.contains("SendParcelStepper("), "T956：数量步进走 Send 变体（可单独禁用减号）")
        XCTAssertTrue(qSlice.contains("decreasesEnabled: current > Self.minQuantity"), "数量=1 时 decreasesEnabled=false")
        XCTAssertTrue(options.contains("let decreasesEnabled: Bool"))
        XCTAssertTrue(options.contains("foregroundStyle(disabled ? AppGlassColor.ink3 : AppGlassColor.teal)"),
                      "减号置灰：disabled 时 ink3，正常 teal")
        XCTAssertTrue(options.contains(".disabled(disabled)"), "disabled 态原生 Button 不可点（行为+读屏）")
        XCTAssertTrue(options.contains("private func glassStepButton"), "glass 步进圆钮（15pt glyph / 44 触盒）")
    }
}

/// T1129（批次 3 无障碍 + 批次 4 测试质量）的回归守卫。
///
/// ## 防的是什么
/// - `SendParcelOptions` 里的图形若没有隐藏，读屏会逐个念出符号名（如「text bubble」），
///   在表单里形成噪音；反过来，**带语义的图标不能盲目隐藏**，那会把信息一起删掉。
/// - catalog 结构测试在资源路径变化时曾用 `XCTSkip` 静默失效（保护假绿）。
final class T1129AccessibilityAndTestQualityTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: packageRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// 纯装饰的 fallback 图标必须隐藏。
    func testGlassGlyphFallbackIconIsHiddenFromAccessibility() throws {
        let options = try source("Sources/OnwayUI/Send/SendParcelOptions.swift")
        let start = try XCTUnwrap(options.range(of: "struct SendParcelGlassGlyph: View"))
        let body = options[start.lowerBound...]
        let end = try XCTUnwrap(body.range(of: "\n}\n"))
        let glyphBody = body[..<end.lowerBound]
        XCTAssertTrue(glyphBody.contains("Image(systemName: symbol)"), "fallback 仍用系统符号")
        XCTAssertTrue(
            glyphBody.contains(".accessibilityHidden(true)"),
            "纯装饰 fallback 图标必须 accessibilityHidden，否则读屏念出符号名"
        )
    }

    /// 圆形步进按钮：图标不单独朗读，但**按钮的语义标签必须保留**。
    func testClassicStepButtonIconHiddenButKeepsLabel() throws {
        let options = try source("Sources/OnwayUI/Send/SendParcelOptions.swift")
        let start = try XCTUnwrap(options.range(of: "private func classicStepButton("))
        let rest = options[start.lowerBound...]
        let end = try XCTUnwrap(rest.range(of: "\n    }\n"))
        let buttonBody = rest[..<end.lowerBound]
        XCTAssertTrue(
            buttonBody.contains(".accessibilityHidden(true)"),
            "按钮里的图标不应单独朗读"
        )
        XCTAssertTrue(
            buttonBody.contains(".accessibilityLabel(label)"),
            "带语义的按钮必须保留 accessibilityLabel（不能只 hidden 了事）"
        )
    }

    /// catalog 缺失时必须失败而不是跳过。
    func testCatalogLookupFailsInsteadOfSkipping() throws {
        let tests = try source("Tests/OnwayDataTests/AuthRepositoryLiveErrorTests.swift")
        let start = try XCTUnwrap(tests.range(of: "private static func catalogText(forKey key: String)"))
        let rest = tests[start.lowerBound...]
        let end = try XCTUnwrap(rest.range(of: "\n    }\n"))
        let helper = rest[..<end.lowerBound]
        XCTAssertFalse(helper.contains("XCTSkip"), "catalog 路径/解析失败不得静默跳过")
        XCTAssertTrue(helper.contains("XCTFail("), "找不到 catalog 必须让测试失败")
    }
}
