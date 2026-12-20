// OnwayUITests —— F-01 欢迎页（A1）的结构约束
//
// 这个文件看守的是**「页面接的是哪套组件、有没有绕过框架」**，不是像素。
// 像素由 `A1WelcomeSnapshotTests` 的两张基线看守；跳转行为由 T167 的集成测试看守。
//
// 这里补上两者之间那一层，三件事：
//   1. 只用 OnwayUIKit 组件（G-13 / G-14：不裸 Button / TextField、不自己画样式）
//   2. 图标取自 AppIcon（不写裸 SF Symbol 字符串——写错渲染成空白，编译器不管）
//   3. 文案走 L10n（不写字面量——写死的句子不会被翻译，也没有 key 可查）
//
// 第 2 条在本页尤其重要：设计图用的是 `shippingbox.and.arrow.backward`，
// 而 AppIcon 里没有登记这个名字。页面若直接写裸字符串，那么"图标对不对"
// 就只能靠人眼看截图；走 AppIcon 至少能被 `allSymbolNames` 的符号核对测试覆盖。

import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

final class A1WelcomeStructureTests: XCTestCase {

    // MARK: - 工程路径（不依赖当前工作目录）

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    private func source(_ relativePath: String) throws -> String {
        try String(
            contentsOf: packageRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    /// 去掉整行注释，只看会执行的代码。
    ///
    /// 必须去注释：本文件的注释里就写着 `Font.system(size:)`、`AppScreen`、
    /// `shippingbox.and.arrow.backward` 这些被禁的写法（用来解释为什么不用它们）。
    /// 不去注释就会把自己的说明当成违规。
    private func codeLines(of relativePath: String) throws -> [String] {
        try source(relativePath)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }

    private let viewPath = "Sources/OnwayUI/Auth/A1WelcomeView.swift"

    // MARK: - 页面拆两层（本项目的铁律）

    /// 内容层必须存在，且外壳必须**只**套 AppScreen、把内容委托出去。
    ///
    /// 为什么这条是硬的：`AppScreen` 的 body 是 `ScrollView`，
    /// `ImageRenderer` 不布局 scroll content —— 整页拍出来只剩背景，
    /// 门禁 G-16 判 0 张。拆出 Content 才拍得出基线。
    /// 若哪天有人把内容并回外壳，基线文件会一夜之间全变成纯背景，
    /// 而那两张图仍然"通过"——这是最难发现的一种退化。
    func testPageIsSplitIntoContentAndShell() throws {
        let lines = try codeLines(of: viewPath)

        XCTAssertTrue(
            lines.contains { $0.contains("public struct A1WelcomeContent: View") },
            "缺少内容层 A1WelcomeContent —— 它才是能离屏渲染、拍得出基线的那一层"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("public struct A1WelcomeView: View") },
            "缺少外壳 A1WelcomeView"
        )

        // 内容层里**不得**出现 AppScreen / ScrollView：出现即说明内容并回了外壳
        let contentBody = try structBody(named: "A1WelcomeContent")
        XCTAssertFalse(contentBody.isEmpty, "找不到 A1WelcomeContent 的结构体——类名变了就更新本测试")
        for forbidden in ["AppScreen(", "ScrollView"] {
            XCTAssertTrue(
                contentBody.allSatisfy { !$0.contains(forbidden) },
                "内容层出现了 \(forbidden) —— 它必须能离屏渲染，不能含滚动或导航容器"
            )
        }

        // 外壳必须真的把内容委托出去，而不是自己画一遍
        XCTAssertTrue(
            lines.contains { $0.contains("A1WelcomeContent(") },
            "外壳必须构造 A1WelcomeContent，否则委托是空的"
        )
    }

    /// 外壳**不得**传已被删除的 AppScreen 参数（2026-12-11 重做后签名只剩
    /// title/subtitle/showsBack/trailing/content/footer）。
    ///
    /// 这条防的是「照旧签名写、编译报错后随手删一个参数凑合」：
    /// 那种改法能过编译，但会把 `scrolls` / `keyboardPadding` 的旧语义
    /// 悄悄带回来。传了就是编译错误，这里提前把它变成一个说明清楚的断言。
    func testShellDoesNotUseRemovedAppScreenParameters() throws {
        let lines = try codeLines(of: viewPath)

        let removed = ["scrolls:", "titleDisplayMode:", "keyboardPadding:"]
        for parameter in removed {
            XCTAssertTrue(
                lines.allSatisfy { !$0.contains(parameter) },
                "传了 AppScreen 已删除的参数「\(parameter)」—— 2026-12-11 重做后它不存在，编译会失败"
            )
        }

        // A1 无固定底栏：不传 footer 闭包。传了会让两个按钮变成贴键盘的底栏，
        // 与设计图（按钮是内容的一部分、跟着品牌区居中）不一致。
        XCTAssertTrue(
            lines.allSatisfy { !$0.contains("footer:") },
            "欢迎页没有固定底栏，不应传 footer 闭包"
        )
    }

    // MARK: - G-13 / G-14：只用组件库原语

    /// 不得手搓样式，必须用 App 系列原语。
    func testUsesUIKitPrimitivesOnly() throws {
        let lines = try codeLines(of: viewPath)

        // 两个按钮都必须是 AppButton，且一主一次（设计图：Create an account 实心、
        // I already have one 描边）。风格写错在像素上很难看出，在源码上很好断言。
        XCTAssertEqual(
            lines.filter { $0.contains("AppButton(") }.count, 2,
            "欢迎页必须恰好两个 AppButton（开始使用 + 去登录）"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("AppPlainButton(") },
            "设计 01 的入口卡必须走 AppPlainButton 原语"
        )
        let cardCalls = lines.filter {
            $0.contains("entryCard(") && !$0.contains("private func entryCard(")
        }
        XCTAssertEqual(
            cardCalls.count, 2,
            "设计 01 必须有寄件/承运两张入口卡（entryCard 被调用两次）"
        )
        XCTAssertTrue(lines.contains { $0.contains("A1WelcomeCopy.sendTitle") })
        XCTAssertTrue(lines.contains { $0.contains("A1WelcomeCopy.carryTitle") })
        XCTAssertTrue(
            lines.contains { $0.contains("style: .primary") },
            "「Create an account」必须是主按钮"
        )
        // T859 玻璃重设计（pages/01-auth-welcome）：次级入口从旧描边胶囊改为
        // 主按钮下方一行 teal 文字链 —— 仍是 AppButton(.text)、仍走 glass 皮肤。
        XCTAssertTrue(
            lines.contains { $0.contains("style: .text") },
            "「I already have one」必须是次级文字入口（新设计 01：主按钮下 teal 文字链）"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("glass: true") },
            "两个 AppButton 都走玻璃皮肤（glass: true）"
        )

