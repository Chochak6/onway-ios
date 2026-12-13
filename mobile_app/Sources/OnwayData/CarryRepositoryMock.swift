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

        // 显式写 Int，不用 `0` 让它推断 —— 推断失败时编译器报的是
        // 「missing argument label 'into:'」，跟真实原因隔了好几层。
        let total: Int = deliveries
            .filter { interval.contains($0.deliveredAt) }
            .reduce(0) { (sum: Int, item: (deliveredAt: Date, amount: Money)) in
                sum + item.amount.cents
            }

        // `Money` 是 failable init（负分会返回 nil）。累计出来不可能是负的，
        // 但**不用 `!` 也不用 `?? 0`**：
        //   · `!` 把「约束变了」变成崩溃
        //   · `?? 0` 把「约束变了」变成一个假的零收益，用户看到「这月赚了 0」
        // 抛错让问题在这里暴露，比两种掩盖都诚实。
        guard let money = Money(cents: total) else {
            throw AppError.unexpected
        }
        return money
    }

    // MARK: - DEBUG 种子池（T430）

    /// 当月已送达收益种子：三笔已送达订单金额合计（承运首页收益卡有数）。
    public static func seeded(currentUserId: String = "U-a1b2c3d4") -> CarryRepositoryMock {
        let now = Date()
        let mock = CarryRepositoryMock(currentUserId: currentUserId)
        for (ago, cents) in [(86400.0, 18900), (172800.0, 17500), (259200.0, 15900)] {
            if let amount = Money(cents: cents) {
                mock.seedDelivery(at: now.addingTimeInterval(-ago), amount: amount)
            }
        }
        return mock
    }

    // MARK: - 测试与 Preview

    public func seedDelivery(at date: Date, amount: Money) {
        lock.lock()
        defer { lock.unlock() }
        deliveries.append((deliveredAt: date, amount: amount))
    }
}
