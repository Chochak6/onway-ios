import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// 首页重做（T170）的像素基线与结构断言。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么单独一个文件，而不是并进 HomeSegmentSnapshotTests.swift
/// ─────────────────────────────────────────────────────────────────────────
///
/// `HomeSegmentSnapshotTests.swift` 归 T168（4 Tab 改造）。两张卡同时改同一个
/// 测试文件必然互相覆盖，所以 T170 的基线落在**本文件**，基线名也另起一套：
///
///   HomeContent_redesign_default       ← 本文件
///   HomeContent_redesign_default_dark  ← 本文件
///
/// 旧的 `HomeContent_default(_dark)` 仍由 T168 那边的文件引用，名字不复用 ——
/// 复用会让两边的基线互相踩，删一边就把另一边的看守一起删掉。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 这一组基线守的是什么
/// ─────────────────────────────────────────────────────────────────────────
///
/// 设计图的 7 层里，第 1 层（大标题 Send + 问候副标题）由外壳的
/// `AppScreen(title:subtitle:)` 承担，`AppScreen` 的 body 是 ScrollView、
/// `ImageRenderer` 拍不到 —— 所以本文件守的是第 2–7 层：
///
///   2. 主操作卡        3. In progress + See all   4. 进行中的订单卡
///   5. Quick actions   6. 快捷入口两行            7. 货到付款说明
///
/// 尺寸取 393×720：比设计图的手机比例略矮，但足以让 7 层全部落在画面内，
/// 且不会因为多出空白区域而让「内容变少了」这种回归也能通过。
/// **不要**为了凑整改成正方形 —— 正方形会把底部说明挤出画面，
/// 那一层的回归就再也拍不到了。
final class HomeContentRedesignSnapshotTests: XCTestCase {

    /// 内容层画布。见类型注释里为什么是这个尺寸。
    private let canvasSize = CGSize(width: 393, height: 720)

    // MARK: - 像素基线

