// OnwayData —— 订单仓储的真接口实现
//
// 规格来源（唯一依据）：
// - docs/backend/api-11-orders.md（GET /orders/mine、GET /orders/{id}、状态机）
// - Sources/OnwayDomain/Repositories.swift 的 `OrderRepository` 协议（字段以它为准）
//
// 基础设施（已存在，本文件不碰）：
// - `AuthenticatedHTTPClient`：每次请求前从 tokenStore 取 token 塞进 Authorization。
//   所以本文件**从不自己拼认证头** —— 各仓储各拼一份，迟早有一个忘了带。
// - `HTTPErrorMapper`：2xx 之外已自动抛 AppError。所以本文件
//   **不判断任何 HTTP 状态码**（域内唯一的 409/404 语义由 mapper 映射）。
//
// ─────────────────────────────────────────────────────────────────
// 金额为什么不用 Double（这是本文件最容易写错的一处）
// ─────────────────────────────────────────────────────────────────
// 后端把金额给成字符串 `"194.90"`（api-11 §列表项字段：String(Decimal)）。
// 如果中间转 `Double` 再乘 100，`"194.90"` 会得到 `19489.999999999996`，
// 取整成 `19489` 分 —— 每单少 1 分，对账时才会发现，且用户看到的是
// 「RM 194.89」而他自己付了 194.90。
//
// 所以解析全程走**字符串**：按小数点切成整数段与小数段，拼成整数分。
// 没有任何浮点参与，也就没有精度损失。
//
// ─────────────────────────────────────────────────────────────────
// 越权为什么是 404 而不是 403
// ─────────────────────────────────────────────────────────────────
// api-11 §权限：「别人查 → 404 NOT_FOUND，不是 403」。
// 403 等于告诉调用方「这个订单存在，只是你没权限」，那就是一个订单枚举接口。
// 这一条由服务端负责，客户端**不做任何转换** —— 把 404 改成 403 或反过来，
// 都是在客户端重新引入这个信息泄露。

import Foundation
import OnwayDomain

/// `OrderRepository` 的真接口实现。
///
/// 无状态（`Sendable`）：只持有一个 `AuthenticatedHTTPClient`，
/// 所有可变数据都在服务端。这一点与 Mock 不同（Mock 有内存 store），
/// 也正是「Mock → Live 可切换」成立的前提 —— 页面看不到这个差别。
public struct OrderRepositoryLive: OrderRepository, Sendable {

    private let client: AuthenticatedHTTPClient

    public init(client: AuthenticatedHTTPClient) {
        self.client = client
    }

    // MARK: - GET /orders/mine

    public func fetchOrders(_ query: OrderQuery) async throws -> Page<OrderSummary> {
        let response: OrdersPageDTO = try await client.get(
            "orders/mine",
            query: Self.queryParameters(for: query),
            as: OrdersPageDTO.self
        )

        let items = try response.items.map { try Self.summary(from: $0) }
        // `Page` 的 `page` 回填**请求里的页码**：这个响应体是游标分页
        // （`nextCursor` + `hasMore`），没有页码也没有总数（api-11 §分页）。
        // 回填请求值是这个形状下唯一诚实的做法。
        return Page(items: items, page: query.page, total: nil)
    }

