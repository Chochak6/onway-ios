import Foundation

// MARK: - 订单摘要
//
// 来源：W1 §8 契约 + W6 §1.2
// hasCandidates 是派生标志，不是状态。

public struct OrderSummary: Equatable, Sendable {
    public let orderId: String
    public let requestId: String
    public let status: OrderStatus
    /// 有候选但订单仍是 PENDING。只读、只用于显示，不参与流转判断。
    public let hasCandidates: Bool
    public let carrierId: String?
    public let senderId: String
    public let createdAt: Date
    /// 建议价（Q-04 裁定：嵌入式，随创建响应返回）
    public let suggestedPrice: Money?

    public init(
        orderId: String,
        requestId: String,
        status: OrderStatus,
        hasCandidates: Bool,
        carrierId: String?,
        senderId: String,
        createdAt: Date,
        suggestedPrice: Money?
    ) {
        self.orderId = orderId
        self.requestId = requestId
        self.status = status
        self.hasCandidates = hasCandidates
        self.carrierId = carrierId
        self.senderId = senderId
        self.createdAt = createdAt
        self.suggestedPrice = suggestedPrice
    }
}

// MARK: - 金额（MYR，W7 §3 裁定）
//
// 用整数分存储，杜绝浮点误差。这是涉及钱的地方必须做的事。

public struct Money: Equatable, Sendable, Codable {
    /// 以「分」为单位
    public let cents: Int
    public let currencyCode: String

    public init?(cents: Int, currencyCode: String = "MYR") {
        guard cents >= 0 else { return nil }
        guard !currencyCode.isEmpty else { return nil }
        self.cents = cents
        self.currencyCode = currencyCode
    }

    /// 展示用。`RM 12.50`
    public var displayString: String {
        let whole = cents / 100
        let frac = cents % 100
        return String(format: "RM %d.%02d", whole, frac)
    }
}

// MARK: - 订单列表查询参数
//
// O1 统一订单列表用。relationship × group 两个维度（W7 §1 批准）。

public enum OrderRelationship: String, Sendable, CaseIterable {
    case sent, carried, all
}

public enum OrderGroup: String, Sendable, CaseIterable {
    case pending, active, completed
}

public struct OrderQuery: Equatable, Sendable {
    public let relationship: OrderRelationship
    public let group: OrderGroup
    public let page: PositiveInt
    public let pageSize: PositiveInt

    public init(
        relationship: OrderRelationship = .all,
        group: OrderGroup = .pending,
        page: PositiveInt,
        pageSize: PositiveInt
    ) {
        self.relationship = relationship
        self.group = group
        self.page = page
        self.pageSize = pageSize
    }
}

// MARK: - 分页容器（NFR-04 有界）

public struct Page<T: Equatable & Sendable>: Equatable, Sendable {
    public let items: [T]
    public let page: PositiveInt
    public let total: Int?

    public init(items: [T], page: PositiveInt, total: Int? = nil) {
        self.items = items
        self.page = page
        self.total = total
    }
}

// MARK: - Repository 协议
//
// **这是 mock 与真实实现的互换点。** UI 只依赖这组协议，不依赖具体实现。
// 本期用 Mock 实现，后端就绪后换 Live 实现，UI 一行不用改。

public protocol OrderRepository: Sendable {
    /// `GET /orders/mine`
    func fetchOrders(_ query: OrderQuery) async throws -> Page<OrderSummary>

    /// `GET /delivery-requests/{id}`（W3 核实：正文有定义，未进汇总表）
    func fetchOrderDetail(id: String) async throws -> OrderSummary

    /// `POST /orders/{id}/cancel`（W3 核实：正文有定义）
    /// 非法状态 → 抛 AppError.conflict；非本人 → 抛 AppError.forbidden
    func cancelOrder(id: String, reason: String?) async throws -> OrderSummary

    /// `PATCH /orders/{id}/status`
    ///
    /// 承运方推进状态用：ACCEPTED → PICKED_UP → IN_TRANSIT → DELIVERED。
    /// 非法流转 → 抛 AppError.conflict；
    /// 非被指派的承运方 → 抛 AppError.forbidden。
    ///
    /// 实现必须先调 `OrderStateMachine.validate(from:to:)` 做本地预检，
    /// 再发请求——服务端仍会再查一次，但本地预检能拦住明显非法的按钮点击。
    func updateStatus(
        id: String,
        to: OrderStatus,
        remark: String?
    ) async throws -> StatusUpdateResult
}

// MARK: - 状态更新结果
//
// 对应 mock `orders/status_200.json` 的 { order, historyEvent } 结构。

public struct StatusUpdateResult: Equatable, Sendable {
    public let order: OrderSummary
    /// 本次流转追加的历史事件。取消与状态更新都会产生。
    public let historyEvent: StatusHistoryEvent

    public init(order: OrderSummary, historyEvent: StatusHistoryEvent) {
        self.order = order
        self.historyEvent = historyEvent
    }
}

// MARK: - 状态历史事件
//
// 铁律：每次状态变更**追加**一条，绝不修改或删除已有记录（W4 §3.6）。
// 取消也是写一条 history，不是删记录。

