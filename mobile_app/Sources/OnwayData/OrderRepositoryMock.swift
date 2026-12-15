// OnwayData —— 订单仓储的 Mock 实现
//
// ═══════════════════════════════════════════════════════════════════════════
// 这个文件的存在意义
// ═══════════════════════════════════════════════════════════════════════════
//
// 后端还没做。但页面不能因此停在硬编码样例上 —— 那样接真接口时要把每个页面
// 都改一遍，而改动量最大的地方恰恰最容易出错。
//
// 所以：**页面从现在起就只认 `OrderRepository` 协议**，先用这个 Mock 撑着，
// 后端好了把 `AppEnvironment.mode` 改一行，页面一行不用动。
//
// ─────────────────────────────────────────────────────────────────
// 这是「可切换」的关键，不是临时脚手架
// ─────────────────────────────────────────────────────────────────
//
//   · 数据存在内存里，**进程重启就清空** —— 这是刻意的：Mock 不该假装有持久化，
//     否则联调时会有人以为「数据怎么突然没了」是后端问题。
//   · 状态机与校验**照真实规则实现** —— 如果 Mock 允许 ACCEPTED → DELIVERED
//     这种跳跃，页面就会按错误的假设写，等接真接口才发现。
//   · 分页真的分页，不是返回全量再切片 —— 否则「滚到底加载更多」永远不会被测到。

import Foundation
import OnwayDomain

/// 订单仓储的内存实现。
///
/// 线程安全：内部用 `NSLock` 保护 `store`。为什么不用 `actor`：
/// 协议方法已经是 `async`，但 `actor` 会强制所有调用点 `await`，
/// 而这层的调用方本来就在 `await`。用锁更直白，也不会因为
/// `actor` 的 hop 让「读到的数据是不是最新的」变难推理。
public final class OrderRepositoryMock: OrderRepository, @unchecked Sendable {

    private let lock = NSLock()
    private var store: [String: OrderSummary]
    /// 历史事件按 orderId 分组追加。**只增不改**（W4 §3.6 铁律）。
    private var history: [String: [StatusHistoryEvent]]
    /// 当前登录用户。取消/改状态时校验归属。
    private let currentUserId: String

    // MARK: - 初始化

    /// - Parameters:
    ///   - orders: 预置订单。默认空。
    ///   - currentUserId: 当前用户 ID。非本人订单的写操作会被拒。
    public init(
        orders: [OrderSummary] = [],
        currentUserId: String = "U-a1b2c3d4"
    ) {
        var map: [String: OrderSummary] = [:]
        for o in orders { map[o.orderId] = o }
        self.store = map
        self.history = [:]
        self.currentUserId = currentUserId
    }

    // MARK: - 读

    public func fetchOrders(_ query: OrderQuery) async throws -> Page<OrderSummary> {
        lock.lock()
        defer { lock.unlock() }

        var all = Array(store.values)

        // 关系过滤：sent = 我发的，carried = 我接的
        switch query.relationship {
        case .sent:
            all = all.filter { $0.senderId == currentUserId }
        case .carried:
            all = all.filter { $0.carrierId == currentUserId }
        case .all:
            // 双方都是我的订单（我发的 + 我接的）。去重：我发给自己接的不该算两条。
            all = all.filter {
                $0.senderId == currentUserId || $0.carrierId == currentUserId
            }
        }

        // 分组过滤。用 `OrderListSection` 映射，**不自己判断状态** ——
        // 那个映射由 `Tests/OnwayDomainTests/OrderListSectionTests.swift`
        // 逐格钉住，自己再写一份必然漂移。
        all = all.filter { order in
            switch query.group {
            case .pending:   return order.status == .pending
            case .active:    return order.status.listSection == .active
                && order.status != .pending
            case .completed: return order.status.listSection == .completed
            }
        }

        // 排序：新的在前。`createdAt` 相同则按 id 稳定排序 ——
        // 不稳定排序会让分页在两次请求间返回不同的顺序，翻页时看到重复项。
        all.sort { lhs, rhs in
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
            return lhs.orderId > rhs.orderId
        }

        // 真分页，不是切片伪装
        let pageSize = query.pageSize.value
        let page = query.page.value
        let start = min((page - 1) * pageSize, all.count)
        let end = min(start + pageSize, all.count)
        let slice = Array(all[start..<end])

        return Page(items: slice, page: query.page, total: all.count)
    }

    public func fetchOrderDetail(id: String) async throws -> OrderSummary {
        lock.lock()
        defer { lock.unlock() }

        guard let order = store[id] else { throw AppError.notFound }
        // 越权一律 notFound，不是 forbidden —— 403 会泄露「这个订单存在」
        guard order.senderId == currentUserId || order.carrierId == currentUserId else {
            throw AppError.notFound
        }
        return order
    }

    // MARK: - 写

    public func cancelOrder(id: String, reason: String?) async throws -> OrderSummary {
        lock.lock()
        defer { lock.unlock() }

        guard var order = store[id] else { throw AppError.notFound }
        guard order.senderId == currentUserId else { throw AppError.notFound }

        // 只有 PENDING / ACCEPTED 能取消。取件之后不能 —— 货已经在路上。
        guard order.status == .pending || order.status == .accepted else {
            throw AppError.conflict(currentState: order.status)
        }

        let from = order.status
        order = OrderSummary(
            orderId: order.orderId,
            requestId: order.requestId,
            status: .cancelled,
            hasCandidates: order.hasCandidates,
            carrierId: order.carrierId,
            senderId: order.senderId,
            createdAt: order.createdAt,
            suggestedPrice: order.suggestedPrice
        )
        store[id] = order

        appendHistory(
            orderId: id, from: from, to: .cancelled, note: reason
        )
        return order
    }

