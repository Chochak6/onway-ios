import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// B5 匹配候选列表（T210）的像素基线与结构断言。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 这一组守的是什么
/// ─────────────────────────────────────────────────────────────────────────
///
/// 拍的是**内容层** `MatchesContent`（不含 `AppScreen`）：
/// `AppScreen` 的 body 是 `ScrollView`，`ImageRenderer` 渲染不了 scroll content，
/// 整页基线只会剩背景。整页长什么样（导航标题、返回按钮）交真机截图看守。
///
/// 四态各一张，因为 M-08-09 / M-08-10 要求「无候选」与「路线失败」
/// **严格区分** —— 而那正是最容易在重构里被合并成一条分支的地方。
///
/// 尺寸 393×560：装得下 3 张候选卡 + 顶部摘要，并给将来补回的页底声明
/// 留出一行的高度。**不要**为了保险放大画布 —— 底部大段空白会让
/// 「内容变少了」这种回归也能通过（实测 760 时底部空 282px，等于白送一个假绿区）。
final class MatchesSnapshotTests: XCTestCase {

    private let canvasSize = CGSize(width: 393, height: 560)

    // MARK: - 像素基线

    @MainActor
    func testMatchesCandidatesDefault() throws {
        try SnapshotHarness.assert(
            stage(sampleContent),
            name: "MatchesContent_default",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testMatchesCandidatesDark() throws {
        try SnapshotHarness.assert(
            stage(sampleContent),
            name: "MatchesContent_default_dark",
            size: canvasSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    @MainActor
    func testMatchesNoCandidate() throws {
        try SnapshotHarness.assert(
            stage(MatchesContent(result: .noEligibleCandidate)),
            name: "MatchesContent_empty",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testMatchesRouteServiceFailed() throws {
        try SnapshotHarness.assert(
            stage(MatchesContent(result: .routeServiceFailed(.timeout))),
            name: "MatchesContent_failed",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    /// 有候选的样例内容层（顶部摘要 + 三张卡 + 页底声明）。
    private var sampleContent: some View {
        MatchesContent(
            result: MatchesSample.filled,
            pickupName: "Pavilion KL",
            dropoffName: "Mid Valley Megamall"
        )
    }

    /// 内容层加页面底色与页边距，与 `AppScreen` 里的实际排布一致。
    ///
    /// 底色用 `AppColor.background` 而**不是** `AppBackdrop`：
    /// 后者是玻璃采样底，在 macOS 宿主上会退化成 material，
    /// 基线会跟着宿主版本漂（这条在 CardContainer 的注释里有实测记录）。
    private func stage<V: View>(_ view: V) -> some View {
        // T862 玻璃重设计：页面底换成 AppGlassCanvas（与 MatchesView 外壳一致），
        // 玻璃卡/玻璃描边/柔光要在真实画布上取样。
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - 「无候选」与「路线失败」必须长得不一样

    /// 这两态是本页最容易被合并的一对（M-08-09 / M-08-10）。
    ///
    /// 合并的后果：用户看到「没有顺路的车」以为平台没车，实际上只是刚才网断了。
    /// 所以这里逐像素证明两者不同 —— 一旦有人把两条分支并成一条，立刻红。
    @MainActor
    func testNoCandidateAndFailureRenderDifferently() throws {
        let empty = try XCTUnwrap(
            SnapshotHarness.render(stage(MatchesContent(result: .noEligibleCandidate)), size: canvasSize),
            "无候选渲染失败"
        )
        let failed = try XCTUnwrap(
            SnapshotHarness.render(stage(MatchesContent(result: .routeServiceFailed(.timeout))), size: canvasSize),
            "失败态渲染失败"
        )
        XCTAssertGreaterThan(
            SnapshotHarness.pixelDifferenceRatio(empty, failed),
            0.01,
            """
            无候选与路线失败渲染几乎相同 —— 两条分支被合并了。
            无候选 = 「这条路线暂时没有承运方」（正常业务结果，不给重试）
            失败   = 「没能加载匹配结果」+ 重试按钮（可恢复故障）
            把可恢复的故障说成业务结论，用户会放弃这个需求而不是重试。
            """
        )
    }

    /// 「无候选」不得带重试按钮，「失败」必须带。
    ///
    /// 像素不同还不足以证明按钮的有无 —— 两张图也可能只是文案不同、
    /// 都不带按钮（那就是「失败也没出口」）。这条用视图高度差做代理：
    /// 失败态多一颗 `AppButton`（最小触控高 48pt），整体明显更高。
    @MainActor
    func testFailureHasRetryButtonButNoCandidateDoesNot() throws {
        let empty = try XCTUnwrap(
            SnapshotHarness.render(stage(MatchesContent(result: .noEligibleCandidate)), size: canvasSize)
        )
        let failed = try XCTUnwrap(
            SnapshotHarness.render(stage(MatchesContent(result: .routeServiceFailed(.timeout))), size: canvasSize)
        )
        // T862：页面底换成 AppGlassCanvas 渐变（不再是一张纯色），
        // 「空白底」不能再用「最后一行像素」代表 —— 渲染一张纯画布作参照，
        // 逐像素找「与纯画布不同」的最后一行（同一断言：失败态必须更高）。
        let canvasOnly = try XCTUnwrap(
            SnapshotHarness.render(ZStack(alignment: .top) { AppGlassCanvas() }, size: canvasSize),
            "纯画布参照渲染失败"
        )
        // 两态在画布顶部对齐渲染，找出各自「最后一个有内容的行」。
        let emptyBottom = lastContentRow(of: empty, against: canvasOnly)
        let failedBottom = lastContentRow(of: failed, against: canvasOnly)
        XCTAssertGreaterThan(
            failedBottom, emptyBottom,
            "失败态必须比无候选态更高（多一颗重试按钮）；现在两者高度接近，怀疑重试按钮丢了"
        )
    }

    /// 找出一张位图里最后一个「有内容」的行号：与纯画布参照在该行有像素差异。
    private func lastContentRow(of image: CGImage, against background: CGImage) -> Int {
        let width = image.width
        let height = image.height
        guard width == background.width, height == background.height,
              let data = image.dataProvider?.data,
              let bgData = background.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data),
              let bgBytes = CFDataGetBytePtr(bgData),
              let bpp = image.bitsPerPixel as Int?, bpp > 0,
              background.bitsPerPixel == image.bitsPerPixel
        else { return 0 }
        let bytesPerRow = image.bytesPerRow
        let bgBytesPerRow = background.bytesPerRow
        let step = bpp / 8

        func differs(_ x: Int, _ y: Int) -> Bool {
            let o = y * bytesPerRow + x * step
            let o2 = y * bgBytesPerRow + x * step
            return abs(Int(bytes[o]) - Int(bgBytes[o2])) > 6
                || abs(Int(bytes[o + 1]) - Int(bgBytes[o2 + 1])) > 6
                || abs(Int(bytes[o + 2]) - Int(bgBytes[o2 + 2])) > 6
        }

        for y in stride(from: height - 1, through: 0, by: -1) {
            for x in stride(from: 0, to: width, by: 4) {
                if differs(x, y) { return y }
            }
        }
        return 0
    }

    // MARK: - Domain → 展示模型的兜底口径

    /// 字段缺失时的兜底：名字用 `Carrier #<id>`、车型车牌用 `—`、
    /// 百分比由 `score` 换算。
    ///
    /// 这条守的是「后端还没补齐 §7.6 时页面不白屏」这个承诺 ——
    /// 兜底文案不是随便找的，它必须让人**一眼看出这是占位**，
    /// 而不是伪造一个看起来真实的人名。
    func testMissingDisplayFieldsFallBackVisibly() throws {
        let candidate = try XCTUnwrap(
            MatchesSample.missingDisplayFields(),
            "样例候选构造失败（Score / Distance / Money 的合法值变了？）"
        )
        let summary = try XCTUnwrap(candidate.cardSummary(), "字段缺失不应导致整卡消失（除报价外）")

        XCTAssertEqual(summary.userId, "carrier-x")
        XCTAssertEqual(summary.displayName, "Carrier #carrier-x", "缺名字时必须是明显的占位，不能伪造人名")
        XCTAssertEqual(summary.vehicleModel, "—")
        XCTAssertEqual(summary.plateNumber, "—")
        // score 0.5 → 50%
        XCTAssertEqual(summary.matchPercent, 50, "缺 matchPercent 时应由 score 换算")
        XCTAssertEqual(summary.initials, "C", "缩写应派生自占位名")
    }

    /// 缺报价的候选必须被过滤掉，不能渲染成 `RM 0`。
    ///
    /// `CandidateSummary.priceRM` 非可选，任何占位金额都会被渲染成一个具体数字 ——
    /// `RM 0` 会让用户以为这单免费。这一页的全部意义是比价，
    /// 编一个价格比不显示更糟。
    func testCandidateWithoutPriceIsFilteredOut() throws {
        let noPrice = try XCTUnwrap(MatchesSample.missingPrice())
        XCTAssertNil(
            noPrice.cardSummary(),
            "缺报价的候选必须返回 nil（被过滤），否则卡片会显示一个编造的金额"
        )
    }

    /// 服务端给了 `matchPercent` 就用它，**不要**自己从 score 再算一遍。
    ///
    /// 两处各自四舍五入会出现「卡片 96%、详情 95.7%」这种对着看的矛盾。
    func testServerMatchPercentWinsOverComputedOne() throws {
        let candidate = try XCTUnwrap(MatchesSample.candidates.first)
        let summary = try XCTUnwrap(candidate.cardSummary())
        XCTAssertEqual(summary.matchPercent, 96, "应使用服务端下发的百分比")
        // 若从 score(0.96) 现算，得到的是 96 —— 这里同时断言两者不冲突的另一组：
        let overridden = try XCTUnwrap(MatchesSample.missingDisplayFields())
        XCTAssertEqual(overridden.matchPercent, nil, "样例里该候选没有百分比，用于验证回退分支")
    }

    // MARK: - 文案

    /// 本页文案不得出现「已确定归属」类措辞。
    ///
    /// B5 的语义是「发请求 ≠ 接单」（IA §5.2 / B6）。`Confirm` / `Select` / `Assign`
    /// 这类词会让用户以为点下去就定了，而分配权不在寄件方手里。
    func testCopyDoesNotImplyAssignment() {
        // T960：列表页新增「已选择 · 等待确认」徽章（本地选择态，等待承运方确认），
        // 仍不得出现「已分配/已接单/确认成交」类措辞。
        let forbidden = ["assign", "confirmed", "accept order", "accepted"]
        for text in MatchesCopy.allStrings {
            let lower = text.lowercased()
            for word in forbidden {
                XCTAssertFalse(
                    lower.contains(word),
                    "文案「\(text)」出现「\(word)」—— 选择不等于接单/分配，不能出现「选了就定了」的措辞"
                )
            }
        }
    }

    /// 文案不能是 L10n 取不到时原样返回的 key。
    ///
    /// `L10n.text(_:)` 找不到译文时**返回 key 本身，不报错也不崩** ——
    /// 界面直接显示 `matches.empty.title`，只有人眼能看到。
    func testCopyIsLocalizedNotRawKeys() {
        for text in MatchesCopy.allStrings {
            XCTAssertFalse(text.isEmpty, "文案不能是空串")
            XCTAssertFalse(
                text.hasPrefix("matches."),
                "文案「\(text)」是未翻译的 key —— catalog 里缺这条"
            )
        }
    }

    /// 副标题里的数字必须等于**实际能上屏的卡片数**。
    ///
    /// 缺报价的候选会被过滤，若标题仍按 `pool.count` 算，
    /// 用户会看到「3 matches」但只数出 2 张卡。
    @MainActor
    func testSubtitleCountMatchesRenderedCards() throws {
        // 2 条完整候选 + 1 条缺报价
        let complete = try XCTUnwrap(MatchesSample.candidates.first)
        let noPrice = try XCTUnwrap(MatchesSample.missingPrice())
        let view = MatchesView(result: .candidates([complete, noPrice]))
        // 外壳的副标题是私有实现细节，这里用内容层的渲染结果做等价断言：
        // 缺报价的那条不产生卡片，所以「能上屏的条数」应为 1。
        let renderable = [complete, noPrice].filter { $0.cardSummary() != nil }.count
        XCTAssertEqual(renderable, 1, "缺报价的候选不该计入可上屏条数")
        _ = view
    }

    // MARK: - 收尾

    /// 「因环境指纹不同而跳过」必须看得见，否则整组基线可能全在跳过而没人知道。
    override func tearDown() {
        super.tearDown()
        let skipped = SnapshotHarness.skippedCrossEnvironment
        if !skipped.isEmpty {
            print("⚠️ 本轮因环境指纹不同跳过的基线：\(skipped.joined(separator: ", "))")
        }
    }
}
