// OnwayData —— 承运路线仓储的 Mock 实现
//
// 对应 `POST /routes`、`GET /routes/{id}`、`GET /routes/mine`、
// `POST /routes/{id}/close`、以及 M-08 的候选匹配。
//
// 字段口径见 `docs/backend/api-06-routes.md`。

import Foundation
import OnwayDomain

public final class RouteRepositoryMock: RouteRepository, @unchecked Sendable {

    private let lock = NSLock()
    private var store: [String: RouteSummary]
    /// `RouteSummary` 没有归属与状态字段（那是服务端的视图），
    /// 所以在这里单独记。真实实现里它们在 routes 表上。
    private var owners: [String: String] = [:]
    private var statuses: [String: RouteStatus] = [:]
    private let currentUserId: String
    private var nextSequence: Int = 1

    private enum RouteStatus { case active, closed }

    public init(
        routes: [RouteSummary] = [],
        currentUserId: String = "U-a1b2c3d4"
    ) {
        var map: [String: RouteSummary] = [:]
        for r in routes { map[r.routeId] = r }
        self.store = map
        for r in routes {
            owners[r.routeId] = currentUserId
            statuses[r.routeId] = .active
        }
        self.currentUserId = currentUserId
    }

    // MARK: - 发布

    public func publishRoute(_ draft: RouteDraft) async throws -> RouteSummary {
        lock.lock()
        defer { lock.unlock() }

        let id = String(format: "R-%04d", nextSequence)
        nextSequence += 1

        // 归属从「当前会话」推导 —— `RouteDraft` 里没有归属字段，
        // 类型层面就堵住了伪造。
        let summary = RouteSummary(
            routeId: id,
            origin: draft.origin,
            destination: draft.destination,
            departureTime: draft.departureTime,
            transportMode: draft.transportMode,
            capacityLiters: draft.capacityLiters
        )
        store[id] = summary
        owners[id] = currentUserId
        statuses[id] = .active
        return summary
    }

    // MARK: - 候选匹配（M-08）

    /// 返回四态 `MatchResult`，**不退化成数组**。
    ///
    /// 四态的意义：`noMatch` 和 `failed` 是两件事 ——
    /// 前者是「算过了，没有合适的人」，后者是「没算成」。
    /// 界面表现完全不同，混成一个「空数组」会让人分不清该不该重试。
    public func matchCandidates(requestId: String) async throws -> MatchResult {
        lock.lock()
        defer { lock.unlock() }

        // M-08 未实现。返回 `routeServiceFailed` 而不是 `noEligibleCandidate` ——
        // 后者是「算过了，没有合适的人」，那是**结论**；
        // 我们这里是「压根没算」，谎称算过会误导用户。
        return .routeServiceFailed(.providerUnavailable)
    }

    // MARK: - 查询

    public func fetchRoute(id: String) async throws -> RouteSummary {
        lock.lock()
        defer { lock.unlock() }
        guard let route = store[id] else { throw AppError.notFound }
        return route
    }

    public func fetchMyRoutes() async throws -> [RouteSummary] {
        lock.lock()
        defer { lock.unlock() }
        return store.values
            .filter { owners[$0.routeId] == currentUserId }
            .sorted { $0.departureTime > $1.departureTime }
    }

    // MARK: - 关闭

    public func closeRoute(id: String) async throws -> RouteSummary {
        lock.lock()
        defer { lock.unlock() }

        guard let route = store[id] else { throw AppError.notFound }
        // 别人的路线 → notFound，不是 forbidden（不泄露存在性）
        guard owners[id] == currentUserId else { throw AppError.notFound }
        // 已关闭再关 → 冲突
        guard statuses[id] == .active else {
            throw AppError.conflict(currentState: nil)
        }

        statuses[id] = .closed
        return route
    }

    // MARK: - 测试与 Preview

    public func seed(_ route: RouteSummary, ownerId: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        store[route.routeId] = route
        owners[route.routeId] = ownerId ?? currentUserId
        statuses[route.routeId] = .active
    }
}
