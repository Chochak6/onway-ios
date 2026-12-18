// OnwayUITests —— B1 页面结构与首页导航接线
//
// 这个文件看守的不是像素（那在 `SendParcelSnapshotTests`），
// 也不是纯校验逻辑（那在 `SendParcelValidationTests`），
// 而是**「首页那张入口卡点了到底有没有去处」**——本卡要修的那个原始问题。
//
// 状态机的转移逻辑测不到「按钮接没接上」；快照测不到「点了之后路径变没变」。
// 这里用源码结构断言补上这条缝。

import XCTest
@testable import OnwayUI

final class SendParcelStructureTests: XCTestCase {

    // MARK: - 工程路径（不依赖当前工作目录）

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

    private let pagePath = "Sources/OnwayUI/Send/SendParcelView.swift"
    /// T645：三段组件本体在 UIKit。三维判据要数它的三框与单位，锚点跟着形态走。
    private let parcelOptionsPath = "Sources/OnwayUIKit/Primitives/AppParcelOptions.swift"
    /// T763 复审：三张选择 sheet 按 Lead 批准从 SendParcelView.swift 拆出（只搬不改）。
    private let sheetsPath = "Sources/OnwayUI/Send/SendParcelSheets.swift"
    private let homePath = "Sources/OnwayUI/Home/HomeView.swift"
    /// 路由枚举自 T355 起在独立文件。判据 1–2 跟着读这里，
    /// 否则断言的是「HomeView.swift 里必须有这行」——枚举搬走后那行不存在，
    /// 测试会拦下正确的重构。
    private let homeRoutePath = "Sources/OnwayUI/Home/HomeRoute.swift"

    // MARK: - 页面要素（SCREENS B1 逐条）

    /// 顶部必须有 `AppStepBar(current: 1, total: 3)`（T732：Sender v3 三步流程）。
    ///
    /// 这是 B1 在寄件流程里的位置标记。`total` 写错成 4（旧四步流程）
    /// 不会截断编译，只会让用户看到错误的进度。
    func testPageHasStepBarAtStepOne() throws {
        let lines = try codeLines(of: pagePath)
        XCTAssertTrue(
            lines.contains { $0.contains("AppStepBar(current: 1, total: 3)") },
            "B1 是三步流程第一步，必须是 AppStepBar(current: 1, total: 3)"
        )
        XCTAssertFalse(
            lines.contains { $0.contains("AppStepBar(current: 1, total: 4)") },
            "T732：Sender v3 三步流程，不得残留 total: 4"
        )
    }

    /// B1 必须用 `AppScreen`，且**不得**传已删除的 `scrolls:` 参数。
    ///
    /// 旧版这条断言要求 `AppScreen(scrolls: false)`，理由是「一屏放得下 +
    /// 不滚动才能离屏渲染基线」。两条理由在 2026-12-11 都不成立了：
    ///   · 不可滚 = 键盘一来就盖住输入框（本页有三个输入框，正是重灾区）
    ///   · 整页基线不再由 `ImageRenderer` 承担（它渲染不了 scroll content，
    ///     实测 uniqueColors=1），改由内容层基线 + 真机截图看守
    ///
    /// 所以现在断言反过来：**不许**出现 `scrolls:`，防止有人改回去。
    func testPageUsesScrollingScreenAndRemovedParamsStayRemoved() throws {
        let lines = try codeLines(of: pagePath)

        XCTAssertTrue(
            lines.contains { $0.contains("AppScreen(") },
            "B1 必须走 AppScreen 骨架"
        )

        for removed in ["scrolls:", "titleDisplayMode:", "keyboardPadding:"] {
            XCTAssertFalse(
                lines.contains { $0.contains(removed) },
                "AppScreen 的 \(removed) 参数已删除（2026-12-11 布局模型重做）。"
                    + "页面永远可滚、底栏走 footer 闭包固定，不需要也不允许再传它。"
            )
        }
    }