    /// 把 `OrderQuery` 翻成 api-11 §查询参数。
    ///
    /// ⚠️ 这里有一处**协议与后端规格的真实分歧**，写在这里防止下一个人以为是笔误：
    ///
    ///   · 协议 `OrderQuery` 是**页码分页**（`page` / `pageSize`）
    ///   · 后端 `GET /orders/mine` 是**游标分页**（`limit` / `cursor`）
    ///
    /// 两者不能互相推导（页码 → 游标需要服务端状态）。本实现的处理：
    ///   · `pageSize` → `limit`（语义等价，都是「一页要几条」）
    ///   · 不传 `cursor`：协议里没有这个入参，所以每次都请求**第一页**
    ///
    /// 后果：`page > 1` 时拿到的仍是第一页数据。这不是可以悄悄忽略的小问题 ——
    /// 已上报给 Lead，需要「协议加 cursor」或「后端支持页码」其中之一才能真翻页。
    private static func queryParameters(for query: OrderQuery) -> [String: String] {
        var params: [String: String] = [
            // api-11 §查询参数要求 `relationship` 必填。
            // 协议的 `.all`（双方都是我的）在后端枚举里**不存在** ——
            // 只能原样传 `all` 让服务端决定（要么支持，要么按 400 拒），
            // 在客户端私自拆成两次请求会改变分页语义。
            "relationship": query.relationship.rawValue,

            // `group` 在后端是大写枚举（PENDING / ACTIVE / COMPLETED），
            // 协议的 rawValue 是小写，所以必须 uppercase 后传。
            // 不 upper 的话服务端会按「未知枚举值」拒掉，而不是尽量理解。
            "group": query.group.rawValue.uppercased(),

            "limit": String(query.pageSize.value),
        ]

        // `limit` 上限 50（api-11 §分页：「最大 50，不是 100」）。
        // 夹到 50 而不是让服务端报 400：超限是调用方算错了页大小，
        // 用户不该因此看不到列表。夹取在客户端做一次，服务端仍会校验。
        if let size = Int(params["limit"] ?? ""), size > Self.maxLimit {
            params["limit"] = String(Self.maxLimit)
        }
        return params
    }

    /// api-11 §分页：`limit` 最大 50。
    private static let maxLimit = 50

    // MARK: - GET /orders/{id}

    public func fetchOrderDetail(id: String) async throws -> OrderSummary {
        // 路径参数必须转义：订单号里若出现 `/` 或空格，未转义会拼成另一条路由。
        let detail: OrderDetailDTO = try await client.get(
            "orders/\(Self.escaped(id))",
            as: OrderDetailDTO.self
        )
        return try Self.summary(from: detail)
    }

    // MARK: - POST /orders/{id}/cancel

    public func cancelOrder(id: String, reason: String?) async throws -> OrderSummary {
        // 无入参动作：reason 为 nil 时不带请求体。
        //
        // 为什么 reason 用 `CancelBody?` 而不是直接拼字典：`HTTPClient.post`
        // 要求 `Body: Encodable`，传 `nil` 走的是「不带请求体」那条分支。
        // 传一个 `["reason": ""]` 会让服务端收到一个空字符串理由，
        // 与「用户没填理由」是两件事。
        let body: CancelBody? = reason.map { CancelBody(reason: $0) }

        // api-11 没有给出本接口的响应体形状，只给了状态机（§状态机）。
        // 这里按**详情接口的字段形状**解析 —— 两者是同一个实体，
        // api-11 §一个必须先说清的路径问题也说明它们指向同一个 handler。
        // 若服务端返回的是精简形状，解码会抛错而不是静默给出半截数据，
        // 那种失败是可发现的，比兜底成空对象好。
        let updated: OrderDetailDTO = try await client.post(
            "orders/\(Self.escaped(id))/cancel",
            body: body,
            as: OrderDetailDTO.self
        )
        return try Self.summary(from: updated)
    }

    // MARK: - PATCH /orders/{id}/status

