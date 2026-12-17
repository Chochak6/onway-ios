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

    /// 我的路线列表（已保存路线页，T479/T492）。
    ///
    /// 口径说明：取当前登录账号名下**全部**已发布路线（按出发时间倒序，
    /// 与 Mock 的 `fetchMyRoutes()` 既有语义一致）。
    ///
    /// ⚠️ 后端尚**未定稿**本接口：BACKEND-SPEC.md 只有 `POST /routes`（§7.4），
    /// `docs/backend/03-routes.md:127` 明说没有路线查询接口。
    /// Live 实现因此抛 `dependencyUnavailable` 明确未就绪（B 方案，见 Lead 裁定），
    /// 不编造接口名冒充后端已提供。接口定稿后替换 Live 的那一处即可，协议不动。
    func fetchMyRoutes() async throws -> [RouteSummary]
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

/// 包裹三边尺寸，单位 cm。
///
/// ## 为什么是三边而不是 volumeCm3
///
/// 权威 §7.3 的 `dimensionsCm` 就是 `{length, width, height}` 三个整数。
/// 存体积会丢掉「某一维超长」这个信息 —— 而长杆、鱼竿这类物品
/// 正是不超重、不超体积，只是某一维装不进车。
///
/// ## 为什么构造是 failable 的
///
/// §7.3 规定每一维 1 ≤ x ≤ 300。如果允许构造 0 或 5000，
/// 那个非法值会一路流到网络层、由后端返回 400，用户看到的是
/// 「请求格式错误」而不是「尺寸不对」。**在构造处拦住，错误位置就是对的。**
public struct PackageDimensions: Equatable, Sendable {

    /// 每一维的合法区间（权威 §7.3）。
    public static let allowedRange = 1...300

    public let length: Int
    public let width: Int
    public let height: Int

    /// 任一维不在 1...300 内则返回 nil。
    public init?(length: Int, width: Int, height: Int) {
        guard Self.allowedRange.contains(length),
              Self.allowedRange.contains(width),
              Self.allowedRange.contains(height)
        else { return nil }
        self.length = length
        self.width = width
        self.height = height
    }

    /// 体积（cm³）。用于「车装不装得下」这类本地预检。
    public var volumeCm3: Int { length * width * height }
}

public struct RequestDraft: Equatable, Sendable {
    public var parcelName: String
    public var parcelType: String
    /// 「其他」品类的手输说明（U-3 定稿，`docs/backend/10-data-dictionary.md` §6.1）。
    ///
    /// **只在 `parcelType == "GENERAL"` 且用户确实选了「其他」时有值**；
    /// 其余情况为 nil —— 编码层据此整字段不出现（不传 null、不传空串，
    /// 因为 spec 对「未选其他却传 otherNote」是静默忽略，发出去只是噪声）。
    /// ≤500 字符由装配层（`HomeView.makeRequestDraft`）与编码层各守一道。
    public var otherNote: String?
    public var weightKg: PositiveInt
    /// 三边尺寸。**必填**（权威 §7.3），不是可选 ——
    /// 缺它请求体不合法，后端会 400。
    public var dimensions: PackageDimensions
    public var pickup: GeoPoint
    public var destination: GeoPoint
    public var expectedPickupWindow: DateInterval
    public var userOfferedPrice: Money?

