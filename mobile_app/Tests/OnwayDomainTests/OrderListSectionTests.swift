// OnwayDomainTests —— 「列表分段」映射的唯一性守卫
//
// 2026-12-11：曾经有两套「进行中」的定义，各自都对，合起来是 bug。
//   UI 用 `!isTerminal`（含 PENDING），Domain 的 OrderGroup.active 不含 PENDING。
//   差集 {PENDING}，接后端时会丢单。
//
// 这个文件锁住三件事：
//   1. 每个状态的 listSection 归属（含 PENDING 必须进 active）
//   2. listSection 与 queryGroups 的对应关系
//   3. OrderGroup 三段全都有人认领（不出现「哪个查询组都不对应」的空洞）

import XCTest
@testable import OnwayDomain

final class OrderListSectionTests: XCTestCase {

    // MARK: 归属

    /// PENDING 必须在 active 段 —— 这是那次 bug 的核心。
    ///
    /// PENDING 是「有候选待确认」，是最不能从「进行中」里消失的状态。
    func testPendingBelongsToActiveSection() {
        XCTAssertEqual(OrderStatus.pending.listSection, .active,
                       "PENDING 是进行中订单，必须在 active 段。曾经因为它被 Domain 的 OrderGroup 单独分组，UI 与 Domain 出现差集")
    }

    func testEveryStatusHasASection() {
        for status in OrderStatus.allCases {
            // 只要不崩、有返回值即可；下面几条断言具体归属
            _ = status.listSection
        }
    }

    func testNonTerminalStatusesAreActive() {
        let expectedActive: [OrderStatus] = [.pending, .accepted, .pickedUp, .inTransit]
        for status in expectedActive {
            XCTAssertEqual(status.listSection, .active, "\(status) 不是终态，应在 active 段")
        }
    }

    func testTerminalStatusesAreCompleted() {
        let expectedCompleted: [OrderStatus] = [.delivered, .cancelled]
        for status in expectedCompleted {
            XCTAssertEqual(status.listSection, .completed, "\(status) 是终态，应在 completed 段")
        }
    }

    /// listSection 与 isTerminal 必须同口径 —— 两者一旦分叉，就是又一次 bug。
    func testListSectionAgreesWithIsTerminal() {
        for status in OrderStatus.allCases {
            let fromSection = status.listSection == .completed
            XCTAssertEqual(fromSection, status.isTerminal,
                           "\(status)：listSection 与 isTerminal 口径不一致。这两个判据必须同源")
        }
    }

    // MARK: 查询组

    /// active 段要查 pending + active 两组 —— 这正是当初会丢单的地方。
    func testActiveSectionQueriesPendingAndActiveGroups() {
        XCTAssertEqual(OrderStatus.pending.queryGroups, [.pending, .active],
                       "active 段必须同时查 .pending 和 .active，否则 PENDING 单拿不到")
    }

    func testCompletedSectionQueriesOnlyCompletedGroup() {
        XCTAssertEqual(OrderStatus.delivered.queryGroups, [.completed])
    }

    /// OrderGroup 三段都要有人映射到，不能出现「哪个界面段都不查它」的组。
    func testEveryOrderGroupIsReachableFromSomeSection() {
        var reachable = Set<OrderGroup>()
        for status in OrderStatus.allCases {
            reachable.formUnion(status.queryGroups)
        }
        for group in OrderGroup.allCases {
            XCTAssertTrue(reachable.contains(group),
                          "OrderGroup.\(group) 没有任何界面段会查询它 —— 该分组的订单永远拿不到")
        }
    }

    // MARK: 两个枚举不是一回事

    /// 故意锁住：OrderListSection 只有两段，OrderGroup 有三段。
    /// 有人想「合并成一个枚举」时，这条会提醒他两者维度不同。
    func testSectionAndGroupHaveDifferentCardinality() {
        XCTAssertEqual(OrderListSection.allCases.count, 2, "界面只有两段")
        XCTAssertEqual(OrderGroup.allCases.count, 3, "查询维度有三组")
    }
}
