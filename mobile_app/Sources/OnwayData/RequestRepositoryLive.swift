// OnwayData —— M-04 发布寄件请求：真实网络实现（Live）
//
// 契约依据（**唯一**）：
// - docs/api/BACKEND-SPEC.md §7.3 `POST /delivery-requests`
// - docs/api/BACKEND-SPEC.md §7.5 `GET  /delivery-requests/available`
// - docs/api/BACKEND-SPEC.md §7.7 `POST /delivery-requests/{id}/accept`
// - docs/api/BACKEND-SPEC.md §5.1 字段命名（JSON 用 camelCase）/ §5.6 页码分页
//
// ⚠️ `docs/backend/api-04-delivery.md` 里那套「m / t / m³」口径**作废**：
//    权威 spec §7.3 明确 weightKg(Integer) + dimensionsCm(length/width/height)，
//    即 cm / kg。两份文档冲突时一律以 BACKEND-SPEC.md 为准（docs/backend/README 也这么写）。
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么这里要自己写 DTO，而不是直接让 OrderSummary 实现 Codable
// ─────────────────────────────────────────────────────────────────────────
//
//   ① `OrderSummary` / `AcceptedOrder` 是 Domain 类型，让它们承担「线上形状」
//      等于把 wire format 钉进领域层：后端换字段名要改 Domain，
//      UI 也会被动跟着重新编译。DTO 留在这里，映射只发生一次。
//
//   ② 线上 `createdAt` 是 ISO 8601 字符串，而 `OrderSummary.createdAt` 是 `Date`。
//      共享的 `HTTPClient` 没有设置 `dateDecodingStrategy`（默认 `.deferredToDate`，
//      期望的是 timeIntervalSinceReferenceDate 这种数字），直接解 `Date` 会失败，
//      而失败在 `HTTPClient` 里会变成 `.createdButUnreadable` —— 表现为
//      「明明建成功了却说读不回来」。所以这里 DTO 收 String，自己解析。
//
// ─────────────────────────────────────────────────────────────────────────
// 三条硬约束的落实位置
// ─────────────────────────────────────────────────────────────────────────
//
//   ① **请求体不含任何身份字段。** `CreateRequestBody` 里没有 senderId /
//      senderUserId / carrierId 字段，`RequestDraft` 也没有 —— 类型层面就构造不出来，
//      不靠运行时过滤。
//
//   ② **409 必须是 `AppError.conflict`。** 见 `acceptRequest`：这里不做
//      「先查状态再改」那种非原子写法，只发这一个请求，让服务端的
//      `UPDATE ... WHERE status='PENDING'` 决定谁赢；输了的那一方收到的 409
//      原样抛出，由 UI 去刷新，**不重发**（spec §7.7 的「客户端必须理解」一节）。
//
//   ③ 单位是 cm / kg（见文件头的说明）。

import Foundation
import OnwayDomain

// MARK: - Live 实现

/// `RequestRepository` 的真实网络实现。
///
/// 与 `RequestRepositoryMock` 共用同一份协议签名，切换点只在 `AppDependencies`
/// 里（`AppEnvironment.mode = .live`）。UI 与状态机一行都不用改。
///
/// 线程模型：无内部可变状态；`AuthenticatedHTTPClient` 每次请求现取 token，
/// 因此 `@unchecked Sendable` 是安全的（与 Mock / AuthRepositoryLive 同一取舍）。
public final class RequestRepositoryLive: RequestRepository, @unchecked Sendable {

    // MARK: - 依赖

    private let http: AuthenticatedHTTPClient

    /// - Parameter http: 已带认证的共享客户端。**不要**在这里再包一层 URLSession ——
    ///   token 拼装与错误映射都必须只有一处（`HTTPClient` 的头注释写了一样的理由）。
    public init(http: AuthenticatedHTTPClient) {
        self.http = http
    }

    // MARK: - 创建

    /// `POST /delivery-requests`（spec §7.3，成功 201）。
    ///
    /// 返回的是响应里的 `order` 部分 —— 注意响应体是
    /// `{ request, order, routeStatus }` 三块，`routeStatus.result = FAILED`
    /// 时**仍然是 201、订单已创建**，所以这里不看 `routeStatus`：
    /// 路线服务失败只影响建议价，不影响下单。把它当失败是 spec 明文禁止的
    /// （§7.3「路线服务失败时仍返回 201」）。
    public func createRequest(_ draft: RequestDraft) async throws -> OrderSummary {
        let body = CreateRequestBody(draft: draft)
        let response: CreateResponseBody = try await http.post(
            "delivery-requests",
            body: body,
            as: CreateResponseBody.self
        )
        return try response.order.toDomain()
    }

