import Foundation

// MARK: - 匹配结果（四态联合）
//
// 来源：.team/wiki/domain-skeleton.md §4.1
//
// 这是本项目最容易写歪的类型。四条铁律：
// 1. NoEligibleCandidate 与 RouteServiceFailed 是不同类型，UI 必须渲染不同界面
// 2. RouteServiceFailed 带「可重试」语义；NoEligibleCandidate 不带
// 3. 不得把 NoEligibleCandidate 映射成任何错误码
// 4. 不得把 RouteServiceFailed 映射成空列表

public enum FailureReason: Equatable, Sendable {
    case timeout
    case malformedResponse
    case providerUnavailable
    case network
}

public enum MatchResult: Equatable, Sendable {
    /// 有候选。列表非空——空列表不是这个 case，见 NoEligibleCandidate。
    case candidates([MatchCandidate])
    /// 硬过滤后一个都没有。这是**正常业务结果**，不是错误，不可重试。
    case noEligibleCandidate
    /// 路线服务故障。这是**故障**，可重试。绝不能当成「无匹配」。
    case routeServiceFailed(FailureReason)
    /// 入参非法。
    case invalidInput([FieldError])

    /// 是否可重试。UI 用它决定要不要显示 Retry 按钮。
    public var isRetryable: Bool {
        switch self {
        case .routeServiceFailed: return true
        case .candidates, .noEligibleCandidate, .invalidInput: return false
        }
    }

    /// 是否代表错误。UI 用它决定要不要显示错误样式。
    /// 关键：noEligibleCandidate 返回 false —— 无匹配不是错误。
    public var isError: Bool {
        switch self {
        case .routeServiceFailed, .invalidInput: return true
        case .candidates, .noEligibleCandidate: return false
        }
    }
}

// MARK: - 字段错误

/// 字段错误的**机器可读**原因。
///
/// 领域层只描述「错在哪一类」，不描述「用哪种语言说出来」。
/// 显示文案由视图层按本枚举 + 字段名从 String Catalog 取。
///
/// 为什么不是 `message: String`（本类型的前身）：
/// 一旦领域模型持有显示文案，就等于领域层替产品决定了语言。
/// 这个项目真实发生过——`FieldError.message` 在数据层写中文、
/// 在页面层写英文，同一个错误出现三种语言，而编译器完全不管。
/// 把字段从 String 改成枚举是唯一能编译期拦住这件事的做法。
public enum FieldErrorCode: String, Equatable, Sendable, Codable, CaseIterable {
    /// 必填项为空（已按各字段规则 trim 后判空）
    case required
    /// 格式不合法（当前仅邮箱使用）
    case invalidFormat
    /// 字符数少于下限（当前仅密码：8）
    case tooShort
    /// 字符数超过上限（邮箱 254 / 密码 64 / 显示名 80）
    case tooLong
    /// UTF-8 字节数超过上限（密码 72 字节，BCrypt 的真实处理长度）
    case tooLongBytes
    /// 两次输入不一致（确认密码）
    case mismatch
    /// 邮箱已被注册（409 的逐字段投影）
    case alreadyRegistered
}

public struct FieldError: Equatable, Sendable, Codable {
    public let field: String
    public let code: FieldErrorCode
    /// 文案格式化参数（如字符上限、字节上限）。**只用于显示，不参与业务判断。**
    public let arguments: [String]

    public init(field: String, code: FieldErrorCode, arguments: [String] = []) {
        self.field = field
        self.code = code
        self.arguments = arguments
    }
}

// MARK: - 候选（推荐，无归属）
//
// 与 AcceptedOrder 是两个类型。不允许同一个类型既表示推荐又表示已分配。
// 「点击候选」不改变订单归属。

public struct MatchCandidate: Equatable, Sendable {
    public let requestId: String
    public let carrierId: String
    /// 总分。服务端给的。
    public let score: Score
    /// 绕行距离。服务端给的，只用于展示。
    public let detour: Distance
    /// 四项分项。详情页展开时用（AC-FR-06-6）。
    public let breakdown: MatchScoreBreakdown

    // MARK: 展示字段（T210 补，取自 §7.6）
    //
    // ## 为什么这些字段必须在这里，而不是让页面去「join」
    //
    //  候选卡片要显示「姓名、车牌、18 min away、96% match、RM 189」
    //  （产品 M-08-07），而接口清单里**没有** `GET /carriers/{id}` ——
    //  客户端拿不到承运方资料，**无法自行 join**。
    //
    //  所以这些字段只能由候选接口一并返回，也只能挂在候选对象上。
    //
    // ## 为什么全部是可选
    //
    //  后端可能还没按新 §7.6 补齐字段。做成可选让客户端能解码旧响应、
    //  在卡片上退化成「承运方 #3」这类兜底，而不是整条列表解不出来。
    //  强行非可选会让「后端少给一个字段」变成「整页白屏」。

