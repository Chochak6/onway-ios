// OnwayData —— 统一的 HTTP 客户端
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么单独抽一个，而不是每个 Live 仓储各写一份 URLSession 调用
// ═══════════════════════════════════════════════════════════════════════════
//
//   1. **认证头只能有一处拼**。各写各的，迟早有一个仓储忘了带 Authorization，
//      表现为「只有订单列表 401，用户以为登录失效」。这种 bug 很难查。
//   2. **错误映射只能有一处**。`HTTPErrorMapper` 已经存在（M-12 §6.1），
//      每个仓储各调一次也没问题，但「什么算成功」这种判断必须统一 ——
//      2xx 之外全抛，不能有的看 200、有的看 2xx。
//   3. **超时与重试策略必须一致**。让每个仓储自己决定超时，就会出现
//      「登录 30 秒超时，下单 60 秒超时」这种没人能解释的差异。
//
// 这个客户端**不认识任何业务类型** —— 它只处理「Data 进、Data 出」。
// 业务字段的编解码在各自的 Live 仓储里。

import Foundation
import OnwayDomain

/// 后端 HTTP 客户端。所有 `*RepositoryLive` 共用它。
public struct HTTPClient: Sendable {

    private let baseURL: URL
    private let session: URLSession
    private let timeoutSeconds: TimeInterval
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    /// - Parameters:
    ///   - baseURL: 后端根地址，不带结尾斜杠。
    ///   - session: 注入点。生产用 `.shared`；测试注入带 `URLProtocol` 的配置，
    ///     这样测试不依赖外网。
    ///   - timeoutSeconds: 单请求超时。弱网下无限等 = 用户看着转圈不知道发生了什么。
    public init(
        baseURL: URL,
        session: URLSession = .shared,
        timeoutSeconds: TimeInterval = 30
    ) {
        self.baseURL = baseURL
        self.session = session
        self.timeoutSeconds = timeoutSeconds
        // ⚠️ **不要**加 `.convertFromSnakeCase` / `.convertToSnakeCase`。
        //
        // `docs/api/BACKEND-SPEC.md` §5.1 明确：JSON 层用 camelCase
        // （`orderId` / `carrierId` / `hasCandidates`），数据库列才用 snake_case，
        // 映射在服务端 DTO 层完成。原文：「**不要**用全局 SNAKE_CASE 命名策略，
        // 避免同一字段两种写法导致契约漂移」。
        //
        // 这条不是风格偏好，是会直接坏事的：编码策略设成 `.convertToSnakeCase`
        // 之后，Swift 的 `parcelName` 会被发成 `"parcel_name"`，而服务端等的是
        // `"parcelName"` —— **所有带 body 的写请求全部 400**，且报错指向字段缺失，
        // 很难看出根因在编解码策略上。
        //
        // 这个问题由 T201 的 Junior 4 实测发现（他复刻本文件配置跑了一遍
        // 才看到实际输出）。解码方向同理，不做转换。
        // 服务端给的是 ISO 8601 带时区偏移的字符串（`2026-12-12T10:30:00+08:00`），
        // 不是数字时间戳。JSONDecoder 默认是 `.deferredToDate`，那期待的是
        // Double 秒数 —— 不设这一行，任何解成 `Date` 的字段都会解码失败。
        //
        // 这个坑由 T198 的 Senior 2 报出来：他在自己的仓储里绕开了
        // （当 String 取回来手动解析），但每个 Live 仓储各绕一次是债。
        self.decoder.dateDecodingStrategy = .custom { decoder in
            // `.iso8601` 不接受小数秒（`...:00.123+08:00`），而不少后端会带。
            // 两种都收：先试带毫秒的，再退到标准 ISO8601。
            let raw = try decoder.singleValueContainer().decode(String.self)
            if let withFraction = Self.fractionalFormatter.date(from: raw) {
                return withFraction
            }
            if let plain = Self.isoFormatter.date(from: raw) {
                return plain
            }
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "Not a valid ISO 8601 date: \(raw)"
                )
            )
        }
        // 编码策略同样保持默认（原生 camelCase）—— 理由见上面那段注释。
    }

    // MARK: - 公有方法

    /// GET。`query` 为 nil 时不带查询串。
    public func get<Response: Decodable>(
        _ path: String,
        query: [String: String]? = nil,
        token: String?,
        as type: Response.Type = Response.self
    ) async throws -> Response {
        var components = URLComponents(
            url: baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )
        if let query, !query.isEmpty {
            components?.queryItems = query
                .sorted { $0.key < $1.key }
                .map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components?.url else { throw AppError.unexpected }
        return try await send(url: url, method: "GET", body: nil, token: token)
    }

    /// POST。`body` 为 nil 时不带请求体（用于 `/cancel` 这类无入参动作）。
    public func post<Body: Encodable, Response: Decodable>(
        _ path: String,
        body: Body?,
        token: String?,
        idempotencyKey: String? = nil,
        as type: Response.Type = Response.self
    ) async throws -> Response {
        let url = baseURL.appendingPathComponent(path)
        let data = try body.map { try encoder.encode($0) }
        return try await send(
            url: url, method: "POST", body: data,
            token: token, idempotencyKey: idempotencyKey
        )
    }

    /// PATCH。语义同 POST。
    public func patch<Body: Encodable, Response: Decodable>(
        _ path: String,
        body: Body,
        token: String?,
        as type: Response.Type = Response.self
    ) async throws -> Response {
        let url = baseURL.appendingPathComponent(path)
        let data = try encoder.encode(body)
        return try await send(url: url, method: "PATCH", body: data, token: token)
    }

    /// 无响应体的 POST（返回 204 的接口用）。
    public func postNoContent<Body: Encodable>(
        _ path: String,
        body: Body?,
        token: String?
    ) async throws {
        let url = baseURL.appendingPathComponent(path)
        let data = try body.map { try encoder.encode($0) }
        _ = try await sendRaw(url: url, method: "POST", body: data, token: token)
    }

    // MARK: - 私有

    /// 带小数秒的 ISO 8601。
    private static let fractionalFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// 标准 ISO 8601（不带小数秒）。
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// 从错误响应体里取 `fieldErrors`。取不到就返回空数组（不抛）。
    ///
    /// 这里**不校验整个错误体的形状** —— mapper 只关心状态码与字段错误。
    /// 校验形状是 M-12 §6.4 的事，且畸形体已经被 mapper 按 500 兜住。
    private static func parseFieldErrors(from data: Data) -> [FieldError] {
        struct Envelope: Decodable {
            struct Item: Decodable {
                let field: String
                /// 稳定错误码，如 `INVALID_FORMAT`。服务端**必须**返回它 ——
                /// 只给 `message` 原始文案的话，客户端没法本地化，
                /// 也没法在两种语言下复用同一套校验逻辑。
                let code: String?
            }
            let fieldErrors: [Item]?
        }
        let decoder = JSONDecoder()
        // 同 init 里的理由：JSON 层是 camelCase，不做命名转换。
        guard let envelope = try? decoder.decode(Envelope.self, from: data) else {
            return []
        }
        return (envelope.fieldErrors ?? []).compactMap { item in
            // 认不出的 code 直接跳过：塞一个瞎猜的 code 会造成
            // 「必填」变「格式错」这类误导，比不显示更糟。
            guard let code = item.code.flatMap(Self.fieldCode(from:)) else { return nil }
            return FieldError(field: item.field, code: code)
        }
    }

    /// 服务端的错误码 → 客户端的本地化枚举。
    ///
    /// 两边的取值**必须一一对应**，由 `docs/backend/api-12-errors.md` 约定。
    /// 服务端加新码时这里也要加，否则那条错误会被静默丢掉。
    private static func fieldCode(from raw: String) -> FieldErrorCode? {
        switch raw.uppercased() {
        case "REQUIRED":           return .required
        case "INVALID_FORMAT":     return .invalidFormat
        case "TOO_SHORT":          return .tooShort
        case "TOO_LONG":           return .tooLong
        case "TOO_LONG_BYTES":     return .tooLongBytes
        case "MISMATCH":           return .mismatch
        case "ALREADY_REGISTERED": return .alreadyRegistered
        default:                   return nil
        }
    }

    private func send<Response: Decodable>(
        url: URL,
        method: String,
        body: Data?,
        token: String?,
        idempotencyKey: String? = nil
    ) async throws -> Response {
        let data = try await sendRaw(
            url: url, method: method, body: body,
            token: token, idempotencyKey: idempotencyKey
        )
        guard let decoded = try? decoder.decode(Response.self, from: data) else {
            // 2xx 但解不开 = 服务端违约。**不能抛 unexpected** ——
            // 那个语义是「操作没成功」，但 2xx 说明服务端认为成功了。
            // 上层会据此走「已创建但读不回」的分支，而不是骗用户重试。
            throw AppError.createdButUnreadable
        }
        return decoded
    }

    private func sendRaw(
        url: URL,
        method: String,
        body: Data?,
        token: String?,
        idempotencyKey: String? = nil
    ) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let idempotencyKey {
            request.setValue(idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
        }
        request.httpBody = body

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            // 网络层失败（断网、超时、DNS）。**不是服务端错误**，
            // 所以映射成可重试的依赖不可用，而不是 500。
            throw AppError.dependencyUnavailable(retryable: true)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AppError.dependencyUnavailable(retryable: true)
        }

        // 2xx 之外一律抛，由 HTTPErrorMapper 按 M-12 §6.1 的结构解析。
        guard (200..<300).contains(http.statusCode) else {
            // M-12 §6.1：错误体里的 `fieldErrors` 要交给 mapper，
            // 否则 400 会退化成「什么都没说」的通用错误。
            let fields = Self.parseFieldErrors(from: data)
            throw HTTPErrorMapper.map(statusCode: http.statusCode, fieldErrors: fields)
        }
        return data
    }
}

