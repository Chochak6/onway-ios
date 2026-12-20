import XCTest
@testable import OnwayUI

/// T914 · 取消订单后：从「进行中」移除，并入「已完成」段（`.cancelled`），静态 Completed 两单保留。
/// 断言纯派生 `OrdersListSampleData.orders(in:cancelledIds:)`（OrdersListView.orders 直接调用它），
/// 并钉住视图确实传入 `cancelledIds`（避免只修 helper 不接线）。
/// 模拟器实测证据（取消 GP-2609 后 Active 3 / Completed 3 含 Cancelled）见 `~/.dsh/evidence/T914/` 5 张截图。
final class T914CancelledOrderVisibilityTests: XCTestCase {

    private let cancelledId = "GP-2609"

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    /// 取消 GP-2609：Completed 2→3（含 Cancelled 的 GP-2609），Active 4→3 且不含它。
    func testCancelledOrderAppearsInCompletedAndLeavesActive() throws {
        let baselineActive = OrdersListSampleData.orders(in: .active)
        let baselineCompleted = OrdersListSampleData.orders(in: .completed)
        XCTAssertEqual(baselineActive.count, 4, "基线：Active 4 单")
        XCTAssertEqual(baselineCompleted.count, 2, "基线：Completed 静态 2 单（GP-2571 / GP-2540）")

        let cancelled: Set<String> = [cancelledId]
        let active = OrdersListSampleData.orders(in: .active, cancelledIds: cancelled)
        let completed = OrdersListSampleData.orders(in: .completed, cancelledIds: cancelled)

        // Active：4→3，不含已取消单，其余 3 单与基线顺序/内容一致。
        XCTAssertEqual(active.count, 3, "取消后进行中 4→3")
        XCTAssertFalse(active.contains { $0.id == cancelledId }, "已取消单不得留在进行中")
        XCTAssertEqual(active.map(\.id), baselineActive.filter { $0.id != cancelledId }.map(\.id),
                       "Active 其余订单顺序/内容不变")

        // Completed：2→3，包含 GP-2609 且状态为 .cancelled；静态两单原样保留在前。
        XCTAssertEqual(completed.count, 3, "取消后已完成 2→3")
        let moved = try XCTUnwrap(completed.first { $0.id == cancelledId }, "Completed 必须包含刚取消的 GP-2609")
        XCTAssertEqual(moved.status, .cancelled, "GP-2609 在 Completed 显示为已取消（Cancelled）")
        XCTAssertEqual(Array(completed.prefix(2)), baselineCompleted,
                       "静态 Completed 两单（GP-2571 delivered / GP-2540 cancelled）不得被破坏")
        XCTAssertEqual(completed.map(\.id), baselineCompleted.map(\.id) + [cancelledId],
                       "追加在后、与静态两单不重复")

        // 行字段用原静态样本，不丢货名/重量/路线/金额（时间线/详情可继续展示）。
        let original = try XCTUnwrap(OrdersListSampleData.allOrders.first { $0.id == cancelledId })
        XCTAssertEqual(moved.cargo, original.cargo)
        XCTAssertEqual(moved.weight, original.weight)
        XCTAssertEqual(moved.serviceType, original.serviceType)
        XCTAssertEqual(moved.pickup, original.pickup)
        XCTAssertEqual(moved.dropoff, original.dropoff)
        XCTAssertEqual(moved.amount, original.amount)
        // 副文案必须与已取消状态一致（`.cancelled(on: 今天)`），不得沿用原状态文案（如「正在前往取件」）。
        guard case .cancelled(let cancelledOn) = moved.note else {
            return XCTFail("已取消行副文案应为 .cancelled(on:)；实际 \(moved.note)")
        }
        XCTAssertFalse(cancelledOn.isEmpty, "取消日期文案不得为空")
        XCTAssertNotEqual(moved.note, original.note, "不得沿用原状态 note")
        XCTAssertEqual(moved.hasCandidates, original.hasCandidates)

        // 分段计数直接取 orders.count（副本）→ 断言新计数。
        XCTAssertEqual(OrdersListCopy.countSubtitle(active.count), OrdersListCopy.countSubtitle(3))
        XCTAssertEqual(OrdersListCopy.countSubtitle(completed.count), OrdersListCopy.countSubtitle(3))
    }

