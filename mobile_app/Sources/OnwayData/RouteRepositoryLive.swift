// OnwayData —— 承运路线仓储的真接口实现
//
// 权威依据：`docs/api/BACKEND-SPEC.md`
//   · §7.4 `POST /routes` —— 发布承运路线
//   · §7.6 `GET /delivery-requests/{id}` —— 请求详情 + 匹配结果
//   · §10 接口清单明确写着：**不存在 `POST /match`**，匹配由服务端在创建请求后自动触发
//
// 基础设施（已存在，本文件不碰）：
// - `AuthenticatedHTTPClient`：自动带 Authorization，本文件不拼认证头
// - `HTTPErrorMapper`：2xx 之外自动抛 AppError，本文件不判断状态码
//
// ─────────────────────────────────────────────────────────────────
// 两处「卡面与权威文档冲突」的地方，都以文档为准
// ─────────────────────────────────────────────────────────────────
//
// ① 卡面说「`publishType=ROUTE` 与 `SERVICE_AREA` 二选一，两种都要能发」。
//    那是 `docs/backend/api-06-routes.md` 的内容 —— 而 §7.4 的 `POST /routes`
//    请求体**没有 `publishType` 字段**，它只有 ROUTE 一种形态
//    （`origin` / `destination` / `arrivalWindow`）。
//    本实现按 §7.4 发，不带 `publishType`。若后端确实要支持 SERVICE_AREA，
//    那需要先改 §7.4 —— 我不会对着两份互相矛盾的文档同时实现。
//
// ② `RouteDraft` 协议里**没有 `arrivalWindow`**，而 §7.4 它是必填
//    （`arrivalWindow.end` 必须 > `.start`）。见 `publishBody(from:)` 里的说明，
//    这是我在本卡内绕不过去的协议缺口，已写进汇报。
//
// ─────────────────────────────────────────────────────────────────
// matchCandidates 为什么是 GET 而不是 POST /match
// ─────────────────────────────────────────────────────────────────
// §10 的接口清单末尾写明「本清单之外的路径不存在……不存在 `POST /match`」。
// 匹配结果的唯一来源是 §7.6 的 `GET /delivery-requests/{id}`，
// 响应里的 `matchResult` 对象就是协议要的那四态。

import Foundation
import OnwayDomain

/// `RouteRepository` 的真接口实现。
public struct RouteRepositoryLive: RouteRepository, Sendable {

    private let client: AuthenticatedHTTPClient

    public init(client: AuthenticatedHTTPClient) {
        self.client = client
    }

    // MARK: - POST /routes

    public func publishRoute(_ draft: RouteDraft) async throws -> RouteSummary {
        let response: RouteResponseDTO = try await client.post(
            "routes",
            body: try Self.publishBody(from: draft),
            as: RouteResponseDTO.self
        )
        return try Self.summary(from: response)
    }

    /// 把 `RouteDraft` 翻成 §7.4 的请求体。
    ///
    /// `arrivalWindow` 直接取 `draft.arrivalWindow` —— 它已经是类型的一部分
    /// （Lead 2026-12-12 补进 `RouteDraft`）。
    ///
    /// 早先这里用 `departureTime + 1 小时` 兜底，理由是「不假装知道用户想几点到」。
    /// 但兜底出来的区间会**直接进数据库、再拿去跑匹配**：
    /// 用户看到的是「有人顺路」，实际是我们拿一个编的窗口算出来的。
    /// 所以协议补上字段后，兜底必须删掉，不是留着当 fallback。
    private static func publishBody(from draft: RouteDraft) throws -> RoutePublishBody {
        // §7.4：`start >= departureTime` 且 `end > start`。
        // `DateInterval` 只保证 `start <= end`，所以这两条本地先拦。
        // 服务端会再查一遍，但发一个明知非法的请求只会拿到 400，
        // 不如在这里给调用方一个明确的 `AppError.validation`。
        guard draft.isArrivalWindowValid else {
            throw AppError.validation([
                FieldError(field: "arrivalWindow", code: .invalidFormat)
            ])
        }

        return RoutePublishBody(
            origin: PlaceBody(point: draft.origin, label: nil),
            destination: PlaceBody(point: draft.destination, label: nil),
            departureTime: iso8601.string(from: draft.departureTime),
            arrivalWindow: RouteArrivalWindowBody(
                start: iso8601.string(from: draft.arrivalWindow.start),
                end: iso8601.string(from: draft.arrivalWindow.end)
            ),
            transportMode: draft.transportMode.rawValue,
            capacityLiters: draft.capacityLiters.value,
            // §7.4：`restrictions` 可选，默认 `[]`。原样透传，不替协议补默认值。
            restrictions: draft.restrictions
        )
    }

    // MARK: - 我的路线列表（后端未定稿，B 方案）

