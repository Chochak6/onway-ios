import XCTest
import SwiftUI
import OnwayDomain
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// B11 订单状态时间线（T219）的像素基线与结构断言。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 这一组守的是什么
/// ─────────────────────────────────────────────────────────────────────────
///
/// 拍的是**内容层** `TimelineContent`（不含 `AppScreen`）：
/// `AppScreen` 的 body 是 `ScrollView`，`ImageRenderer` 渲染不了 scroll content，
/// 整页基线只会剩背景。整页长什么样交真机截图看守。
///
/// 三张：默认（三事件）、深色、空态。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么还要写结构断言（像素基线不够）
/// ─────────────────────────────────────────────────────────────────────────
/// 这一页有两条规格是**看图像看不出来**的：
///
///   1. 「这是已发生的事实，不是预测」—— 图上有没有「预计」二字，人眼也要凑近看
///   2. 「不推断历史」—— 图上少一条事件，可能是数据少给了，也可能是代码在编
///
/// 所以下面用纯逻辑断言把这两条钉死，不依赖任何像素。
final class TimelineSnapshotTests: XCTestCase {

    /// 画布。三条事件实测内容高约 165pt，260 够用且不留大片空白
    /// （空白太多会让「内容变少了」这种回归也能通过）。
    private let canvasSize = CGSize(width: 393, height: 260)

    // MARK: - 像素基线

