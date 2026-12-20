import XCTest
@testable import OnwayDomain
@testable import OnwayUI
@testable import OnwayUIKit

/// T920：设计 13 新增「全部」段（`.all`）的订单派生逻辑。
/// - 默认仍 `.active`；`.all` 含全部订单（进行中 + 已完成/已取消）；
/// - 取消后的订单在 `.all` 里只出现一次（旧状态行被 `.cancelled` 行替换，不重复）；
/// - T914 的取消并入已完成逻辑不破。
final class T920OrdersAllSectionTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testAllSectionContainsEveryStaticOrderInOrder() {
        let all = OrdersListSampleData.orders(in: .all)
        XCTAssertEqual(all.map(\.id), ["GP-2614", "GP-2609", "GP-2603", "GP-2588", "GP-2571", "GP-2540"])
        XCTAssertEqual(all.count, 6, "全部 = 4 进行中 + 2 已完成/已取消")
        XCTAssertEqual(OrdersListSampleData.orders(in: .active).count, 4)
        XCTAssertEqual(OrdersListSampleData.orders(in: .completed).count, 2)
        XCTAssertEqual(OrdersListSection.allCases, [.all, .active, .completed])
    }

    func testAllSectionReplacesCancelledOrderOnceAndAppendsIt() {
        let all = OrdersListSampleData.orders(in: .all, cancelledIds: ["GP-2609"])
        XCTAssertEqual(all.count, 6, "取消后全部仍应 6 单：GP-2609 的旧 accepted 行被 cancelled 行替换，而不是多一行")
        XCTAssertEqual(all.filter { $0.id == "GP-2609" }.count, 1)
        XCTAssertEqual(all.first(where: { $0.id == "GP-2609" })?.status, .cancelled)
        XCTAssertEqual(all.map(\.id), ["GP-2614", "GP-2603", "GP-2588", "GP-2571", "GP-2540", "GP-2609"])
        XCTAssertEqual(all.last?.status, .cancelled)
        XCTAssertEqual(OrdersListSampleData.orders(in: .active, cancelledIds: ["GP-2609"]).count, 3)
        XCTAssertEqual(OrdersListSampleData.orders(in: .completed, cancelledIds: ["GP-2609"]).count, 3)
    }

    func testAllSectionDoesNotDuplicateOrderAlreadyCancelledInStaticSample() {
        let all = OrdersListSampleData.orders(in: .all, cancelledIds: ["GP-2540"])
        XCTAssertEqual(all.count, 6)
        XCTAssertEqual(all.filter { $0.id == "GP-2540" }.count, 1, "GP-2540 已是静态 cancelled 行，不得重复")
        XCTAssertEqual(all.map(\.id), ["GP-2614", "GP-2609", "GP-2603", "GP-2588", "GP-2571", "GP-2540"])
    }

    func testCopyForAllSectionAndChineseStatusChipsResolve() {
        XCTAssertFalse(OrdersListCopy.listSubtitle.isEmpty)
        XCTAssertFalse(OrdersListCopy.listSubtitle.contains("orders."))
        for status in OrderStatus.allCases {
            let chip = OrdersListCopy.statusChipTitle(status)
            XCTAssertFalse(chip.isEmpty)
            XCTAssertFalse(chip.contains(".") && chip.contains("order"), "状态胶囊文案必须解析为文案而非 key：\(chip)")
        }
        XCTAssertEqual(OrdersListSection.all.title, L10n.text("orders.segment.all"))
    }

    /// T920 设计 15：时间线正序（已发布→已接单→已取件→运送中）、每行有说明副行（用现有样例名 Amir Rahman）、
    /// 取消原因仍作为 cancelled 行副行；`estimatedArrival` 只由 OrdersListView 从 `arrivingToday` 注入。
    func testTimelineChronologicalSubtitleRowsAndEstimatedWiring() throws {
        let events = TimelineDemoHistory.events(
            for: .inTransit,
            orderId: "GP-2614",
            pickup: "Pavilion KL",
            dropoff: "Mid Valley Megamall"
        )
        XCTAssertEqual(events.map(\.toStatus), [.pending, .accepted, .pickedUp, .inTransit], "设计 15：事件按时间正序（不是最新在上）")
        XCTAssertEqual(events.map(\.at), events.map(\.at).sorted(), "事件 at 必须递增")
        for event in events {
            let note = event.note ?? ""
            XCTAssertFalse(note.isEmpty, "每条事件都要有说明副行：\(event.toStatus)")
        }
        XCTAssertTrue(events[1].note?.contains("Amir Rahman") == true, "已接单副行用现有样例承运人 Amir Rahman（设计帧写 Aiman R.）")
        XCTAssertTrue(events[2].note?.contains("Pavilion KL") == true, "已取件副行带取件点")
        XCTAssertTrue(events[3].note?.contains("Mid Valley Megamall") == true, "运送中副行带送达地")

        let cancelled = TimelineDemoHistory.events(
            for: .cancelled, orderId: "GP-2609", cancelledFrom: .accepted, cancelReason: .planChanged
        )
        XCTAssertEqual(cancelled.last?.toStatus, .cancelled)
        XCTAssertTrue(cancelled.last?.note?.contains(L10n.text("order.cancel.reason.planChanged")) == true,
                      "已取消事件仍显示取消原因副行（T914 行为不破）")

        XCTAssertFalse(TimelineCopy.estimatedTitle.isEmpty)
        XCTAssertFalse(TimelineCopy.estimatedNote.isEmpty)
        for status in OrderStatus.allCases {
            XCTAssertFalse(TimelineCopy.defaultNote(for: status).isEmpty)
        }

        let timelineSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/Orders/TimelineView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(timelineSource.contains("if lhs.at != rhs.at { return lhs.at < rhs.at }"), "时间线必须按时间正序")
        XCTAssertTrue(timelineSource.contains("estimatedRow(time: estimatedArrival)"), "设计 15：末尾预计送达行必须渲染")
        let listSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/Orders/OrdersListView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(listSource.contains("estimatedArrival: estimatedArrivalText(for: id)"), "OrdersListView 必须注入预计送达时刻")
        XCTAssertTrue(listSource.contains("cargoSummary: OrdersListSampleData.allOrders.first(where: { $0.id == id })?.cargo"),
                      "时间线副标必须带「单号 · 包裹类型」的 cargoSummary")
    }
}