    /// 后端尚**没有**路线查询接口（`BACKEND-SPEC.md` 只有 `POST /routes` §7.4；
    /// `docs/backend/03-routes.md:127` 明说「没有 GET /routes/{id}；承运人首页的
    /// 路线是固定数据」）。因此这里**不发明** `GET /routes/mine` 之类的接口名——
    /// 那样接真接口时只会 404 或被后端改名，等于把问题往后推。
    ///
    /// 现抛 `dependencyUnavailable(retryable: false)` 明确「依赖未就绪」：
    /// 编译期协议已强制本方法存在（忘补就红），运行期明确报错走 UI 错误态，
    /// 绝不假装空数据。后端把路线查询接口定稿后，替换方法体为真 HTTP 即可，
    /// 协议与调用方都不动。
    public func fetchMyRoutes() async throws -> [RouteSummary] {
        throw AppError.dependencyUnavailable(retryable: false)
    }

    // MARK: - 匹配候选（GET /delivery-requests/{id}）

    public func matchCandidates(requestId: String) async throws -> MatchResult {
        let response: RequestDetailDTO = try await client.get(
            "delivery-requests/\(Self.escaped(requestId))",
            as: RequestDetailDTO.self
        )
        return try Self.matchResult(from: response.matchResult)
    }

    // MARK: - 辅助

    /// 路径段转义：订单/请求 ID 里若出现 `/`，未转义会拼成另一条路由。
    private static func escaped(_ segment: String) -> String {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        return segment.addingPercentEncoding(withAllowedCharacters: allowed) ?? segment
    }

    /// ISO 8601 输出。请求体里的时间一律 UTC（`Z` 结尾）。
    ///
    /// 用固定的 formatter 而不是每次 new：`ISO8601DateFormatter` 构造有成本，
    /// 而发布路线是用户主动操作、量级不高，可读性优先。
    private static let iso8601: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    /// ISO 8601 字符串 → `Date`。两种格式都试（有/无小数秒）。
    static func date(fromISO8601 raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }

        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: raw) { return date }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }
}

// MARK: - 请求体

private struct RoutePublishBody: Encodable {
    let origin: PlaceBody
    let destination: PlaceBody
    let departureTime: String
    let arrivalWindow: RouteArrivalWindowBody
    let transportMode: String
    let capacityLiters: Int
    let restrictions: [String]
}

/// 坐标 + 可选地名。§7.4 的 `origin` / `destination` 结构。
private struct PlaceBody: Encodable {
    let latitude: Double
    let longitude: Double
    let label: String?

    init(point: GeoPoint, label: String?) {
        self.latitude = point.latitude
        self.longitude = point.longitude
        self.label = label
    }
}

private struct RouteArrivalWindowBody: Encodable {
    let start: String
    let end: String
}

// MARK: - 响应
//
// decoder 的 key 策略是 `convertFromSnakeCase`，属性名写 camelCase。
// 日期先解成 String：decoder 没设 dateDecodingStrategy。

/// §7.4 的成功响应。
private struct RouteResponseDTO: Decodable {
    let routeId: String
    let origin: PlaceDTO
    let destination: PlaceDTO
    let departureTime: String
    let arrivalWindow: WindowDTO?
    let transportMode: String
    let capacityLiters: Int
    let restrictions: [String]?
}

private struct PlaceDTO: Decodable {
    let latitude: Double
    let longitude: Double
    let label: String?
}

private struct WindowDTO: Decodable {
    let start: String
    let end: String
}

/// §7.6 的响应。本层只用 `matchResult`；其余字段保留解码以便将来详情页取用。
private struct RequestDetailDTO: Decodable {
    let matchResult: MatchResultDTO?
}

/// §7.6 的 `matchResult` 对象。四态由 `type` 区分。
private struct MatchResultDTO: Decodable {
    let type: String
    /// `CANDIDATES` 时存在。
    let candidates: [CandidateDTO]?
    /// `ROUTE_SERVICE_FAILED` 时存在。
    let reason: String?
    let retryable: Bool?
}

private struct CandidateDTO: Decodable {
    let requestId: String
    let carrierId: String
    /// 总分，[0,1]。
    let score: Double
    let detour: DistanceDTO?
    /// 时间兼容度，[0,1]。§7.6 只给这一项分项。
    let timeWindowFit: Double?
}

private struct DistanceDTO: Decodable {
    let meters: Int
}

// MARK: - DTO → 领域模型

private extension RouteRepositoryLive {