    public func updateStatus(
        id: String,
        to: OrderStatus,
        remark: String?
    ) async throws -> StatusUpdateResult {
        // T591 DEBUG 接缝：`-uitest-progress-delay-ms <ms>` 人工延迟（在锁外，
        // 不改归属校验/状态机/落库语义），供拍「推进中按钮禁用」态；
        // `-uitest-progress-fail 1` 抛 dependencyUnavailable（走 HomeView catch 挂横幅，不落库）。
        // 无参时零影响（常量求值一次 ProcessInfo）。Release 编译期剔除。
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uitest-progress-fail") {
            try await Task.sleep(nanoseconds: 300_000_000)
            throw AppError.dependencyUnavailable(retryable: true)
        }
        if let idx = ProcessInfo.processInfo.arguments.firstIndex(of: "-uitest-progress-delay-ms"),
           ProcessInfo.processInfo.arguments.indices.contains(idx + 1),
           let ms = UInt64(ProcessInfo.processInfo.arguments[idx + 1]) {
            try await Task.sleep(nanoseconds: ms * 1_000_000)
        }
        #endif
        lock.lock()
        defer { lock.unlock() }

        guard var order = store[id] else { throw AppError.notFound }
        guard order.carrierId == currentUserId else { throw AppError.forbidden }

        // 本地预检。服务端仍会再查，但这里先拦能挡住明显非法的按钮点击。
        try OrderStateMachine.validate(from: order.status, to: to)

        let from = order.status
        order = OrderSummary(
            orderId: order.orderId,
            requestId: order.requestId,
            status: to,
            hasCandidates: order.hasCandidates,
            carrierId: order.carrierId,
            senderId: order.senderId,
            createdAt: order.createdAt,
            suggestedPrice: order.suggestedPrice
        )
        store[id] = order

        let event = appendHistory(orderId: id, from: from, to: to, note: remark)
        return StatusUpdateResult(order: order, historyEvent: event)
    }

    // MARK: - 测试与调试用

    /// 追加一条预置订单。给测试与 Preview 用，**不对外暴露为仓储方法**。
    public func seed(_ order: OrderSummary) {
        lock.lock()
        defer { lock.unlock() }
        store[order.orderId] = order
    }

    /// 某个订单的历史事件。给详情页与时间线用。
    public func historyEvents(for orderId: String) -> [StatusHistoryEvent] {
        lock.lock()
        defer { lock.unlock() }
        return history[orderId] ?? []
    }

    // MARK: - DEBUG 种子池（T430）

    /// 全状态种子：我发 PENDING×2（含/不含候选）、ACCEPTED（带承运方）、我接 IN_TRANSIT、DELIVERED、CANCELLED。
    /// 历史事件在 `seededHistory` 里单独挂（`seed` 只写 store，不写 history）。
    public static func seeded(currentUserId: String = "U-a1b2c3d4") -> OrderRepositoryMock {
        let now = Date()
        func ord(_ id: String, _ status: OrderStatus, _ candidates: Bool,
                 _ carrier: String?, _ sender: String, _ ago: TimeInterval) -> OrderSummary {
            OrderSummary(orderId: id, requestId: id, status: status, hasCandidates: candidates,
                         carrierId: carrier, senderId: sender,
                         createdAt: now.addingTimeInterval(-ago), suggestedPrice: Money(cents: 1800))
        }
        let mock = OrderRepositoryMock(orders: [
            ord("GP-SEED-1", .pending, false, nil, currentUserId, 3600),
            ord("GP-SEED-2", .pending, true, nil, currentUserId, 7200),
            ord("GP-SEED-3", .accepted, false, "U-carrier-96", currentUserId, 10800),
            ord("GP-SEED-4", .inTransit, false, currentUserId, "U-sender-other", 14400),
            ord("GP-SEED-5", .delivered, false, "U-carrier-88", currentUserId, 86400),
            ord("GP-SEED-6", .cancelled, false, nil, currentUserId, 90000),
        ], currentUserId: currentUserId)
        mock.seedHistoryForVerifiedSeed()
        return mock
    }

    /// 给种子单补时间线（承运推进四态、已取消、已完成各有事件链）。
    private func seedHistoryForVerifiedSeed() {
        let t = Date()
        func ev(_ id: String, _ from: OrderStatus, _ to: OrderStatus, _ ago: TimeInterval, _ note: String? = nil) {
            history[id, default: []].append(StatusHistoryEvent(
                orderId: id, fromStatus: from, toStatus: to, actorId: currentUserId,
                at: t.addingTimeInterval(-ago), note: note))
        }
        ev("GP-SEED-3", .pending, .accepted, 9000)
        ev("GP-SEED-4", .accepted, .pickedUp, 12000)
        ev("GP-SEED-4", .pickedUp, .inTransit, 10000)
        ev("GP-SEED-5", .accepted, .pickedUp, 80000)
        ev("GP-SEED-5", .pickedUp, .inTransit, 70000)
        ev("GP-SEED-5", .inTransit, .delivered, 60000)
        ev("GP-SEED-6", .pending, .cancelled, 85000, "seed cancelled")
    }

    // MARK: - 私有

    @discardableResult
    private func appendHistory(
        orderId: String,
        from: OrderStatus,
        to: OrderStatus,
        note: String?
    ) -> StatusHistoryEvent {
        let event = StatusHistoryEvent(
            orderId: orderId,
            fromStatus: from,
            toStatus: to,
            actorId: currentUserId,
            at: Date(),
            note: note
        )
        history[orderId, default: []].append(event)
        return event
    }
}
