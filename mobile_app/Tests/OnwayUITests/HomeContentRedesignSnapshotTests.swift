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

    /// 扫描/比对只在下半区进行时，从画布高度的哪个比例开始。
    ///
    /// ⚠ 这**不是**裁切锚点，别把它当成当年那个会被挪来挪去的比例：
    ///   · 裁切锚点（已删除）：决定「留白带具体在哪一行」，布局一变就要重估
    ///   · 这个范围（保留）：只回答「从哪往下找」，宽松到布局怎么变都成立
    ///
    /// 为什么 0.6 是安全的：首页自上而下是「主操作卡 / In progress / 底部说明」，
    /// 订单卡与它下面的留白、说明一定落在下半区。这个先验比原来的 0.945 宽得多，
    /// 不承担精确度 —— 精确度由 `cardBottomWhitespace` 从像素里找。
    private let lowerHalfStartRatio: CGFloat = 0.6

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
        // T664：第一行改只读后新增「暂无历史订单」说明 1 条。16 + 1 = 17。
        // T697：悬浮卡拆层新增等待态标题 1 条。17 + 1 = 18。
        // T719（T715 方向甲减法）：主操作卡三行说明 sendEntryBody 与底部
        // 付款长句 paymentNote 两段提示不再在首页渲染 → 从 HomeCopy.allStrings
        // 移出。18 − 2 = 16。两段文案的 L10n 键（home.send.entry.body /
        // home.note.cashOnly）与 HomeCopy 属性都保留（Help/条款、B4/B9 价区
        // 仍用），只是不出现在首页屏幕上 → 本清单（屏幕可见文案）不再列它们。
        XCTAssertEqual(strings.count, 16, "文案条数变了：新增或删除层都要同步更新这条断言")

        // 2. 主操作卡（T719：只剩图标 + 标题 + chevron，无说明）
        XCTAssertTrue(strings.contains(HomeCopy.sendEntryTitle), "缺主操作卡标题")
        XCTAssertFalse(strings.contains(HomeCopy.sendEntryBody), "T719：主操作卡说明已从首页移除，不应再出现在可见文案清单")
        // 3. 区块标题 + 唯一计数（T719）
        XCTAssertTrue(strings.contains(HomeCopy.inProgressTitle), "缺 In progress 区块标题")
        XCTAssertTrue(strings.contains(HomeCopy.seeAllTitle), "缺 View all")
        // 5 + 6. 下单主卡内的入口三行（T467：原底部独立快捷入口区块已并入这里）
        XCTAssertTrue(strings.contains(HomeCopy.repeatTitle), "缺 Repeat a past request")
        XCTAssertTrue(strings.contains(HomeCopy.savedRoutesTitle), "缺 Saved routes")
        XCTAssertTrue(strings.contains(HomeCopy.historyTitle), "缺 History")
        XCTAssertTrue(strings.contains(HomeCopy.comingSoon), "缺「即将上线」标记")
        // 7. 底部付款长句：T719 起首页 0 处（键仍保留，见 testPaymentNote…）
        XCTAssertFalse(strings.contains(HomeCopy.paymentNote), "T719：付款长句已从首页移除，不应再出现在可见文案清单")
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
        //   · 0.95 → T469 卡片每条多出「状态段」一行后，卡片整体又变高，
        //     0.95（y=684）再次落进卡内 —— 同样是误报。
        //
        // 当前实测（T469 基线）：卡片内容到 y≈675，卡后留白 **678–697**，
        // 底部说明文字从 y≈699 起。取 0.94（y≈677）作为起点虽然落在留白边缘，
        // 但比对窗口只到 0.97（y≈698）为止 —— 再往下就进底部说明的文字差异区。
        //
        // 也就是说：**窗口要窄，只框「卡后留白」这一段**。框大了必然把
        // 「灰条 vs 文字」的差异算进位移，那正是这个测试历来误报的根因。
        // ── 锚点：按内容定位，不用比例（T472）─────────────────────────
        //
        // 上面那段历史里每一次「挪比例」，本质都是在追同一个东西：
        // **订单卡底边与底部说明起点之间的那片留白**。它随布局移动，
        // 而比例是死的，所以布局一变就必须重新目测。
        //
        // 现在改成从像素里把这个结构找出来：两态各自独立求「卡后留白」的上下界，
        // 再取两态留白带的交集作比对窗口。交集非空本身约束了两态留白没有完全错开；
        // 内容是否真的一致由下面两条判据负责（见下方「比对窗口取交集」说明）。
        let loadingWhitespace = try XCTUnwrap(
            Self.cardBottomWhitespace(in: loading, canvasHeight: Int(canvasSize.height)),
            """
            加载态：找不到「订单卡底边与底部说明起点之间的留白带」。

            这条测试靠自动识别卡底与说明起点来定位比对窗口，扫不到说明页面结构
            与它假设的「卡 / 留白 / 说明」三段式不一样了（例如多了一层满宽背景、
            或留白被压缩到不足 1 行）。

            这不是「跳过」，是失败：静默退回某个比例会让这条测试重新变成
            「追比例」的老问题，而且从此永远绿 —— 比没有更糟。
            该怎么做：先看 HomeContent 的垂直结构是否变了；若确实变了，
            调整本函数里对「留白带」的定义（见 cardBottomWhitespace 注释），
            不要改回硬编码比例。
            """
        )
        let loadedWhitespace = try XCTUnwrap(
            Self.cardBottomWhitespace(in: loaded, canvasHeight: Int(canvasSize.height)),
            "有数据态：找不到「订单卡底边与底部说明起点之间的留白带」（原因同上）"
        )

        // 比对窗口取两态留白带的**交集**。
        //
        // 为什么不要求两态锚点逐像素相等：卡底边带抗锯齿，同一块留白在两态里
        // 可能差 1 行归属（实测 loading 677..697 / loaded 678..697）。
        // 那一行差异属于**卡片边缘**，不是「下方内容位移」—— 拿它当红是误报，
        // 而这个测试历来正是被这类边缘差异逼着调比例。
        //
        // 真正该守的两件事由下面两条判据各自负责：
        //   · 判据 1：留白带内逐像素相同（容差 0）—— 留白本身没变
        //   · 判据 2：整个下半区最优位移 dy = 0 —— 下方内容没有整体位移
        // 交集窗口保证：比的确实是「两态都确认是留白」的那一段，不越界到卡片或说明。
        // 再向内缩 1 像素：交界处那一行带抗锯齿，属于卡片底边/说明顶边的过渡，
        // 不属于「留白」。缩 1 行是**固定的边缘余量**，不是比例 ——
        // 它不随画布高度变化，也不需要在布局改动后重新估算。
        let intersection = loadingWhitespace.intersection(loadedWhitespace)
        let band = intersection.insetBy(dx: 0, dy: 1)
        guard !band.isNull, band.height >= 1 else {
            // 交集为空就**到此为止**：继续往下会变成「裁剪失败」，把
            // 「布局错开了」这个真因掩盖成一句看不出所以然的 nil。
            XCTFail("""
            两态的留白带没有交集 —— 两态的卡底/说明起点已经错开到完全不重叠，
            这不是抗锯齿级的差异，是布局真的变了（下方内容发生了位移）。
            加载态留白带：\(loadingWhitespace)  有数据态留白带：\(loadedWhitespace)
            """)
            return
        }
        let loadingBand = try XCTUnwrap(loading.cropping(to: band), "loading 留白带裁剪失败")
        let loadedBand = try XCTUnwrap(loaded.cropping(to: band), "loaded 留白带裁剪失败")

        // ── 判据 1：留白带内逐像素相等（容差 0）──────────────────────────
        // 这一条证明「卡后留白在加载态与有数据态完全一致」。
        XCTAssertEqual(
            SnapshotHarness.pixelDifferenceRatio(loadingBand, loadedBand),
            0,
            """
            加载态的订单区高度与有数据态不同 —— 加载完成时页面下方的内容 \
            会整体位移，用户会以为点错了。

            改法：骨架必须复用真实卡片（见 HomeContent.loadingCards），\
            不要另画一套灰方块或居中 spinner。当前两态的卡片高度差导致下半张错位。
            """
        )

        // ── 判据 2：整幅下半区的位移量为 0（交叉相关）───────────────────
        // 窄带只证明「那一段留白没变化」，证明不了「整页没有整体位移」——
        // 万一两态一起平移、窄带恰好落在等价的留白里，判据 1 会误过。
        // 这里在**整个下半区**（y ≥ 60%）上找让两图最相似的那个 dy：
        // 布局一致时最优 dy 必然是 0；任何整体位移（哪怕 1px）都会让最优 dy
        // 变成非 0，这里立刻红。返回值是「b 的采样行 y+dy 与 a 的第 y 行对齐」，
        // 因此符号只表达相对方向：有数据态向下偏 1px 时常见为 -1；反向偏为 +1。
        // 这条判据只断言 `dy == 0`，不依赖正负号。
        //
        // 为什么用交叉相关而不是直接比像素：下半区含「灰条 vs 真实文字」，
        // 内容本来就不同，直接比必然非 0。找最优位移则只看**位置**是否对齐，
        // 正是「有没有跳」该问的问题。
        let halfBand = CGRect(
            x: 0,
            y: canvasSize.height * lowerHalfStartRatio,
            width: canvasSize.width,
            height: canvasSize.height * (1 - lowerHalfStartRatio)
        )
        let loadingHalf = try XCTUnwrap(loading.cropping(to: halfBand), "loading 下半区裁剪失败")
        let loadedHalf = try XCTUnwrap(loaded.cropping(to: halfBand), "loaded 下半区裁剪失败")
        XCTAssertEqual(
            Self.bestVerticalShift(loadingHalf, loadedHalf, maxShift: 3),
            0,
            """
            加载态与有数据态的下半区存在整体位移 —— 加载完成时页面内容会跳一下。
            最优位移必须为 0（布局完全对齐），非 0 说明两态的卡片高度仍不一致。
            """
        )
    }

    /// 在渲染图里找出「订单卡底边 → 底部说明起点」之间那片留白带。
    ///
    /// ## 为什么要有它（T472）
    ///
    /// 这条测试原来用 `canvasSize.height * 0.945` 这类比例裁窗口。比例是**死的**，
    /// 而留白带随布局移动 —— 于是每改一次页面就要人眼重估一次数字。
    /// 历史记录：0.62 → 0.72 → 0.95 → 0.945-0.968，四次全是在追布局。
    ///
    /// 现在改成从像素里把这个结构**找出来**：比例消失，锚点跟着内容走。
    ///
    /// ## 判据（只扫下半区，不依赖任何颜色常量）
    ///
    /// 1. **行是否「空行」**：采样点的颜色种类不超过 3。
    ///    留白行只有背景色、卡片白与少量抗锯齿过渡色；文字/图标行颜色种类明显更多。
    ///    用「种类数」而不是「等于某个背景色常量」：换主题、换深浅色都不用改这里。
    /// 2. 在 `y >= 0.5 × canvasHeight` 的下半区里找**最长的一段连续空行**，
    ///    它就是「订单卡底边 → 底部说明起点」之间的留白带。下半区要求这段留白下方
    ///    仍不到图像最底行，避免把页面末尾空白误当留白带。
    /// 3. `0.5` 只是**扫描下限先验**，不是定位比例：它只排除上半区骨架/卡片差异，
    ///    精确上下界由最长连续空行算法给出。调用方的下半区判据 2 用 0.6，
    ///    这里用更宽的 0.5 是为了多扫几十行也不伤正确性，但仍不能宽到上半区。
    ///
    /// ## 找不到时返回 nil（调用方必须显式失败）
    ///
    /// 刻意不返回「默认窗口」：静默兜底会让这条测试重新变回「永远绿」，
    /// 那比现在的追比例更糟。调用方用 `XCTUnwrap` 把它变成红。
    ///
    /// - Returns: 留白带的矩形（整幅宽）；找不到返回 nil。
    static func cardBottomWhitespace(in image: CGImage, canvasHeight: Int) -> CGRect? {
        let px = SnapshotHarness.pixels(image)
        guard px.bpp > 0, image.width > 0, image.height > 0 else { return nil }

        /// 这一行是不是「空行」——只由背景/卡片两种浅色组成，**没有任何字形像素**。
        ///
        /// 为什么不是「整行纯色」：卡片白（`ffffff`）与页面背景（`f8fafc`）不同，
        /// 一行里同时出现两者是正常的（卡片边缘那一行），但那一行仍然没有内容。
        /// 实测留白行是 `f8fafc ffffff ffffff …`，纯色判据会把它误判成「有内容」。
        ///
        /// 所以判据改成**颜色种类数**：采样整行颜色并去重，超过 3 种就不是空行。
        /// 留白行实测只有背景色、卡片白及少量过渡色
        /// （诊断数据里底部说明那行出现 `1f7f78`、`4e5865` 这类额外颜色）。
        /// 用种类数而不是「等于某个颜色常量」，换主题、换深浅色都不用改这里。
        /// 这里没有亮度阈值：浅色文字（例如 `d9e9e8`）也会增加颜色种类而被识别为非空行。
        func isBlankRow(_ y: Int) -> Bool {
            let step = max(1, image.width / 64)
            var colors = Set<UInt32>()
            var x = 0
            while x < image.width {
                let o = y * px.bytesPerRow + x * px.bpp
                guard o + 2 < px.bytes.count else { return false }
                let r = UInt32(px.bytes[o]), g = UInt32(px.bytes[o + 1]), b = UInt32(px.bytes[o + 2])
                colors.insert((r << 16) | (g << 8) | b)
                // 超过 3 种颜色就不可能是空行，早退
                if colors.count > 3 { return false }
                x += step
            }
            return true
        }

        // 只在下半区找：留白带一定在订单卡之下。
        // 0.5：比调用方的 0.6 更宽一档 —— 这里只要「别扫到上半区」，
        // 宽一点没有代价（多扫几十行），窄了反而可能漏掉留白。
        let lowerBound = Int(Double(canvasHeight) * 0.5)
        guard lowerBound < image.height else { return nil }

        // 在下半区里找**最长的一段连续空行** —— 那就是「卡底到说明之间」的留白带。
        //
        // 为什么不是「从底部往上第一段空行」：那样会被边缘抗锯齿的 1 行差异带偏
        // （实测两态会差 1 行，导致断言在「起点相等」上误红）。
        // 最长段是稳定的：它是同一块留白，边缘那一行的归属不影响它的范围。
        // 收集所有连续空行段，**先剔除贴到页面底边的那一段**（T481）。
        //
        // 为什么必须剔除：首页把入口卡的三行搬走后，卡片与底部说明之间几乎贴住，
        // 最长的空行段变成了「说明文字以下的页尾空白」（实测 y=687..719 到底）。
        // 若仍按「最长段」选，就会选到页尾那段，随后被下面
        // `whitespaceEnd + 1 < image.height` 的守卫判成 nil ——
        // 于是这条测试在结构变化后报「找不到留白带」，而真正的留白一直存在。
        // 剔除页尾段之后选最长，仍然满足原意：找的是「卡底与说明之间」那块。
        var runs: [(start: Int, end: Int)] = []
        var runStart: Int? = nil
        var y = lowerBound
        while y < image.height {
            if isBlankRow(y) {
                if runStart == nil { runStart = y }
            } else if let s0 = runStart {
                runs.append((s0, y - 1))
                runStart = nil
            }
            y += 1
        }
        // 末尾没有闭合的段 → 它一直延伸到页面底边，属于页尾空白，不收录。
        var best: (start: Int, end: Int)? = nil
        for r in runs where r.end + 1 < image.height {
            if best == nil || (r.end - r.start) > (best!.end - best!.start) { best = r }
        }
        guard let whitespace = best else { return nil }
        let whitespaceStart = whitespace.start
        let whitespaceEnd = whitespace.end

        // 留白带必须真的有高度，且下方必须还有内容（底部说明），
        // 否则「留白」可能只是页面末尾的空白 —— 那种情况不该被当成比对窗口。
        guard whitespaceEnd > whitespaceStart else { return nil }
        guard whitespaceEnd + 1 < image.height else { return nil }

        return CGRect(
            x: 0,
            y: whitespaceStart,
            width: image.width,
            height: whitespaceEnd - whitespaceStart + 1
        )
    }

    /// 一维交叉相关：在 `[-maxShift, maxShift]` 里找让 `a` 与 `b` 最相似的竖直位移。
    ///
    /// 返回最优 `shift`：实现将 a 的第 `y` 行与 b 的第 `y + shift` 行比较。
    /// 因此 `shift` 表示**到 b 中找 a 对应行的行偏移**，不是 SwiftUI `offset(y:)`
    /// 的带符号位移值。若 b 的内容相对 a 向下偏 1px，最优采样通常是 `shift == -1`
    /// （要用上一行才能对齐）；向上偏 1px 则为 `+1`。判据只要求返回 `0`。
    /// 判据用「位置是否对齐」，而不是「内容是否相同」—— 加载态下半区本来就有
    /// 灰条，与真实文字不可能逐像素相同，但那不代表页面跳了。
    static func bestVerticalShift(_ a: CGImage, _ b: CGImage, maxShift: Int) -> Int {
        let pa = SnapshotHarness.pixels(a)
        let pb = SnapshotHarness.pixels(b)
        guard pa.bpp > 0, pb.bpp > 0 else { return .max }

        let height = a.height
        let width = a.width
        var best = 0
        var bestScore = Double.greatestFiniteMagnitude

        for shift in -maxShift...maxShift {
            var total = 0
            var count = 0
            // 每 2 像素取一行、每 3 像素取一列：够稳且比全量快一个数量级。
            var y = maxShift
            while y < height - maxShift {
                let yb = y + shift
                if yb >= 0 && yb < height {
                    for x in stride(from: 0, to: width, by: 3) {
                        let ia = y * pa.bytesPerRow + x * pa.bpp
                        let ib = yb * pb.bytesPerRow + x * pb.bpp
                        for c in 0..<min(pa.bpp, 3) {
                            total += abs(Int(pa.bytes[ia + c]) - Int(pb.bytes[ib + c]))
                        }
                        count += 1
                    }
                }
                y += 2
            }
            guard count > 0 else { continue }
            let score = Double(total) / Double(count)
            if score < bestScore {
                bestScore = score
                best = shift
            }
        }
        return best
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