    // MARK: - 浏览可接任务

    /// `GET /delivery-requests/available`（spec §7.5）。
    ///
    /// 分页是**页码分页**（`page` / `pageSize` / `total`），不是游标 ——
    /// spec §5.6 与客户端 `Page<T>` 的既有形状一致。
    ///
    /// `pageSize` 上限 20：spec 写「超过截断为 20」。这里在客户端先夹一次，
    /// 免得传 50 上去拿到 20 条却以为自己拿到了 50 条。
    public func fetchAvailableRequests(_ query: OrderQuery) async throws -> Page<OrderSummary> {
        let response: AvailableResponseBody = try await http.get(
            "delivery-requests/available",
            query: [
                "page": String(query.page.value),
                "pageSize": String(min(query.pageSize.value, Self.maxPageSize)),
            ],
            as: AvailableResponseBody.self
        )
        return try response.toDomain()
    }

    // MARK: - 接单（抢占）

    /// `POST /delivery-requests/{id}/accept`（spec §7.7，成功 200）。
    ///
    /// **请求体为空**：承运方身份由服务端从 JWT 派生，传 `carrierUserId` 是禁止的。
    ///
    /// 并发语义：这是全系统唯一的抢占操作。两个人同时接同一单，
    /// 后到的那个收到 `409 ORDER_ALREADY_ACCEPTED`，此处**原样抛出
    /// `AppError.conflict`**。刻意不写成「先 GET 看状态、再 POST 改状态」——
    /// 那中间有一个窗口，两个人都看到 PENDING 然后都去写，
    /// 后写的那个会把前一个覆盖掉，等于一单卖给两个人。
    public func acceptRequest(id: String) async throws -> AcceptedOrder {
        let response: AcceptResponseBody = try await http.post(
            "delivery-requests/\(id)/accept",
            body: EmptyBody?.none,
            as: AcceptResponseBody.self
        )
        return try response.toDomain()
    }

    // MARK: - 常量

    /// spec §7.5：`pageSize` 1–20，超过截断为 20。
    static let maxPageSize = 20
}

// MARK: - 线上 DTO：请求

/// `POST /delivery-requests` 请求体（spec §7.3）。
///
/// 字段名与 spec 的 JSON **逐字一致**（camelCase，§5.1）。
///
/// ⚠️ 两个已知缺口，写在这里而不是藏起来：
///
/// 1. **`dimensionsCm` 是 spec 的必填字段，但 `RequestDraft` 目前没有尺寸**。
///    这个类型只能描述「名称 / 类型 / 重量 / 起点 / 终点 / 时间窗 / 报价」。
///    本卡 `allowed_files` 只给了这一个新文件，改不了 Domain。
///    所以这里**不编造**尺寸（填 1×1×1 会让后端存一个假体积，等于伪造数据），
///    而是不发这个字段 —— 后端会按 §7.3 返回 `400 VALIDATION_FAILED`，
///    `fieldErrors` 指向 `dimensionsCm`。这是可见、可定位的失败，
///    比静默存一个假尺寸好。已开 R 单跟踪「RequestDraft 缺尺寸」。
///
/// 2. `specialHandling` 是选填，`RequestDraft` 也没有对应字段，
///    按 spec 默认值 `[]` 显式发出去（比不发更明确：语义是「没有特殊要求」，
///    不是一个未知值）。
struct CreateRequestBody: Encodable, Sendable {

    let parcelName: String
    let parcelType: String
    /// 「其他」手输说明（U-3）。**仅非 nil 时编码**：spec 要求未选「其他」时
    /// 整字段不出现（不传 null、不传空串），所以这里用 `encodeIfPresent`。
    let otherNote: String?
    let weightKg: Int
    /// 三边尺寸（spec §7.3 必填）。`RequestDraft.dimensions` 已保证
    /// 每一维在 1...300，这里直接展开即可，不需要再校验。
    let dimensionsCm: DimensionsBody
    let specialHandling: [String]
    let pickup: LocationBody
    let destination: LocationBody
    let expectedPickupWindow: WindowBody
    let userOfferedPrice: MoneyBody?