    public func updateStatus(
        id: String,
        to: OrderStatus,
        remark: String?
    ) async throws -> StatusUpdateResult {
        // ── 本地预检（协议明确要求，顺序不能反）──────────────────────────
        //
        // 先查本地状态机再发请求，而不是「发了再说」：
        //   · 明显非法的按钮点击（例如 PICKED_UP → CANCELLED）不该产生一次网络往返
        //   · 服务端仍会再查一次（api-11 §状态机：「后端必须校验」），
        //     客户端这次预检不是替代它，是提前拦住不该发出的请求
        //
        // 预检需要「当前状态」，而本方法的入参里没有它。
        // 所以先取一次详情 —— 这不是多余请求：状态可能已被另一端改过，
        // 用本地缓存的旧状态做预检会把一个合法流转误判成非法（或反过来）。
        let current = try await fetchOrderDetail(id: id)

        // `OrderStateMachine.validate` 抛 `TransitionError`（同状态 / 终态 / 非法）。
        // 这里把它翻译成 `AppError.conflict(currentState:)`：
        // 与服务端 409 的语义保持一致，UI 侧只需要处理一种错误，
        // 不必再区分「本地拦的」还是「服务端拒的」—— 两者的后续动作都是刷新。
        do {
            try OrderStateMachine.validate(from: current.status, to: to)
        } catch {
            throw AppError.conflict(currentState: current.status)
        }

        let updated: OrderDetailDTO = try await client.patch(
            "orders/\(Self.escaped(id))/status",
            body: StatusBody(status: to.rawValue, remark: remark),
            as: OrderDetailDTO.self
        )

        let summary = try Self.summary(from: updated)

        // `historyEvent` 取响应 `history` 的**最后一条**：api-11 §history
        // 约定按 `at` 正序（早的在前），所以刚追加的那条在末尾。
        // 取不到就退回用「本次流转」自己构造一条 —— 详情响应可能被裁剪过字段，
        // 缺一条历史不该让整次状态更新失败（订单状态已经变了，那是事实）。
        let event = Self.lastHistoryEvent(from: updated)
            ?? StatusHistoryEvent(
                orderId: summary.orderId,
                fromStatus: current.status,
                toStatus: summary.status,
                // actorId 在 api-11 里没有回传（只有 `actorName`，是展示名）。
                // 用空串而不是编一个 ID：编一个会让「谁改的」在审计里指向错误的人。
                actorId: "",
                at: Self.date(fromISO8601: updated.updatedAt) ?? Date(),
                note: remark
            )

        return StatusUpdateResult(order: summary, historyEvent: event)
    }

    // MARK: - 路径与查询串

    /// 路径段转义。
    ///
    /// `addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)` 不会转义
    /// `/`，而订单号里出现 `/` 会把一条路径拆成两段。所以显式再挡一次。
    private static func escaped(_ segment: String) -> String {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        return segment.addingPercentEncoding(withAllowedCharacters: allowed) ?? segment
    }
}

// MARK: - DTO
//
// `HTTPClient` 的 decoder 已设 `convertFromSnakeCase`，所以这里的属性名
// 直接写 camelCase，不要写 `order_id` 这种下划线形式（会解不出来）。
//
// 日期一律先解成 `String`：`HTTPClient` **没有**设置 `dateDecodingStrategy`
// （它只有 key 策略），默认的 `.deferredToDate` 只认时间戳数字，
// 而 api-11 给的是 ISO 8601 字符串。所以解码后再手工解析。

/// `GET /orders/mine` 的响应体。
private struct OrdersPageDTO: Decodable {
    let items: [OrderListItemDTO]
    /// 下一页游标。`nil` 表示没有更多。
    let nextCursor: String?
    let hasMore: Bool
}

/// 列表项（api-11 §列表项字段）。
///
/// ⚠️ 生成 `Decodable` 不够用，所以手写 `init(from:)` —— 见文件末尾
/// `RequiredOrderFields` 那段说明：`carrierId` 必须区分「字段缺失」与「显式 null」。
private struct OrderListItemDTO: Decodable {
    let orderId: String
    let cargoModelName: String
    let serviceType: String
    let status: String
    let statusText: String?
    let dropoffAreaName: String
    /// String(Decimal)，如 `"194.90"`。
    let totalAmount: String
    let createdAt: String
    let deliveredAt: String?
    let counterpartyName: String
    let counterpartyPhone: String?

    // ── 协议 `OrderSummary` 要、api-11 曾漏写的四个字段（Lead 2026-12-12 裁决：后端必须返回）
    /// `nil` = 后端没返回这个字段 → 视为契约违约，抛错。
    let requestId: String?
    let senderId: String?
    /// 双层可选：外层 `nil` = 字段缺失（违约）；`.some(nil)` = 显式 `null`（PENDING 尚无承运方，合法）。
    let carrierId: String??
    let hasCandidates: Bool?

