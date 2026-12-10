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
        XCTAssertEqual(strings.count, 9, "文案条数变了：新增或删除层都要同步更新这条断言")

        // 2. 主操作卡
        XCTAssertTrue(strings.contains(HomeCopy.sendEntryTitle), "缺主操作卡标题")
        XCTAssertTrue(strings.contains(HomeCopy.sendEntryBody), "缺主操作卡说明")
        // 3. 区块标题
        XCTAssertTrue(strings.contains(HomeCopy.inProgressTitle), "缺 In progress 区块标题")
        XCTAssertTrue(strings.contains(HomeCopy.seeAllTitle), "缺 See all")
        // 5. 区块标题
        XCTAssertTrue(strings.contains(HomeCopy.quickActionsTitle), "缺 Quick actions 区块标题")
        // 6. 快捷入口两行
        XCTAssertTrue(strings.contains(HomeCopy.repeatTitle), "缺 Repeat a past request")
        XCTAssertTrue(strings.contains(HomeCopy.savedAddressesTitle), "缺 Saved addresses")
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
        XCTAssertEqual(orders.count, 2, "设计图只展示 2 条进行中的订单")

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
