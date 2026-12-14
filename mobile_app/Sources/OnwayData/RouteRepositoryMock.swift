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

        // DEBUG 种子按 requestId 分派（T430）：SEED-1 无候选、SEED-2 三候选降序、SEED-3 路线失败可重试。
        // 未知 id 仍返回 routeServiceFailed —— 「没算」不能谎称「算过无匹配」。
        switch requestId {
        case "REQ-SEED-1": return .noEligibleCandidate
        case "REQ-SEED-2": return .candidates(Self.seededCandidates(requestId: requestId))
        case "REQ-SEED-3": return .routeServiceFailed(.providerUnavailable)
        default:           return .routeServiceFailed(.providerUnavailable)
        }
    }

    /// 三候选（96/88/74 降序，含姓名/车型/车牌/报价/ETA 四项展示字段）。
    private static func seedScore(_ value: Double) -> Score {
        let clamped = min(max(value.isFinite ? value : 0.5, 0.0), 1.0)
        guard let score = Score(clamped) else { fatalError("seed score out of range") }
        return score
    }

    private static var seedDistance: Distance {
        guard let distance = Distance(meters: 800) else { fatalError("seed detour out of range") }
        return distance
    }

    private static var seedPenalty: Score {
        guard let penalty = Score(0.05) else { fatalError("seed penalty out of range") }
        return penalty
    }

    static func seededCandidates(requestId: String) -> [MatchCandidate] {
        func c(_ carrier: String, _ percent: Int, _ score: Double, _ name: String,
               _ vehicle: String, _ plate: String, _ eta: Int, _ priceCents: Int) -> MatchCandidate {
            MatchCandidate(
                requestId: requestId, carrierId: carrier,
                score: seedScore(score), detour: seedDistance,
                breakdown: MatchScoreBreakdown(
                    routeSimilarity: seedScore(score),
                    capacityMatch: seedScore(score),
                    timeCompatibility: seedScore(score),
                    detourPenalty: seedPenalty, total: seedScore(score)),
                displayName: name, vehicleModel: vehicle, plateNumber: plate,
                matchPercent: percent, price: Money(cents: priceCents), etaMinutes: eta)
        }
        return [
            c("U-carrier-96", 96, 0.96, "Aina Rahman", "Cold Van 4.2m", "WQK 8184", 18, 18900),
            c("U-carrier-88", 88, 0.88, "Daniel Tan", "Van 2.8t", "BMA 2210", 26, 17500),
            c("U-carrier-74", 74, 0.74, "Priya Nair", "Pickup 1t", "VKY 9042", 35, 15900),
        ]
    }

    /// DEBUG 种子：两条我的路线（在架）。
    ///
    /// `now` 默认取运行时刻（产品行为不变，app 里两条路线是「1 小时后 / 明天」出发）。
    /// 快照测试传固定值：样例时间随运行时刻走会让基线每天漂移（T514 实测：
    /// 基线录于 12-14，12-15 零点后日期行变了就红）。
    public static func seeded(currentUserId: String = "U-a1b2c3d4", now: Date = Date()) -> RouteRepositoryMock {
        func pt(_ lat: Double, _ lon: Double) -> GeoPoint {
            guard let point = GeoPoint(latitude: lat, longitude: lon) else {
                // 种子坐标皆为合法吉隆坡范围，走到这里说明常量写错，必须暴露而非静默造假点。
                fatalError("seed route coordinate out of range")
            }
            return point
        }
        let cap: (Int) -> PositiveInt = { value in
            guard let positive = PositiveInt(value) else { fatalError("seed capacity must be positive") }
            return positive
        }
        return RouteRepositoryMock(routes: [
            RouteSummary(routeId: "R-SEED-1", origin: pt(3.1390, 101.6869), destination: pt(3.0820, 101.6180),
                         departureTime: now.addingTimeInterval(3600), transportMode: .van, capacityLiters: cap(1200)),
            RouteSummary(routeId: "R-SEED-2", origin: pt(3.0820, 101.6180), destination: pt(5.4141, 100.3293),
                         departureTime: now.addingTimeInterval(86400), transportMode: .car, capacityLiters: cap(450)),
        ], currentUserId: currentUserId)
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
