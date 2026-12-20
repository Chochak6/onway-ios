import XCTest
import SwiftUI
import OnwayDomain
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// 订单列表（T173）的像素基线与结构断言。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么基线名带 `OrdersListContent_` 前缀
/// ─────────────────────────────────────────────────────────────────────────
///
/// 门禁 G-16 按 **View 名**逐组件核对基线数量：
/// `ls __Snapshots__ | grep -cE "^${ViewName}[_\.]"` 要 ≥ 2 张。
/// 本卡新增的 View 是 `OrdersListContent`（内容层，可离屏渲染）与
/// `OrdersListView`（外壳，body 里是 AppScreen → 结构性豁免）。
///
/// 所以三张图的前缀必须是 `OrdersListContent_`，否则门禁判「0 张基线」。
/// 卡面写的 `OrdersList_active` 这类短名会被 G-16 判缺基线 —— 这是命名必须
/// 跟着机器检查走的例子，不是随意改名。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 这组基线守的是什么
/// ─────────────────────────────────────────────────────────────────────────
///
/// 设计图 22-order-list.png 里，大标题「Orders」+ 副标题「N orders」+ 右上
/// 搜索按钮由外壳的 `AppScreen(title:subtitle:trailing:)` 承担，`AppScreen`
/// 的 body 是 ScrollView、`ImageRenderer` 拍不到。所以本文件守的是内容层：
///
///   1. 分段控件 Active / Completed
///   2. 订单卡四行（状态+单号 / 货物·重量+服务 / 起终点 / 发丝线 / 时间+价格）
///   3. 空态
///
/// 「两段切换后内容确实不同」不靠像素单独证明：下面有纯逻辑断言（两段的
/// 单号集合互不相交、条数不同、副标题文案不同），再叠加一条两段渲染差异
/// 断言。三条加起来才算证据。
final class OrdersListSnapshotTests: XCTestCase {

    /// Active 段画布：四张卡全部落在画面内。
    ///
    /// 高度按「四张卡 + 分段」实测撑开，留一点余量而不是给满屏：
    /// 画布过高时多出来的空白会让「卡片被删掉一张」这种回归也能通过
    /// （差别只落在几百个像素上，占比被摊薄）。
    private let activeCanvas = CGSize(width: 393, height: 780)

    /// Completed 段与空态画布：内容只有两张卡 / 一个空态，用矮画布。
    private let shortCanvas = CGSize(width: 393, height: 440)

    // MARK: - 像素基线

    @MainActor
    func testOrdersListActive() throws {
        try SnapshotHarness.assert(
            stage(OrdersListContent(
                section: .active,
                orders: OrdersListSampleData.orders(in: .active)
            )),
            name: "OrdersListContent_active",
            size: activeCanvas,
            tolerance: 0.02
        )
    }