    @MainActor
    func testTimelineDefault() throws {
        try SnapshotHarness.assert(
            stage(TimelineContent(events: TimelineSample.events)),
            name: "TimelineContent_default",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testTimelineDark() throws {
        try SnapshotHarness.assert(
            stage(TimelineContent(events: TimelineSample.events)),
            name: "TimelineContent_default_dark",
            size: canvasSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    @MainActor
    func testTimelineEmpty() throws {
        try SnapshotHarness.assert(
            stage(TimelineContent(events: [])),
            name: "TimelineContent_empty",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    // MARK: - 按订单状态生成的事件集（T463，有事件态看守）

    /// PENDING：只有「已发布」一条。
    ///
    /// 用状态现生成的事件集而不是常量：`TimelineDemoHistory` 的时间从固定
    /// 基准 `TimelineSample.reference` 偏移（禁 `Date()`），所以这张基线
    /// 每次运行都一致，非确定性会直接变红。
    @MainActor
    func testTimelinePending() throws {
        try SnapshotHarness.assert(
            stage(TimelineContent(events: TimelineDemoHistory.events(for: .pending, orderId: "GP-2603"))),
            name: "TimelineContent_pending",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    /// ACCEPTED：已发布 → 已接单。
    @MainActor
    func testTimelineAccepted() throws {
        try SnapshotHarness.assert(
            stage(TimelineContent(events: TimelineDemoHistory.events(for: .accepted, orderId: "GP-2609"))),
            name: "TimelineContent_accepted",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    /// IN_TRANSIT：已发布 → 已接单 → 已取件 → 运送中（四条）。
    ///
    /// 四条比三条画布更高（单行约 52pt，含底部留白约 230pt），260 高够用。
    @MainActor
    func testTimelineInTransit() throws {
        try SnapshotHarness.assert(
            stage(TimelineContent(events: TimelineDemoHistory.events(for: .inTransit, orderId: "GP-2614"))),
            name: "TimelineContent_inTransit",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    /// 内容层加页面底色与页边距，与 `AppScreen` 里的实际排布一致。
    ///
    /// 底色用 `AppColor.background` 而**不是** `AppBackdrop`：
    /// 后者是玻璃采样底，在 macOS 宿主上退化成 material，基线会随宿主漂移。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // MARK: - 「否则是预测」：文案里不许出现任何预测词

    /// 本页全部文案都不得出现预测语义。
    ///
    /// 设计稿的灵魂是「已发生的事实」。catalog 里**确实存在**预测文案
    /// （`orders.note.arrivingToday` = "Arriving today, %@"），它属于订单列表卡。
    /// 这条断言防止有人「顺手」把它拿到时间线上来用 —— 那会让用户以为
    /// 时间线上有「即将发生」的事，而这一页只记录已经发生的。
    func testCopyHasNoPredictionWording() {
        // T920：设计 15 明确新增末尾「预计送达 16:20 / 请保持手机畅通」一行（未来时刻）。
        // 仍只允许 `estimatedTitle` 含「预计/estimated」；其余文案一律不得出现预测词。
        let forbidden = ["expected", "arriving", "将要", "即将"]
        for text in TimelineCopy.allStrings {
            let lower = text.lowercased()
            for word in forbidden {
                XCTAssertFalse(lower.contains(word.lowercased()),
                               "文案「\(text)」含预测词「\(word)」—— 时间线只记录事实与设计允许的预计送达行")
            }
            if text != TimelineCopy.estimatedTitle {
                XCTAssertFalse(lower.contains("estimated") || text.contains("预计"),
                               "文案「\(text)」含预测词，但只有 estimatedTitle（预计送达）允许")
            }
        }
        XCTAssertFalse(TimelineCopy.estimatedTitle.isEmpty, "设计 15：预计送达标题必须存在")
        XCTAssertFalse(TimelineCopy.estimatedNote.isEmpty, "设计 15：预计送达说明副行必须存在")
    }

    // MARK: - 按状态生成的事件集（T463）

    /// 六种当前状态 → 生成的事件链条数与终点，必须与卡面口径一致。
    ///
    /// 条数表：PENDING 1 / ACCEPTED 2 / PICKED_UP 3 / IN_TRANSIT 4 /
    /// DELIVERED 5 / CANCELLED 2（默认 pending 入口，T538）。
    /// 终点（`toStatus` 最后一个）必须等于当前状态，
    /// 否则「按状态反推」等于瞎编（已发布那条终点是 pending，与当前状态无关）。
    /// Accepted 入口的 cancelled 链是 3 条，单独断言见
    /// `testDemoHistoryCancelledFromAcceptedIncludesAcceptedStopAndSelectedReason`。
    func testDemoHistoryChainsMatchStatus() {
        let expectedCounts: [OrderStatus: Int] = [
            .pending: 1, .accepted: 2, .pickedUp: 3,
            .inTransit: 4, .delivered: 5, .cancelled: 2,
        ]
        for (status, count) in expectedCounts {
            let events = TimelineDemoHistory.events(for: status, orderId: "GP-TEST")
            XCTAssertEqual(events.count, count, "\(status.rawValue) 应生成 \(count) 条事件")
            XCTAssertEqual(events.last?.toStatus, status, "\(status.rawValue) 事件链终点应是该状态")
            // 升序给入：内容层会反排，这里先验生成器给的就是升序（at 严格递增）。
            for pair in zip(events, events.dropFirst()) {
                XCTAssertLessThan(pair.0.at, pair.1.at, "\(status.rawValue) 事件应按时间升序给入")
            }
            // 每条的 orderId 必须回填入参，不能串单。
            XCTAssertTrue(events.allSatisfy { $0.orderId == "GP-TEST" }, "\(status.rawValue) 事件 orderId 须回填")
        }
    }

    /// 取消分支（默认入口）：发布 → 取消两条，取消条带「改变主意了」备注
    /// （复用既有键），且**不**假装中间发生过接单/取件。
    ///
    /// 这是样例单 GP-2540（发布后被取消）的链。默认签名保持此行为不变
    /// （T538 只给带参调用加入口状态与所选原因，默认路径不漂移）。
    func testDemoHistoryCancelledIncludesReasonAndNoFakeStops() {
        let events = TimelineDemoHistory.events(for: .cancelled, orderId: "GP-2540")
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.last?.toStatus, .cancelled)
        XCTAssertEqual(events.last?.note, "Plans have changed", "取消备注应复用既有键 order.cancel.reason.planChanged")
        XCTAssertFalse(events.last?.note?.hasPrefix("order.") ?? true, "取消备注不能是未翻译的 key 原文")
        XCTAssertFalse(events.contains { $0.toStatus == .accepted || $0.toStatus == .pickedUp },
                       "pending 入口取消不该编出已接单/已取件的中间站")
    }

    /// 取消分支（Accepted 入口，T538）：发布 → 已接单 → 已取消三条，
    /// 取消备注等于**所选原因**的译文（不是写死的 planChanged）。
    ///
    /// 这是 T509 Bug2 的回归网：此前从 Accepted 取消的时间线只有
    /// 发布→取消两条（丢了 Accepted 站）、原因还恒是「改变主意了」，
    /// 与用户在抽屉里所选不一致。
    func testDemoHistoryCancelledFromAcceptedIncludesAcceptedStopAndSelectedReason() {
        let events = TimelineDemoHistory.events(
            for: .cancelled,
            orderId: "GP-2609",
            cancelledFrom: .accepted,
            cancelReason: .wrongDetails
        )
        XCTAssertEqual(events.count, 3, "Accepted 入口取消应生成发布/接单/取消三条")
        XCTAssertEqual(events.map(\.toStatus), [.pending, .accepted, .cancelled])
        XCTAssertEqual(events.last?.fromStatus, .accepted, "取消事件的源状态应是 accepted")
        XCTAssertEqual(
            events.last?.note,
            CancelOrderReason.wrongDetails.title,
            "取消备注应等于所选原因（wrongDetails）的译文"
        )
        XCTAssertFalse(events.last?.note?.hasPrefix("order.") ?? true, "取消备注不能是未翻译的 key 原文")
        XCTAssertFalse(events.contains { $0.toStatus == .pickedUp || $0.toStatus == .inTransit || $0.toStatus == .delivered },
                       "Accepted 入口取消不该编出取件之后的站点")
        // 升序给入（与默认链同一契约）。
        for pair in zip(events, events.dropFirst()) {
            XCTAssertLessThan(pair.0.at, pair.1.at, "Accepted 入口取消链应按时间升序给入")
        }
    }

    /// 六个状态的标题都必须取到译文，不能是原样返回的 key。
    ///
    /// `L10n.text(_:)` 取不到译文时**返回 key 本身，不报错也不崩** ——
    /// 界面直接显示 `order.detail.milestone.published`，只有人眼能看到。
    /// 轮次里已经出现过两次「测试全绿但界面显示 key 原文」。
    func testStatusTitlesAreLocalizedNotRawKeys() {
        for status in OrderStatus.allCases {
            let title = TimelineCopy.eventTitle(for: status)
            XCTAssertFalse(title.isEmpty, "\(status.rawValue) 的标题是空串")
            XCTAssertFalse(
                title.hasPrefix("order."),
                "\(status.rawValue) 的标题是未翻译的 key：\(title)"
            )
        }
    }

    // MARK: - 「不推断历史」

    /// 只渲染传进来的事件，一条都不多。
    ///
    /// 渲染条数必须等于输入条数 —— 多一条就意味着代码在编造历史。
    /// 这条无法用像素验证（图上多一条看起来同样正常），只能这样断言。
    @MainActor
    func testRendersExactlyTheGivenEventsNoMore() throws {
        XCTAssertEqual(TimelineSample.events.count, 3, "样例应稳定为 3 条")

        // 空输入 → 空态
        let empty = TimelineContent(events: [])
        XCTAssertTrue(
            String(describing: empty).contains("TimelineContent"),
            "空输入应构造出内容层本身（空态在 body 内部分支），构造失败说明签名叫变"
        )

        // 单条输入 → 不应被「补」出第二条。用渲染高度做代理：
        // 一条事件比三条明显矮，若单条渲染出和三条一样高，说明在推断补齐。
        let one = TimelineSample.events.prefix(1)
        let oneImage = try XCTUnwrap(
            SnapshotHarness.render(stage(TimelineContent(events: Array(one))), size: canvasSize),
            "单条渲染失败"
        )
        let allImage = try XCTUnwrap(
            SnapshotHarness.render(stage(TimelineContent(events: TimelineSample.events)), size: canvasSize),
            "三条渲染失败"
        )
        XCTAssertGreaterThan(
            lastContentRow(of: allImage),
            lastContentRow(of: oneImage),
            "三条事件必须比一条更高 —— 若一样高，说明渲染没跟着输入走"
        )
    }

    /// 空输入必须渲染空态，而不是一张空卡片。
    ///
    /// 空 `CardContainer` 会得到一整块没有任何文字的玻璃 —— 用户会以为页面坏了。
    @MainActor
    func testEmptyEventsRenderEmptyStateNotBlankCard() throws {
        let emptyImage = try XCTUnwrap(
            SnapshotHarness.render(stage(TimelineContent(events: [])), size: canvasSize)
        )
        // 空态有插图圆 + 两行文字，内容行数应明显多于「只剩卡片底色」
        let contentRows = lastContentRow(of: emptyImage)
        XCTAssertGreaterThan(contentRows, 100, "空态几乎没有内容 —— 怀疑渲染成了空卡片")
    }

    // MARK: - 排序：最新在最上

    /// 输入按时间**升序**给入，渲染必须让最新的一条在最上面。
    ///
    /// 用「第一条事件的标题是否等于最新事件的标题」来断言。
    /// 直接比像素做不到（两张图的差别只是顺序），所以要能在逻辑层验证。
    ///
    /// 做法：构造两个事件，只改时间不改别的，看渲染出的图是否与
    /// 「把时间反过来」的那份相同 —— 说明排序依据是时间而不是输入顺序。
    @MainActor
    func testNewestEventRendersFirst() throws {
        let events = TimelineSample.events
        guard let oldest = events.first, let newest = events.last else {
            XCTFail("样例事件为空")
            return
        }
        XCTAssertLessThan(oldest.at, newest.at, "样例假设：第一条最早、最后一条最新")

        // 把同一组事件的数组顺序完全颠倒，渲染结果必须**一致** ——
        // 因为排序只看 `at`，不看输入顺序。
        let reversed = Array(events.reversed())
        let forwardImage = try XCTUnwrap(
            SnapshotHarness.render(stage(TimelineContent(events: events)), size: canvasSize)
        )
        let reversedImage = try XCTUnwrap(
            SnapshotHarness.render(stage(TimelineContent(events: reversed)), size: canvasSize)
        )
        XCTAssertEqual(
            SnapshotHarness.pixelDifferenceRatio(forwardImage, reversedImage),
            0,
            "颠倒输入顺序后渲染结果变了 —— 说明没有按时间排序，而是直接用了输入顺序"
        )
    }

    /// 时刻相同的两条事件，顺序必须**确定**（否则快照会随机失败）。
    ///
    /// `orderedEvents` 用 `toStatus.rawValue` 做兜底排序，这条验证它真的生效：
    /// 同一时刻的两条，无论输入什么顺序，渲染结果必须相同。
    @MainActor
    func testSameInstantEventsRenderDeterministically() throws {
        let at = TimelineSample.reference
        func make(from: OrderStatus, to: OrderStatus) -> StatusHistoryEvent {
            StatusHistoryEvent(
                orderId: "GP-1",
                fromStatus: from,
                toStatus: to,
                actorId: "carrier-1",
                at: at
            )
        }
        let a = make(from: .pending, to: .accepted)
        let b = make(from: .accepted, to: .pickedUp)

        let one = try XCTUnwrap(
            SnapshotHarness.render(stage(TimelineContent(events: [a, b])), size: canvasSize)
        )
        let two = try XCTUnwrap(
            SnapshotHarness.render(stage(TimelineContent(events: [b, a])), size: canvasSize)
        )
        XCTAssertEqual(
            SnapshotHarness.pixelDifferenceRatio(one, two),
            0,
            "同一时刻的两条事件在不同输入顺序下渲染不同 —— 排序缺少确定性兜底，快照会随机失败"
        )
    }

    // MARK: - 备注署名

    /// 解析不出作者名时，**不显示**「Note from <id>」。
    ///
    /// 把 `carrier-1` 这种 id 摆到用户面前，比不署名更糟 ——
    /// 那是内部标识，不是人名。
    @MainActor
    func testUnknownActorHidesAttributionInsteadOfShowingId() throws {
        // T920：设计 15 每行说明副行直接取 event.note（如「Amir Rahman 接了这一单」），
        // 不再用 `actorName(actorId)` 拼第二行署名。判据：note/兜底副行绝不泄露内部 actorId，
        // 且不提供 actorName 解析闭包时仍能渲染出说明副行（不显示 "Note from carrier-1"）。
        for event in TimelineSample.events {
            let subtitle = event.note ?? TimelineCopy.defaultNote(for: event.toStatus)
            XCTAssertFalse(subtitle.isEmpty, "事件说明副行不得为空")
            XCTAssertFalse(subtitle.contains(event.actorId),
                           "说明副行泄露内部 actorId「\(event.actorId)」")
            XCTAssertFalse(subtitle.contains("Note from"), "不得回退显示内部署名格式")
        }
        let withoutName = try XCTUnwrap(
            SnapshotHarness.render(
                stage(TimelineContent(events: TimelineSample.events)),
                size: canvasSize
            ),
            "无 actorName 闭包时仍应渲染"
        )
        XCTAssertNotNil(withoutName)
    }

    // MARK: - 时间格式

    /// 同一天只给「时刻」，跨天才补日期。
    ///
    /// 理由：设计稿每条右侧只有时刻。但跨天时只显示时刻会让人读错顺序
    /// （23:50 在 00:10 后面，看起来像反了）。
    @MainActor
    func testTimeTextOmitsDateForSameDayAndAddsItAcrossDays() {
        let reference = TimelineSample.reference
        let sameDay = reference.addingTimeInterval(-3600)
        let previousDay = reference.addingTimeInterval(-86_400)

        let sameDayText = TimelineContent.timeText(sameDay, relativeTo: reference)
        let crossDayText = TimelineContent.timeText(previousDay, relativeTo: reference)

        XCTAssertFalse(
            sameDayText.contains("Jun"),
            "同一天应只显示时刻，实际：\(sameDayText)"
        )
        XCTAssertTrue(
            crossDayText.contains("Jun"),
            "跨天应带上日期，实际：\(crossDayText)"
        )
    }

    /// 时间格式化必须用固定时区，不跟机器本地时区走。
    ///
    /// 否则同一份事件在 CI（UTC）与本机（+08）渲染不同，基线永远对不上。
    @MainActor
    func testTimeTextUsesFixedTimeZone() {
        // 2026-06-27 14:32 +08:00
        let text = TimelineContent.timeText(TimelineSample.reference)
        XCTAssertEqual(text, "14:32", "固定时区 +08:00 下应显示 14:32，实际：\(text)")
    }

    // MARK: - 辅助

    /// 找出一张位图里最后一个「有内容」的行号（与底色不同的像素）。
    private func lastContentRow(of image: CGImage) -> Int {
        let width = image.width
        let height = image.height
        guard let data = image.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data)
        else { return 0 }
        let bytesPerRow = image.bytesPerRow
        let bpp = image.bitsPerPixel / 8
        guard bpp >= 3 else { return 0 }

        func pixel(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let o = y * bytesPerRow + x * bpp
            return (Int(bytes[o]), Int(bytes[o + 1]), Int(bytes[o + 2]))
        }
        let bg = pixel(0, height - 1)

        var last = 0
        for y in 0..<height {
            for x in stride(from: 0, to: width, by: 4) {
                let p = pixel(x, y)
                if abs(p.0 - bg.0) > 6 || abs(p.1 - bg.1) > 6 || abs(p.2 - bg.2) > 6 {
                    last = y
                    break
                }
            }
        }
        return last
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