    /// 字段必须从 OnwayUIKit 取控件，不得自绘（G-13 / G-14）。
    ///
    /// ## 2026-12-13（T322）改了「允许的实现形态」，没有放宽约束
    ///
    /// 货物类型从 `AppPicker(.menu)` 下拉菜单改成四格图标选择器，控件由
    /// `AppChoiceGrid` 承载。所以本方法的要求从「必须出现 `AppPicker(`」
    /// 变成「必须出现 `AppChoiceGrid(`」。
    ///
    /// **变的只是「哪一类控件算数」**：页面仍然必须从 OnwayUIKit 取，
    /// 仍然不许自绘。下面 `forbidden` 列表**一条都没删** ——
    /// 裸 TextField / Button / Picker / `RoundedRectangle(` / `Color(` /
    /// `Font.system(` 依旧全部禁止。
    ///
    /// 为什么四格的圆角要放进组件而不是页面：`RoundedRectangle(` 的禁令是
    /// 全站通用约束（「容器用组件，不要各页手搓」），不该为某一页松开。
    /// 绘制放进 `AppChoiceGrid` 正是这条约束的本意。
    func testPageUsesUIKitPrimitivesOnly() throws {
        let lines = try codeLines(of: pagePath)

        // 2026-12-11（T178）：`AppTextField(` 之外还要认 `AppTextField.bareInput(`。
        //
        // B1 改成设计图的「卡内行式」后，输入框由 `AppFormRow` 承载，它内部调的是
        // `AppTextField.bareInput(...)` —— 同样是从组件库取输入控件，只是走的是
        // 「无装饰出口」而不是带标签描边的完整形态。
        //
        // 只匹配 `AppTextField(` 会把这种合法形态判成「没在组件库里取」
        // （`.` ≠ `(`，字面量对不上）。注意用前缀匹配而不是精确串：两种出口都算数。
        //
        // 判据意图没变：页面仍然必须从 OnwayUIKit 取输入控件，不得自绘 ——
        // 下面 forbidden 里的 `(?<!App)TextField\(` 继续挡裸 TextField。
        // T645 起 B1 三段走共用组件 `AppParcelOptions(`：页面层不再直写
        // AppTextField / AppChoiceGrid / CardContainer（全在组件体内），
        // 所以这三项改判为「AppParcelOptions 存在即可」；AppButton( /
        // AppScreen( 仍须各自存在，判据强度不变。
        // T763：Sender 不再经 `AppParcelOptions`（那是 T645 的旧路），主表改
        // `AppInsetGroupedSection` 行 + `LabeledContent`（T753 帧2 的 List 语汇；
        // 为什么不是系统 List 见 `AppInsetGrouped.swift` 头注释）。判据强度不变：
        // 仍必须从 OnwayUIKit 取分组容器，仍不许手搓。
        for component in ["AppButton(", "AppScreen(", "AppInsetGroupedSection {", "LabeledContent {"] {
            XCTAssertTrue(
                lines.contains { $0.contains(component) },
                "缺少 \(component)：页面必须在 OnwayUIKit 里取组件"
            )
        }

        let forbidden: [(String, String)] = [
            ("(?<!App)TextField\\(", "裸 TextField"),
            ("(?<!App)SecureField\\(", "裸 SecureField"),
            ("(?<!App)Button\\(", "裸 Button"),
            ("(?<!App)Picker\\(", "裸 Picker"),
            ("RoundedRectangle\\(", "手搓 RoundedRectangle（容器用 CardContainer）"),
            ("Color\\(", "直接写 Color（取 AppColor）"),
            ("Font\\.system\\(", "写死字号（用 AppFont）"),
        ]

        for (pattern, reason) in forbidden {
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

    /// 尺寸必须是**三个独立输入**且各带单位（SCREENS B1 禁止项
    /// 「单位必须随数值出现，不允许裸数字」）。
    ///
    /// T645 形态变更：三维输入框进共用组件 `AppParcelOptions`（XL 展开三框），
    /// 页面只绑三个字符串 Binding。判据拆两段、数量仍是 3、不放宽：
    ///   · 页面层：`lengthText/widthText/heightText` 三个 Binding 各一处
    ///     （少绑一个边长 → 红，仍挡「两个边长被合并」）
    ///   · 组件层：三框各自一个 `AppTextField.bareInput(`，且每个框右侧各带
    ///     一处 cm 单位后缀（删一个单位 → 计数 ≠3 → 红）
    func testThreeDimensionsEachCarryUnit() throws {
        // T763：三维输入框搬进 `SendParcelSizeSheet`（XL 选中才展开）——
        // 判据跟实现搬：三格仍是三个独立输入 + 各自 cm 单位；页面层用
        // `lengthDraft/widthDraft/heightDraft` 三个 draft 承载（不合并成一个串）。
        let sheetLines = try codeLines(of: sheetsPath)
        for draft in ["lengthDraft", "widthDraft", "heightDraft"] {
            XCTAssertTrue(
                sheetLines.contains { $0.contains(draft) },
                "XL 自定义三维必须三个独立 draft（\(draft)）——合并成一串就指不出缺哪一项"
            )
        }
        let block = slice(sheetLines, from: "private var customDimensionsFields", to: "private func dimensionField")
        XCTAssertFalse(block.isEmpty, "找不到 SendParcelSizeSheet 的 customDimensionsFields")
        XCTAssertEqual(
            block.filter { $0.contains("dimensionField(") }.count, 3,
            "三个边长必须各自一个输入框（SCREENS B1：三个 TextField 长/宽/高）"
        )
        XCTAssertTrue(
            sheetLines.contains { $0.contains("send.parcel.unit.cm") },
            "尺寸框必须带 cm 单位后缀——裸数字是 SCREENS B1 的禁止项"
        )

        // Carry 侧 `AppParcelOptions` 的三框未动（组件保留给 Carry）。
        let componentLines = try codeLines(of: parcelOptionsPath)
        let carryBlock = slice(componentLines, from: "private var customDimensionsFields", to: "private func dimensionField")
        XCTAssertEqual(
            carryBlock.filter { $0.contains("dimensionField(") }.count, 3,
            "Carry 侧组件三框保持原样"
        )
    }

    /// 「下一步」按钮的可用性必须接到校验，且禁用时有非颜色提示。
    func testNextButtonWiredToValidationAndHasBlockerHint() throws {
        let lines = try codeLines(of: pagePath)

        XCTAssertTrue(
            lines.contains { $0.contains("isEnabled: isNextEnabled") },
            "按钮必须接 isEnabled，否则校验形同虚设"
        )

        // T600：按钮已从内容层的 nextButton 搬进外壳的 footer 闭包。
        // T763：原来的 `hasAttemptedNext = true` 是死分支（isEnabled=false 时
        // AppButton 不可点、action 不触发）→ 语义改为「用户从某个 sheet 提交过一次
        // 选择」（`hasCommittedSelection`），由 sheet 的 Save/Done 置位。
        let nextBlock = lines
        XCTAssertTrue(
            nextBlock.contains { $0.contains("hasCommittedSelection = true") },
            "sheet 提交后要标记（T763 校验时机），否则笼统提示永不出现"
        )
        XCTAssertTrue(
            nextBlock.contains { $0.contains("guard isNextEnabled else { return }") },
            "按钮回调里必须再判一次校验——只靠 isEnabled 挡不住程序化触发"
        )
        XCTAssertFalse(
            lines.contains { $0.contains("hasAttemptedNext") },
            "T763：hasAttemptedNext 死分支必须已删（不是改名留着死代码）"
        )

        // 非颜色提示（SCREENS §2.6 Disabled 硬要求）：T763 改由 `blockerMessage` 计算，
        // 只在 `hasCommittedSelection` 为真且仍有 blocker 时返回文案 → 不再常驻。
        let hintBlock = slice(lines, from: "private var blockerMessage", to: "private var nextButton")
        XCTAssertFalse(hintBlock.isEmpty, "缺少 blockerMessage——禁用但说不出原因 = 用户卡死")
        XCTAssertTrue(
            hintBlock.contains { $0.contains("ParcelStepBlocker.first(") },
            "提示必须由 ParcelStepBlocker 推出原因，不是一句笼统的话"
        )
        XCTAssertTrue(
            hintBlock.contains { $0.contains("guard hasCommittedSelection else { return nil }") },
            "blockerHint 不得常驻：只在用户提交过一次选择后才给"
        )
    }

    /// 不得出现 sender / carrier 身份名词（IA-FLOW §3.1 的硬禁令）。
    func testPageHasNoIdentityNouns() throws {
        let lines = try codeLines(of: pagePath)
        for token in ["sender", "carrier"] {
            XCTAssertTrue(
                lines.allSatisfy { !$0.lowercased().contains(token) },
                "B1 出现身份名词「\(token)」——同一账号的两种工作流，不是身份"
            )
        }
    }

    /// 不得出现下单/支付接口（本卡明确不做，本期无后端）。
    func testPageHasNoSubmitOrPaymentAPI() throws {
        let forbidden = ["submitRequest", "POST /", "checkout", "Checkout", "payment", "Payment"]
        let lines = try codeLines(of: pagePath)
        for token in forbidden {
            XCTAssertTrue(
                lines.allSatisfy { !$0.contains(token) },
                "B1 不该出现下单/支付痕迹「\(token)」——本卡不做下单"
            )
        }
    }

    // MARK: - T732 Sender v3 结构断言

    /// 顶部说明句走 `send.parcel.caption`（定稿 02/11），且页面不再有选车型痕迹。
    func testCaptionAndNoVehicleSelectionRemain() throws {
        let lines = try codeLines(of: pagePath)
        XCTAssertTrue(
            lines.contains { $0.contains("send.parcel.caption") },
            "顶部说明句必须用 T731 落库的 send.parcel.caption"
        )
        for token in ["vehicleClass", "specificModel", "vehicleSection", "vehicleReferenceHint", "send.parcel.vehicle"] {
            XCTAssertFalse(
                lines.contains { $0.contains(token) },
                "T732：寄件人不再选车型，SendParcelView 不得残留「\(token)」"
            )
        }
        XCTAssertFalse(
            lines.contains { $0.contains("HomeQuickEntries") },
            "T732：定稿 B1 底部只有 Next，三行快捷入口已从本页移除"
        )
    }

    /// T763：Quantity / Note / 三张 sheet 的结构断言 —— Sender 不再经 AppParcelOptions。
    ///
    /// 旧断言（`quantity:` / `note:` / `sectionOrder:` / `kindOrder:` 传给 AppParcelOptions）
    /// 守的是 T731 形态；T763 换成 inset-grouped 行 + sheet 后，这些参数已从组件删掉、
    /// 顺序搬进 `SendParcelItemTypeSheet.optionOrder`。这里改成守新形态，判据不降。
    func testSenderUsesInsetGroupedRowsAndSheetsNotParcelOptions() throws {
        let lines = try codeLines(of: pagePath)
        let body = lines.joined(separator: "\n")
        let sheetLines = try codeLines(of: sheetsPath)
        let sheetBody = sheetLines.joined(separator: "\n")

        // 主表五行（T753 帧2）
        for token in [
            "AppInsetGroupedSection {",
            "AppInsetGroupedRow(isFirst: true) { sizeRow }",
            "AppInsetGroupedRow { itemTypeRow }",
            "AppInsetGroupedRow { weightRow }",
            "AppInsetGroupedRow { quantityRow }",
            "AppInsetGroupedRow { noteRow }",
            "AppStepBar(current: 1, total: 3)",
            "SendParcelCopy.caption",
        ] {
            XCTAssertTrue(body.contains(token), "SendParcelView 缺 \(token)（T763 主表分组行）")
        }

        // 三张选择 sheet + 既有 Note sheet 都在外壳挂的 .appSheet 上
        for token in [
            "SendParcelSizeSheet(",
            "SendParcelItemTypeSheet(",
            "SendParcelWeightSheet(",
            "SendParcelNoteSheet(",
        ] {
            XCTAssertTrue(body.contains(token), "SendParcelView 缺 \(token)")
        }
        XCTAssertGreaterThanOrEqual(
            lines.filter { $0.contains(".appSheet(") }.count, 4,
            "四张 sheet（Size / Item type / Weight / Note）都走 .appSheet"
        )

        // 组件已不再被 Sender 调用（T763 下线边界：只留 Carry）
        XCTAssertFalse(
            lines.contains { $0.contains("AppParcelOptions(") },
            "T763：SendParcelView 不得再调用 AppParcelOptions"
        )

        // 系统 List / Picker / Stepper / ProgressView 在 ImageRenderer 下黄条（T760/T763 实测）——
        // 页面文件与 sheet 文件里都不得引入（不是「观感选择」，是会造出假基线）。
        // 注意别误伤 `AppStepper(`：它是既有自绘原语（这次 Quantity 行就是复用它）。
        // T763 复审后 sheet 搬到 SendParcelSheets.swift：**两个文件都查**（不因拆文件放宽）。
        let allLines = lines + sheetLines
        let allBody = body + "\n" + sheetBody
        for banned in ["List {", "List(", "Picker(", "ProgressView("] {
            XCTAssertFalse(allBody.contains(banned), "T763：页面/sheet 不得用系统 \(banned)（ImageRenderer 黄条）")
        }
        XCTAssertFalse(
            allLines.contains { $0.contains("Stepper(") && !$0.contains("AppStepper(") },
            "T763：页面/sheet 不得用系统 Stepper(（ImageRenderer 黄条）—— Quantity 用既有 AppStepper"
        )
        XCTAssertTrue(body.contains("AppStepper("), "Quantity 行必须复用既有 AppStepper（不新造第二套步进视觉）")

        // 单选行：AppInsetGroupedRow + checkmark（不是 Picker）—— 在 sheet 文件里
        XCTAssertTrue(sheetBody.contains("AppInsetGroupedRow"), "sheet 单选行用 AppInsetGroupedRow")
        XCTAssertTrue(sheetBody.contains("checkmark"), "sheet 单选行用 checkmark 表达选中")

        // Item type / Weight 档位顺序是设计定稿（不再靠组件 kindOrder 覆盖值）
        XCTAssertTrue(
            sheetBody.contains("[.documents, .parcel, .fragile, .box, .other]"),
            "Item type 选项顺序沿用 T732：documents/parcel/fragile/box/other（sheet 文件里）"
        )

        // AppParcelOptions 侧：Sender 专用参数已删
        let componentLines = try codeLines(of: parcelOptionsPath)
        let componentBody = componentLines.joined(separator: "\n")
        for removed in ["sectionOrder", "kindOrder", "SectionOrder", "quantity:", "onTapNote", "onTapNote:"] {
            XCTAssertFalse(
                componentBody.contains(removed),
                "T763：AppParcelOptions 不得残留 Sender 专用参数 \(removed)"
            )
        }
        XCTAssertTrue(
            componentLines.contains { $0.contains("AppParcelOptions(") || $0.contains("public struct AppParcelOptions") },
            "AppParcelOptions 本体保留给 Carry"
        )
    }

    /// T763：draft 新增 sizePreset / weightPreset（带默认值）+ 外壳回填 + onNext 带回。
    ///
    /// 为什么必须进 draft：`sizePreset` 原先是 Content @State —— 返回再进 dimensions
    /// 在、档位归 nil，行只能显示 Select；`selectedWeightPreset` 更是组件 @State，
    /// `<1 kg` 与 `1 kg` 都写 "1"，没它 sheet 重开高亮就错。
    func testDraftCarriesPresetSelectionsRoundTrip() throws {
        let lines = try codeLines(of: pagePath)
        let body = lines.joined(separator: "\n")

        for token in [
            "public var sizePreset: ParcelSizePreset?",
            "public var weightPreset: ParcelWeightPreset?",
            "sizePreset: ParcelSizePreset? = nil",
            "weightPreset: ParcelWeightPreset? = nil",
            "self._sizePreset = State(initialValue: initial.sizePreset)",
            "self._weightPreset = State(initialValue: initial.weightPreset)",
            "sizePreset: sizePreset,",
            "weightPreset: weightPreset",
        ] {
            XCTAssertTrue(body.contains(token), "T763 draft 往返缺 \(token)")
        }
        // 默认值：旧调用（不带两个新参数）仍能编译 —— 结构上由 `= nil` 保证（上已断言）。
        // 运行时口径：空 draft 两档为 nil；显式传入则原样保留。
        let draft = SendParcelDraft()
        XCTAssertNil(draft.sizePreset)
        XCTAssertNil(draft.weightPreset)
        let filled = SendParcelDraft(sizePreset: .medium, weightPreset: .three)
        XCTAssertEqual(filled.sizePreset, .medium)
        XCTAssertEqual(filled.weightPreset, .three)
        XCTAssertEqual(SendParcelDraft(weightText: "3").weightPreset, nil, "旧构造不猜档位")
    }

    // MARK: - 首页导航接线（本卡修的那个「点了没去处」）

    /// 首页入口卡必须真的能把用户推进 B1。
    ///
    /// 五条判据层层递进 —— 枚举 → case → append → 装配 → 注册，
    /// 缺任何一环，「点了没去处」都会以不同形态复现：
    ///   1. 有类型化路由枚举 `HomeRoute`（`HomeRoute.swift`）
    ///   2. `.sendParcel` case 存在（`HomeRoute.swift`）
    ///   3. `onSendEntry` 里真的 `path.append(.sendParcel)`（`HomeView.swift`）
    ///   4. `destination` 分支返回 `SendParcelView`（`HomeView.swift`）
    ///   5. 注册了 `navigationDestination(for: HomeRoute.self)`（`HomeView.swift`）
    ///
    /// 为什么分两个文件读（T355 枚举抽出之后）：
    ///   1–2 守「路由长什么样」（类型定义，在 `HomeRoute.swift`）
    ///   3–5 守「路由怎么被用起来」（视图装配，在 `HomeView.swift`）
    /// 搬移只搬了前者。所以这里拆成两个变量，而不是把路径全换掉 ——
    /// 把装配判据也搬走，会让「回调没 append」这类真 bug 从这条测试里溜过去。
    ///
    /// 第 3 条是关键：前两条都在，但回调里没 append（或 append 了别的）
    /// 时，按钮依然「点了没去处」——那正是本卡要修的问题。
    func testHomeSendEntryPushesParcelPage() throws {
        let lines = try codeLines(of: homePath)
        let routeLines = try codeLines(of: homeRoutePath)

        XCTAssertTrue(
            routeLines.contains { $0.contains("enum HomeRoute") },
            "必须有类型化路由枚举（IA-FLOW §2.3 禁止字符串硬编码）"
        )
        XCTAssertTrue(
            routeLines.contains { $0.contains("case sendParcel") },
            "路由里必须有 sendParcel"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("path.append(.sendParcel)") },
            "首页 Next 的 onNext 必须真的 append(.sendParcel)，否则点了没去处"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("SendParcelView(") },
            "destination 必须返回 SendParcelView"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("navigationDestination(for: HomeRoute.self)") },
            "必须注册 navigationDestination，否则 append 不会真的跳页"
        )
    }

    /// 外部回调与内部导航**都要**执行。
    ///
    /// 只调外部回调 → 默认传空闭包的调用方那里按钮是死的（就是原来的 bug）；
    /// 只 push → 宿主失去了接深链/埋点的钩子。两个都得在。
    func testHomeSendEntryAlsoInvokesExternalCallback() throws {
        let lines = try codeLines(of: homePath)

        // ── 为什么这里用花括号配平，而不是找下一个参数名 ──────────────────
        //
        // 第一版写的是「从 `onSendEntry: {` 往后取到 `onCarryEntry:` 为止」。
        // 那个锚点在 2026-12-11 断掉了：T168 把首页改成 4 Tab 之后，
        // HomeView 不再有承运入口，`onCarryEntry` 这个参数整个消失，
        // 于是 `firstIndex(where:)` 找不到结束位置，断言报「无法界定闭包范围」。
        //
        // 根因不在测试写错，在**锚定方式错**：锚在相邻的参数名上，
        // 那个名字是签名的一部分，签名一变测试就废 —— 而它保护的逻辑
        // （闭包里同时做两件事）根本没变。
        //
        // 改成配平花括号之后，锚点变成「这个闭包自己」，与周围参数无关。
        // 以后再增删参数，这条测试不会跟着坏。
        guard let start = lines.firstIndex(where: { $0.contains("onNext: {") }) else {
            XCTFail("HomeView 里找不到 onNext: { 闭包——首页 Next 没接导航？")
            return
        }

        // T733：首页 Send 段 Next 的 onNext 闭包（原主操作卡 onSendEntry 闭包已随重做移除）。
        // 从 `onNext: {` 所在行开始，数花括号直到配平。
        // 起始深度为 0，逐行累加 `{` 与 `}` 的差值，第一次回到 0 即为闭包结束。
        var depth = 0
        var end = start
        var opened = false
        for i in start..<lines.count {
            let line = lines[i]
            for ch in line {
                if ch == "{" { depth += 1; opened = true }
                if ch == "}" { depth -= 1 }
            }
            end = i
            if opened && depth == 0 { break }
        }

        guard opened, depth == 0 else {
            XCTFail("onNext 闭包的花括号没有配平——源码结构可能被改坏了")
            return
        }

        // 含首尾行：闭包内容在 `{` 与 `}` 之间，两行都要算进来
        let block = Array(lines[start...end])

        XCTAssertTrue(
            block.contains { $0.contains("onSendEntry()") },
            "闭包内必须调用外部回调 onSendEntry()（T733 保留局部变量名），否则宿主钩子失效。实际内容：\(block)"
        )
        XCTAssertTrue(
            block.contains { $0.contains("path.append(.sendParcel)") },
            "同一次点击还必须 push 页面。实际内容：\(block)"
        )
    }

    /// 页面能构造出来（公开 API 可用）。
    @MainActor
    func testPageCanBeConstructed() {
        _ = SendParcelView()
        _ = SendParcelView(onNext: { _ in })
        _ = SendParcelContent(kind: .constant(.parcel), dimensions: .constant(ParcelDimensions()), weight: .constant(""), otherName: .constant(""), quantity: .constant(1), note: .constant(""), sizePreset: .constant(nil), weightPreset: .constant(nil))
        _ = HomeView()
    }

    // MARK: - T747：Review 一屏化 / 底栏不遮内容 / 推入页无 TabBar

    /// 底栏必须让滚动内容**避让**，不能盖在内容上。
    ///
    /// 判据钉的是结构而不是像素：`AppScreen` 的 footer 必须走
    /// `.safeAreaInset(edge: .bottom)`（系统会让内容让出高度），
    /// 而不是 `.overlay(alignment: .bottom)`（overlay 不参与布局 → 盖内容）。
    /// 后者正是用户真机看到的「提交按钮压在金额卡上」。
    func testAppScreenFooterReservesContentSpace() throws {
        let lines = try codeLines(of: "Sources/OnwayUIKit/Primitives/AppScreen.swift")
        XCTAssertTrue(
            lines.contains { $0.contains(".safeAreaInset(edge: .bottom") },
            "footer 必须用 safeAreaInset 让内容避让；改成 overlay 会盖住最后一张卡（T747 真机缺陷）"
        )
        XCTAssertFalse(
            lines.contains { $0.contains(".overlay(alignment: .bottom)") && $0.contains("footerBar") },
            "footer 不得再走 overlay(alignment:.bottom) —— 它不参与布局，会压住内容"
        )
        // 键盘口径（T640 footer 不上浮）必须在。
        XCTAssertTrue(
            lines.contains { $0.contains(".ignoresSafeArea(.keyboard") },
            "T640 键盘口径（footer 不随键盘上浮）不能因改 footer 实现而丢"
        )
        // T749：点按收集器已从 AppScreen 的 overlay 提到**窗口层**（RootView），
        // 因此这里反过来断言：AppScreen 不再自己挂收集器（避免双 recognizer），
        // 而全窗口规则装在 RootView 上。判据跟着实现搬，不是放宽。
        // AppScreen 的 body 不得再出现「overlay 里挂收集器」的旧写法；
        // 收集器类型本身仍在文件内（它是全窗口实现的一部分），所以判据钉
        // 「body 里那层 overlay 挂载」而不是类型名。
        XCTAssertFalse(
            lines.contains { $0.contains(".overlay {") && $0.contains("KeyboardDismissTapCatcher") },
            "T749：AppScreen 不得再在 overlay 里挂收集器（已统一到 RootView）"
        )
        let app = try codeLines(of: "OnwayApp/OnwayApp.swift")
        XCTAssertTrue(
            app.contains { $0.contains(".keyboardDismissOnOutsideTap()") },
            "T749：全窗口键盘收起规则必须装在 RootView"
        )
    }

    /// Review 必须用 inline 标题：大标题展开态会吃掉约 96pt，一屏放不下三卡 + Submit。
    func testReviewUsesInlineTitleForSingleScreen() throws {
        let home = try codeLines(of: "Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(
            home.contains { $0.contains("titleDisplayMode: .inline") },
            "Review 必须传 titleDisplayMode: .inline（T747 一屏化）；大标题展开态会挤掉内容"
        )
        let review = try codeLines(of: "Sources/OnwayUI/Send/SendReviewView.swift")
        XCTAssertTrue(
            review.contains { $0.contains("titleDisplayMode: titleDisplayMode") },
            "SendReviewView 必须把 titleDisplayMode 透传给 AppScreen，否则 HomeView 传了也没用"
        )
    }

    /// 推入页隐藏 TabBar（定稿「推入页无底栏」），且首页根视图**不能**隐藏。
    func testPushedReviewHidesTabBar() throws {
        let home = try codeLines(of: "Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(
            home.contains { $0.contains("HidesTabBarOnPush()") },
            "Review 推入页必须挂 HidesTabBarOnPush（iOS 上 .toolbar(.hidden, for: .tabBar)）"
        )
        XCTAssertTrue(
            home.contains { $0.contains("content.toolbar(.hidden, for: .tabBar)") },
            "隐藏逻辑本体要在 modifier 里（带 #if os(iOS) 守卫，macOS 宿主编译需要）"
        )
    }

    /// 一屏化：Review 内容层的段间距必须是压缩后的 `AppSpacing.lg`（16），
    /// 不能再回到 24 —— 回到 24 一屏就放不下（实测内容高 555 → 约 600+）。
    func testReviewContentUsesCompactSpacing() throws {
        let review = try codeLines(of: "Sources/OnwayUI/Send/SendReviewView.swift")
        // T778：按设计稿 `review_inner()` 重排成「细 Route Thread + 一张主卡 + 金额卡」，
        // 卡间距 `.amtcard{margin-top:12px}` → 内容层 spacing 12。
        XCTAssertTrue(
            review.contains { $0.contains("VStack(alignment: .leading, spacing: Self.cardGap)") },
            "Review 内容层卡间距 12pt（设计稿 .amtcard margin-top:12px，走命名常量）"
        )
        XCTAssertFalse(
            review.contains { $0.contains("VStack(alignment: .leading, spacing: AppSpacing.xl)") },
            "不得回到 24pt 段间距（会把内容 + Submit 挤出一屏）"
        )
        // T778：不再有「段标题 + 分组」的三段结构；卡内小标题按设计稿 13/600。
        XCTAssertFalse(
            review.contains { $0.contains("AppInsetGroupedSection {") },
            "T778：Review 不再用三段 AppInsetGroupedSection（设计稿是一张主卡 + 金额卡）"
        )
        XCTAssertTrue(
            review.contains { $0.contains("AppFont.footnote.weight(.semibold)") },
            "卡内小标题（Order details / Recommended amount）13/600（设计稿 .sectitle / .eyebrow）"
        )
    }

    // MARK: - 辅助

    /// 从 `start` 标记行切到 `end` 标记行（不含 end）。
    ///
    /// 按**精确声明前缀**匹配、先去缩进——裸 `contains` 会被
    /// `dimensionsField` / `weightField` 这类同前缀的兄弟变量撞车
    /// （T158 那次就是栽在这里，报了一堆假红）。
    private func slice(_ lines: [String], from start: String, to end: String) -> [String] {
        func isDeclaration(_ rawLine: String, _ marker: String) -> Bool {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix(marker) else { return false }
            let rest = line.dropFirst(marker.count)
            // marker 自带 ":" 时（如 "onSendEntry: {"），rest 可能直接是 " {"；
            // marker 是纯标识符时（如 "private var blockerHint"），rest 以 ":" 或 "(" 开头。
            // 两种情况都要放行，否则切片起点找不到。
            return rest.hasPrefix(":") || rest.hasPrefix("(") || rest.hasPrefix(" ")
                || rest.hasPrefix("{") || rest.isEmpty
        }
        guard let startIndex = lines.firstIndex(where: { isDeclaration($0, start) }) else { return [] }
        guard let endIndex = lines.firstIndex(where: { isDeclaration($0, end) }),
              endIndex > startIndex else { return [] }
        return Array(lines[startIndex..<endIndex])
    }
}