// MARK: - 认证 token 的取用
//
// 仓储不该自己管 token —— 那是 `AuthTokenStore` 的事。
// 这里只提供一个小包装：从 tokenStore 读当前 token 传给 HTTPClient。

/// 带认证的客户端包装。每次请求前从 `AuthTokenStore` 取最新 token。
public struct AuthenticatedHTTPClient: Sendable {

    private let client: HTTPClient
    private let tokenStore: any AuthTokenStore

    public init(client: HTTPClient, tokenStore: any AuthTokenStore) {
        self.client = client
        self.tokenStore = tokenStore
    }

    public func get<Response: Decodable>(
        _ path: String,
        query: [String: String]? = nil,
        as type: Response.Type = Response.self
    ) async throws -> Response {
        let token = try? tokenStore.read()
        return try await client.get(path, query: query, token: token, as: type)
    }

    public func post<Body: Encodable, Response: Decodable>(
        _ path: String,
        body: Body?,
        idempotencyKey: String? = nil,
        as type: Response.Type = Response.self
    ) async throws -> Response {
        let token = try? tokenStore.read()
        return try await client.post(
            path, body: body, token: token,
            idempotencyKey: idempotencyKey, as: type
        )
    }

    public func patch<Body: Encodable, Response: Decodable>(
        _ path: String,
        body: Body,
        as type: Response.Type = Response.self
    ) async throws -> Response {
        let token = try? tokenStore.read()
        return try await client.patch(path, body: body, token: token, as: type)
    }
}
