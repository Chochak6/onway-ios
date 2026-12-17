// OnwayData —— 寄件请求仓储的 Mock 实现
//
// 对应 `POST /delivery-requests`、`GET /delivery-requests/available`、
// `POST /delivery-requests/{id}/accept`。
//
// 字段口径见 `docs/backend/api-04-delivery.md`。**单位是 m / t / m³，
// 不是 cm / kg / L** —— 这个错误最容易犯，写在这里提醒。

import Foundation
import OnwayDomain

public final class RequestRepositoryMock: RequestRepository, @unchecked Sendable {

    private let lock = NSLock()
    /// 我发布的请求。key 是 requestId。
    private var store: [String: OrderSummary]
    /// 接单成功后产生的订单归属。给测试断言用。
    private var accepted: [String: AcceptedOrder]
    private let currentUserId: String
    private var nextSequence: Int = 1
    /// 最近一次 `createRequest` 收到的草稿（T739）。
    ///
    /// 给测试断言「UI 到底把哪些字段发上去了」用（尤其 `userOfferedPrice`
    /// 未调金额时必须是 nil）。只在读的时候加锁，不改变任何既有行为。
    private var recordedDrafts: [RequestDraft] = []

    /// 最近一次建单的草稿；从没建过单时为 nil。
    ///
    /// T743：`RequestDraft` 自带 `otherNote`，整份草稿原样记下来即可断言
    /// 「选『其他』时 otherNote 是不是手输品名」——Mock 不需要单独存一份字段，
    /// 也不做二次改写（改写了就不再是「UI 实际发出去的东西」）。
    public var lastCreatedDraft: RequestDraft? {
        lock.lock()
        defer { lock.unlock() }
        return recordedDrafts.last
    }

    public init(
        requests: [OrderSummary] = [],
        currentUserId: String = "U-a1b2c3d4"
    ) {
        var map: [String: OrderSummary] = [:]
        for r in requests { map[r.requestId] = r }
        self.store = map
        self.accepted = [:]
        self.currentUserId = currentUserId
    }

    // MARK: - 创建

    public func createRequest(_ draft: RequestDraft) async throws -> OrderSummary {
        lock.lock()
        defer { lock.unlock() }

        let id = String(format: "REQ-%04d", nextSequence)
        nextSequence += 1
        recordedDrafts.append(draft)

        // 状态一律 PENDING —— 客户端不能指定（M-04 §5.2）。
        let order = OrderSummary(
            orderId: id,
            requestId: id,
            status: .pending,
            hasCandidates: false,
            carrierId: nil,
            // 身份从「当前会话」推导，不用 draft 里的任何东西 ——
            // `RequestDraft` 里本来也没有 senderId 字段（类型层面就堵住了）。
            senderId: currentUserId,
            createdAt: Date(),
            suggestedPrice: nil
        )
        store[id] = order
        return order
    }

    // MARK: - 浏览可接任务

    public func fetchAvailableRequests(_ query: OrderQuery) async throws -> Page<OrderSummary> {
        lock.lock()
        defer { lock.unlock() }

        // 「可接」= 状态 PENDING 且还没有承运方，且不是我发的
        var all = store.values.filter {
            $0.status == .pending
                && $0.carrierId == nil
                && $0.senderId != currentUserId
        }

        all.sort { lhs, rhs in
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
            return lhs.orderId > rhs.orderId
        }

        let pageSize = query.pageSize.value
        let page = query.page.value
        let start = min((page - 1) * pageSize, all.count)
        let end = min(start + pageSize, all.count)

        return Page(
            items: Array(all[start..<end]),
            page: query.page,
            total: all.count
        )
    }

    // MARK: - 接单

    public func acceptRequest(id: String) async throws -> AcceptedOrder {
        lock.lock()
        defer { lock.unlock() }

        guard var order = store[id] else { throw AppError.notFound }

        // 已被别人接走 → 冲突。这是 M-09 的原子抢占语义：
        // **必须真的原子**（数据库用 UPDATE ... WHERE status='PENDING'
        // 加受影响行数判断），不能先查再改。
        guard order.status == .pending, order.carrierId == nil else {
            throw AppError.conflict(currentState: order.status)
        }
        guard order.senderId != currentUserId else {
            // 自己发给自己接，规则上不允许
            throw AppError.forbidden
        }

        order = OrderSummary(
            orderId: order.orderId,
            requestId: order.requestId,
            status: .accepted,
            hasCandidates: order.hasCandidates,
            carrierId: currentUserId,
            senderId: order.senderId,
            createdAt: order.createdAt,
            suggestedPrice: order.suggestedPrice
        )
        store[id] = order

        let result = AcceptedOrder(
            orderId: order.orderId,
            carrierId: currentUserId,
            senderId: order.senderId,
            status: .accepted
        )
        accepted[id] = result
        return result
    }

    // MARK: - DEBUG 种子池（T430）

    /// 全状态种子：无候选 / 有候选 / 路线失败各一条（均我发），外加一条他人发的（可接列表出现、自单不可接对照）。
    /// 候选明细与路由失败由 `RouteRepositoryMock.seeded` 按 requestId 对应返回。
    public static func seeded(currentUserId: String = "U-a1b2c3d4") -> RequestRepositoryMock {
        let now = Date()
        func req(_ id: String, _ candidates: Bool, _ sender: String, _ ago: TimeInterval) -> OrderSummary {
            OrderSummary(orderId: id, requestId: id, status: .pending, hasCandidates: candidates,
                         carrierId: nil, senderId: sender,
                         createdAt: now.addingTimeInterval(-ago), suggestedPrice: Money(cents: 1800))
        }
        return RequestRepositoryMock(requests: [
            req("REQ-SEED-1", false, currentUserId, 3600),
            req("REQ-SEED-2", true, currentUserId, 7200),
            req("REQ-SEED-3", false, currentUserId, 10800),
            req("REQ-SEED-4", false, "U-other-seed", 1800),
        ], currentUserId: currentUserId)
    }

    // MARK: - 测试与 Preview

    public func seed(_ request: OrderSummary) {
        lock.lock()
        defer { lock.unlock() }
        store[request.requestId] = request
    }
}
