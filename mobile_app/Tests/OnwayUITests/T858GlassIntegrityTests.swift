import XCTest
import Foundation

/// T858 · 玻璃重设计 ② 表单类控件：additive 边界 + 规格结构断言。
///
/// 这里不拍图（像素由 `T858GlassControlsSnapshotTests` 的 light/dark 基线看守），
/// 只钉住几件「基线证明不了」的规矩：
///   1. 每个改动都带默认 `glass: false` / `glassLevel: nil`，旧调用不改也走旧外观；
///   2. 玻璃色/字阶/圆角来自 T857 的 AppGlass* token；图标走 AppGlyphView（经 AppGlassGlyph 桥）；
///   3. AppToggle 玻璃态用原生 Toggle + 自定义 ToggleStyle（避免系统 switch 黄条占位）；
///   4. **T841 修复**：AppDatePicker 不再用 `opacity(0.02)` 的隐形 DatePicker 吃点击 ——
///      整块值槽叠透明原生 Button → 弹原生 DatePicker 面板（graphical / wheel）。
final class T858GlassIntegrityTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ relative: String) throws -> String {
        try String(contentsOf: packageRoot.appendingPathComponent(relative), encoding: .utf8)
    }

    private func codeLines(_ relative: String) throws -> [String] {
        try source(relative)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { line in
                let t = line.trimmingCharacters(in: .whitespaces)
                return !t.hasPrefix("//") && !t.hasPrefix("/*") && !t.hasPrefix("*")
            }
    }

    // MARK: - 1. additive：每个玻璃开关默认关闭

    func testEveryGlassSwitchDefaultsToClassic() throws {
        let expectations: [(String, String)] = [
            ("Sources/OnwayUIKit/Primitives/AppButton.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Primitives/AppPlainButton.swift", "glassLevel: AppGlassLevel? = nil"),
            ("Sources/OnwayUIKit/Primitives/AppIconButton.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Primitives/AppTextField.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Primitives/AppSegmentedControl.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Primitives/AppToggle.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Primitives/AppDatePicker.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Primitives/AppChoiceGrid.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Primitives/AppParcelOptions.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Primitives/AppPicker.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Components/StatusChip.swift", "glass: Bool = false"),
            ("Sources/OnwayUIKit/Components/ServiceTypeBadge.swift", "glass: Bool = false"),
        ]
        for (file, needle) in expectations {
            let text = try source(file)
            XCTAssertTrue(text.contains(needle), "\(file) 的 glass 开关没有默认关闭（additive 边界）")
        }
    }

    // MARK: - 2. 玻璃 token + AppGlyphView

    func testGlassControlsUseGlassTokensAndGlyphBridge() throws {
        let files = [
            "Sources/OnwayUIKit/Primitives/AppGlassControls.swift",
            "Sources/OnwayUIKit/Primitives/AppButton.swift",
            "Sources/OnwayUIKit/Primitives/AppPlainButton.swift",
            "Sources/OnwayUIKit/Primitives/AppIconButton.swift",
            "Sources/OnwayUIKit/Primitives/AppTextField.swift",
            "Sources/OnwayUIKit/Primitives/AppSegmentedControl.swift",
            "Sources/OnwayUIKit/Primitives/AppToggle.swift",
            "Sources/OnwayUIKit/Primitives/AppDatePicker.swift",
            "Sources/OnwayUIKit/Primitives/AppChoiceGrid.swift",
            "Sources/OnwayUIKit/Primitives/AppParcelOptions.swift",
            "Sources/OnwayUIKit/Primitives/AppPicker.swift",
            "Sources/OnwayUIKit/Components/StatusChip.swift",
            "Sources/OnwayUIKit/Components/ServiceTypeBadge.swift",
        ]

        // AppGlassControls 是零件库：必须集中用 AppGlassColor / AppGlassLevel / AppGlassType / AppGlassRadius。
        let controls = try codeLines("Sources/OnwayUIKit/Primitives/AppGlassControls.swift").joined(separator: "\n")
        for token in ["AppGlassColor.", "AppGlassLevel.", "AppGlassRadius."] {
            XCTAssertTrue(controls.contains(token), "AppGlassControls 应使用 \(token)")
        }
        XCTAssertTrue(controls.contains("AppGlyphView("), "AppGlassControls 的 AppGlassGlyph 必须走 AppGlyphView")
        XCTAssertTrue(controls.contains("init?(symbolName: String)"), "旧 SF 符号名应能反查到 AppGlyph")
        XCTAssertTrue(controls.contains("ToggleStyle"), "玻璃开关应是原生 ToggleStyle")
        XCTAssertTrue(controls.contains("RoundedRectangle") && controls.contains("style: .continuous"))

        // 每个有视觉玻璃分支的文件都要真正读取 AppGlass* token（不能只加了个参数却不改外观）。
        let visualFiles: [(String, String)] = [
            ("Sources/OnwayUIKit/Primitives/AppButton.swift", "AppGlassColor"),
            ("Sources/OnwayUIKit/Primitives/AppPlainButton.swift", "glassSurface"),
            ("Sources/OnwayUIKit/Primitives/AppIconButton.swift", "AppGlyphView"),
            ("Sources/OnwayUIKit/Primitives/AppTextField.swift", "AppGlassColor"),
            ("Sources/OnwayUIKit/Primitives/AppSegmentedControl.swift", "AppGlassColor"),
            ("Sources/OnwayUIKit/Primitives/AppToggle.swift", "AppGlassSwitchToggleStyle"),
            ("Sources/OnwayUIKit/Primitives/AppDatePicker.swift", "AppGlyphView"),
            ("Sources/OnwayUIKit/Primitives/AppChoiceGrid.swift", "AppGlassColor"),
            ("Sources/OnwayUIKit/Primitives/AppParcelOptions.swift", "AppGlassColor"),
            ("Sources/OnwayUIKit/Primitives/AppPicker.swift", "AppGlassColor"),
            ("Sources/OnwayUIKit/Components/StatusChip.swift", "AppGlassGlyph"),
            ("Sources/OnwayUIKit/Components/ServiceTypeBadge.swift", "AppGlassGlyph"),
        ]
        for (file, needle) in visualFiles {
            let text = try codeLines(file).joined(separator: "\n")
            XCTAssertTrue(text.contains(needle), "\(file) 的玻璃分支没有用 \(needle)")
        }

        // 字阶：有文字的玻璃控件必须经 `.appGlassType(...)`（不吃旧 AppFont）。
        let typographyFiles = [
            "Sources/OnwayUIKit/Primitives/AppButton.swift",
            "Sources/OnwayUIKit/Primitives/AppTextField.swift",
            "Sources/OnwayUIKit/Primitives/AppSegmentedControl.swift",
            "Sources/OnwayUIKit/Primitives/AppToggle.swift",
            "Sources/OnwayUIKit/Primitives/AppDatePicker.swift",
            "Sources/OnwayUIKit/Primitives/AppChoiceGrid.swift",
            "Sources/OnwayUIKit/Primitives/AppParcelOptions.swift",
            "Sources/OnwayUIKit/Primitives/AppPicker.swift",
            "Sources/OnwayUIKit/Components/StatusChip.swift",
            "Sources/OnwayUIKit/Components/ServiceTypeBadge.swift",
        ]
        for file in typographyFiles {
            let text = try codeLines(file).joined(separator: "\n")
            XCTAssertTrue(text.contains(".appGlassType("), "\(file) 的玻璃分支必须用 AppGlassType 字阶")
        }

        // 所有玻璃控件源码不得写裸 RGB 色（硬编码 hex/Color(red:)）。
        for file in files {
            let text = try codeLines(file).joined(separator: "\n")
            XCTAssertFalse(text.contains("Color(red:"), "\(file) 不得写裸 RGB 色")
            XCTAssertFalse(text.contains("UIColor(red:"), "\(file) 不得写裸 RGB 色")
            XCTAssertFalse(text.contains("NSColor(srgbRed:"), "\(file) 不得写裸 RGB 色")
        }
    }

    // MARK: - 3. Toggle 玻璃态不用系统 switch（避免黄条占位基线）

    func testGlassToggleUsesNativeToggleWithCustomStyle() throws {
        let toggle = try codeLines("Sources/OnwayUIKit/Primitives/AppToggle.swift").joined(separator: "\n")
        XCTAssertTrue(toggle.contains("Toggle(isOn: $isOn)"), "玻璃开关仍由原生 Toggle 承载状态与无障碍")
        XCTAssertTrue(toggle.contains(".toggleStyle(AppGlassSwitchToggleStyle())"), "玻璃分支用自定义 ToggleStyle")
        XCTAssertTrue(toggle.contains(".toggleStyle(.switch)"), "旧分支的系统 switch 保留（默认外观不变）")
        XCTAssertTrue(toggle.contains("glassHorizontalLayout"), "横排玻璃开关存在")
        XCTAssertTrue(toggle.contains("glassVerticalLayout"), "AX3 竖排玻璃开关存在")

        // 旧系统 switch 在 ImageRenderer 下是黄条占位 → 所有 glass 基线必须 0 黄（由 Python 复核）；
        // 源码层钉住：AppGlassSwitchToggleStyle 不得用系统 SwitchToggleStyle。
        let controls = try codeLines("Sources/OnwayUIKit/Primitives/AppGlassControls.swift").joined(separator: "\n")
        XCTAssertFalse(controls.contains("SwitchToggleStyle()"), "玻璃样式不得退回系统 switch 渲染")
        XCTAssertTrue(controls.contains("configuration.isOn.toggle()"), "自定义 ToggleStyle 必须把点击写回绑定")
    }

    // MARK: - 4. T841：AppDatePicker 命中区修复

    /// T1012：弹层从 `.popover`（气泡，周围会露出底层表单文字/按钮边）改为系统模态 `.sheet`
    /// （不透明画布 + 原生 toolbar 标题/「完成」+ 系统 DatePicker）。T841 的「不靠隐形控件吃点击」
    /// 与「用系统 DatePicker 本体」两条不变。
    func testAppDatePickerHasNoInvisibleHitAreaAndUsesNativePickerSheet() throws {
        let code = try codeLines("Sources/OnwayUIKit/Primitives/AppDatePicker.swift").joined(separator: "\n")
        XCTAssertFalse(code.contains("opacity(0.02)"), "不得再靠 opacity(0.02) 的隐形 DatePicker 吃点击")
        XCTAssertFalse(code.contains("opacity(0.0"), "不得再用极低透明度的隐形控件")

        // 整块槽的原生命中区：原生 AppPlainButton（内部 Button + plain）→ presentPicker。
        XCTAssertTrue(code.contains("AppPlainButton(action: presentPicker)"), "整块值槽应由原生 AppPlainButton 触发")
        XCTAssertTrue(code.contains("showPicker = true"), "点击后应打开选择器面板")
        XCTAssertTrue(code.contains(".sheet(isPresented: $showPicker)"), "用系统模态 sheet 承载 DatePicker")
        XCTAssertFalse(code.contains(".popover(isPresented: $showPicker)"), "不得再用 popover（底层内容会从上沿/两侧透出）")
        XCTAssertFalse(code.contains(".presentationCompactAdaptation(.popover)"), "不再强制 popover 适配")
        XCTAssertTrue(code.contains(".presentationDetents([.large])"), "sheet 撑满，底层页面不可见")
        XCTAssertTrue(code.contains(".presentationDragIndicator(.visible)"), "抓手交给系统")
        XCTAssertTrue(code.contains("NavigationStack {"), "标题/完成走原生 toolbar")
        XCTAssertTrue(code.contains("ToolbarItem(placement: .confirmationAction)"), "「完成」在原生 toolbar")
        XCTAssertTrue(code.contains("AppGlassColor.canvas"), "sheet 底不透明")
        XCTAssertTrue(code.contains("styledNativePicker("), "面板必须用系统 DatePicker 本体")

        // 旧 compact DatePicker 只保留为布局占位：不可见、不可点、无读屏 —— 绝不是命中区。
        XCTAssertTrue(code.contains("datePickerControl"), "旧槽的几何占位保留，避免既有时间页布局漂移")
        XCTAssertTrue(code.contains(".hidden()"), "占位控件不可见（去鬼影）")
        XCTAssertTrue(code.contains(".allowsHitTesting(false)"), "占位控件不得吃点击")
        XCTAssertTrue(code.contains(".labelsHidden()"), "占位控件 label 隐藏")

        // 系统 picker 样式：iOS 上日期/日期时间用 graphical，纯时间用 wheel；不自绘日历/wheel。
        XCTAssertTrue(code.contains(".datePickerStyle(.graphical)"), "系统 graphical 日历用于日期/日期时间")
        XCTAssertTrue(code.contains(".datePickerStyle(.wheel)"), "系统 wheel 用于纯时间（iOS）")

        // 无手势伪装。
        let withoutComments = try codeLines("Sources/OnwayUIKit/Primitives/AppDatePicker.swift").joined(separator: "\n")
        XCTAssertFalse(withoutComments.contains("onTapGesture"), "不得用 onTapGesture 伪装命中区")
        XCTAssertTrue(code.contains("guard isEnabled else { return }"), "禁用态不得打开选择器")
        XCTAssertTrue(code.contains(".accessibilityLabel(label)"), "保留 a11y label")
        XCTAssertTrue(code.contains(".accessibilityValue(formattedValue)"), "保留 a11y value（读当前值）")
    }

    // MARK: - 5. glass 基线成对存在（light + dark）

    func testEveryGlassBaselineExistsInBothThemes() throws {
        let names = [
            "AppButton_glass_board", "AppPlainButton_glass_default", "AppTextField_glass_default",
            "AppSegmentedControl_glass_default", "AppToggle_glass_default", "AppDatePicker_glass_default",
            "AppChoiceGrid_glass_default", "AppStepper_glass_default", "AppParcelOptions_glass_default",
            "AppPicker_glass_default", "StatusChip_glass_default", "ServiceTypeBadge_glass_default",
        ]
        let dir = packageRoot.appendingPathComponent("Tests/OnwayUIKitTests/__Snapshots__")
        for name in names {
            for file in ["\(name).png", "\(name)_dark.png", "\(name).env.json", "\(name)_dark.env.json"] {
                XCTAssertTrue(
                    FileManager.default.fileExists(atPath: dir.appendingPathComponent(file).path),
                    "缺 glass 基线文件：\(file)"
                )
            }
        }
    }
}