    private enum CodingKeys: String, CodingKey {
        case orderId, cargoModelName, serviceType, status, statusText
        case dropoffAreaName, totalAmount, createdAt, deliveredAt
        case counterpartyName, counterpartyPhone
        case requestId, senderId, carrierId, hasCandidates
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        orderId = try c.decode(String.self, forKey: .orderId)
        cargoModelName = try c.decode(String.self, forKey: .cargoModelName)
        serviceType = try c.decode(String.self, forKey: .serviceType)
        status = try c.decode(String.self, forKey: .status)
        statusText = try c.decodeIfPresent(String.self, forKey: .statusText)
        dropoffAreaName = try c.decode(String.self, forKey: .dropoffAreaName)
        totalAmount = try c.decode(String.self, forKey: .totalAmount)
        createdAt = try c.decode(String.self, forKey: .createdAt)
        deliveredAt = try c.decodeIfPresent(String.self, forKey: .deliveredAt)
        counterpartyName = try c.decode(String.self, forKey: .counterpartyName)
        counterpartyPhone = try c.decodeIfPresent(String.self, forKey: .counterpartyPhone)

        requestId = try c.decodeIfPresent(String.self, forKey: .requestId)
        senderId = try c.decodeIfPresent(String.self, forKey: .senderId)
        // `decodeIfPresent` 把「字段缺失」和「显式 null」都返回 nil，区分不了。
        // 所以先用 `contains` 判字段在不在：
        //   不在  → 外层 nil（契约违约）
        //   在且 null → .some(nil)（PENDING 尚无承运方，合法）
        //   在有值 → .some(.some(id))
        if c.contains(.carrierId) {
            carrierId = .some(try c.decodeIfPresent(String.self, forKey: .carrierId))
        } else {
            carrierId = nil
        }
        hasCandidates = try c.decodeIfPresent(Bool.self, forKey: .hasCandidates)
    }
}

/// 详情（api-11 §详情字段）。`history` 可能缺席。
private struct OrderDetailDTO: Decodable {
    let orderId: String
    let status: String
    let statusText: String?
    let serviceType: String
    let cargoModelName: String
    let totalAmount: String

    let pickupAddressLine: String?
    let dropoffAddressLine: String?

    let counterpartyName: String?
    let counterpartyPhone: String?

    let createdAt: String
    let updatedAt: String?
    let deliveredAt: String?

    let history: [HistoryItemDTO]?

    // ── 与列表项同一组必填字段（Lead 2026-12-12 裁决：后端必须返回）
    let requestId: String?
    let senderId: String?
    let carrierId: String??
    let hasCandidates: Bool?

    private enum CodingKeys: String, CodingKey {
        case orderId, status, statusText, serviceType, cargoModelName, totalAmount
        case pickupAddressLine, dropoffAddressLine
        case counterpartyName, counterpartyPhone
        case createdAt, updatedAt, deliveredAt, history
        case requestId, senderId, carrierId, hasCandidates
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        orderId = try c.decode(String.self, forKey: .orderId)
        status = try c.decode(String.self, forKey: .status)
        statusText = try c.decodeIfPresent(String.self, forKey: .statusText)
        serviceType = try c.decode(String.self, forKey: .serviceType)
        cargoModelName = try c.decode(String.self, forKey: .cargoModelName)
        totalAmount = try c.decode(String.self, forKey: .totalAmount)
        pickupAddressLine = try c.decodeIfPresent(String.self, forKey: .pickupAddressLine)
        dropoffAddressLine = try c.decodeIfPresent(String.self, forKey: .dropoffAddressLine)
        counterpartyName = try c.decodeIfPresent(String.self, forKey: .counterpartyName)
        counterpartyPhone = try c.decodeIfPresent(String.self, forKey: .counterpartyPhone)
        createdAt = try c.decode(String.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        deliveredAt = try c.decodeIfPresent(String.self, forKey: .deliveredAt)
        history = try c.decodeIfPresent([HistoryItemDTO].self, forKey: .history)

        requestId = try c.decodeIfPresent(String.self, forKey: .requestId)
        senderId = try c.decodeIfPresent(String.self, forKey: .senderId)
        if c.contains(.carrierId) {
            carrierId = .some(try c.decodeIfPresent(String.self, forKey: .carrierId))
        } else {
            carrierId = nil
        }
        hasCandidates = try c.decodeIfPresent(Bool.self, forKey: .hasCandidates)
    }
}

private struct HistoryItemDTO: Decodable {
    let fromStatus: String
    let toStatus: String
    let at: String
    let actorName: String?
    let note: String?
}

/// `POST /orders/{id}/cancel` 的请求体。
private struct CancelBody: Encodable {
    let reason: String
}

/// `PATCH /orders/{id}/status` 的请求体。
private struct StatusBody: Encodable {
    let status: String
    let remark: String?
}

// MARK: - DTO → 领域模型

private extension OrderRepositoryLive {

