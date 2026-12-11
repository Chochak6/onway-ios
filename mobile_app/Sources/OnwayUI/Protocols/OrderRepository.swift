// OnwayUI —— 订单仓储的 **Contract 空壳**（无实现，一调即炸）
//
// ═══════════════════════════════════════════════════════════════════════════
// 本文件**不**声明 `OrderRepository` 协议 —— 它已经存在
// ═══════════════════════════════════════════════════════════════════════════
//
// 卡面（T174）要求「新建 public protocol OrderRepository，至少两个异步方法：
// 拉列表（带分页参数）、按 id 拉单条」。开工前按要求先去 Domain 找了一遍，
// 结论是**它已经在那儿，且方法比卡面要求的多**：
//
//     Sources/OnwayDomain/Repositories.swift:115
//     public protocol OrderRepository: Sendable {
//         func fetchOrders(_ query: OrderQuery) async throws -> Page<OrderSummary>
//         func fetchOrderDetail(id: String) async throws -> OrderSummary
//         func cancelOrder(id: String, reason: String?) async throws -> OrderSummary
//         func updateStatus(id: String, to: OrderStatus, remark: String?) async throws -> StatusUpdateResult
//     }
//
// 分页列表 = `fetchOrders(_ query: OrderQuery)`，`OrderQuery` 里带
// `page` / `pageSize` 两个 `PositiveInt`；按 id 拉单条 = `fetchOrderDetail(id:)`。
// 卡面要的两条**逐条对得上**。
//
// 所以这里**不重复声明**。卡面自己写了理由，照办：
//   「复с既有领域模型……**不要新建重复类型**。这条最重要——新建重复类型比不建更糟。」
//
// 为什么重复声明在这个项目里是真的更糟，不只是「不好看」：
//
//   1. 同名协议分居两个 module，`import OnwayDomain` 之后 `OrderRepository`
//      不限定 module 就有歧义；限定写 `OnwayUI.OrderRepository` 又会让页面
//      依赖反向（UI 不该定义数据契约）。两套协议还会各自漂移：
//      改了 Domain 那份，UI 这份不会报错，只会在运行时对不上。
//
//   2. `OnwayData` 只依赖 `OnwayDomain`，**看不见 `OnwayUI`**。声明在 UI 的
//      协议，Data 层的 Live 实现根本 conform 不了 —— 那条「将来接后端时
//      只换实现、UI 一行不改」的路会被这个声明直接堵死。
//
//   3. 已有 4 个仓储协议都在 Domain 同一处（`OrderRepository` /
//      `RequestRepository` / `RouteRepository` / `AuthRepository`），
//      第 5 个另起一处，下一个找契约的人会先看到 UI 那个空的，
//      以为这就是全部。
//
// ─────────────────────────────────────────────────────────────────
// 那这个文件到底提供什么
// ─────────────────────────────────────────────────────────────────
//
// `UnimplementedOrderRepository` —— 卡面第 3 条要的那个**空壳**。
//
// 它存在的唯一理由：让页面现在就能依赖「一个 OrderRepository」而拿到能编译
// 的类型，同时**没有任何一处**假装自己拿到了数据。所有方法体都是
// `fatalError`，一调就崩。
//
// ─────────────────────────────────────────────────────────────────
// 为什么必须 fatalError，而不是 return Page(items: [], …)
// ─────────────────────────────────────────────────────────────────
//
// 返回空 `Page` 会让「没接后端」在界面上长得和「你确实没有订单」一模一样：
// 用户看到「还没有订单」，以为系统真的查过了。
//
// 而 `Loadable` 的四态里 `.empty` 与 `.failed` 本来就是分开的
// （见 `OnwayDomain/AppError.swift` 顶部那条铁律：「Empty 与 Failed 必须分开
// —— 空列表不是错误」）。空壳返回空数组，等于在数据层先把这条铁律废掉：
// 上层拿到的永远是一个合法的空结果，`.failed` 分支永远走不到，
// 那套四态状态机就白设计了。
//
// `fatalError` 的代价是「崩」。但它崩在**开发期、第一次调用时**，
// 堆栈直指这里，一眼看出是空壳没换。空数组则是把一个错误藏到用户面前，
// 且要等到有人抱怨「为什么我明明有单却显示没有」才会被发现。
//
// 两个错误不对等：开发期崩溃可修，线上静默说谎不可查。