    init(draft: RequestDraft) {
        // 包裹名称（spec：trim 后 1–80）。装配层 `HomeView.makeRequestDraft` 已校验，
        // 这里**对称兜底**：编码层是发请求前的最后一道，超长值发上去只会换回 400
        // 与一条通用失败提示。做法与 `otherNote` 一致 —— **降级为空串**而不是截断：
        // 截断会静默改写用户数据（81 字符砍成 80 条「看起来成功」的请求），
        // 而空串会让后端按 §7.3 明确报 `parcelName` 必填失败，错误位置仍然正确。
        // 合法值原样通过，不受影响。
        let trimmedName = draft.parcelName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.parcelName = (1...80).contains(trimmedName.count) ? trimmedName : ""
        // spec 的枚举是大写（`DOCUMENT`）。`RequestDraft.parcelType` 是自由 String，
        // 这里只做大写化，**不做枚举校验**：认不出就让它原样发上去，
        // 由后端按 §7.3 回 400 并指明该字段 —— 客户端自己拦会拦成
        // 「本地报错、后端其实接受」的分叉。
        //
        // kind → parcelType 的收敛（T743）在装配层 `HomeView.makeRequestDraft` 用
        // 显式映射表完成（documents→DOCUMENT，parcel/box/fragile/other→GENERAL），
        // 这里保持「自由 String + 大写化」不变：编码层不猜业务分类。
        self.parcelType = draft.parcelType.uppercased()
        // 「其他」说明：只透传非空且 ≤500 的值（spec §6.1 上限）。
        // 装配层已拦过一道，这里再守一次：编码层是发请求前的最后一道，
        // 超过 500 会被后端 400，本地先降级成「不带该字段」比发非法值好。
        if let note = draft.otherNote,
           !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           note.count <= 500 {
            self.otherNote = note
        } else {
            self.otherNote = nil
        }
        self.weightKg = draft.weightKg.value
        self.dimensionsCm = DimensionsBody(draft.dimensions)
        self.specialHandling = []
        self.pickup = LocationBody(draft.pickup)
        self.destination = LocationBody(draft.destination)
        self.expectedPickupWindow = WindowBody(draft.expectedPickupWindow)
        self.userOfferedPrice = draft.userOfferedPrice.map(MoneyBody.init)
    }
}

/// 三边尺寸（spec §7.3 `dimensionsCm`）。
struct DimensionsBody: Encodable, Sendable {
    let length: Int
    let width: Int
    let height: Int

    init(_ dimensions: PackageDimensions) {
        self.length = dimensions.length
        self.width = dimensions.width
        self.height = dimensions.height
    }
}

/// 坐标（spec §7.3 `pickup` / `destination`）。
///
/// `label` 是选填（≤120 字符），`GeoPoint` 里没有 label —— 不发即可，
/// 不要用 `"\(lat), \(lng)"` 拼一个假地址上去。
struct LocationBody: Encodable, Sendable {
    let latitude: Double
    let longitude: Double

    init(_ point: GeoPoint) {
        self.latitude = point.latitude
        self.longitude = point.longitude
    }
}

/// 期望取件时间窗（spec §7.3）。
struct WindowBody: Encodable, Sendable {
    let start: String
    let end: String

    init(_ interval: DateInterval) {
        self.start = ISO8601.string(from: interval.start)
        self.end = ISO8601.string(from: interval.end)
    }
}

/// 金额（spec §7.3 / §7.5 的 `{cents, currencyCode}`）。
///
/// 出入参共用：请求里带 `userOfferedPrice`（选填），响应里带 `suggestedPrice`。
struct MoneyBody: Codable, Sendable {
    let cents: Int
    let currencyCode: String

    init(_ money: Money) {
        self.cents = money.cents
        self.currencyCode = money.currencyCode
    }
}

/// 用于「没有请求体」的 POST。
///
/// `Optional<EmptyBody>` 为 nil 时 `HTTPClient.post` 不会写 `httpBody`，
/// 也就是一个真正的空体请求（spec §7.7 要求请求体为空）。
struct EmptyBody: Encodable, Sendable {}

// MARK: - 线上 DTO：响应

