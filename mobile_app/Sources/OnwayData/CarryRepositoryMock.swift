// OnwayData —— 承运侧仓储的 Mock 实现
//
// 只实现 `CarryRepository` 目前唯一的方法：按月收益汇总。
//
// ⚠️ 「进行中的承运任务」**不在这里** —— 它走
// `OrderRepository.fetchOrders(OrderQuery(relationship: .carried, group: .active, …))`。
// 不再给一个 `activeJobs()`：那是同一个查询的第二个入口，
// 两处各自演进时没有任何机制保证一致。

import Foundation
import OnwayDomain

public final class CarryRepositoryMock: CarryRepository, @unchecked Sendable {

    private let lock = NSLock()
    /// 已送达订单的收益记录：(送达时间, 金额)。
    private var deliveries: [(deliveredAt: Date, amount: Money)]
    private let currentUserId: String

    public init(
        deliveries: [(deliveredAt: Date, amount: Money)] = [],
        currentUserId: String = "U-a1b2c3d4"
    ) {
        self.deliveries = deliveries
        self.currentUserId = currentUserId
    }

    /// 指定月份的承运收益合计。
    ///
    /// **按 `deliveredAt` 归属月份，不是 `createdAt`。**
    /// 11 月下单、12 月送达的订单，收益算 12 月 —— 钱是送达时才该算挣到。
    public func monthlyEarnings(in interval: DateInterval) async throws -> Money {
        lock.lock()
        defer { lock.unlock() }

        let total = deliveries
            .filter { interval.contains($0.deliveredAt) }
            .reduce(0) { $0 + $1.amount.minorUnits }

        return Money(minorUnits: total)
    }

    // MARK: - 测试与 Preview

    public func seedDelivery(at date: Date, amount: Money) {
        lock.lock()
        defer { lock.unlock() }
        deliveries.append((deliveredAt: date, amount: amount))
    }
}