    /// 承运方姓名。
    public let displayName: String?
    /// 车型，如 `Cold Van`。
    public let vehicleModel: String?
    /// 车牌，如 `WQK 8184`。线下交接认车牌，卡片必显示。
    public let plateNumber: String?
    /// 展示用百分比（0–100）。
    ///
    /// 与 `score`（0.0–1.0）并存，不由客户端换算：
    /// 谁负责四舍五入会变成扯皮，而这个数字用户会盯着看。
    public let matchPercent: Int?
    /// 该候选的报价。
    public let price: Money?
    /// 到取件点的预计分钟数，卡片显示为 `18 min away`。
    public let etaMinutes: Int?

    public init(
        requestId: String,
        carrierId: String,
        score: Score,
        detour: Distance,
        breakdown: MatchScoreBreakdown,
        displayName: String? = nil,
        vehicleModel: String? = nil,
        plateNumber: String? = nil,
        matchPercent: Int? = nil,
        price: Money? = nil,
        etaMinutes: Int? = nil
    ) {
        self.requestId = requestId
        self.carrierId = carrierId
        self.score = score
        self.detour = detour
        self.breakdown = breakdown
        self.displayName = displayName
        self.vehicleModel = vehicleModel
        self.plateNumber = plateNumber
        self.matchPercent = matchPercent
        self.price = price
        self.etaMinutes = etaMinutes
    }

    /// 时间兼容度的便捷读取。
    ///
    /// 之前它是独立字段 `timeWindowFit`，与 `breakdown.timeCompatibility` 是同一个数，
    /// 两处各存一份必然有一天不一致。现在只留 breakdown 一处。
    public var timeWindowFit: Score { breakdown.timeCompatibility }
}

// MARK: - 已接单（已归属，carrierId 非空）
//
// 与 MatchCandidate 是两个类型。carrierId 在这里是**已写入**的状态。

public struct AcceptedOrder: Equatable, Sendable {
    public let orderId: String
    public let carrierId: String
    public let senderId: String
    public let status: OrderStatus

    public init(orderId: String, carrierId: String, senderId: String, status: OrderStatus) {
        self.orderId = orderId
        self.carrierId = carrierId
        self.senderId = senderId
        self.status = status
    }

    /// 已接单的订单状态必须至少是 ACCEPTED —— 构造不出来就说明状态错位。
    public static func make(
        orderId: String,
        carrierId: String,
        senderId: String,
        status: OrderStatus
    ) -> AcceptedOrder? {
        guard status != .pending else { return nil }
        return AcceptedOrder(orderId: orderId, carrierId: carrierId, senderId: senderId, status: status)
    }
}

// MARK: - 温度能力
//
// 来源：M-06 §字段表 `temperature` Enum = COLD / FROZEN / AMBIENT。
// 承运方单选一个（M-06 AC-M06-4：选 Frozen 后 Cold 自动取消）。
//
// 为什么用「能力等级」而不是「集合包含」：车的温控能力是有序的——
// 冷冻车能运冷藏货，冷藏车运不了冷冻货。用等级比较才能表达这件事，
// 用 Set 只能是「有/没有」，会把「冷冻车可运冷藏货」判成不匹配。

public enum TemperatureClass: String, CaseIterable, Sendable, Codable {
    /// 常温。任何车都能运。
    case ambient = "AMBIENT"
    /// 冷藏。
    case cold = "COLD"
    /// 冷冻。
    case frozen = "FROZEN"

    /// 能力等级。数字越大能力越强，能覆盖的需求越多。
    var level: Int {
        switch self {
        case .ambient: 0
        case .cold:    1
        case .frozen:  2
        }
    }

    /// 这辆车能不能满足这个需求。
    ///
    /// 常温需求任何车都能满足（包括冷冻车空跑常温货）；
    /// 冷藏需求要冷藏或冷冻车；冷冻需求只能冷冻车。
    public func canSatisfy(_ need: TemperatureClass) -> Bool {
        level >= need.level
    }
}

// MARK: - 三维容量区间
//
// W14 裁定：长度 m、载重 t、体积 m³。**是区间不是单值**——承运人自己也不精确，
// 逼他填一个精确数字只会得到假数据。
//
// 单位刻意不用 kg / L：报告原文给的就是 m / t / m³，换算一次就多一次出错机会。