    static func summary(from dto: RouteResponseDTO) throws -> RouteSummary {
        guard let origin = GeoPoint(latitude: dto.origin.latitude,
                                    longitude: dto.origin.longitude),
              let destination = GeoPoint(latitude: dto.destination.latitude,
                                         longitude: dto.destination.longitude) else {
            // 坐标越界 = 服务端给了不可能的经纬度，属于违约，不是可用的数据
            throw AppError.createdButUnreadable
        }
        guard let mode = TransportMode(rawValue: dto.transportMode) else {
            throw AppError.createdButUnreadable
        }
        guard let capacity = PositiveInt(dto.capacityLiters) else {
            throw AppError.createdButUnreadable
        }
        guard let departure = date(fromISO8601: dto.departureTime) else {
            throw AppError.createdButUnreadable
        }

        return RouteSummary(
            routeId: dto.routeId,
            origin: origin,
            destination: destination,
            departureTime: departure,
            transportMode: mode,
            capacityLiters: capacity
        )
    }

    /// `matchResult` 对象 → 协议的四态联合。
    ///
    /// **不得退化成数组**（协议与 MatchResult.swift 的铁律）。
    /// 未知 `type` 也不静默当成「无候选」—— `noEligibleCandidate` 是
    /// 正常业务结果，把契约违约说成「没人顺路」会让用户去放宽条件，
    /// 而真正的问题是我们读不懂响应。
    static func matchResult(from dto: MatchResultDTO?) throws -> MatchResult {
        guard let dto else { throw AppError.createdButUnreadable }

        switch dto.type.uppercased() {
        case "CANDIDATES":
            let candidates = (dto.candidates ?? []).compactMap(candidate(from:))
            // 有 `CANDIDATES` 却一条都构造不出来 = 响应形状不对，不是「无候选」
            guard !candidates.isEmpty else { throw AppError.createdButUnreadable }
            return .candidates(candidates)

        case "NO_ELIGIBLE_CANDIDATE":
            return .noEligibleCandidate

        case "ROUTE_SERVICE_FAILED":
            return .routeServiceFailed(failureReason(from: dto.reason))

        default:
            throw AppError.createdButUnreadable
        }
    }

    static func candidate(from dto: CandidateDTO) -> MatchCandidate? {
        guard let score = Score(dto.score) else { return nil }

        // `detour` 缺失时无法给出绕行距离（`Distance` 不接受 0 表示未知）。
        // 少一条候选比编一个 0 米绕行更诚实：0 米会被 UI 显示成「完全顺路」。
        guard let meters = dto.detour?.meters, let detour = Distance(meters: meters) else {
            return nil
        }

        // §7.6 只给 `score` 与 `timeWindowFit`，**没有**四项分项。
        // 协议要求 `MatchScoreBreakdown` 五项齐全，所以这里：
        //   · `timeCompatibility` 用真实的 `timeWindowFit`
        //   · `total` 用真实的 `score`
        //   · `routeSimilarity` / `capacityMatch` / `detourPenalty` 填 0
        //
        // ⚠️ TODO（等 docs/api/BACKEND-SPEC.md §7.6 补齐这三项）：
        //   **服务端未返回，恒为 0，等 §7.6 补齐。**
        //   这三项现在不是「分数很低」，而是「根本没有数据」。
        //   详情页分项展开会显示三个 0，用户分辨不出「没数据」与「真的是 0」。
        //   接手的人请先看 §7.6 是否已加 `matchScoreBreakdown`，
        //   加了就把下面三行换成真实字段，别去追查「为什么分数是 0」。
        let timeFit = dto.timeWindowFit.flatMap { Score($0) } ?? Score(0) ?? score
        // 「恒为 0」的那三个字段：服务端未返回（§7.6 只给 score + timeWindowFit）。
        // 这不是算出来 0 分，是没有数据 —— 见上方 TODO。
        let notProvided = Score(0) ?? score
        let breakdown = MatchScoreBreakdown(
            routeSimilarity: notProvided,   // 服务端未返回，恒为 0，等 §7.6 补齐
            capacityMatch: notProvided,     // 服务端未返回，恒为 0，等 §7.6 补齐
            timeCompatibility: timeFit,     // 真实值，来自 timeWindowFit
            detourPenalty: notProvided,     // 服务端未返回，恒为 0，等 §7.6 补齐
            total: score                    // 真实值，来自 score
        )

        return MatchCandidate(
            requestId: dto.requestId,
            carrierId: dto.carrierId,
            score: score,
            detour: detour,
            breakdown: breakdown
        )
    }

    static func failureReason(from raw: String?) -> FailureReason {
        switch raw?.uppercased() {
        case "TIMEOUT":             return .timeout
        case "MALFORMED_RESPONSE":  return .malformedResponse
        case "NETWORK":             return .network
        // 未知原因落到可重试的「服务不可用」：
        // 往「可重试」偏是安全方向 —— 用户点一次重试，最多再失败一次；
        // 往「不可重试」偏会让一次瞬时故障变成「无解」。
        default:                    return .providerUnavailable
        }
    }
}