    @MainActor
    func testOrdersListActiveDark() throws {
        try SnapshotHarness.assert(
            stage(OrdersListContent(
                section: .active,
                orders: OrdersListSampleData.orders(in: .active)
            )),
            name: "OrdersListContent_active_dark",
            size: activeCanvas,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    @MainActor
    func testOrdersListCompleted() throws {
        try SnapshotHarness.assert(
            stage(OrdersListContent(
                section: .completed,
                orders: OrdersListSampleData.orders(in: .completed)
            )),
            name: "OrdersListContent_completed",
            size: shortCanvas,
            tolerance: 0.02
        )
    }

    @MainActor
    func testOrdersListEmpty() throws {
        try SnapshotHarness.assert(
            stage(OrdersListContent(section: .active, orders: [])),
            name: "OrdersListContent_empty",
            size: shortCanvas,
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

    // MARK: - 两段切换确实不同（本卡要求的证据）

    /// 两段的订单**集合**必须不同，而且是互不相交的两组。
    ///
    /// 只断言「条数不同」不够：两段各放同样 2 条不同的单也能通过。
    /// 这里断言三件事：两组都非空、两组单号互不相交、合起来等于全量。
    func testActiveAndCompletedHoldDisjointOrders() {
        let active = OrdersListSampleData.orders(in: .active)
        let completed = OrdersListSampleData.orders(in: .completed)

        XCTAssertFalse(active.isEmpty, "Active 段不能为空，否则「两段不同」无从谈起")
        XCTAssertFalse(completed.isEmpty, "Completed 段不能为空，否则这条断言等于只比了「有 vs 无」")

        let activeIDs = Set(active.map(\.id))
        let completedIDs = Set(completed.map(\.id))
        XCTAssertTrue(
            activeIDs.isDisjoint(with: completedIDs),
            "同一张订单同时出现在两段：\(activeIDs.intersection(completedIDs))"
        )

        XCTAssertEqual(
            activeIDs.union(completedIDs).count,
            OrdersListSampleData.allOrders.count,
            "有订单既不在 Active 也不在 Completed —— 分段归属有空洞"
        )

        XCTAssertNotEqual(
            active.count, completed.count,
            "两段条数恰好相同会让「切换后条数变了」这条肉眼证据消失，样例数据应保持不同"
        )
    }

    /// 分段归属必须与「终态」定义一致。
    ///
    /// 这条挡的是「把 delivered 塞进 Active」这类错误 ——
    /// 类型上抓不到（delivered 是合法状态），只有归属判断能抓。
    func testSectionMembershipFollowsTerminality() {
        // T920：新增 `.all`（全部订单）＝ 任何状态都属于它；`.active`/`.completed` 仍按终态互斥。
        for status in OrderStatus.allCases {
            XCTAssertTrue(OrdersListSection.all.contains(status), "\(status.rawValue) 必须属于「全部」段")
            let binary = OrdersListSection.allCases.filter { $0 != .all && $0.contains(status) }
            XCTAssertEqual(
                binary.count, 1,
                "\(status.rawValue) 在「进行中/已完成」中应恰好属于一段，实际属于 \(binary.count) 段"
            )
            let expected: OrdersListSection = status.isTerminal ? .completed : .active
            XCTAssertEqual(binary.first, expected, "\(status.rawValue) 的归属与 isTerminal 不一致")
        }
        XCTAssertEqual(OrdersListSection.allCases, [.all, .active, .completed],
                       "分段顺序按设计 13：全部 / 进行中 / 已完成")
    }

    /// 副标题在两段下必须给出不同文案（外壳传给 AppScreen 的就是它）。
    func testCountSubtitleDiffersBetweenSections() {
        let active = OrdersListSampleData.orders(in: .active).count
        let completed = OrdersListSampleData.orders(in: .completed).count

        XCTAssertNotEqual(
            OrdersListCopy.countSubtitle(active),
            OrdersListCopy.countSubtitle(completed),
            "两段副标题文案相同，用户看不出「切换生效了」"
        )
    }

    /// 单复数：1 条时不能显示 `1 orders`。
    func testCountSubtitleIsSingularForOne() {
        let one = OrdersListCopy.countSubtitle(1)
        let two = OrdersListCopy.countSubtitle(2)

        XCTAssertNotEqual(one, two, "1 条与 2 条用了同一条文案")
        XCTAssertFalse(one.contains("%d"), "单数文案还留着格式占位符：\(one)")
        XCTAssertFalse(two.contains("%d"), "复数文案的占位符没有被替换：\(two)")
    }

    /// 两段**渲染结果**必须真的不同（像素级）。
    ///
    /// 逻辑上集合不同，不代表视觉上也不同 —— 比如两段都渲染成空态、
    /// 或者内容被裁掉只剩分段控件，逻辑断言全绿而画面是错的。
    @MainActor
    func testActiveAndCompletedRenderDifferently() throws {
        let active = try XCTUnwrap(
            SnapshotHarness.render(
                stage(OrdersListContent(
                    section: .active,
                    orders: OrdersListSampleData.orders(in: .active)
                )),
                size: activeCanvas
            ),
            "Active 段渲染失败"
        )
        let completed = try XCTUnwrap(
            SnapshotHarness.render(
                stage(OrdersListContent(
                    section: .completed,
                    orders: OrdersListSampleData.orders(in: .completed)
                )),
                size: activeCanvas
            ),
            "Completed 段渲染失败"
        )

        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(active, completed),
            0.02,
            "两段渲染结果几乎相同，说明切换没有真正换内容"
        )
    }

    // MARK: - 空态与失败态

    /// 空数组必须走空态：文案是 `.noData` 那一套，不是错误提示。
    ///
    /// 这条挡的是「把空列表当成错误」——那会让新用户一进来就看到红字。
    /// `EmptyStateView` 的变体选择由本层决定，所以断言放在这里。
    func testEmptyCopyIsNoDataNotFailure() {
        let title = OrdersListCopy.emptyTitle.lowercased()
        let message = OrdersListCopy.emptyMessage.lowercased()

        for forbidden in ["error", "failed", "retry", "失败", "重试"] {
            XCTAssertFalse(title.contains(forbidden), "空态标题混入了错误语义：\(title)")
            XCTAssertFalse(message.contains(forbidden), "空态说明混入了错误语义：\(message)")
        }
    }

    /// 金额缺失时显示占位 `--`，不显示 `RM 0.00`。
    ///
    /// 后者会让用户以为这单免费 —— 与 `OrderCard` 的 error 态同一口径。
    func testMissingAmountFallsBackToPlaceholder() {
        let missing = OrdersListOrder(
            id: "GP-0",
            status: .pending,
            cargo: "Box",
            weight: "1 kg",
            serviceType: .express,
            pickup: "A",
            dropoff: "B",
            note: .matchesFound(count: 0),
            amount: nil
        )
        XCTAssertEqual(missing.amountText, OrdersListOrder.missingValue)
        XCTAssertNotEqual(missing.amountText, "RM 0.00", "缺失金额被显示成 0 元")
    }

    // MARK: - 文案

    /// 文案清单不得为空，且必须已经过 L10n（不是空串）。
    ///
    /// 空串说明 key 在 catalog 里缺失或拼错 —— 这种情况界面会显示 key 本身，
    /// 但代码不报错。这条把「拿到的是一句真文案」钉住。
    func testAllStringsAreResolved() {
        let strings = OrdersListCopy.allStrings
        XCTAssertEqual(strings.count, 17, "T920 文案条数 9→17（新增 listSubtitle、全部段、6 个中文状态胶囊标题）：增删层都要同步更新这条断言")
        for text in strings {
            XCTAssertFalse(text.isEmpty, "有一条文案解析成了空串")
            XCTAssertFalse(
                text.contains("orders."),
                "文案里出现了未解析的 key：\(text)"
            )
        }
    }

    /// 样例数据必须与设计图一致（Active 段的前两张）。
    ///
    /// 样例值一旦漂移，基线图与设计图的对照就失去意义。
    func testActiveSampleMatchesDesignReference() {
        let active = OrdersListSampleData.orders(in: .active)
        XCTAssertEqual(active.count, 4, "设计图 Active 段展示 4 张卡")

        let first = active[0]
        XCTAssertEqual(first.id, "GP-2614")
        XCTAssertEqual(first.status, .inTransit)
        XCTAssertEqual(first.cargo, "Small parcel")
        XCTAssertEqual(first.weight, "2 kg")
        XCTAssertEqual(first.serviceType, .express)
        XCTAssertEqual(first.pickup, "Pavilion KL")
        XCTAssertEqual(first.dropoff, "Mid Valley Megamall")

        let second = active[1]
        XCTAssertEqual(second.id, "GP-2609")
        XCTAssertEqual(second.status, .accepted)
        XCTAssertEqual(second.cargo, "Documents")
        XCTAssertEqual(second.weight, "0.5 kg")
        XCTAssertEqual(second.serviceType, .sameDay)
    }

    // MARK: - 收尾

    /// 「因环境指纹不同而跳过」必须看得见。
    override func tearDown() {
        super.tearDown()
        let skipped = SnapshotHarness.skippedCrossEnvironment
        if !skipped.isEmpty {
            print("⚠️ 本轮因环境指纹不同跳过的基线：\(skipped.joined(separator: ", "))")
        }
    }
}