        let forbiddenPatterns: [(String, String)] = [
            ("(?<!App)TextField\\(", "裸 TextField"),
            ("(?<!App)SecureField\\(", "裸 SecureField"),
            ("(?<!App)(?<!Plain)Button\\(", "裸 Button（AppButton / AppPlainButton）"),
            ("Color\\(", "直接写 Color（取 AppColor）"),
            ("Font\\.system\\(", "写死字号（用 AppFont）"),
            ("padding\\([0-9]", "裸数值 padding（用 AppSpacing）"),
            ("frame\\(width: [0-9]", "裸数值宽度（用 @ScaledMetric + token）"),
            ("frame\\(height: [0-9]", "裸数值高度（用 @ScaledMetric + token）"),
        ]

        for (pattern, reason) in forbiddenPatterns {
            let regex = try NSRegularExpression(pattern: pattern)
            for line in lines {
                let range = NSRange(line.startIndex..<line.endIndex, in: line)
                XCTAssertNil(
                    regex.firstMatch(in: line, range: range),
                    "出现\(reason)：\(line)"
                )
            }
        }
    }

    /// 图标必须取自 AppIcon，不得写裸 SF Symbol 字符串。
    ///
    /// 为什么单独一条：`Image(systemName: "documents")` 是能编译的，
    /// 写错不报错、不崩溃，运行时渲染成**一块空白**。本项目已经因此踩过两次
    /// （B1 的 Documents 格、C2 的 SUV/Van/Lorry 三格全空），
    /// 两次都是靠人眼看截图才发现。走 AppIcon 才能被符号核对测试覆盖。
    func testIconsComeFromAppIcon() throws {
        let lines = try codeLines(of: viewPath)

        // T859 玻璃重设计（T857 图标抽象）：本页两处图标改走 `AppGlyphView` 语义 key
        // —— `.box`（= shippingbox，与旧 AppIcon.Cargo.box 同一符号）、`.lock`（= lock.shield）；
        // 现在仍是 SF Symbols，将来换图只改 AppGlyph 一处。不得裸写 SF Symbol 字符串。
        XCTAssertTrue(
            lines.contains { $0.contains("AppGlyphView(.box") },
            "寄件卡图标必须走 AppGlyphView(.box)（语义 key，不写裸字符串）"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("glyph: .route") },
            "承运卡图标必须走 AppGlyphView(.route)"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("AppGlyphView(.chevronRight") },
            "入口卡右侧箭头必须走 AppGlyphView(.chevronRight)"
        )

        // 任何 `Image(systemName:` 后面紧跟双引号字面量 = 裸符号名
        let bareSymbol = try NSRegularExpression(pattern: "systemName: \"")
        for line in lines {
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            XCTAssertNil(
                bareSymbol.firstMatch(in: line, range: range),
                "出现裸 SF Symbol 字符串（应取 AppIcon 里的常量）：\(line)"
            )
        }
    }

    // MARK: - 文案走 L10n

    /// 文案必须走 L10n 真源，不得写字面量。
    ///
    /// 只扫内容层与外壳的结构体内部——`A1WelcomeCopy` 本身是文案表，
    /// 它的 `L10n.text("…")` 参数是 key，不是文案，所以按 struct 切片而非整文件。
    func testUserFacingStringsGoThroughL10n() throws {
        for name in ["A1WelcomeContent", "A1WelcomeView"] {
            let body = try structBody(named: name)
            XCTAssertFalse(body.isEmpty, "找不到 \(name) 的结构体——类名变了就更新本测试")

            var offenders: [String] = []
            for line in body {
                // L10n.text("...") 是唯一合法的文案用法；参数是 key，不是文案
                if line.contains("L10n.text(") { continue }

                // 判据：含空格的字符串才是「用户可见句子」。
                // 空串 ""（外壳的 title 就是空串）没有空格，不是文案。
                let realLiterals = quotes(in: line).filter { $0.contains(" ") }
                if !realLiterals.isEmpty { offenders.append(line) }
            }

            XCTAssertTrue(
                offenders.isEmpty,
                "\(name) 里出现疑似硬编码文案，应走 L10n 真源：\(offenders)"
            )
        }
    }

    /// 文案表必须把五条可见文案都收进去，且顺序即渲染顺序。
    ///
    /// 这条守的是「文案表与页面不同步」：页面加了第六行字但忘了进
    /// `allStrings`，快照与文案测试就都看不到它。
    @MainActor
    func testCopyTableCoversEveryVisibleString() {
        let all = A1WelcomeCopy.allStrings
        XCTAssertEqual(all.count, 8, "设计 01 欢迎页有八条可见文案：大标题、说明、两张卡的标题/副标、主按钮、登录链")

        XCTAssertEqual(all[0], A1WelcomeCopy.headline)
        XCTAssertEqual(all[1], A1WelcomeCopy.intro)
        XCTAssertEqual(all[2], A1WelcomeCopy.sendTitle)
        XCTAssertEqual(all[3], A1WelcomeCopy.sendSubtitle)
        XCTAssertEqual(all[4], A1WelcomeCopy.carryTitle)
        XCTAssertEqual(all[5], A1WelcomeCopy.carrySubtitle)
        XCTAssertEqual(all[6], A1WelcomeCopy.getStarted)
        XCTAssertEqual(all[7], A1WelcomeCopy.signIn)
        XCTAssertTrue(A1WelcomeCopy.headline.contains("\n"), "设计 01 的标题分两行")

        // 文案必须真的查到了译文，不能是 key 本身回显。
        // NSLocalizedString 查不到时原样返回 key，症状是页面上显示 "a1.welcome.brand"。
        for value in all {
            XCTAssertFalse(value.isEmpty, "文案查表为空——catalog 里缺 key")
            XCTAssertFalse(
                value.hasPrefix("a1.welcome."),
                "文案回显成了 key 本身（\(value)）——说明 catalog 里没有这条，或 .strings 没重新生成"
            )
        }

        // 中文主文案按设计稿：大标题与两卡标题（测试环境取当前 locale）
        XCTAssertTrue(A1WelcomeCopy.headline.contains("顺路") || A1WelcomeCopy.headline.contains("On your way"))
        XCTAssertTrue(A1WelcomeCopy.sendTitle.contains("寄件") || A1WelcomeCopy.sendTitle.contains("Send"))
    }

    /// 两个按钮的动作必须真的接到传入的闭包上。
    ///
    /// 只断言「有 AppButton」不够——按钮存在但 action 是空闭包，
    /// 点了什么都不发生，而所有源码断言仍然绿。
    func testActionsAreWiredToCallbacks() throws {
        let lines = try codeLines(of: viewPath)

        XCTAssertTrue(
            lines.contains { $0.contains("private let onCreateAccount: () -> Void") },
            "内容层必须持有 onCreateAccount 依赖"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("private let onSignIn: () -> Void") },
            "内容层必须持有 onSignIn 依赖"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("onCreateAccount()") },
            "注册按钮必须调 onCreateAccount()，否则点了没反应"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("onSignIn()") },
            "登录按钮必须调 onSignIn()"
        )

        // 外壳必须把两个闭包透传进内容层，否则内容层拿到的是默认空闭包
        XCTAssertTrue(
            lines.contains { $0.contains("onCreateAccount: onCreateAccount") },
            "外壳必须把 onCreateAccount 透传进 A1WelcomeContent"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("onSignIn: onSignIn") },
            "外壳必须把 onSignIn 透传进 A1WelcomeContent"
        )
    }

    // MARK: - 能构造出来

    /// 两种入口都能构造（公开 API 可用，不需要真实网络）。
    @MainActor
    func testViewCanBeConstructed() {
        _ = A1WelcomeView()
        _ = A1WelcomeView(onCreateAccount: {}, onSignIn: {})
        _ = A1WelcomeContent()
        _ = A1WelcomeContent(onCreateAccount: {}, onSignIn: {})
    }

    // MARK: - 像素基线
    //
    // ⚠️ 为什么这两张基线写在**本文件**而不是卡面点名的
    // `Tests/OnwayUIKitTests/SnapshotCoverageTests.swift`：
    //
    // `A1WelcomeContent` 属于 OnwayUI，而 `OnwayUIKitTests` 的依赖是
    // `["OnwayUIKit", "OnwayDomain", "OnwaySnapshotSupport"]` —— **不含 OnwayUI**。
    // 把页面内容层写进那个文件，`import OnwayUI` 直接编不过。
    // 而 `Package.swift` 不在本卡的 allowed_files 里，不能加依赖。
    //
    // `OnwayUITests` 的依赖里同时有 OnwayUI 与 OnwaySnapshotSupport，
    // 且 `PageSnapshotTests` 已经在这里拍 RegisterContent / LoginContent 的基线，
    // 落在同一个 `Tests/OnwayUIKitTests/__Snapshots__/` 目录（harness 按包根定位，
    // 与测试文件位置无关）。所以放在本文件与既有做法完全一致。
    //
    // 拍的是**内容层**：外壳的 body 是 AppScreen → ScrollView，
    // ImageRenderer 不布局 scroll content，拍外壳只剩背景（门禁会判假测试）。

    private let snapshotWidth: CGFloat = 393

    /// 给内容层套上页面底色与页边距。
    ///
    /// 不套 `AppColor.background` 的话画布是透明的，
    /// 深色基线在透明底上肉眼分不出深色到底生效没有。
    /// T859：内容层自己铺 `AppGlassCanvas`（玻璃重设计）；快照舞台只给页面
    /// 左右 20pt 边距（与 AppScreen 的 stack 同口径），画布由内容层外扩铺满 393pt。
    private func stage<V: View>(_ view: V) -> some View {
        ZStack {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// 默认态基线。
    ///
    /// 高度 700：内容层是「两个 Spacer 撑开」的两段式布局，
    /// 必须给足一屏高度才排得出设计图那个形态（品牌区居中偏上、按钮贴底）。
    /// 高度不足会把两个 Spacer 压成 0，品牌区与按钮挤在一起 ——
    /// 那种图会被误读成布局回归。
    @MainActor
    func testA1WelcomeContentDefault() throws {
        try SnapshotHarness.assert(
            stage(A1WelcomeContent()),
            name: "A1WelcomeContent_default",
            size: CGSize(width: snapshotWidth, height: 852)
        )
    }

    /// 深色态基线。
    ///
    /// 深色下最该验的是三件事：图标托的 `primaryContainer` 是否转成深青、
    /// 主按钮的 `textPrimary` 填充是否变成近白（配深色字，仍可读）、
    /// 隐私说明的 `textSecondary` 是否还有足够对比。
    @MainActor
    func testA1WelcomeContentDark() throws {
        try SnapshotHarness.assert(
            stage(A1WelcomeContent()),
            name: "A1WelcomeContent_default_dark",
            size: CGSize(width: snapshotWidth, height: 852),
            scheme: .dark
        )
    }

    // MARK: - 辅助

    /// 取某个 struct 的结构体内部代码行（已去注释、按花括号配平）。
    private func structBody(named name: String) throws -> [String] {
        let all = try codeLines(of: viewPath)
        guard let start = all.firstIndex(where: {
            $0.contains("struct \(name)") && $0.contains(": View")
        }) else { return [] }

        var result: [String] = []
        var depth = 0
        var opened = false
        for line in all[start...] {
            let opens = line.filter { $0 == "{" }.count
            let closes = line.filter { $0 == "}" }.count
            if !opened && opens > 0 { opened = true }
            depth += opens
            depth -= closes
            if opened { result.append(line) }
            if opened && depth <= 0 { break }
        }
        return result
    }

    /// 从一行源码里取出所有双引号字面量的内容（不含引号本身）。
    private func quotes(in line: String) -> [String] {
        var result: [String] = []
        var current: String?
        for character in line {
            if character == "\"" {
                if let captured = current {
                    result.append(captured)
                    current = nil
                } else {
                    current = ""
                }
            } else if current != nil {
                current?.append(character)
            }
        }
        return result
    }
}
