// OnwayUI —— 承运侧仓储的 **Contract 空壳**（无实现，一调即炸）
//
// ═══════════════════════════════════════════════════════════════════════════
// 这个文件为什么只放「承运侧真正缺的那一块」
// ═══════════════════════════════════════════════════════════════════════════
//
// 卡面（T174）要的是「承运侧：进行中的任务、本月收益」。开工前把 Domain
// 翻了一遍，两件事的处境**完全不同**，不能对称处理：
//
// ── 「进行中的任务」已经有了，不该再声明一次 ──────────────────────────
//
// 它就是「我作为承运方、状态在 ACCEPTED/PICKED_UP/IN_TRANSIT 的订单」，
// 而这件事 `OnwayDomain.OrderRepository` 已经能**精确表达**：
//
//     Sources/OnwayDomain/Repositories.swift:115  OrderRepository.fetchOrders
//     Sources/OnwayDomain/Repositories.swift:79   OrderQuery
//     Sources/OnwayDomain/Repositories.swift:70   OrderRelationship.carried
//     Sources/OnwayDomain/Repositories.swift:75   OrderGroup.active
//
// `OrderGroup.active` 覆盖的正是 ACCEPTED / PICKED_UP / IN_TRANSIT 三个状态
// （这条映射由 `Tests/OnwayDomainTests/ContractFenceTests.swift:93
// testOrderGroupMapping` 逐格钉住，不是口头约定）。
//
// 所以「进行中的承运任务」的取法只有一句：
//
//     try await orderRepository.fetchOrders(
//         OrderQuery(relationship: .carried, group: .active, page: …, pageSize: …)
//     )   // → Page<OrderSummary>
//
// **本文件不在 `CarryRepository` 里再造一个 `activeJobs()`。**
//
// 理由与 `OrderRepository.swift` 头部第 2 条同源，但这里更要紧：
// 那是**同一个查询**。两处各留一个入口，等于允许它们对「什么算进行中」
// 给出不同答案——比如哪天 `.active` 分组口径调整，改了 OrderRepository 侧，
// Carry 侧不会报错，只会悄悄漏单或多数。这种漂移编译器抓不到，
// 只会在生产上表现为「我的活怎么少了一单」。
//
// 卡面自己已经把这条写成最高优先：
//   「复用既有领域模型……**不要新建重复类型**。这条最重要。」
// 一条查询两个入口，是同一类错。
//
// ── 「本月收益」真的没有，这才是要补的 ──────────────────────────────
//
// 全仓搜过 `earning / revenue / payout / income / carryTask / carryOrder`，
// 零命中；`Money`（`OnwayDomain/Repositories.swift:41`）只是金额本身，
// 没有「按月汇总」这个概念。这是唯一的真缺口，所以本文件只补它。
//
// 为什么收益归承运侧、不塞进 OrderRepository：订单仓储回答「有哪些订单」，
// 收益回答「这些订单折成多少钱」。后者是**聚合口径**——退单算不算、
// 只算 DELIVERED 还是也算 CANCELLED、用下单时间还是送达时间归月，
// 每个问题都能单独改。塞进订单仓储会让这些口径与分页查询长在一起。
//
// ─────────────────────────────────────────────────────────────────
// 将来接后端时改哪一层
// ─────────────────────────────────────────────────────────────────
//
//   · 本协议：**不动**
//   · 页面：**不动**（只认协议）
//   · 新增 `OnwayData/Carry/CarryRepositoryLive.swift`（或 Mock）conform 它，
//     内部持有 `any OrderRepository` 供「进行中任务」复用，不要另写查询
//   · 组装处：注入从 `UnimplementedCarryRepository()` 换成 Live
//
// 对应后端接口：**待定**。没有后端，也没有接口草案。
// 唯一可以先定的是「按月」这个口径必须是服务端算的，不要客户端拉全量订单再
// reduce ——退款、手续费、跨月归属都只能服务端知道。

import Foundation
import OnwayDomain

// MARK: - 承运侧仓储

