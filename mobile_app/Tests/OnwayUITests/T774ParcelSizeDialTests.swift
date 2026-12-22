// OnwayUITests —— T774：Parcel 尺寸选择回主表（T767 设计稿 03 帧）
//
// 看守三件事（像素在 `SendParcelSnapshotTests` / `SnapshotCoverageTests`）：
//   1. 64pt 圆钮：选中底 `AppColor.primaryContainerSoft`（T773 已合并，直接用 token）、
//      1.5pt **内**描边（strokeBorder，不越出圆外）、读屏 label 含「尺寸 + 范围」。
//   2. Item type / Weight 胶囊：选中 brand-soft 底 + 内描边 + primary 字；Item type 五枚带图标。
//   3. Sender Parcel 主表恢复内联（T763 收进 sheet 的方向被 T774 撤回）：
//      Size → Item type → Weight → Quantity → Note 直接在主表；三张选择 sheet 删除。

import XCTest
@testable import OnwayUI

final class T774ParcelSizeDialTests: XCTestCase {

    // MARK: - 工程路径（不依赖当前工作目录）

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    private func rawText(of relativePath: String) throws -> String {
        try String(
            contentsOf: packageRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func codeLines(of relativePath: String) throws -> [String] {
        try rawText(of: relativePath)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }

    private func slice(_ lines: [String], from start: String, to end: String) -> [String] {
        func isDeclaration(_ rawLine: String, _ marker: String) -> Bool {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix(marker) else { return false }
            let rest = line.dropFirst(marker.count)
            return rest.hasPrefix(":") || rest.hasPrefix("(") || rest.hasPrefix(" ")
                || rest.hasPrefix("{") || rest.isEmpty
        }
        guard let startIndex = lines.firstIndex(where: { isDeclaration($0, start) }),
              let endIndex = lines.firstIndex(where: { isDeclaration($0, end) }),
              endIndex > startIndex else { return [] }
        return Array(lines[startIndex..<endIndex])
    }

    private let pagePath = "Sources/OnwayUI/Send/SendParcelView.swift"
    private let parcelOptionsPath = "Sources/OnwayUIKit/Primitives/AppParcelOptions.swift"

    // MARK: - 1. Size 圆钮（T767 CSS：.sz / .sz.on）

    /// 64pt 圆钮：选中底用 `AppColor.primaryContainerSoft`（T773 token），描边 1.5pt 内描边
    /// （`strokeBorder`，不再用居中 `stroke` 让半幅越出圆外）。
    func testSizeButtonUsesBrandSoftFillAndInsetStroke() throws {
        let lines = try codeLines(of: parcelOptionsPath)
        let block = slice(lines, from: "private func sizeButton", to: "private var customDimensionsFields")
        XCTAssertFalse(block.isEmpty, "找不到 sizeButton")

        XCTAssertTrue(
            block.contains { $0.contains(".fill(isSelected ? AppColor.primaryContainerSoft : AppColor.segmentTrack)") },
            "选中底必须是 AppColor.primaryContainerSoft（T773 token；未选 segmentTrack）"
        )
        XCTAssertTrue(
            block.contains { $0.contains(".strokeBorder(AppColor.primary, lineWidth: 1.5)") },
            "选中描边必须是 1.5pt 内描边（strokeBorder）"
        )
        XCTAssertFalse(
            block.contains { $0.contains(".stroke(AppColor.primary") },
            "不得再用居中 stroke（1.5pt 半幅画在圆外，与 inset box-shadow 不符）"
        )
        XCTAssertFalse(
            block.contains { line in
                // 精确排除 AppColor.primaryContainer（10% alpha 混色），但允许 primaryContainerSoft。
                guard let r = line.range(of: "AppColor.primaryContainer") else { return false }
                let after = line[r.upperBound...]
                return !after.hasPrefix("Soft")
            },
            "选中底不得退回 AppColor.primaryContainer（10% alpha 混色 ≠ primaryContainerSoft #E6F2F0）"
        )

        // 规格锚点：64×64 圆 + 两行（17/700 上行、11/500 下行）+ 行距 1pt。
        XCTAssertTrue(block.contains { $0.contains(".frame(width: 64, height: 64)") })
        XCTAssertTrue(block.contains { $0.contains(".font(AppFont.body.weight(.bold))") })
        XCTAssertTrue(block.contains { $0.contains(".font(AppFont.captionSmall.weight(.medium))") })
        XCTAssertTrue(block.contains { $0.contains("VStack(spacing: 1)") })

        // T773 已合并：不得再有局部硬编码色，必须用主干 token（硬编码会触发门禁）。
        let raw = try rawText(of: parcelOptionsPath)
        XCTAssertFalse(raw.contains("brandSoftFill"), "T773 已合并，不得再有局部 brandSoftFill 常量")
        XCTAssertFalse(raw.contains("TODO(T773)"), "T773 已合并，TODO 应已清除")
        XCTAssertFalse(raw.contains("0xE6 / 255"), "不得硬编码颜色值（改用 AppColor.primaryContainerSoft）")
        XCTAssertTrue(raw.contains("AppColor.primaryContainerSoft"), "选中底必须用主干 token AppColor.primaryContainerSoft")
    }

    /// 读屏：rawValue 含「尺寸 + 范围」（如 `Size M, ≤50cm`），选中态 `.isSelected` + `.isButton`。
    func testSizeButtonAccessibilityLabelCarriesSizePrefixAndSelectedTrait() throws {
        let lines = try codeLines(of: parcelOptionsPath)
        let block = slice(lines, from: "private func sizeButton", to: "private var customDimensionsFields")
        XCTAssertTrue(
            block.contains {
                $0.contains("L10n.text(\"send.parcel.size.label\")")
                    && $0.contains("item.shortLabel")
                    && $0.contains("item.captionKey")
            },
            "圆钮无障碍 label 必须含尺寸（Size）前缀 + 档位 + 范围"
        )
        XCTAssertTrue(
            block.contains { $0.contains(".accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)") },
            "选中圆钮必须带 .isSelected，未选仍是 .isButton"
        )
        // 两行文字在同一个 Button label 内，合起来就是「Size M, ≤50cm」。
        XCTAssertFalse(
            block.contains { $0.contains(".accessibilityLabel(\"\\(item.shortLabel) \\(L10n.text(item.captionKey))\")") },
            "不得退回旧的裸字母 label（\"M ≤50cm\"）"
        )
    }

    /// 设计稿 03 帧圆钮下没有回显/占位文案行（旧 `sizeEcho` 整段去掉，不留占位文字挤长版式）。
    func testSizeEchoRemoved() throws {
        let raw = try rawText(of: parcelOptionsPath)
        XCTAssertFalse(raw.contains("sizeEcho"), "旧回显/占位行 sizeEcho 已按 T767 03 帧删除")
        XCTAssertFalse(raw.contains("send.parcel.size.unselected.echo"), "未选占位说明不再渲染")
        XCTAssertFalse(raw.contains("echoText("), "回显拼串函数不应残留")
    }

    // MARK: - 2. 胶囊 chip（T767 CSS：.cap / .cap.on）

    /// chip：选中 brand-soft 底 + 1.5 内描边 + primary 字（选中 600 / 未选 500）；
    /// Item type 五枚带图标（`kindSymbol` 映射 AppIcon.Cargo），Weight 不带。
    func testChipsFollowBrandSoftAndItemTypeIcons() throws {
        let lines = try codeLines(of: parcelOptionsPath)
        let chip = slice(lines, from: "private func chipLabel", to: "private var customWeightField")
        XCTAssertFalse(chip.isEmpty, "找不到 chipLabel")
        XCTAssertTrue(
            chip.contains { $0.contains(".fill(isSelected ? AppColor.primaryContainerSoft : AppColor.segmentTrack)") },
            "chip 选中底必须是 AppColor.primaryContainerSoft"
        )
        XCTAssertTrue(
            chip.contains { $0.contains(".strokeBorder(AppColor.primary, lineWidth: 1.5)") },
            "chip 选中描边必须 1.5pt 内描边"
        )
        XCTAssertTrue(chip.contains { $0.contains("if let symbol") }, "chipLabel 须支持可选前置图标")
        XCTAssertTrue(chip.contains { $0.contains("Image(systemName: symbol)") })
        XCTAssertTrue(chip.contains { $0.contains("AppFont.subheadline.weight(.semibold)") }, "选中 600")
        XCTAssertTrue(chip.contains { $0.contains("AppFont.subheadline.weight(.medium)") }, "未选 500")
        XCTAssertTrue(chip.contains { $0.contains(".frame(minHeight: 36)") }, "chip 高 36")

        let mapping = slice(lines, from: "private func kindSymbol", to: "private func kindChip")
        XCTAssertFalse(mapping.isEmpty, "找不到 kindSymbol")
        for key in ["AppIcon.Cargo.documents", "AppIcon.Cargo.parcel", "AppIcon.Cargo.fragile", "AppIcon.Cargo.box"] {
            XCTAssertTrue(mapping.contains { $0.contains(key) }, "kindSymbol 缺 \(key)")
        }
        XCTAssertTrue(
            lines.contains {
                $0.contains("chipLabel(L10n.text(\"send.parcel.kind.\\(raw)\"), isSelected: isSelected, symbol: kindSymbol(raw))")
            },
            "五枚 Item type chip 都要接图标"
        )
        // Weight chip 不带图标：仍调两参 chipLabel（symbol 默认 nil）。
        let weight = slice(lines, from: "private func weightChip", to: "private var customWeightChip")
        XCTAssertTrue(
            weight.contains { $0.contains("chipLabel(L10n.text(item.titleKey), isSelected: isSelected)") },
            "Weight chip 不加图标（设计帧只有 Item type 带图标）"
        )
    }

    /// 段标题星号品牌色（设计 `.lbl2 i{color:var(--brand)}`）；数量数字 17/700。
    func testSectionAsteriskAndQuantityTypography() throws {
        let lines = try codeLines(of: parcelOptionsPath)
        let label = slice(lines, from: "private func sectionLabel", to: "private func quantitySection")
        XCTAssertTrue(label.contains { $0.contains("AppColor.primary") }, "段标题 * 应为品牌色")
        XCTAssertFalse(label.contains { $0.contains("AppColor.danger") }, "段标题 * 不再是 danger 红")

        let quantity = slice(lines, from: "private func quantitySection", to: "static let minQuantity")
        XCTAssertTrue(quantity.contains { $0.contains(".font(AppFont.body.weight(.bold))") }, "数量值 17/700")
        XCTAssertTrue(quantity.contains { $0.contains("Capsule(style: .continuous)") }, "数量步进器白色胶囊壳")
    }

    // MARK: - 3. Sender Parcel 主表内联（撤回 T763 的 sheet 方向）

    /// 主表：AppStepBar → SendParcelOptions（Size → Item type → Weight → Quantity → Note）；T956 起无 caption 行。
    /// T763 的 5 行 LabeledContent + 三张 sheet 全部撤掉（`SendParcelSheets.swift` 删除）。
    func testSenderParcelTableIsInlineAgainNotSheets() throws {
        let page = try codeLines(of: pagePath)
        XCTAssertTrue(
            page.contains { $0.contains("SendParcelOptions(") },
            "Parcel 主表内联 Send 专用选项组件（T956：AppParcelOptions 的 Send 本地变体）"
        )
        XCTAssertTrue(
            page.contains { $0.contains("sectionOrder: [.size, .kind, .weight]") },
            "段序按 03 帧：Size → Item type → Weight"
        )
        XCTAssertTrue(
            page.contains { $0.contains("kindOrder: [\"documents\", \"parcel\", \"fragile\", \"box\", \"other\"]") },
            "Item type 胶囊序按 03 帧：Documents / Parcel / Fragile / Box / Other"
        )
        for wiring in ["quantity: $quantity", "note: $note", "onTapNote: onTapNote"] {
            XCTAssertTrue(page.contains { $0.contains(wiring) }, "主表内联必须接上 \(wiring)")
        }
        for banned in [
            "AppInsetGroupedSection", "SendParcelSizeSheet", "SendParcelItemTypeSheet",
            "SendParcelWeightSheet", "isSizeSheetPresented", "isItemTypeSheetPresented",
            "isWeightSheetPresented", "hasCommittedSelection",
        ] {
            XCTAssertFalse(
                page.contains { $0.contains(banned) },
                "T774：Parcel 主表已回内联，不应残留 \(banned)"
            )
        }

        let sheetsPath = packageRoot.appendingPathComponent("Sources/OnwayUI/Send/SendParcelSheets.swift")
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: sheetsPath.path),
            "T763 新增的三张选择 sheet 文件已随 T774 退回内联删除"
        )

        // 圆钮处说明句下面紧接 AppParcelOptions（caption 在主表顶部）。
        // 03 帧：进 Next 流程后 TabBar 消失（推入页无底栏）；不隐藏时 TabBar 压住 footer 的 Next。
        // T1109：HidesTabBarOnPush 现为真实内省实现（无动画锁 UITabBarController.tabBar）。
        XCTAssertTrue(
            page.contains { $0.contains(".modifier(HidesTabBarOnPush())") },
            "T774：Parcel 推入页必须挂 HidesTabBarOnPush（T767 03 帧全屏无底栏）"
        )

        // T956（设计 07）：自动 caption 行已删除（进度条后直接「尺寸 *」）；选项组紧随其后。
        let captionIndex = page.firstIndex { $0.contains("Text(SendParcelCopy.caption)") }
        let optionsIndex = page.firstIndex { $0.contains("SendParcelOptions(") }
        XCTAssertNil(captionIndex, "T956：设计 07 不得再渲染 caption 行")
        XCTAssertNotNil(optionsIndex, "SendParcelOptions 选项组必须存在")
    }
}
