// OnwayUI —— 承运侧仓储的 **Contract 空壳**（无实现，一调即炸）
//
// ═══════════════════════════════════════════════════════════════════════════
// 协议本身在 Domain，不在本文件 —— 2026-12-11 评审修正
// ═══════════════════════════════════════════════════════════════════════════
//
// `CarryRepository` 这个 protocol 曾经声明在本文件里。那是**分层错误**，
// 已挪到 `Sources/OnwayDomain/Repositories.swift`，与另外 5 个仓储协议并列。
//
// 为什么必须挪（不是洁癖，是本文件自己论证过的那条）：
//
//   `OnwayData` 只依赖 `OnwayDomain`，**看不见 `OnwayUI`**
//   （`Package.swift:39` 与 `:54`）。协议声明在 UI 层，则
//
//       struct CarryRepositoryLive: CarryRepository { … }   // 放在 OnwayData
//
//   **编译不过**，报 `cannot find type 'CarryRepository' in scope`。
//   实测复现过（评审 PR #46 时放探针验的）。
//
//   后果是「将来接后端只换实现、UI 一行不改」这条路被声明位置直接堵死，
//   只剩两种更糟的绕法：让 `OnwayData` 反向依赖 `OnwayUI`（分层崩），
//   或把网络实现写进 UI（G-11 直接违规）。
//
// `OrderRepository.swift` 头部第 2 条早就论证过这件事，但当时的
// `CarryRepository` 没做到 —— 同一份判断只执行了一半。现在两边一致。
//
// ─────────────────────────────────────────────────────────────────
// 那这个文件留下什么
// ─────────────────────────────────────────────────────────────────
//
// `UnimplementedCarryRepository` —— 卡面第 3 条要的那个**空壳**。
//
// 空壳可以留在 UI：它只是「一个 conform 到 Domain 协议的 struct」，
// 方向是 UI → Domain，合法。协议在 Domain、空壳在 UI、Live 实现将来在 Data，
// 三者方向都顺。
//
// ─────────────────────────────────────────────────────────────────
// 为什么必须 fatalError，而不是 `return Money(cents: 0)`
// ─────────────────────────────────────────────────────────────────
//
// 返回 0 会让承运首页显示「本月收益 RM 0.00」，用户读作「我这个月没挣钱」。
// 而事实是「这个功能还没接后端」。两者在屏幕上长得一模一样，用户没有任何
// 线索区分 —— 这比崩溃更糟：崩溃是开发期一次，说谎是上线后每一天。
//
// 与 `UnimplementedOrderRepository` 同一条取舍，细节见那个文件头部
// 「为什么必须 fatalError」。
//
// ⚠ 本空壳在 Release 构建里**也必须**被换掉。它不会因为优化等级而变成
//   空操作，`fatalError` 在 Release 同样终止进程 —— 这正是要的效果：
//   拿它当默认注入，第一次调用就崩，不会静默上线。
//
// ─────────────────────────────────────────────────────────────────
// 将来接后端时改哪一层
// ─────────────────────────────────────────────────────────────────
//
//   · 协议：`OnwayDomain/Repositories.swift`，**不动**
//   · 页面 / ViewModel：**不动**（只认 `any CarryRepository`）
//   · 新增：`OnwayData/Carry/CarryRepositoryLive.swift`（或 Mock）conform 它，
//     内部持有 `any OrderRepository` 供「进行中任务」复用，不要另写查询
//   · 组装处：把注入的 `UnimplementedCarryRepository()` 换成 Live
//
// 对应后端接口：**待定**。没有后端，也没有接口草案。
// 唯一可以先定的是「按月」这个口径必须服务端算 —— 退款、手续费、
// 跨月归属都只有服务端知道，客户端拉全量订单再 reduce 一定对不上。

import Foundation
import OnwayDomain

// MARK: - 承运侧仓储的空壳

/// `CarryRepository`（见 `OnwayDomain/Repositories.swift`）的未实现版本。
/// **一调即 `fatalError`。**
///
/// 用法：页面/ViewModel 需要一个 `CarryRepository` 而又没有真实现时注入它，
/// 于是「接后端」这件事在类型层面始终是**显式的、待办的**，
/// 而不是被一个看起来正常的空实现悄悄盖住。
///
/// 什么时候可以删掉它：`OnwayData` 里出现第一个真实 `CarryRepository` 实现时。
/// 在那之前它应该一直炸着 —— 炸着说明这件事还没做完。
///
/// `Sendable` 由协议约束，空 struct 无存储属性，自动满足。
public struct UnimplementedCarryRepository: CarryRepository {

    public init() {}

    /// 未实现。见类型注释。
    public func monthlyEarnings(in month: DateInterval) async throws -> Money {
        fatalError("CarryRepository.monthlyEarnings is not implemented. See T174.")
    }
}

// MARK: - 「进行中任务」的取法（给实现者照抄，不改它就没坑）
//
// 下面这段是**注释**，不是代码 —— 它记录的是将来 Live/Mock 实现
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