public struct StatusHistoryEvent: Equatable, Sendable {
    public let orderId: String
    public let fromStatus: OrderStatus
    public let toStatus: OrderStatus
    public let actorId: String
    public let at: Date
    public let note: String?

    public init(
        orderId: String,
        fromStatus: OrderStatus,
        toStatus: OrderStatus,
        actorId: String,
        at: Date,
        note: String? = nil
    ) {
        self.orderId = orderId
        self.fromStatus = fromStatus
        self.toStatus = toStatus
        self.actorId = actorId
        self.at = at
        self.note = note
    }
}

public protocol RequestRepository: Sendable {
    /// `POST /delivery-requests`
    /// 注意：请求体**不含** senderUserId（安全铁律，W1 §8.1）
    func createRequest(_ draft: RequestDraft) async throws -> OrderSummary

    /// `GET /delivery-requests/available`
    func fetchAvailableRequests(_ query: OrderQuery) async throws -> Page<OrderSummary>

    /// `POST /delivery-requests/{id}/accept`
    /// 已被别人接受 → 抛 AppError.conflict
    func acceptRequest(id: String) async throws -> AcceptedOrder
}

public protocol RouteRepository: Sendable {
    /// `POST /routes`
    func publishRoute(_ draft: RouteDraft) async throws -> RouteSummary

    /// 匹配候选。返回值必须是 MatchResult 四态，不得退化成数组。
    func matchCandidates(requestId: String) async throws -> MatchResult
}

public protocol AuthRepository: Sendable {
    /// `POST /auth/register`
    func register(_ draft: RegistrationDraft) async throws -> RegistrationResult

    /// `POST /auth/login`
    func login(email: String, password: String) async throws -> LoginResult
}

// MARK: - 承运侧仓储
//
// 为什么在这里（与上面 4 个并列）而不是在 `OnwayUI/Protocols/`：
//
//   `OnwayData` 只依赖 `OnwayDomain`（见 Package.swift 的第 39 行与第 54 行），
//   **看不见 `OnwayUI`**。协议若声明在 UI 层，`OnwayData` 里的 Live / Mock
//   实现根本 conform 不了 —— 编译期就会报 `cannot find type in scope`。
//   那样「将来接后端只换实现、UI 一行不改」这条路会被直接堵死，
//   只剩两种更糟的绕法：让 Data 反向依赖 UI（分层崩），或把网络实现写进 UI
//   （违反 G-11）。
//
//   所以仓储协议一律属于 Domain，UI 只**依赖**协议，不定义协议。
//   这条不是本文件新立的规矩，是既有 4 个协议的惯例，第 5、6 个照办。

/// 承运侧仓储。**只放订单仓储表达不了的东西。**
///
/// 当前只有一项：按月收益汇总。
///
/// ⚠ 「进行中的承运任务」**不在这里** —— 它用
/// `OrderRepository.fetchOrders(OrderQuery(relationship: .carried, group: .active, …))`
/// 表达（`OrderGroup.active` 覆盖 ACCEPTED / PICKED_UP / IN_TRANSIT，
/// 由 `Tests/OnwayDomainTests/ContractFenceTests.swift` 的
/// `testOrderGroupMapping` 逐格钉住）。
///
/// 不再给一个 `activeJobs()`：那是**同一个查询的第二个入口**。
/// 两处各自演进时没有任何机制保证一致，口径一调就会静默漏单或多数。
///
/// 继承 `Sendable`：与上面 4 个仓储协议同一口径，保证能跨 actor 传递
/// （ViewModel 在 MainActor，实现在别处）。
public protocol CarryRepository: Sendable {

    /// 指定月份的承运收益合计。
    ///
    /// - Parameter month: 要统计的月份区间。**由调用方给**，不在这里推算。
    ///
    /// 为什么是 `DateInterval` 而不是 `Date` 或 `Int` 月份：
    /// 「哪个月」这件事在不同日历/时区下答案不同（马来西亚没有夏令时，
    /// 但用户换区、或将来支持跨区结算时就有）。把区间显式传进来，
    /// 日历与时区的选择留在表现层一处，实现只管「这个区间内挣了多少」。
    /// 传 `Date` 的话，实现必须自己挑日历，同一个调用在两个实现里
    /// 可能归到不同月份——那是没法测的。
    ///
    /// 为什么返回 `Money` 而不是 `Int`/`Double`：金额一律走
    /// `OnwayDomain.Money`（整数分存储，杜绝浮点误差）。这是全项目铁律，
    /// 没有例外。
    ///
    /// TODO（收益明细）：现在只返回金额。承运首页「This month」卡片在设计图里
    /// 是**两行**——「RM 486.00」+「from 23 deliveries, all collected in cash」
    /// （`DesignPreview/.../CarryHomeScreen.swift:85-86`）。等第一张真正接
    /// 这个接口的卡落地、需求清楚了，**此处应换成 `EarningsSummary`**
    /// （金额 + 单数 + 结算口径），而不是让页面自己去 `OrderRepository`
    /// 另算一遍单数——客户端算出来的单数与金额不是同一个口径，迟早出现
    /// 「RM 486.00 from 21 deliveries」这种自相矛盾。
    /// 本期刻意不定那个类型：没有 Live 实现时为想象的需求写代码，
    /// 形状一定是错的。
    ///
    /// - Throws: `AppError`。与 `AuthRepository` 同一套错误口径
    ///   （`OnwayDomain/AppError.swift`），不新造错误枚举。
    func monthlyEarnings(in month: DateInterval) async throws -> Money
}