public struct CapacityRange: Equatable, Sendable {
    public let lengthMeters: ClosedRange<Double>
    public let loadTonnes: ClosedRange<Double>
    public let volumeCubicMeters: ClosedRange<Double>

    /// 用「松散的上下界」构造 —— **外部数据必须走这一条**。
    ///
    /// 为什么不用 `ClosedRange` 作唯一入口：`4.3...3.8` 在 Swift 里构造
    /// `ClosedRange` 的**那一刻**就崩溃了（`Range requires lowerBound <= upperBound`），
    /// 根本走不到任何校验代码。也就是说，用 ClosedRange 当入口，
    /// 「区间写反」这个错误永远轮不到你处理，直接是崩溃。
    ///
    /// 而服务端下发的 min/max 是两个独立数字，必须能在不崩的前提下判它非法。
    /// 所以真正的外部入口是下面这个接受六个 Double 的初始化器。
    public init?(
        minLength: Double, maxLength: Double,
        minLoad: Double, maxLoad: Double,
        minVolume: Double, maxVolume: Double
    ) {
        guard let length = Self.range(minLength, maxLength),
              let load = Self.range(minLoad, maxLoad),
              let volume = Self.range(minVolume, maxVolume)
        else { return nil }
        self.lengthMeters = length
        self.loadTonnes = load
        self.volumeCubicMeters = volume
    }

    /// 便捷构造：只在代码里写字面量时用（编译器已经保证 lower ≤ upper）。
    /// 校验仍然走一遍，防止 0 或负数。
    public init?(
        lengthMeters: ClosedRange<Double>,
        loadTonnes: ClosedRange<Double>,
        volumeCubicMeters: ClosedRange<Double>
    ) {
        self.init(
            minLength: lengthMeters.lowerBound, maxLength: lengthMeters.upperBound,
            minLoad: loadTonnes.lowerBound, maxLoad: loadTonnes.upperBound,
            minVolume: volumeCubicMeters.lowerBound, maxVolume: volumeCubicMeters.upperBound
        )
    }

    private static func range(_ low: Double, _ high: Double) -> ClosedRange<Double>? {
        guard low.isFinite, high.isFinite, low > 0, low <= high else { return nil }
        return low...high
    }
}

// MARK: - 货物限制
//
// 承运方声明「我愿意带什么」，寄件需求声明「我这单需要什么」。
// 用 Set 的包含关系判断：**需求是接受的子集**才能匹配。
//
// 铁律：默认不接。承运方没有明确勾选的品类，一律不匹配。
// 反过来（没勾选 = 都可以）会造成「把易碎品丢给只想带文件的人」。

public enum CargoRestriction: String, CaseIterable, Sendable, Codable {
    case fragile
    case food
    case liquid
    case chilled
    case oversized
}

// MARK: - 承运方供给
//
// 这是硬过滤的**输入**。之前这里没有这个类型，导致过滤函数只能拿到已经打好分
// 的候选去「过滤」——而分数是打分阶段的产物，用它做过滤等于没有过滤。

public struct CarrierOffer: Equatable, Sendable {
    public let carrierId: String
    /// 能带多少
    public let capacity: CapacityRange
    /// 愿意带什么（默认空集 = 只接普通货）
    public let accepts: Set<CargoRestriction>
    /// 温控能力。M-06 单车单选一个值。
    public let temperature: TemperatureClass
    /// 按自己的路线，到达取件地的时间。路线服务给的，不是我们算的。
    public let pickupArrival: Date
    /// 绕行距离。路线服务给的，只用于展示（「+1.2 km」）。
    public let detour: Distance

    public init(
        carrierId: String,
        capacity: CapacityRange,
        accepts: Set<CargoRestriction>,
        temperature: TemperatureClass,
        pickupArrival: Date,
        detour: Distance
    ) {
        self.carrierId = carrierId
        self.capacity = capacity
        self.accepts = accepts
        self.temperature = temperature
        self.pickupArrival = pickupArrival
        self.detour = detour
    }
}

// MARK: - 寄件需求
//
// 硬过滤的另一个输入。注意这里只有「货要什么」，没有「谁寄的」——
// 身份由服务端从 JWT 派生，客户端不参与。

public struct DeliveryDemand: Equatable, Sendable {
    public let requestId: String
    public let lengthMeters: Double
    public let loadTonnes: Double
    public let volumeCubicMeters: Double
    /// 这单**需要**承运方接受的品类。空集 = 普通货，谁都能带。
    public let requires: Set<CargoRestriction>
    /// 这单需要的温控等级。默认 `.ambient`。
    public let needsTemperature: TemperatureClass
    /// 寄件方要求的取件时间窗
    public let pickupWindow: DateInterval