    /// 列表项 → `OrderSummary`。
    static func summary(from dto: OrderListItemDTO) throws -> OrderSummary {
        let required = try RequiredOrderFields(
            requestId: dto.requestId,
            senderId: dto.senderId,
            carrierId: dto.carrierId,
            hasCandidates: dto.hasCandidates,
            orderId: dto.orderId
        )

        return OrderSummary(
            orderId: dto.orderId,
            requestId: required.requestId,
            status: try status(from: dto.status),
            hasCandidates: required.hasCandidates,
            carrierId: required.carrierId,
            senderId: required.senderId,
            createdAt: date(fromISO8601: dto.createdAt) ?? Date(),
            suggestedPrice: money(fromAmountString: dto.totalAmount)
        )
    }

    /// 详情 → `OrderSummary`。
    static func summary(from dto: OrderDetailDTO) throws -> OrderSummary {
        let required = try RequiredOrderFields(
            requestId: dto.requestId,
            senderId: dto.senderId,
            carrierId: dto.carrierId,
            hasCandidates: dto.hasCandidates,
            orderId: dto.orderId
        )

        return OrderSummary(
            orderId: dto.orderId,
            requestId: required.requestId,
            status: try status(from: dto.status),
            hasCandidates: required.hasCandidates,
            carrierId: required.carrierId,
            senderId: required.senderId,
            createdAt: date(fromISO8601: dto.createdAt) ?? Date(),
            suggestedPrice: money(fromAmountString: dto.totalAmount)
        )
    }

    /// 协议 `OrderSummary` 要、而 api-11 曾漏写的那四个字段的**存在性校验**。
    ///
    /// ─────────────────────────────────────────────────────────────────
    /// 为什么缺失要抛错，而不是给一个"合理的默认值"
    /// ─────────────────────────────────────────────────────────────────
    /// 首版实现做过兜底（`requestId = orderId`、`senderId = ""`、`hasCandidates = false`），
    /// 被 Lead 驳回，理由是对的：
    ///
    ///   `senderId` 填空串后，任何「这单是不是我的」判断**永远为假**。
    ///   用户的表现是「我点不进自己的订单」—— 而那看起来像权限 bug，
    ///   实际上是后端少返回了一个字段。这条链在联调期最难查：
    ///   客户端一切正常、服务端日志一切正常，只是有个字段没人读。
    ///
    /// 所以改成：**字段缺失 → 抛 `.createdButUnreadable`**。
    /// 语义上「服务端 2xx 但响应体不合约」正是这个 case 的本意，
    /// 而且它不可重试 —— 重发只会拿到同样的残缺响应。
    ///
    /// `carrierId` 特殊：PENDING 订单还没有承运方，服务端返回 `null` 是**合法**的。
    /// 只有「字段根本不在 JSON 里」才算违约。这个区分在 DTO 的自定义解码里做
    /// （`String??` 的外层表示「字段存在与否」）。
    struct RequiredOrderFields {
        let requestId: String
        let senderId: String
        let carrierId: String?
        let hasCandidates: Bool

        init(
            requestId: String?,
            senderId: String?,
            carrierId: String??,
            hasCandidates: Bool?,
            orderId: String
        ) throws {
            // requestId 缺失/空串都算违约：它不是可选字段，空串也没有意义
            guard let requestId, !requestId.isEmpty,
                  // senderId 同样：空串会让权限判断恒为假，比缺失更隐蔽
                  let senderId, !senderId.isEmpty,
                  // 外层 nil = 字段缺失；.some(nil) = 显式 null（合法，见上）
                  let carrierId,
                  let hasCandidates else {
                throw AppError.createdButUnreadable
            }

            self.requestId = requestId
            self.senderId = senderId
            // 外层已确认存在，这里取内层：null → nil，有值 → 值
            self.carrierId = carrierId
            self.hasCandidates = hasCandidates
        }
    }