import Foundation
import OnwayDomain

// MARK: - 订单仓储的空壳

/// `OrderRepository` 的未实现版本。**任何方法一调即 `fatalError`。**
///
/// 用法：页面/ViewModel 需要一个 `OrderRepository` 而又没有真实现时注入它，
/// 于是「接后端」这件事在类型层面始终是**显式的、待办的**，
/// 而不是被一个看起来正常的空实现悄悄盖住。
///
/// 什么时候可以删掉它：`OnwayData` 里出现第一个真实 `OrderRepository` 实现时。
/// 在那之前它应该一直炸着——炸着说明这件事还没做完。
///
/// `Sendable` 是 `OrderRepository` 的约束，空 struct 无存储属性，自动满足。
public struct UnimplementedOrderRepository: OrderRepository {

    public init() {}

    /// 未实现。见文件头「为什么必须 fatalError」。
    public func fetchOrders(_ query: OrderQuery) async throws -> Page<OrderSummary> {
        fatalError("OrderRepository.fetchOrders is not implemented. See T174.")
    }

    public func fetchOrderDetail(id: String) async throws -> OrderSummary {
        fatalError("OrderRepository.fetchOrderDetail is not implemented. See T174.")
    }

    public func cancelOrder(id: String, reason: String?) async throws -> OrderSummary {
        fatalError("OrderRepository.cancelOrder is not implemented. See T174.")
    }

    public func updateStatus(
        id: String,
        to: OrderStatus,
        remark: String?
    ) async throws -> StatusUpdateResult {
        fatalError("OrderRepository.updateStatus is not implemented. See T174.")
    }
}

// MARK: - 页面侧应当依赖什么
//
// 一句话：依赖 `OnwayDomain.OrderRepository` 这个**协议**，
// 不依赖 `UnimplementedOrderRepository`，也不依赖任何具体实现。
//
//     // 对：只认协议，换实现时这一行不用改
//     struct OrdersViewModel {
//         private let repository: any OrderRepository
//         init(repository: any OrderRepository) { self.repository = repository }
//     }
//
//     // 错：页面知道具体类型，换实现要改所有调用点
//     struct OrdersViewModel {
//         private let repository = UnimplementedOrderRepository()
//     }
//
// 单测与预览注入 `UnimplementedOrderRepository`（或测试替身），
// App 组装处将来注入 Live 实现。这是 `AuthRepository` + `AuthRepositoryMock`
// 已经走过的同一套：`Sources/OnwayData/Auth/AuthRepositoryMock.swift` 与
// 协议同名地放在两处，切换点只在依赖注入。
//
// ── 将来接后端时改哪一层 ───────────────────────────────────────────────
//
//   · 协议：**不动**（`OnwayDomain/Repositories.swift`）
//   · 页面/ViewModel：**不动**（只认协议）
//   · 新增：`OnwayData/Orders/OrderRepositoryLive.swift`（或 Mock），
//     conform 到同一个 `OrderRepository`
//   · 组装处：把注入的实例从 `UnimplementedOrderRepository()` 换成 Live
//
// 也就是说，「接后端」应该只是**加一个实现 + 改一行注入**。
// 如果将来发现要改页面，说明有地方绕过了协议直接依赖了具体类型——那是回归。
//
// ── 对应哪个后端接口 ──────────────────────────────────────────────
//
// 待定。协议里每条方法的上方已经写了**预期**的 REST 路径
// （`GET /orders/mine` 等），那是 W1 §8 契约的草案标注，不是已确认的后端实现。
// 真接口就绪后以接口文档为准，届时若有出入改的是 Domain 里那段注释与
// Live 实现的映射，不是这个方法签名。