    public init(
        parcelName: String,
        parcelType: String,
        weightKg: PositiveInt,
        dimensions: PackageDimensions,
        pickup: GeoPoint,
        destination: GeoPoint,
        expectedPickupWindow: DateInterval,
        userOfferedPrice: Money? = nil,
        otherNote: String? = nil
    ) {
        self.parcelName = parcelName
        self.parcelType = parcelType
        self.otherNote = otherNote
        self.weightKg = weightKg
        self.dimensions = dimensions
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

// MARK: - 订单详情（M-05 / B9）
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么不直接扩展 `OrderSummary`
// ═══════════════════════════════════════════════════════════════════════════
//
//   `OrderSummary` 是**列表**用的：8 个字段，够渲染一张卡片。
//   详情页要的多得多（路线、货物、承运人、金额、里程），
//   塞进 Summary 会让列表接口不得不返回一堆用不上的东西。
//
//   两个类型，两种用途，各自只带自己需要的字段。

/// 承运方摘要（详情页展示 + 联系入口）。
public struct CarrierBrief: Equatable, Sendable {
    public let userId: String
    public let displayName: String
    /// 车辆与评分，如 `Perodua Bezza · 4.9 ★`。
    public let vehicleSummary: String?
    /// 电话。**只在已接单后给**，未接单为 nil。
    ///
    /// 为什么不是「掩码字符串」：掩码是**传输层**的约定（`011****5390`），
    /// 领域层该拿到干净的值或没有。展示时再决定怎么遮。
    public let phone: String?

    public init(
        userId: String,
        displayName: String,
        vehicleSummary: String? = nil,
        phone: String? = nil
    ) {
        self.userId = userId
        self.displayName = displayName
        self.vehicleSummary = vehicleSummary
        self.phone = phone
    }
}

/// 订单详情。
///
/// ## 一条刻意的设计：动作由这里判定，不由 UI 判
///
/// `canCancel` / `canViewTimeline` 是**计算出来的布尔**，不是让页面写
/// `if status == .pending || status == .accepted`。
///
/// 理由：那个条件散落在详情页、列表页、通知入口三处时，
/// 改状态机（比如「已取件也能取消」）必然会漏改一处，
/// 而漏掉的那处不会报错 —— 用户点了一个本该消失的按钮。
///
/// 判定规则集中在这里，将来要改只改一处、只测一处。
public struct OrderDetail: Equatable, Sendable {

    // MARK: 基本

    public let orderId: String
    public let status: OrderStatus
    /// 状态副文案，如 `Arriving today, 16:20`。服务端给，没有则 nil。
    public let statusText: String?

    // MARK: 路线

    public let pickupLabel: String
    public let dropoffLabel: String
    /// 距离文案，如 `12.4 km`。算不出来为 nil —— 页面隐藏该行，不显示 0。
    public let distanceText: String?
    /// 时间窗文案，如 `Today 14:00–18:00`。
    public let windowText: String?

    // MARK: 货物

    public let cargoName: String
    public let serviceType: String
    public let weightText: String
    /// 物品备注（`Birthday gift` 这类），没有则不显示该行。
    public let itemNote: String?

    // MARK: 承运人

    /// 未接单时为 nil —— 页面整块隐藏，不显示「待分配」占位。
    public let carrier: CarrierBrief?

    // MARK: 金额

    /// 订单金额。未定价为 nil。
    public let totalAmount: Money?

    public init(
        orderId: String,
        status: OrderStatus,
        statusText: String? = nil,
        pickupLabel: String,
        dropoffLabel: String,
        distanceText: String? = nil,
        windowText: String? = nil,
        cargoName: String,
        serviceType: String,
        weightText: String,
        itemNote: String? = nil,
        carrier: CarrierBrief? = nil,
        totalAmount: Money? = nil
    ) {
        self.orderId = orderId
        self.status = status
        self.statusText = statusText
        self.pickupLabel = pickupLabel
        self.dropoffLabel = dropoffLabel
        self.distanceText = distanceText
        self.windowText = windowText
        self.cargoName = cargoName
        self.serviceType = serviceType
        self.weightText = weightText
        self.itemNote = itemNote
        self.carrier = carrier
        self.totalAmount = totalAmount
    }

    // MARK: 动作判定（唯一真源）

    /// 能否取消。
    ///
    /// 规则来自 M-05-05 与权威 §7.9：`PENDING` / `ACCEPTED` 可取消，
    /// 取件之后不能（货已在承运方手上）。
    ///
    /// **已送达与已取消都返回 false** —— 前者结束了，后者本来就没在跑。
    public var canCancel: Bool {
        status == .pending || status == .accepted
    }

    /// 能否查看状态时间线。
    ///
    /// 已完结的订单**仍然可以看**（M-05-08：历史记录里要能回看），
    /// 所以恒真。它与「画不画里程碑进度条」是两件事 ——
    /// 后者见 `showsMilestones`。
    public var canViewTimeline: Bool { true }

    /// 能否查看匹配候选（T424 订单链）。
    ///
    /// 只有 `PENDING` —— 还在找承运方，候选列表才有意义。
    ///
    /// - `ACCEPTED` 起：已经有承运方在跑，主动作走时间线跟踪，不再看匹配。
    /// - 终态（`DELIVERED` / `CANCELLED`）：单已完结，匹配无对象。
    ///
    /// 与 `canCancel` 分开写而不是复用：`canCancel` 含 `ACCEPTED`
    /// （已接单也能取消），而看匹配到 `ACCEPTED` 就该停。
    /// 两个集合不同，合并成一个谓词迟早会有人改一处忘另一处。
    public var canViewMatches: Bool {
        status == .pending
    }

    /// 能否编辑（T425）。
    ///
    /// 只有 `PENDING` —— 还在找承运方，改了地址/时间还有意义。
    ///
    /// - `ACCEPTED` 起：入口直接不渲染（元素不存在，非置灰）：单子已在
    ///   承运方手上，改单等于让对方白跑一趟，产品口径是「入口消失」。
    /// - 终态（`DELIVERED` / `CANCELLED`）：单已完结，无可改。
    ///
    /// 与 `canCancel` / `canViewMatches` 分开写：三者的状态集合
    /// （编辑 = 仅 PENDING、取消 = PENDING+ACCEPTED、看匹配 = 仅 PENDING）
    /// 现在恰好编辑与看匹配同集，但语义不同 —— 合并成一个谓词迟早会
    /// 有人为了「已接单也能看匹配」改一处连带放开编辑。
    public var canEdit: Bool {
        status == .pending
    }

    /// 是否显示四段里程碑进度条。
    ///
    /// ## 为什么单独一个属性（这是修一个骨架缺陷）
    ///
    /// 原设计只有 `canViewTimeline`（恒真）+ `milestoneIndex`，注释里写
    /// 「取消时不画进度条，那条由 canViewTimeline + 状态判断共同决定」。
    ///
    /// 那是自相矛盾的：一边要求页面不许自己判状态，一边又要求页面判状态。
    /// 页面作者只能二选一 —— 要么违反约定写 `if status != .cancelled`，
    /// 要么在不该画的时候画了。
    ///
    /// 所以把「画不画」也收进领域层。**取消的订单不画进度条**：
    /// 它没有「走到第几步」这回事，四段进度条会显示成「只发布了」，
    /// 而实际上它永远不会被发布了。
    public var showsMilestones: Bool { status.showsMilestones }

    /// 时间线的四个里程碑当前走到第几个（0-based，已完成的最后一个）。
    ///
    /// Published → Accepted → Picked up → Delivered。
    ///
    /// 取消时返回 0，但那个值永远不会被用到 —— `showsMilestones` 为 false。
    public var milestoneIndex: Int { status.milestoneIndex }
}

// MARK: - 四段里程碑（唯一真源）

/// 四段里程碑的判定规则挂在 `OrderStatus` 上，而不是只挂在 `OrderDetail` 上。
///
/// ## 为什么下沉（T469）
///
/// 首页「In progress」卡片也要显示「走到第几步」。如果规则只写在
/// `OrderDetail` 里，首页要么造一个 `OrderDetail`（为一个进度条拉齐十几个
/// 无关字段），要么在视图层重写一遍 `switch status` —— 而后者正是
/// `OrderDetail` 注释里明令禁止的「页面自己判状态」：以后状态机改了，
/// 首页这一份不会跟着变，且不会有测试红。
///
/// 下沉到 `OrderStatus` 之后，「Published → Accepted → Picked up → Delivered」
/// 这条链**只有这一处定义**，明细页与首页卡片都是调用方。
public extension OrderStatus {

    /// 是否画四段里程碑。取消态不画：它没有「走到第几步」这回事。
    var showsMilestones: Bool { self != .cancelled }

    /// 当前走到第几个（0-based）。`inTransit` 与 `pickedUp` 同为 2 ——
    /// 「已取件」与「在路上」在四段里是同一段，不是两段。
    var milestoneIndex: Int {
        switch self {
        case .pending:   return 0
        case .accepted:  return 1
        case .pickedUp:  return 2
        case .inTransit: return 2
        case .delivered: return 3
        case .cancelled: return 0
        }
    }

    /// 当前段的文案 key。与 `milestoneIndex` 一一对应，
    /// 文案沿用明细页既有那四个 key，不新造。
    var milestoneKey: String {
        switch milestoneIndex {
        case 0:  return "order.detail.milestone.published"
        case 1:  return "order.detail.milestone.accepted"
        case 2:  return "order.detail.milestone.pickedUp"
        default: return "order.detail.milestone.delivered"
        }
    }
}

// MARK: - 可接任务详情（M-09 / C5）
//
// 承运方在列表里点 View 进来，看到任务全貌，决定接不接。

/// 一条可接任务的完整信息（承运方视角）。
///
/// 为什么不是 `OrderDetail`：两者字段有交集但语义不同 ——
/// 这里的「对方」是寄件人（可能是陌生人），电话要**接受后**才给；
/// 而 `OrderDetail` 的「对方」是承运方，电话在接单后本来就该有。
/// 合成一个类型会让「什么阶段给电话」这件事变成运行时判断。
public struct TaskDetail: Equatable, Sendable {

    public let requestId: String

    // MARK: 货物

    public let cargoName: String
    /// 规格摘要，如 `Birthday gift · 2 kg · Medium`。
    public let specText: String
    public let serviceType: String

    // MARK: 路线

    public let pickupLabel: String
    public let dropoffLabel: String
    /// 到取件点的距离文案，如 `12.4 km away`。
    public let pickupDistanceText: String?
    public let windowText: String?

    // MARK: 顺路判定

    /// 是否顺路（服务端算的）。false 时页面不该给接单入口。
    public let fitsRoute: Bool
    /// 绕行文案，如 `+1.2 km`。算不出为 nil。
    public let detourText: String?

    // MARK: 价格

    /// 寄件方的出价。为空表示议价（`Open Bid`）。
    public let offeredPrice: Money?

    // MARK: 寄件人

    public let senderName: String
    /// 电话。**接单前一律 nil**（M-09-03：接受后才给）。
    public let senderPhone: String?

    // MARK: 补充

    public let cargoInfo: String?
    public let orderNote: String?

    public init(
        requestId: String,
        cargoName: String,
        specText: String,
        serviceType: String,
        pickupLabel: String,
        dropoffLabel: String,
        pickupDistanceText: String? = nil,
        windowText: String? = nil,
        fitsRoute: Bool,
        detourText: String? = nil,
        offeredPrice: Money? = nil,
        senderName: String,
        senderPhone: String? = nil,
        cargoInfo: String? = nil,
        orderNote: String? = nil
    ) {
        self.requestId = requestId
        self.cargoName = cargoName
        self.specText = specText
        self.serviceType = serviceType
        self.pickupLabel = pickupLabel
        self.dropoffLabel = dropoffLabel
        self.pickupDistanceText = pickupDistanceText
        self.windowText = windowText
        self.fitsRoute = fitsRoute
        self.detourText = detourText
        self.offeredPrice = offeredPrice
        self.senderName = senderName
        self.senderPhone = senderPhone
        self.cargoInfo = cargoInfo
        self.orderNote = orderNote
    }

    /// 能否接单。
    ///
    /// **只有顺路才能接。** 不顺路的任务出现在列表里就是 bug，
    /// 但接口不该因为「列表已经过滤过」就假定这里一定顺路 ——
    /// 深链、推送、返回栈都可能把一个不顺路的任务带到这一页。
    public var canAccept: Bool { fitsRoute }
}

/// 接单动作的状态。
///
/// ## 为什么要做成枚举，而不是几个 Bool
///
/// `isSubmitting` + `hasConflict` 两个 Bool 有四种组合，其中
/// 「正在提交且已冲突」是表达不了的态 —— 用 Bool 就一定有人写出那个分支。
///
/// 更实际的：M-09-12 要求「首个请求发出后按钮禁用，防重复提交」。
/// 把「禁用」绑在 `.submitting` 这一个 case 上，UI 不可能忘。
public enum AcceptState: Equatable, Sendable {

    /// 还没点。按钮可点（前提是 `TaskDetail.canAccept`）。
    case idle

    /// 请求已发出，等响应。**按钮必须禁用**，这是防重复提交的唯一手段。
    case submitting

    /// 接单成功。页面应跳走。
    case accepted(orderId: String)

    /// 被抢先了（409）。
    ///
    /// 设计稿有一整屏专门画这个：`Someone got there first` +
    /// `Back to available jobs`。**这不是普通错误提示** ——
    /// 用户刚决定要接，结果被别人抢先，他需要知道「不是你操作错了，
    /// 是这单没了」，以及下一步点哪里。
    case takenByOther

    /// 任务已不存在（404）。
    case gone

    /// 其它失败（网络、500）。可重试。
    case failed

    /// 按钮是否该禁用。
    ///
    /// `.accepted` / `.takenByOther` / `.gone` 都是终态 —— 页面要跳走或换内容，
    /// 留在原按钮上会让用户以为还能再点。
    public var isButtonDisabled: Bool {
        switch self {
        case .submitting, .accepted, .takenByOther, .gone:
            return true
        case .idle, .failed:
            return false
        }
    }
}