    /// 状态字符串 → `OrderStatus`。
    ///
    /// 未知状态**抛错而不是落回默认值**：`APPROVED` 这类服务端新加的状态
    /// 如果被当成 `pending`，订单会显示在错误的段里，而用户与开发者都不知道。
    /// 抛错至少能让问题在第一次请求时就暴露。
    static func status(from raw: String) throws -> OrderStatus {
        guard let status = OrderStatus(rawValue: raw.uppercased()) else {
            throw AppError.unexpected
        }
        return status
    }

    /// 金额字符串 → `Money`（整数分）。**全程字符串，不经过任何浮点。**
    ///
    /// 接受 `"194.90"` / `"194.9"` / `"194"`；拒绝负号、千分位逗号、货币符号、
    /// 以及小数超过两位的输入（多出来的位是无中生有的精度，四舍五入会改变金额）。
    static func money(fromAmountString raw: String) -> Money? {
        guard let cents = cents(fromAmountString: raw) else { return nil }
        return Money(cents: cents)
    }

    static func cents(fromAmountString raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var whole = ""
        var fraction = ""
        var seenDot = false

        for character in trimmed {
            if character == "." {
                // 第二个小数点 = 畸形输入
                guard !seenDot else { return nil }
                seenDot = true
            } else if character.isASCII, character.isNumber {
                if seenDot { fraction.append(character) } else { whole.append(character) }
            } else {
                // `-`、`,`、`RM`、`+` 一律拒绝：静默吞掉会把非法金额当成合法
                return nil
            }
        }

        guard !whole.isEmpty || !fraction.isEmpty else { return nil }
        // 超过两位小数不接受：`"1.005"` 无法用「分」精确表示
        guard fraction.count <= 2 else { return nil }

        // 小数段补零到两位：`"194.9"` → `90` 分
        let paddedFraction = fraction.padding(toLength: 2, withPad: "0", startingAt: 0)
        guard let wholeValue = Int(whole.isEmpty ? "0" : whole),
              let fractionValue = Int(paddedFraction) else { return nil }

        // 溢出保护：`Int` 上限之上的金额不该被截断成负数
        let (base, multiplyOverflowed) = wholeValue.multipliedReportingOverflow(by: 100)
        guard !multiplyOverflowed else { return nil }
        let (total, addOverflowed) = base.addingReportingOverflow(fractionValue)
        guard !addOverflowed else { return nil }
        return total
    }

    /// ISO 8601 字符串 → `Date`。
    ///
    /// 两种格式都试：api-11 的样例是 `2026-12-12T10:30:00+08:00`（无小数秒），
    /// 但服务端实现很容易多给一个 `.123`。只试一种会让整条列表解不出来。
    static func date(fromISO8601 raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }

        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: raw) { return date }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }

    /// 详情 `history` 的最后一条 → `StatusHistoryEvent`。
    ///
    /// 返回 `nil` 的情况：history 缺席、为空、或首尾任一状态解析不出来。
    /// 调用方会用「本次流转」自己构造一条兜底。
    static func lastHistoryEvent(from dto: OrderDetailDTO) -> StatusHistoryEvent? {
        guard let last = dto.history?.last else { return nil }
        guard let from = try? status(from: last.fromStatus),
              let to = try? status(from: last.toStatus) else { return nil }
        return StatusHistoryEvent(
            orderId: dto.orderId,
            fromStatus: from,
            toStatus: to,
            // api-11 只回传 `actorName`（展示名），没有 ID。
            // 用空串而不是拿 name 冒充 ID —— 两者语义不同，混用会让审计查不到人。
            actorId: "",
            at: date(fromISO8601: last.at) ?? Date(),
            note: last.note
        )
    }
}