// MARK: - 草稿类型
//
// 关键：这些类型里**没有** userId 字段。
// 客户端不可能提交身份——这是编译期防线，不是靠 code review 提醒。

public struct RequestDraft: Equatable, Sendable {
    public var parcelName: String
    public var parcelType: String
    public var weightKg: PositiveInt
    public var pickup: GeoPoint
    public var destination: GeoPoint
    public var expectedPickupWindow: DateInterval
    public var userOfferedPrice: Money?

    public init(
        parcelName: String,
        parcelType: String,
        weightKg: PositiveInt,
        pickup: GeoPoint,
        destination: GeoPoint,
        expectedPickupWindow: DateInterval,
        userOfferedPrice: Money? = nil
    ) {
        self.parcelName = parcelName
        self.parcelType = parcelType
        self.weightKg = weightKg
        self.pickup = pickup
        self.destination = destination
        self.expectedPickupWindow = expectedPickupWindow
        self.userOfferedPrice = userOfferedPrice
    }
}

public struct RouteDraft: Equatable, Sendable {
    public var origin: GeoPoint
    public var destination: GeoPoint
    public var departureTime: Date

    /// 预计到达时间窗。
    ///
    /// 为什么必须有这个字段：`POST /routes` 的权威定义（`docs/api/BACKEND-SPEC.md`
    /// §7.4）把它列为**必填**，且 `start >= departureTime`、`end > start`。
    /// 之前 `RouteDraft` 里没有它，实现方只能拿 `departureTime + 1 小时` 去猜 ——
    /// 猜出来的区间会直接进数据库，然后拿去做匹配。那是拿假数据当契约。
    ///
    /// 用 `DateInterval` 而不是两个 `Date`：与 `RequestDraft.expectedPickupWindow`
    /// 同一口径，且 `DateInterval` 自身保证 `start <= end`，
    /// 只剩「严格大于」和「不早于出发」两条要另外校验。
    public var arrivalWindow: DateInterval

    public var transportMode: TransportMode
    public var capacityLiters: PositiveInt
    public var restrictions: [String]

    /// 到达时间窗是否满足服务端的两条约束。
    ///
    /// `DateInterval` 允许 `duration == 0`（起止相同），而 spec 要求**严格**大于；
    /// 另外 `start` 不得早于 `departureTime`。
    /// 这两条服务端会再查一遍，但本地先拦能给出更快的反馈。
    public var isArrivalWindowValid: Bool {
        arrivalWindow.duration > 0 && arrivalWindow.start >= departureTime
    }

    public init(
        origin: GeoPoint,
        destination: GeoPoint,
        departureTime: Date,
        arrivalWindow: DateInterval,
        transportMode: TransportMode,
        capacityLiters: PositiveInt,
        restrictions: [String] = []
    ) {
        self.origin = origin
        self.destination = destination
        self.departureTime = departureTime
        self.arrivalWindow = arrivalWindow
        self.transportMode = transportMode
        self.capacityLiters = capacityLiters
        self.restrictions = restrictions
    }
}

public enum TransportMode: String, Sendable, CaseIterable, Codable {
    case car, motorcycle, van, bicycle, walking
}

public struct RouteSummary: Equatable, Sendable {
    public let routeId: String
    public let origin: GeoPoint
    public let destination: GeoPoint
    public let departureTime: Date
    public let transportMode: TransportMode
    public let capacityLiters: PositiveInt

    public init(
        routeId: String,
        origin: GeoPoint,
        destination: GeoPoint,
        departureTime: Date,
        transportMode: TransportMode,
        capacityLiters: PositiveInt
    ) {
        self.routeId = routeId
        self.origin = origin
        self.destination = destination
        self.departureTime = departureTime
        self.transportMode = transportMode
        self.capacityLiters = capacityLiters
    }
}

public struct RegistrationDraft: Equatable, Sendable {
    public var displayName: String
    public var email: String
    public var password: String

    public init(displayName: String, email: String, password: String) {
        self.displayName = displayName
        self.email = email
        self.password = password
    }
}

/// 注册成功返回的安全用户投影。
/// **不含密码、不含哈希、不含 token 以外的内部字段**（NFR-13）。
public struct RegistrationResult: Equatable, Sendable {
    public let userId: UserId
    public let displayName: String
    public let email: String

    public init(userId: UserId, displayName: String, email: String) {
        self.userId = userId
        self.displayName = displayName
        self.email = email
    }
}

public struct LoginResult: Equatable, Sendable {
    public let userId: UserId
    public let displayName: String
    public let token: String

    public init(userId: UserId, displayName: String, token: String) {
        self.userId = userId
        self.displayName = displayName
        self.token = token
    }
}
