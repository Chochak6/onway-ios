import XCTest
import SwiftUI
import OnwayDomain
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// B6 候选人详情（T220）的像素基线与结构断言。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 这组基线守的是什么
/// ─────────────────────────────────────────────────────────────────────────
///
/// 设计图 `10-candidate.png` 里，大标题（承运人姓名）与返回按钮由外壳的
/// `AppScreen(title:showsBack:)` 承担；`AppScreen` 的 body 是 ScrollView，
/// `ImageRenderer` 拍不到，所以本文件守的是**内容层**：
///
///   1. 头部卡（头像 + 姓名 + `96% match` + `18 min away`）
///   2. 三张明细卡（Route / Time window / Vehicle capacity）
///   3. 每卡的匹配分百分比（**数据缺失时不出现**，见下）
///   4. 底部 `Request this carrier`
///
/// 基线名以 `CandidateDetailContent_` 开头：门禁 G-16 按 **View 名**逐组件核对
/// 基线数量（`grep -cE "^${ViewName}[_\.]"` ≥ 2），本卡新增的可渲染 View 就叫
/// `CandidateDetailContent`。外壳 `CandidateDetailView` 的 body 里是 AppScreen，
/// 按结构被判为 shell 而豁免。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么除了像素还要有逻辑断言
/// ─────────────────────────────────────────────────────────────────────────
///
/// 本卡最容易做错的一处不是布局，而是**把「恒为 0 的分项」画成真实分数**。
/// 那种错误在像素上是「多了三个 0%」，肉眼很容易当成正常；而它给用户的结论是
/// 「这位承运方完全不匹配」——与「我们还没拿到这几个数」正好相反。
///
/// 像素基线证明不了「这里到底该不该画」，所以退化判定单独抽成
/// `CandidateDetailContent.isBreakdownMissing(_:)` 并用纯逻辑断言钉死。
final class CandidateDetailSnapshotTests: XCTestCase {

    /// 内容层画布。
    ///
    /// 高度按「头部卡 + 三张明细卡 + 按钮」实测撑开；刻意不拉满整屏：
    /// 画布过高时多出来的空白会把「少了一张卡」这类回归摊薄到看不出来。
    private let canvasSize = CGSize(width: 393, height: 852)

    // MARK: - 像素基线