/// `POST /delivery-requests` 201 响应（spec §7.3）。
///
/// 只解 `order`：`request` 是寄件请求实体（UI 目前不展示），
/// `routeStatus` 只影响建议价、不影响下单结论。
/// 少解一块就少一处「字段改名导致整条解析失败」的风险。
struct CreateResponseBody: Decodable, Sendable {
    let order: OrderBody
}

/// `GET /delivery-requests/available` 200 响应（spec §7.5）。
struct AvailableResponseBody: Decodable, Sendable {
    let items: [OrderBody]
    let page: Int
    let total: Int?

    func toDomain() throws -> Page<OrderSummary> {
        // page 来自服务端；`PositiveInt` 拒绝 0 或负数 —— 服务端违约时
        // 不能把 0 当成合法页码混进去，退回第 1 页。
        let pageNumber = PositiveInt(page) ?? PositiveInt(1)
        guard let pageNumber else {
            // `PositiveInt(1)` 不可能为 nil，这里只是把「不崩」写成显式分支。
            throw AppError.unexpected
        }
        return Page(
            items: try items.map { try $0.toDomain() },
            page: pageNumber,
            total: total
        )
    }
}

/// `POST /delivery-requests/{id}/accept` 200 响应（spec §7.7）。
struct AcceptResponseBody: Decodable, Sendable {
    let orderId: String
    let carrierId: String
    let senderId: String
    let status: String

    func toDomain() throws -> AcceptedOrder {
        guard let orderStatus = OrderStatus(rawValue: status) else {
            // 认不出的状态不能猜成 ACCEPTED —— 那会让「其实没接成」看起来成功了。
            throw AppError.unexpected
        }
        // `AcceptedOrder.make` 自带守卫：状态为 PENDING 时返回 nil。
        // 它挡住的是「服务端回了 200 但状态还是 PENDING」这种违约响应。
        guard let accepted = AcceptedOrder.make(
            orderId: orderId,
            carrierId: carrierId,
            senderId: senderId,
            status: orderStatus
        ) else {
            throw AppError.unexpected
        }
        return accepted
    }
}

/// 订单（spec §7.3 的 `order` / §7.5 的 `items[]`，两块字段完全相同）。
struct OrderBody: Decodable, Sendable {
    let orderId: String
    let requestId: String
    let status: String
    let hasCandidates: Bool
    let carrierId: String?
    let senderId: String
    let createdAt: String
    let suggestedPrice: MoneyBody?

    func toDomain() throws -> OrderSummary {
        guard let orderStatus = OrderStatus(rawValue: status) else {
            throw AppError.unexpected
        }
        guard let created = ISO8601.date(from: createdAt) else {
            throw AppError.unexpected
        }
        return OrderSummary(
            orderId: orderId,
            requestId: requestId,
            status: orderStatus,
            hasCandidates: hasCandidates,
            carrierId: carrierId,
            senderId: senderId,
            createdAt: created,
            suggestedPrice: suggestedPrice.flatMap(Money.from(body:))
        )
    }
}

/// 金额出参。`Money.init?(cents:currencyCode:)` 是可选构造（拒绝负数），
/// 服务端给了非法值就当「没有建议价」，不要把 -1 塞进 UI 显示成 `RM -0.01`。
extension Money {
    static func from(body: MoneyBody) -> Money? {
        Money(cents: body.cents, currencyCode: body.currencyCode)
    }
}

// MARK: - 时间

/// ISO 8601 编解码。
///
/// 为什么不用共享 `HTTPClient` 的 decoder 的 `dateDecodingStrategy`：
/// 那是别的卡的文件（不在本卡 allowed_files 里），而且改全局策略会影响
/// 所有已有 Live 仓储。这里只在本文件内做，作用域最小。
///
/// 两种格式都要支持：spec 的示例是 `2026-12-01T02:15:00Z`（无小数秒），
/// 但真实服务端常带毫秒（`...:00.123Z`）。用两个 formatter 各试一次，
/// 都不成才返回 nil —— 直接抛给调用方当作契约违约处理。
enum ISO8601 {

    private static let plain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static func string(from date: Date) -> String {
        plain.string(from: date)
    }

    static func date(from text: String) -> Date? {
        plain.date(from: text) ?? fractional.date(from: text)
    }
}