    public init?(
        requestId: String,
        lengthMeters: Double,
        loadTonnes: Double,
        volumeCubicMeters: Double,
        requires: Set<CargoRestriction>,
        needsTemperature: TemperatureClass = .ambient,
        pickupWindow: DateInterval
    ) {
        // 三个尺寸都必须为正。0 或负数意味着上游算错了，不能当成「很小的货」放过去。
        guard lengthMeters > 0, loadTonnes > 0, volumeCubicMeters > 0,
              lengthMeters.isFinite, loadTonnes.isFinite, volumeCubicMeters.isFinite
        else { return nil }
        // 时间窗必须为正长度，空窗等于永远不会匹配，要当成非法输入而不是「无候选」
        guard pickupWindow.duration > 0 else { return nil }

        self.requestId = requestId
        self.lengthMeters = lengthMeters
        self.loadTonnes = loadTonnes
        self.volumeCubicMeters = volumeCubicMeters
        self.requires = requires
        self.needsTemperature = needsTemperature
        self.pickupWindow = pickupWindow
    }
}

// MARK: - 淘汰原因
//
// 为什么要单独给原因：UI 要回答用户「为什么这辆车没推荐给我」。
// 只返回一个被过滤后的数组，产品侧就只能写「暂无匹配」——
// 而用户真正需要知道的是「你的货太大」还是「没有车愿意带易碎品」。

public enum RejectReason: String, CaseIterable, Sendable {
    /// 尺寸超过承运方容量（长 / 重 / 体积任一）
    case capacityExceeded
    /// 承运方温控能力不满足这单要求
    case temperatureUnsupported
    /// 承运方不接受这单需要的某个品类
    case restrictionNotAccepted
    /// 承运方到达时间不在取件窗内
    case timeWindowMissed
}

// MARK: - 硬过滤
//
// 「容量不够的车不可能被推荐」的保证分两层：
//
// 1. **类型层**：打分函数只接受 `HardFiltered`，而 `HardFiltered` 的 init 是
//    `fileprivate`——只有本文件的 `HardFilter.evaluate` 造得出来。
//    任何绕过过滤直接打分的行为在编译期就不成立。
//
// 2. **逻辑层**：`evaluate` 真的执行三条规则（容量 / 品类 / 时间窗），
//    而不是拿分数当过滤条件。
//
// 为什么第 2 层必须写清楚：这一版之前，注释写的是「容量、货物限制、时间窗」，
// 代码只有一句 `filter { $0.score >= minimumScore }`，测试名却叫
// `testHardFilterMustRunBeforeScoring`。**任何人翻报告都会以为这条测过了。**
// 这是形式测试的典型形态：名字描述规范，断言只验证实现碰巧做到的那一点点。

public struct HardFiltered: Equatable, Sendable {
    public let demand: DeliveryDemand
    public let offer: CarrierOffer

    fileprivate init(demand: DeliveryDemand, offer: CarrierOffer) {
        self.demand = demand
        self.offer = offer
    }

    public var carrierId: String { offer.carrierId }
    public var requestId: String { demand.requestId }
}

public enum HardFilter {

    /// 三条规则依次判定，任一不满足即淘汰。
    public static func evaluate(
        demand: DeliveryDemand,
        offers: [CarrierOffer]
    ) -> [HardFiltered] {
        offers.compactMap { offer in
            guard rejectReason(demand: demand, offer: offer) == nil else { return nil }
            return HardFiltered(demand: demand, offer: offer)
        }
    }

    /// 判定单对（需求, 供给）为什么被淘汰；通过返回 nil。
    ///
    /// 顺序固定：容量 → 品类 → 时间窗。
    /// 固定顺序是为了让「多个条件同时不满足」时返回稳定的原因，便于断言与展示。
    public static func rejectReason(
        demand: DeliveryDemand,
        offer: CarrierOffer
    ) -> RejectReason? {
        if !capacityFits(demand: demand, offer: offer) { return .capacityExceeded }
        if !temperatureFits(demand: demand, offer: offer) { return .temperatureUnsupported }
        if !restrictionsFit(demand: demand, offer: offer) { return .restrictionNotAccepted }
        if !timeWindowFits(demand: demand, offer: offer) { return .timeWindowMissed }
        return nil
    }

    // MARK: 规则 1：容量