    @MainActor
    func testCandidateDetailDefault() throws {
        try SnapshotHarness.assert(
            stage(CandidateDetailContent(
                candidate: CandidateDetailPreviewData.withBreakdown,
                context: CandidateDetailPreviewData.context
            )),
            name: "CandidateDetailContent_default",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testCandidateDetailDefaultDark() throws {
        try SnapshotHarness.assert(
            stage(CandidateDetailContent(
                candidate: CandidateDetailPreviewData.withBreakdown,
                context: CandidateDetailPreviewData.context
            )),
            name: "CandidateDetailContent_default_dark",
            size: canvasSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    /// 内容层加页面底色与页边距，与 `AppScreen` 里的实际排布一致。
    ///
    /// 底色用 `AppColor.background`（卡面要求），不用 `AppBackdrop`：
    /// 背景玻璃在 ImageRenderer 里会参与半透明合成，深浅两条基线的底色
    /// 会随渲染时机漂移，基线守不住。
    private func stage<V: View>(_ view: V) -> some View {
        // T862 玻璃重设计：页面底换成 AppGlassCanvas（与 CandidateDetailView 外壳一致）。
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - 退化判定（本卡最重要的一条）

    /// 三个加权项全 0 → 判为数据缺失。
    ///
    /// 这就是「当前后端真实状态」：服务端还没按 §7.6 返回分项。
    func testAllZeroBreakdownIsTreatedAsMissing() {
        let missing = CandidateDetailPreviewData.breakdownMissing
        XCTAssertTrue(
            CandidateDetailContent.isBreakdownMissing(missing.breakdown),
            "三项全 0 必须判为数据缺失 —— 否则界面会画出「路线 0 分」，让用户以为完全不匹配"
        )
    }

    /// 有任一项非 0 → 判为可用，四张分项都要画。
    ///
    /// 反方向也要钉：如果判定写成「任一项为 0 就算缺失」，
    /// 那只要有一项真的是 0 分，整块分项就会被悄悄藏起来，用户永远看不到真实差异。
    func testNonZeroBreakdownIsTreatedAsAvailable() {
        let available = CandidateDetailPreviewData.withBreakdown
        XCTAssertFalse(
            CandidateDetailContent.isBreakdownMissing(available.breakdown),
            "四项都有值时不该被判成缺失"
        )
    }

    /// 只有一项非 0 也必须算「可用」。
    ///
    /// 这条挡的是把判据写成 `||`（「任一为 0 就算缺失」）的错法：
    /// 那样「路线确实 0 分」的真实数据会被整块藏掉。
    func testSingleNonZeroComponentStillCountsAsAvailable() {
        let onlyRoute = MatchScoreBreakdown(
            routeSimilarity: score(0.5),
            capacityMatch: score(0),
            timeCompatibility: score(0),
            detourPenalty: score(0),
            total: score(0.5)
        )
        XCTAssertFalse(
            CandidateDetailContent.isBreakdownMissing(onlyRoute),
            "只要有一项非 0 就不能判为缺失，否则真实的 0 分会被掩盖"
        )
    }

    /// 0…1 → 0…100 的取整。
    ///
    /// 边界值单列：`0.96` 必须显示 96%（不是 95%），`0.995` 进位到 100%。
    func testPercentRounding() {
        XCTAssertEqual(CandidateDetailContent.percent(score(0.96)), 96)
        XCTAssertEqual(CandidateDetailContent.percent(score(0)), 0)
        XCTAssertEqual(CandidateDetailContent.percent(score(1)), 100)
        XCTAssertEqual(CandidateDetailContent.percent(score(0.995)), 100)
        XCTAssertEqual(CandidateDetailContent.percent(score(0.884)), 88)
    }

    /// T960：选中态与未选中态必须渲染出可见差异（按钮文案/勾选 + 确认提示）。
    @MainActor
    func testSelectedStateRendersDifferentlyFromUnselected() throws {
        let available = try XCTUnwrap(
            SnapshotHarness.render(
                stage(CandidateDetailContent(
                    candidate: CandidateDetailPreviewData.withBreakdown,
                    context: CandidateDetailPreviewData.context
                )),
                size: canvasSize
            ),
            "未选中版本渲染失败"
        )
        let selected = try XCTUnwrap(
            SnapshotHarness.render(
                stage(CandidateDetailContent(
                    candidate: CandidateDetailPreviewData.withBreakdown,
                    context: CandidateDetailPreviewData.context,
                    isSelected: true
                )),
                size: canvasSize
            ),
            "选中版本渲染失败"
        )
        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(available, selected),
            0.001,
            "选中后按钮/提示必须真的变化，不能是死按钮"
        )
    }

    /// T960：设计 11 的档案卡不再展示旧版分项/上下文行；候选真实字段（姓名/车型/报价）
    /// 仍必须参与渲染 —— 换一个不同报价/名字的候选，像素必须不同。
    @MainActor
    func testCandidateRealDataDrivesRenderedProfile() throws {
        let a = try XCTUnwrap(
            SnapshotHarness.render(
                stage(CandidateDetailContent(candidate: CandidateDetailPreviewData.withBreakdown)),
                size: canvasSize
            )
        )
        let b = try XCTUnwrap(
            SnapshotHarness.render(
                stage(CandidateDetailContent(candidate: CandidateDetailPreviewData.alternate)),
                size: canvasSize
            )
        )
        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(a, b),
            0.001,
            "换候选（姓名/车型/报价/绕行不同）渲染结果必须变化"
        )
    }

    // MARK: - 文案

    /// 文案清单不得为空，且必须已经解析（不是空串、不是 key 原文）。
    ///
    /// 空串或 key 原文说明 catalog 缺 key 或拼错 —— 界面会显示
    /// `matches.detail.title` 这种东西，而代码不报错。
    func testAllStringsAreResolved() {
        let strings = CandidateDetailCopy.allStrings
        XCTAssertEqual(strings.count, 21, "T960 设计 11 文案条数：增删层都要同步更新这条断言")
        for text in strings {
            XCTAssertFalse(text.isEmpty, "有一条文案解析成了空串")
            XCTAssertFalse(
                text.contains("matches.detail."),
                "文案里出现了未解析的 key：\(text)"
            )
        }
    }

    /// 新设计的格式串（认证评分/完成单数/准时率/绕行/主按钮价格）走 catalog 参数替换。
    func testProfileFormatStringsUseCatalogArguments() {
        XCTAssertTrue(CandidateDetailCopy.verifiedRating("4.9").contains("4.9"))
        XCTAssertTrue(CandidateDetailCopy.completedOrders("128").contains("128"))
        XCTAssertTrue(CandidateDetailCopy.onTimeRate("98%").contains("98"))
        XCTAssertTrue(CandidateDetailCopy.detourOnly("0.8 km").contains("0.8 km"))
        XCTAssertTrue(CandidateDetailCopy.requestTitle(price: "RM 18.00").contains("RM 18.00"))
        XCTAssertNotEqual(CandidateDetailCopy.selectedTitle(price: "RM 18.00"), CandidateDetailCopy.requestTitle(price: "RM 18.00"))
    }

    // MARK: - T979：底部主按钮避让悬浮玻璃 TabBar

    /// 底部 CTA 的让位 = 浮条高 68 + 底距 18 + 间距 8 = 94pt（与 T940 `HomeView` 同口径），
    /// 必须 ≥ 浮条自身占用（86），否则主按钮/已选择提示行又会被浮条压住（T970 复测 P1）。
    func testCandidateDetailCTAClearsGlassTabBar() {
        XCTAssertEqual(
            CandidateDetailView.glassTabBarClearance,
            AppGlassTabBar<Int>.height + AppGlassTabBar<Int>.bottomInset + AppSpacing.sm
        )
        XCTAssertGreaterThanOrEqual(
            CandidateDetailView.glassTabBarClearance,
            AppGlassTabBar<Int>.height + AppGlassTabBar<Int>.bottomInset
        )
    }

    /// 源码接线：CTA 容器真的用了这个让位（防止常量写了但没用）。
    func testCandidateDetailViewAppliesTabBarClearance() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/OnwayUI/Send/CandidateDetailView.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(source.contains(".padding(.bottom, Self.glassTabBarClearance)"))
        XCTAssertTrue(source.contains("AppGlassTabBar<Int>.height + AppGlassTabBar<Int>.bottomInset + AppSpacing.sm"))
        // 不得用散落魔法数撑开底栏。
        XCTAssertFalse(source.contains(".padding(.bottom, 86)"))
        XCTAssertFalse(source.contains(".padding(.bottom, 94)"))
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

    // MARK: - 辅助

    /// 构造合法的 `Score`。测试里的分数都是常量字面量，落在 [0, 1] 内。
    private func score(_ value: Double) -> Score {
        Score(value)!
    }
}