    @MainActor
    func testHomeContentRedesignDefault() throws {
        try SnapshotHarness.assert(
            stage(HomeContent()),
            name: "HomeContent_redesign_default",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeContentRedesignDark() throws {
        try SnapshotHarness.assert(
            stage(HomeContent()),
            name: "HomeContent_redesign_default_dark",
            size: canvasSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    // MARK: - 四态的另外三张（T176）
    //
    // `HomeContent_redesign_default(_dark)` 两张**不重录**：它们守的是
    // 「默认仍是 loaded」这条硬约束，重录等于把这条约束一起删掉。
    // 默认态万一被改错，这两张会红 —— 那正是它们该做的事。

    @MainActor
    func testHomeContentLoading() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(phase: .loading)),
            name: "HomeContent_loading",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeContentEmpty() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(phase: .empty)),
            name: "HomeContent_empty",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeContentFailed() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(phase: .failed(message: ""))),
            name: "HomeContent_failed",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    /// 内容层加页面底色与页边距，与 `AppScreen` 里的实际排布一致。
    ///
    /// 少了这两样，玻璃材质没有可采样的底，基线会比真机暗一整档 ——
    /// 那种差异会被 2% 容差吃掉，基线就失去意义了。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // MARK: - 结构断言
    //
    // 像素基线只能告诉你「变了」，说不清「哪一层没了」。下面这几条补上定位能力：
    // 改坏某一层时，先看是哪条断言红的，不必去比对两张 PNG。

    /// 7 层里的 6 层（第 1 层在外壳）必须都出现在文案清单里。
    ///
    /// 这条挡的是「整层被误删」：少写一个 `SectionHeader` 或漏掉底部说明，
    /// 像素基线会红，但看 diff 图很难一眼发现少的是哪一行字。
    func testAllSevenLayersArePresent() {
        let strings = HomeCopy.allStrings
        // T467：删掉「快捷入口」区块标题 1 条（区块已并入下单主卡）、
        // 删掉「已保存地址」1 条（屏幕上的那一行换成了「已保存路线」），
        // 新增「已保存路线」「历史」「即将上线」3 条。15 - 2 + 3 = 16。
        XCTAssertEqual(strings.count, 16, "文案条数变了：新增或删除层都要同步更新这条断言")

        // 2. 主操作卡
        XCTAssertTrue(strings.contains(HomeCopy.sendEntryTitle), "缺主操作卡标题")
        XCTAssertTrue(strings.contains(HomeCopy.sendEntryBody), "缺主操作卡说明")
        // 3. 区块标题
        XCTAssertTrue(strings.contains(HomeCopy.inProgressTitle), "缺 In progress 区块标题")
        XCTAssertTrue(strings.contains(HomeCopy.seeAllTitle), "缺 See all")
        // 5 + 6. 下单主卡内的入口三行（T467：原底部独立快捷入口区块已并入这里）
        XCTAssertTrue(strings.contains(HomeCopy.repeatTitle), "缺 Repeat a past request")
        XCTAssertTrue(strings.contains(HomeCopy.savedRoutesTitle), "缺 Saved routes")
        XCTAssertTrue(strings.contains(HomeCopy.historyTitle), "缺 History")
        XCTAssertTrue(strings.contains(HomeCopy.comingSoon), "缺「即将上线」标记")
        // 7. 底部边界说明
        XCTAssertTrue(strings.contains(HomeCopy.paymentNote), "缺货到付款说明")
    }

    /// 首页文案不得出现身份语义。
    ///
    /// 设计图主操作卡的说明原文是 `Find a carrier already heading that way`，
    /// 照抄就会踩 IA-FLOW §3.1 / §3.2 的禁止项（同一个 User 账号的两种工作流，
    /// 不是账号属性）。这条断言就是防止有人「按设计图原样抄回来」。
    func testHomeCopyHasNoIdentityWording() {
        let strings = HomeCopy.allStrings
        XCTAssertFalse(strings.isEmpty, "文案清单不能为空 —— 空了这条断言等于没测")

        for text in strings {
            let lower = text.lowercased()
            for phrase in HomeCopy.forbiddenIdentityPhrases {
                XCTAssertFalse(
                    lower.contains(phrase.lowercased()),
                    "文案「\(text)」含禁止的身份语义片段「\(phrase)」（IA-FLOW §3.1 / §3.2）"
                )
            }
        }
    }

    /// 底部说明必须说清「平台不经手资金」。
    ///
    /// 只说 `cash on delivery` 不够：用户会以为钱走平台担保、出了问题平台兜底。
    /// 这是产品边界，不是免责声明。
    func testPaymentNoteStatesPlatformDoesNotProcessPayments() {
        let note = HomeCopy.paymentNote.lowercased()
        XCTAssertTrue(note.contains("cash on delivery"), "没说清付款方式")
        XCTAssertTrue(
            note.contains("does not process payments"),
            "必须明确平台不经手支付，否则用户会以为走平台担保"
        )
    }

    /// 进行中订单的样例数据必须与设计图一致。
    ///
    /// 本期没有后端，数据是静态样例（见 `HomeContent.swift` 顶部）。
    /// 样例值一旦漂移，基线图和设计图的对照就失去意义 ——
    /// 所以把「设计图上的那两条」钉成断言。
    func testSampleOrdersMatchDesignReference() {
        let orders = HomeSampleData.activeOrders
        // T459：设计定稿要求这一组显示**全部**进行中订单（徽标计数 + View all N），
        // 不再是「只展示 2 条」。条数与订单列表 Active 段对齐（4 条），
        // 太少则「漏单」这个 bug 在首页照不出来。
        XCTAssertEqual(orders.count, 4, "进行中订单须与订单列表 Active 段等量（4 条）")

        let first = orders[0]
        XCTAssertEqual(first.id, "GP-2614")
        XCTAssertEqual(first.status, .inTransit)
        XCTAssertEqual(first.cargo, "Small parcel")
        XCTAssertEqual(first.weight, "2 kg")
        XCTAssertEqual(first.price, "RM 18.00")
        XCTAssertEqual(first.pickup, "Pavilion KL")
        XCTAssertEqual(first.dropoff, "Mid Valley Megamall")

        let second = orders[1]
        XCTAssertEqual(second.id, "GP-2609")
        XCTAssertEqual(second.status, .accepted)
        XCTAssertEqual(second.cargo, "Documents")
        XCTAssertEqual(second.weight, "0.5 kg")
        XCTAssertEqual(second.price, "RM 12.00")
        XCTAssertEqual(second.pickup, "KL Sentral")
        XCTAssertEqual(second.dropoff, "Bangsar South")
    }

    /// 样例数据不得混入已作废的状态值。
    ///
    /// 类型上已经挡住（`OrderStatus` 只有 6 个 case，`completed` / `matched`
    /// 构造不出来），这条额外断言的是「进行中的订单里不该有终态」——
    /// 一条 `delivered` 混进 `activeOrders` 会让首页长期显示一条已完成的单，
    /// 而类型检查抓不到。
    func testSampleOrdersAreActuallyInProgress() {
        for order in HomeSampleData.activeOrders {
            XCTAssertFalse(
                order.status.isTerminal,
                "\(order.id) 是终态 \(order.status.rawValue)，不该出现在「进行中」里"
            )
        }
    }

    /// 深色与浅色必须真的画出不同的像素。
    ///
    /// 挡的是「深色下忘了走 token、写死了浅色值」——
    /// 那种情况两张基线会一模一样，而各自单独看都正常。
    @MainActor
    func testLightAndDarkRenderDifferently() throws {
        let light = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent()), size: canvasSize, scheme: .light),
            "浅色渲染失败"
        )
        let dark = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent()), size: canvasSize, scheme: .dark),
            "深色渲染失败"
        )
        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(light, dark),
            0.01,
            "深浅两色渲染结果几乎相同，说明深色下有颜色没走 token"
        )
    }

    // MARK: - 四态的语义（T176）
    //
    // 像素基线只能回答「变了没有」，回答不了「变对没变对」。
    // 下面这几条把四态里最容易做错的几条判断钉死。

    /// 默认必须是 `.loaded`，且就是样例数据那两条。
    ///
    /// 这条是本卡的硬约束：加了状态之后，现有行为一点不能变。
    /// 直接拿「不传 phase」与「显式传 .loaded(样例数据)」比像素 ——
    /// 两者差一个像素都说明默认值不是 loaded，或者 loaded 分支被改过。
    @MainActor
    func testDefaultPhaseIsLoaded() throws {
        let implicit = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent()), size: canvasSize),
            "默认构造渲染失败"
        )
        let explicit = try XCTUnwrap(
            SnapshotHarness.render(
                stage(HomeContent(phase: .loaded(HomeSampleData.activeOrders))),
                size: canvasSize
            ),
            "显式 loaded 渲染失败"
        )
        XCTAssertEqual(
            SnapshotHarness.pixelDifferenceRatio(implicit, explicit),
            0,
            "HomeContent() 的默认状态不是 .loaded(HomeSampleData.activeOrders) —— "
            + "加了四态之后默认行为变了，这违反本卡「现有行为一点不能变」的约束"
        )
    }

    /// `.loaded([])` 与 `.empty` 必须渲染成同一张图。
    ///
    /// 两处含义相同（都是「一条进行中的订单都没有」），如果渲染不同，
    /// 调用方传空数组就会得到一块「既没卡片也没说明」的空白 ——
    /// 而那是最难被 review 发现的一种空页。
    @MainActor
    func testLoadedWithEmptyArrayRendersAsEmpty() throws {
        let emptyArray = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent(phase: .loaded([]))), size: canvasSize),
            "loaded([]) 渲染失败"
        )
        let explicitEmpty = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent(phase: .empty)), size: canvasSize),
            "empty 渲染失败"
        )
        XCTAssertEqual(
            SnapshotHarness.pixelDifferenceRatio(emptyArray, explicitEmpty),
            0,
            ".loaded([]) 与 .empty 必须同一形态，否则空数组会渲染成一块空白"
        )
    }

    /// 空态与失败态必须**长得不一样**。
    ///
    /// 两者都用 `EmptyStateView`，很容易被「顺手合并成一个分支」。
    /// 一旦合并，新用户第一次进首页（空列表）会看到「加载失败 + 重试」，
    /// 而重试永远不会变出订单。
    @MainActor
    func testEmptyAndFailedLookDifferent() throws {
        let empty = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent(phase: .empty)), size: canvasSize),
            "empty 渲染失败"
        )
        let failed = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent(phase: .failed(message: ""))), size: canvasSize),
            "failed 渲染失败"
        )
        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(empty, failed),
            0.005,
            "空态与失败态渲染几乎相同 —— 说明两者被合并了；"
            + "空态是「你还没有订单」（不给重试），失败态是「加载失败」（必须给重试）"
        )
    }

    /// 空态与失败态的**文案**必须是两套，不能复用。
    ///
    /// 光看图不一样还不够：如果有人把空态的 message 换成
    /// `home.error.message`（「出了点问题，请重试」），图会变，
    /// 但「新用户看到 bug 提示」这个产品错误没人拦。
    func testEmptyAndFailedCopyAreDistinct() {
        XCTAssertNotEqual(
            HomeCopy.emptyTitle, HomeCopy.errorTitle,
            "空态与失败态标题不能相同"
        )
        XCTAssertNotEqual(
            HomeCopy.emptyMessage, HomeCopy.errorMessage,
            "空态与失败态说明不能相同"
        )
        XCTAssertFalse(
            HomeCopy.emptyMessage.lowercased().contains("error")
            || HomeCopy.emptyMessage.lowercased().contains("retry"),
            "空态文案不能说「出错/重试」—— 空列表不是故障"
        )
    }

    /// 四种形态必须落在 `HomePhase` 的四个 case 上，不是几个 Bool 拼出来的。
    ///
    /// 这条看起来像在测语言特性，实际测的是**这张卡的核心要求**：
    /// 一旦有人把 `HomePhase` 换成 `isLoading` + `isEmpty` + `errorMessage`
    /// 三个字段，`switch` 的穷尽性就没了，四个矛盾组合（比如「加载中且出错」）
    /// 会静默落进某个 else 分支。这条断言把那个改动变成编译失败。
    func testHomePhaseIsExhaustiveEnum() {
        // 逐个 case 走一遍：新增第五个 case 时，这个 switch 会报
        // 「switch must be exhaustive」，逼着人回来同时更新视图与测试。
        func describe(_ phase: HomePhase) -> String {
            switch phase {
            case .loading:              return "loading"
            case .loaded(let orders):   return "loaded(\(orders.count))"
            case .empty:                return "empty"
            case .failed(let message):  return "failed(\(message))"
            }
        }

        XCTAssertEqual(describe(.loading), "loading")
        XCTAssertEqual(describe(.loaded(HomeSampleData.activeOrders)), "loaded(4)")
        XCTAssertEqual(describe(.empty), "empty")
        XCTAssertEqual(describe(.failed(message: "boom")), "failed(boom)")

        // isLoaded 只在 loaded 为真 —— 它被视图用来判断「要不要画数据区」，
        // 一旦写成 `!loading` 之类的宽松条件，空态就会被当成有数据。
        XCTAssertTrue(HomePhase.loaded([]).isLoaded)
        XCTAssertFalse(HomePhase.loading.isLoaded)
        XCTAssertFalse(HomePhase.empty.isLoaded)
        XCTAssertFalse(HomePhase.failed(message: "").isLoaded)
    }

    /// 失败态的 message 为空时，必须退回通用文案，不能显示一片没有说明的空态。
    ///
    /// 调用方可能只知道「失败了」而说不出原因；那种情况把空字符串直接喂给
    /// `EmptyStateView` 会得到一个只有标题、下面空一行的怪页面。
    @MainActor
    func testFailedWithEmptyMessageFallsBackToGenericCopy() throws {
        let blank = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent(phase: .failed(message: ""))), size: canvasSize),
            "failed(\"\") 渲染失败"
        )
        let generic = try XCTUnwrap(
            SnapshotHarness.render(
                stage(HomeContent(phase: .failed(message: HomeCopy.errorMessage))),
                size: canvasSize
            ),
            "failed(通用文案) 渲染失败"
        )
        XCTAssertEqual(
            SnapshotHarness.pixelDifferenceRatio(blank, generic),
            0,
            "失败态空 message 没有退回通用文案，页面会缺一行说明"
        )
    }

    // MARK: - 加载态不能引起布局跳动（本卡评审重点）

    /// 加载态与有数据态，**订单区以下的内容必须在同一个位置**。
    ///
    /// ── 这条测的是什么 ────────────────────────────────────────────────
    /// 首页自上而下是「主操作卡 / In progress / Quick actions / 底部说明」。
    /// 加载态如果把订单区画成一个居中 spinner（80pt），加载完成时这块变成
    /// 两张订单卡（约 190pt），下面所有内容整体下移 110pt ——
    /// 用户看到的是「页面刚才不是这样」，会以为自己点错了。
    ///
    /// 这条断言把画面底部那段（Quick actions + 底部说明）逐像素比对：
    /// 只要加载态与有数据态的订单区**高度不同**，那一段就会错位，这里立刻红。
    ///
    /// ── 为什么切下半张图而不是整张 ────────────────────────────────────
    /// 上半张本来就该不同（骨架灰块 vs 真实文字），整张比会永远不相等，
    /// 断言就只能放宽到一个很大的容差 —— 而那等于没测。
    @MainActor
    func testLoadingKeepsLowerPageLayoutStable() throws {
        let loading = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent(phase: .loading)), size: canvasSize),
            "loading 渲染失败"
        )
        let loaded = try XCTUnwrap(
            SnapshotHarness.render(stage(HomeContent()), size: canvasSize),
            "loaded 渲染失败"
        )

        // 下半张：订单卡之下的底部说明。
        //
        // 切点比例是**靠人眼看基线图定的**，必须落在「订单卡下方、底部说明上方」
        // 那片留白里。历次调整记录：
        //   · 0.62 → T459 四卡合一后卡片变高，落进了卡内 View all 行（误报）
        //   · 0.72 → T459 时恰好在卡下留白
        //   · 0.95 → T467 删掉底部「快捷入口」区块后，订单卡整体上移、
        //     0.72 落进了卡内 View all 行（那一行加载态是灰条、有数据态是文字，
        //     必然有像素差 —— 测的就成了「那行长得像不像」，不是「有没有位移」）。
        //     实测当前基线：订单卡底边 y≈665，卡后留白 676–687，
        //     底部说明从 y≈700 起。0.95 对应 y=684，正落在这段留白里。
        let bandTopRatio = 0.95
        let band = CGRect(
            x: 0,
            y: canvasSize.height * bandTopRatio,
            width: canvasSize.width,
            height: canvasSize.height * (1 - bandTopRatio)
        )
        let loadingBand = try XCTUnwrap(loading.cropping(to: band), "loading 下半张裁剪失败")
        let loadedBand = try XCTUnwrap(loaded.cropping(to: band), "loaded 下半张裁剪失败")

        XCTAssertEqual(
            SnapshotHarness.pixelDifferenceRatio(loadingBand, loadedBand),
            0,
            """
            加载态的订单区高度与有数据态不同 —— 加载完成时页面下方的 \
            Quick actions 与底部说明会整体位移，用户会以为点错了。

            改法：骨架必须复用真实卡片（见 HomeContent.loadingCards），\
            不要另画一套灰方块或居中 spinner。当前两态的卡片高度差导致下半张错位。
            """
        )
    }

    /// 加载态屏幕上不得出现任何文字。
    ///
    /// 「加载中显示 Loading… 字样」是本卡明确不要的做法：占位文字会和数据
    /// 一起消失、又和新内容一起出现，视觉上比骨架块更吵。
    /// 这条钉的是「加文案时别顺手把它写进屏幕」，读屏文案走
    /// `loadingAccessibilityLabel`，它不在 `allStrings` 里。
    func testLoadingShowsNoVisibleCopy() {
        XCTAssertFalse(
            HomeCopy.allStrings.contains(HomeCopy.loadingAccessibilityLabel),
            "加载态的无障碍文案混进了可见文案清单 —— 说明它会被画到屏幕上"
        )
        XCTAssertFalse(
            HomeCopy.loadingAccessibilityLabel.isEmpty,
            "加载态必须有读屏文案，否则读屏用户听到的是一片空白"
        )
    }

    // MARK: - 收尾

    /// 「因环境指纹不同而跳过」必须看得见。
    ///
    /// `SnapshotHarness` 在渲染环境与基线记录时不一致时会**跳过**像素比对
    /// 而不是失败（跨机器抗锯齿差异）。如果哪天全部跳过而没人知道，
    /// 这一组基线就退化成形式测试了。所以把跳过清单打出来。
    override func tearDown() {
        super.tearDown()
        let skipped = SnapshotHarness.skippedCrossEnvironment
        if !skipped.isEmpty {
            print("⚠️ 本轮因环境指纹不同跳过的基线：\(skipped.joined(separator: ", "))")
        }
    }
}