/// 承运侧仓储。**只放订单仓储表达不了的东西。**
///
/// 当前只有一项：按月收益汇总。
///
/// ⚠ 「进行中的承运任务」**不在这里** —— 用
/// `OrderRepository.fetchOrders(OrderQuery(relationship: .carried, group: .active, …))`。
/// 见文件头那一段，那里写了为什么不给第二个入口。
///
/// 继承 `Sendable`：与 `OnwayDomain` 里 4 个仓储协议同一口径，
/// 保证能跨 actor 传递（ViewModel 在 MainActor，实现在别处）。
public protocol CarryRepository: Sendable {

    /// 指定月份的承运收益合计。
    ///
    /// - Parameter month: 要统计的月份区间。**由调用方给**，不在这里推算。
    ///
    /// 为什么是 `DateInterval` 而不是 `Date` 或 `Int` 月份：
    /// 「哪个月」这件事在不同日历/时区下答案不同（马来西亚没有夏令时，
    /// 但用户换区、或将来支持跨区结算时就有）。把区间显式传进来，
    /// 日历与时区的选择留在表现层一处，实现只管「这个区间内挣了多少」。
    /// 传 `Date` 的话，实现必须自己挑日历，同一个调用在两个实现里
    /// 可能归到不同月份——那是没法测的。
    ///
    /// 为什么返回 `Money` 而不是 `Int`/`Double`：金额一律走
    /// `OnwayDomain.Money`（整数分存储，杜绝浮点误差）。这是全项目铁律，
    /// 没有例外；也不为本卡发明一个新的「收益」类型——`Money` 就是金额，
    /// 再包一层只是换个名字。
    ///
    /// - Throws: `AppError`。与 `AuthRepository` 同一套错误口径
    ///   （`OnwayDomain/AppError.swift`），不新造错误枚举。
    func monthlyEarnings(in month: DateInterval) async throws -> Money
}

// MARK: - 承运侧仓储的空壳

/// `CarryRepository` 的未实现版本。**一调即 `fatalError`。**
///
/// 为什么是 `fatalError` 而不是 `return Money(cents: 0)`：
/// 返回 0 会让承运首页显示「本月收益 RM 0.00」，用户读作「我这个月没挣钱」。
/// 而事实是「这个功能还没接后端」。两者在屏幕上长得一模一样，
/// 用户没有任何线索区分——这比崩溃更糟：崩溃是开发期一次，说谎是上线后每一天。
///
/// 与 `UnimplementedOrderRepository` 同一条取舍，细节见那个文件头部
/// 「为什么必须 fatalError」。
public struct UnimplementedCarryRepository: CarryRepository {

    public init() {}

    /// 未实现。见 `UnimplementedCarryRepository` 的文档注释。
    public func monthlyEarnings(in month: DateInterval) async throws -> Money {
        fatalError("CarryRepository.monthlyEarnings is not implemented. See T174.")
    }
}

// MARK: - 「进行中任务」的取法（给实现者照抄，不改它就没坑）
//
// 下面这段是**注释**，不是代码——它记录的是将来 Live/Mock 实现
// `CarryRepository` 时，「进行中任务」那一半应该长什么样。
//
//     public final class CarryRepositoryLive: CarryRepository, Sendable {
//
//         private let orders: any OrderRepository
//
//         public init(orders: any OrderRepository) { self.orders = orders }
//
//         public func activeJobs() async throws -> Page<OrderSummary> {
//             // 唯一的取法。不要在这里另拼 URL、另写过滤条件。
//             try await orders.fetchOrders(
//                 OrderQuery(relationship: .carried, group: .active, page: page, pageSize: pageSize)
//             )
//         }
//
//         public func monthlyEarnings(in month: DateInterval) async throws -> Money {
//             // 月度聚合由服务端算（见文件头「待定」那段）。
//         }
//     }
//
// 为什么不把这个 `activeJobs()` 直接写进 `CarryRepository` 协议：
// 写进去，它就成了一个**独立于** `OrderRepository.fetchOrders` 的契约。
// 两个契约各自演进时，没有任何机制保证它们一致。而它们本该是同一件事。