    /// 默认调用（History 等处复用 `OrdersListContent(orders: OrdersListSampleData.orders(in: .completed))`）保持原样。
    func testDefaultDerivationUnchangedForHistoryReuse() {
        XCTAssertEqual(OrdersListSampleData.orders(in: .completed), OrdersListSampleData.orders(in: .completed, cancelledIds: []),
                       "cancelledIds 为空时 Completed 与改前逐项相同")
        XCTAssertEqual(OrdersListSampleData.orders(in: .active), OrdersListSampleData.orders(in: .active, cancelledIds: []),
                       "cancelledIds 为空时 Active 与改前逐项相同")
        XCTAssertEqual(OrdersListSampleData.orders(in: .completed).map(\.id), ["GP-2571", "GP-2540"],
                       "静态 Completed 两单仍是 GP-2571 / GP-2540（未新增/未删）")
        XCTAssertEqual(OrdersListSampleData.orders(in: .active).map(\.id), ["GP-2614", "GP-2609", "GP-2603", "GP-2588"],
                       "静态 Active 4 单不变")
    }

    /// 已在 Completed 静态样本中的单（GP-2540）被重复登记取消时也不重复追加。
    func testNoDuplicateWhenCancelledIdAlreadyInCompletedSample() {
        let completed = OrdersListSampleData.orders(in: .completed, cancelledIds: ["GP-2540"])
        XCTAssertEqual(completed.count, 2, "已存在于静态 Completed 的 id 不重复追加")
        XCTAssertEqual(completed.map(\.id), ["GP-2571", "GP-2540"])
    }

    /// 多单取消：全部并入 Completed（静态 2 + 取消 N），Active 只留未取消的。
    func testMultipleCancelledOrdersAllMoveToCompleted() {
        let cancelled: Set<String> = ["GP-2609", "GP-2603"]
        let completed = OrdersListSampleData.orders(in: .completed, cancelledIds: cancelled)
        let active = OrdersListSampleData.orders(in: .active, cancelledIds: cancelled)
        XCTAssertEqual(completed.count, 4, "Completed = 静态 2 + 取消 2")
        XCTAssertEqual(Set(completed.filter { $0.status == .cancelled }.map(\.id)), ["GP-2540", "GP-2609", "GP-2603"])
        XCTAssertEqual(active.map(\.id), ["GP-2614", "GP-2588"], "两单取消后 Active 只剩 2 单")
    }

    /// 源码接线：OrdersListView 把 `cancelledIds` 传进派生；confirmCancel 成功后仍 insert（取消状态来源）。
    func testOrdersListViewWiresCancelledIdsIntoDerivation() throws {
        let url = packageRoot.appendingPathComponent("Sources/OnwayUI/Orders/OrdersListView.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(source.contains("OrdersListSampleData.orders(in: section, cancelledIds: cancelledIds)"),
                      "OrdersListView.orders 必须把 cancelledIds 传入 OrdersListSampleData.orders(in:cancelledIds:)")
        XCTAssertTrue(source.contains("cancelledIds.insert(orderId)"),
                      "confirmCancel 成功后仍把订单号记入 cancelledIds（已取消状态/时间线来源）")
        XCTAssertTrue(source.contains("return keptBase + cancelledRows"),
                      "Completed/All 段必须把取消单追加到静态两单之后（而非只剔除）")
        XCTAssertTrue(source.contains("return base.filter { !cancelledIds.contains($0.id) }"),
                      "Active 段只剔除取消单（它们在 Completed 追加出现）")
    }
}
