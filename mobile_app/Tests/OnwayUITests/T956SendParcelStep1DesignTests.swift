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
}