    /// 三个维度都要放得下。
    ///
    /// 比的是承运方区间的**上界**：他说能带 1.5–2.0 t，那 2.0 t 的货就是能带。
    /// 下界是他的「最小承载」，不影响能不能装下这一单。
    public static func capacityFits(demand: DeliveryDemand, offer: CarrierOffer) -> Bool {
        let c = offer.capacity
        return demand.lengthMeters <= c.lengthMeters.upperBound
            && demand.loadTonnes <= c.loadTonnes.upperBound
            && demand.volumeCubicMeters <= c.volumeCubicMeters.upperBound
    }

    // MARK: 规则 2：温度

    /// 温控能力必须够。
    ///
    /// 常温需求任何车都能满足；冷藏需求要冷藏或冷冻车；冷冻需求只能冷冻车。
    /// 等级比较而不是「相等」——冷冻车空跑常温货是正常业务，不该被判不匹配。
    public static func temperatureFits(demand: DeliveryDemand, offer: CarrierOffer) -> Bool {
        offer.temperature.canSatisfy(demand.needsTemperature)
    }

    // MARK: 规则 3：货物限制

    /// 需求需要的品类，必须**全部**被承运方接受。
    ///
    /// 默认拒绝：承运方没勾的品类一律不匹配。
    /// 反过来（没勾 = 都行）会把易碎品丢给只想带文件的人。
    public static func restrictionsFit(demand: DeliveryDemand, offer: CarrierOffer) -> Bool {
        demand.requires.isSubset(of: offer.accepts)
    }

    // MARK: 规则 4：时间窗

    /// 承运方到达取件地的时间必须落在寄件方的取件窗内。
    ///
    /// 是「到达时间」不是「出发时间」——用户关心的是货什么时候被拿走。
    public static func timeWindowFits(demand: DeliveryDemand, offer: CarrierOffer) -> Bool {
        demand.pickupWindow.contains(offer.pickupArrival)
    }
}

// MARK: - 打分
//
// ═══════════════════════════════════════════════════════════════════════════
// 客户端**不计算**匹配分。
// ═══════════════════════════════════════════════════════════════════════════
//
// 依据三条，都是硬依据不是偏好：
//
// 1. BACKEND-SPEC：「不存在 `POST /match`——匹配由服务端在创建请求后自动触发」。
//    匹配本身在服务端跑，分数不是客户端算出来的。
// 2. PRD AC-NFR-08-1：权重 0.40/0.30/0.30 **不得硬编码在客户端**。
// 3. DOMAIN-SKELETON §4.3：「客户端只负责展示服务端算出的分数」。
//
// 所以这一版把之前的 `MatchScorer`（客户端自己加权求和）删掉了。
// 它当时看起来能用，实际上是把服务端的规则复制一份到客户端——
// 一旦服务端调权重，两边结论不一致，用户会看到「推荐了但分数很低」这种矛盾。
//
// 客户端只做两件事：
//   · 排序（按服务端给的总分）
//   · 按最低分阈值筛掉（阈值也是服务端下发的）

/// 服务端给出的一组分项分数。客户端只展示，不参与计算。
///
/// 对应 PRD AC-FR-06-6：详情页可展开看到「路线 / 容量 / 时间 / 绕路惩罚」
/// 四项数值与总分。所以这四个分量必须能原样带回来。
public struct MatchScoreBreakdown: Equatable, Sendable {
    public let routeSimilarity: Score
    public let capacityMatch: Score
    public let timeCompatibility: Score
    /// 绕路惩罚。M-08 §字段表：由**后端**给出，客户端不推算。
    public let detourPenalty: Score
    /// 加权后的总分
    public let total: Score

    public init(
        routeSimilarity: Score,
        capacityMatch: Score,
        timeCompatibility: Score,
        detourPenalty: Score,
        total: Score
    ) {
        self.routeSimilarity = routeSimilarity
        self.capacityMatch = capacityMatch
        self.timeCompatibility = timeCompatibility
        self.detourPenalty = detourPenalty
        self.total = total
    }
}

public enum MatchScorer {

    /// 按总分降序排列，并筛掉低于阈值的。
    ///
    /// 阈值（minimumScore）与权重一样由服务端下发，客户端不得自己定一个。
    /// 传 nil 表示不设阈值——服务端已经筛过的情况。
    public static func rank(
        scored: [MatchCandidate],
        minimumScore: Score? = nil
    ) -> [MatchCandidate] {
        scored
            .filter { candidate in
                guard let minimum = minimumScore else { return true }
                return candidate.score >= minimum
            }
            .sorted { $0.score > $1.score }
    }
}
