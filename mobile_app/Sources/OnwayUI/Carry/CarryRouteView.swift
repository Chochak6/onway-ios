// OnwayUI —— 承运② 地址（发布承运路线第二步，`/carry/route/places`）
//
// T481 四步化：①运力（车）→ ②地址（本文件，现 CarryRouteContent 只留地址区）
// → ③时间（同文件 CarryTimeView，调 T478 TimeModeContent role:.carry）→ ④复核。
// 时间与容量已迁出本页（时间见 CarryTimeView，容量见 CarryCapacityView 只读回显）。
//
// 来源：
// - docs/design/SCREENS.md §C1（430 行起）
// - docs/design/IA-FLOW.md §4.2（C 组主流程）/ §5.3（C1 的入口出口与禁止项）
// - docs/design/STATE-MATRIX.md §C1（S0/S1/S2/S3/S4/S5）
//
// ─────────────────────────────────────────────────────────────────
// 本期没有 MapKit（M-03 未做）—— 这不是遗漏，是刻意的
// ─────────────────────────────────────────────────────────────────
// SCREENS C1 写的是「静态地图预览 + 两处地名 TextField」。地图那一块依赖 M-03，
// 未做；STATE-MATRIX 的 S4/S5 也写明「地图不可用 → 手输兜底」「定位权限拒 → 手输提示」。
// 所以本页直接落在**兜底形态**上：没有地图区、没有定位、没有地址联想，
// 地址完全手输。**不 import MapKit，不引入任何地图依赖。**
//
// 将来 M-03 做完时接的是「地图区 + 手输兜底」两条路，本文件的 `CarryRouteDraft`
// 与 `CarryRouteValidation` 一行都不用改 —— 只是多一个入口把坐标写进 draft。
//
// ─────────────────────────────────────────────────────────────────
// 为什么「未填的地址 / 未选的时间」不塞进 AddressInputRow / AppDatePicker
// ─────────────────────────────────────────────────────────────────
// 这两个原语都只能显示**已有的值**，表达不了「未选」。若给它们塞一个假默认值，
// 再在旁边提示「请先选择」，界面就自相矛盾：上面明明写着时间、下面却说没选。
// B1（T163）踩过这个坑——「Picker 显示已选、提示却说请先选择类型」，
// 用户会以为界面坏了。
//
// 所以未填态是对应字段的**动作按钮**（`Select departure` 之类），填上之后才换成
// 真控件。状态用 `Date?` / 空串表达，`CarryRouteValidation` 接受可选值，
// 单元测试能直接构造「空」这一态而不需要渲染界面。
//
// ─────────────────────────────────────────────────────────────────
// 地址手输放在底部抽屉里
// ─────────────────────────────────────────────────────────────────
// IA-FLOW §2.2 把「时间选择器」明确列为模态；地址编辑同理——抽屉关闭后回到本页
// 原滚动位置。抽屉里才出现真正的输入框：页面主屏不写 TextField（门禁 G-14），
// 地址行本身是只读展示 + 点击动作（`AddressInputRow` 的设计如此）。
//
// 本文件**不得**出现：AppScreen 之外的滚动容器、裸 Button / TextField、
// Color(...) / Font.system(size:)、裸数值间距、sender / carrier 身份名词。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 草稿

/// C1 表单的原始输入。全部是**未解析的字符串 / 可选日期**。
///
/// 为什么不在这里就解析成 Int：用户输入到一半（`"3"` 或空）也要能显示、能回填；
/// 解析只在校验与提交时做。与 `ParcelDimensions` 同一切取。
/// - `Hashable`（T456）：它现在是 `HomeRoute.carryRoute` 的关联值，
///   而路由 `path` 是 `[HomeRoute]`，元素必须 `Hashable`。
///   字段全是 String/Date?，合成实现即可，不需要手写。
public struct CarryRouteDraft: Equatable, Hashable, Sendable {

    /// 起点地址原文。空串表示未填。
    public var origin: String
    /// 起点坐标。经地图选点或搜索回填时存下；手输文字时为 `nil`。
    ///
    /// 为什么要单独存：文字地址只够给人看，`POST /routes`
    /// 要的是经纬度（`RouteDraft.origin: GeoPoint`）。
    /// 坐标缺失时发布必须拦下、让用户用地图重新选点，
    /// 不许拿「0,0」或猜测坐标冒充（项目铁律：不能用 0 代表失败）。
    public var originPoint: GeoPoint?
    /// 终点地址原文。空串表示未填。
    public var destination: String
    /// 终点坐标，口径同 `originPoint`。
    public var destinationPoint: GeoPoint?
    /// 出发时间。`nil` 表示未选——**不用「一个默认时刻」冒充已选**。
    public var departure: Date?
    /// 到达时间。`nil` 表示未选。
    public var arrival: Date?
    /// 可载重量原文（kg）。空串表示未填。
    public var capacityWeight: String
    /// 可载空间原文（L）。空串表示未填。
    public var capacityVolume: String

    public init(
        origin: String = "",
        originPoint: GeoPoint? = nil,
        destination: String = "",
        destinationPoint: GeoPoint? = nil,
        departure: Date? = nil,
        arrival: Date? = nil,
        capacityWeight: String = "",
        capacityVolume: String = ""
    ) {
        self.origin = origin
        self.originPoint = originPoint
        self.destination = destination
        self.destinationPoint = destinationPoint
        self.departure = departure
        self.arrival = arrival
        self.capacityWeight = capacityWeight
        self.capacityVolume = capacityVolume
    }

    /// Hashable 只按文字/时间字段哈希。
    ///
    /// 坐标是发布时才用的附加信息（`GeoPoint` 只有 Equatable 没有
    /// Hashable），不参与导航去重；把它加进哈希要么改 Domain 类型，
    /// 要么用可选字段参与——这里只哈希导航关心的几项即可。
    public func hash(into hasher: inout Hasher) {
        hasher.combine(origin)
        hasher.combine(destination)
        hasher.combine(departure)
        hasher.combine(arrival)
        hasher.combine(capacityWeight)
        hasher.combine(capacityVolume)
    }
}

// MARK: - 阻塞原因

/// 「下一步」为什么不可点。
///
/// SCREENS §2.6 的 Disabled 一行明确要求「`.disabled(true)` + 必须有非颜色提示」。
/// 只把按钮变灰等于让用户自己猜哪里没填，色觉障碍用户甚至看不出变灰了。
///
/// 只报**一个**（按字段顺序取第一个）：同时列出四条「你还没填完」等于把表单
/// 变成一张错误清单，用户反而不知道先改哪个。与 `ParcelStepBlocker` 同一取舍。
public enum CarryRouteBlocker: Equatable, Sendable, CaseIterable {

    case originMissing
    case destinationMissing
    case departureMissing
    case arrivalMissing
    case arrivalBeforeDeparture

    /// 提示文案的 L10n key。
    public var messageKey: String {
        switch self {
        case .originMissing:          return "carry.route.blocker.origin"
        case .destinationMissing:     return "carry.route.blocker.destination"
        case .departureMissing:       return "carry.route.blocker.departure"
        case .arrivalMissing:         return "carry.route.blocker.arrival"
        case .arrivalBeforeDeparture: return "carry.route.blocker.arrivalBeforeDeparture"
        }
    }
}

// MARK: - 容量错误

/// 容量数字输入的两种不合格情形。
///
/// 为什么不复用 `FieldError`：它的 `tooShort` 文案是「至少需要 %@ 个字符」——
/// 对数字字段是错的话。容量要的是「必须大于 0」与「最多 N」两句独立的说法，
/// 塞进字符数语义只会让用户更糊涂。
public enum CarryCapacityIssue: Equatable, Sendable {

    /// 不是数字，或 ≤ 0
    case notPositive
    /// 超过上限
    case exceedsLimit(limit: Int)

    /// 提示文案的 L10n key。
    public var messageKey: String {
        switch self {
        case .notPositive:  return "carry.route.capacity.notPositive"
        case .exceedsLimit: return "carry.route.capacity.exceedsLimit"
        }
    }

    /// 格式化参数（只有 `exceedsLimit` 需要）。
    public var arguments: [CVarArg] {
        switch self {
        case .notPositive:            return []
        case .exceedsLimit(let limit): return [limit]
        }
    }
}

// MARK: - 校验

/// C1 六个字段的校验。**纯函数，不 import SwiftUI、不碰本地化。**
///
/// 本地化映射留在视图层（与 `FieldErrorText` 同一条规矩）：校验只回答
/// 「能不能用」，不该知道当前语言是哪一种。
public enum CarryRouteValidation {

    // MARK: 上限
    //
    // 这两个数字是**契约约束**，不是风格偏好。SCREENS C2 的禁止项要求
    // 「容量无单位说明不得放行」，反过来也成立：单位有了，就得有个上限，
    // 否则用户填 999999 只会被服务端 400 拒掉。上限取「一辆家用车顺路带货」的
    // 现实可达量级，与 `ParcelValidation` 的重量上限取同一口径。

    public static let weightMaxKilograms = 2000
    public static let volumeMaxLitres = 20000

    // MARK: 地址

    /// 地址是否「算填了」。只 trim 判空，不做格式校验——
    /// 本期地址是纯手输文本，没有任何可校验的结构（没有坐标、没有行政区划）。
    public static func isAddressFilled(_ raw: String) -> Bool {
        !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: 时间

    /// 到达是否早于出发。
    ///
    /// SCREENS C1 禁止项：「到达早于出发前端即拦」。相等**不算**早于——
    /// 同一时刻出发并到达是合法的（极短程）。
    ///
    /// 任一时间为 `nil` 时返回 false：那不是「顺序错」，是「还没填」，
    /// 由对应的 `xxxMissing` 分支报。两件事混在一起会让提示文案说错话。
    public static func isArrivalBeforeDeparture(_ draft: CarryRouteDraft) -> Bool {
        guard let departure = draft.departure, let arrival = draft.arrival else {
            return false
        }
        return arrival < departure
    }

    // MARK: 容量

    /// 解析容量输入。
    ///
    /// 空串返回 `nil`（**未填不是错**，容量在 C1 不是必填）；
    /// 非空但不合法返回对应的 issue。
    ///
    /// 与 `ParcelValidation.parseInt` 的差别：那里把「空」和「非法」都归成
    /// `nil`，因为 B1 的重量必填。这里必须区分，所以外层用可选表达「没问题」，
    /// 内层 issue 表达「有问题」。
    public static func capacityIssue(_ raw: String, isWeight: Bool) -> CarryCapacityIssue? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let value = Int(trimmed), value > 0 else { return .notPositive }
        let limit = isWeight ? weightMaxKilograms : volumeMaxLitres
        guard value <= limit else { return .exceedsLimit(limit: limit) }
        return nil
    }

    // MARK: 整体

    /// 第一个阻塞原因。全部合法时返回 `nil`（按钮可点）。
    public static func firstBlocker(for draft: CarryRouteDraft) -> CarryRouteBlocker? {
        if !isAddressFilled(draft.origin) { return .originMissing }
        if !isAddressFilled(draft.destination) { return .destinationMissing }
        if draft.departure == nil { return .departureMissing }
        if draft.arrival == nil { return .arrivalMissing }
        if isArrivalBeforeDeparture(draft) { return .arrivalBeforeDeparture }
        return nil
    }

    /// 地址步是否合法（T481）：只查两处地址是否填了。
    /// 时间在第 3 步独立校验（`SendTimeDraft.validate()`），容量在第 1 步只读回显。
    public static func isAddressStepValid(_ draft: CarryRouteDraft) -> Bool {
        isAddressFilled(draft.origin) && isAddressFilled(draft.destination)
    }

    /// 地址步的第一个阻塞原因（T481）。
    public static func firstAddressBlocker(for draft: CarryRouteDraft) -> CarryRouteBlocker? {
        if !isAddressFilled(draft.origin) { return .originMissing }
        if !isAddressFilled(draft.destination) { return .destinationMissing }
        return nil
    }

    /// 当前步是否合法（决定「下一步」按钮是否可用）。
    ///
    /// T481 后等同地址步校验；保留全量版 `firstBlocker` 供复核兼容读取。
    public static func isStepValid(_ draft: CarryRouteDraft) -> Bool {
        isAddressStepValid(draft)
    }
}

// MARK: - 文案（唯一来源）

/// C1 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
///
/// 与 `HomeCopy` 同一取舍：文案集中一处，测试能整份比对「不含身份名词」。
public enum CarryRouteCopy {

    public static var title: String { L10n.text("carry.route.title") }

    /// 「在地图上选路线」。M-03：地图是路线的另一种填法，与手工输入并存。
    public static var pickOnMap: String { L10n.text("carry.route.pickOnMap") }
    /// 副标题里的「Step 1 of 3」。步数由 `AppStepBar` 视觉呈现，
    /// 但读屏用户看不到那几根细条，所以标题下方必须有一句文字说明。
    public static var subtitle: String { L10n.text("carry.route.subtitle") }
    public static var routeTitle: String { L10n.text("carry.route.title") }

    // MARK: 起点 / 终点

    public static var originLabel: String { L10n.text("carry.route.origin.label") }
    public static var originPlaceholder: String { L10n.text("carry.route.origin.placeholder") }
    public static var originHint: String { L10n.text("carry.route.origin.hint") }
    /// 已填地址时的副标题（T456）：告诉用户这行可点进去改，而不是再喊「请输入」。
    public static var originEditHint: String { L10n.text("carry.route.origin.edit") }

    public static var destinationLabel: String { L10n.text("carry.route.destination.label") }
    public static var destinationPlaceholder: String {
        L10n.text("carry.route.destination.placeholder")
    }
    public static var destinationHint: String { L10n.text("carry.route.destination.hint") }
    public static var destinationEditHint: String { L10n.text("carry.route.destination.edit") }

    public static var addressRequired: String { L10n.text("carry.route.address.required") }

    // MARK: 地址抽屉

    public static var addressSheetTitle: String { L10n.text("carry.route.address.title") }
    public static var addressSheetPlaceholder: String {
        L10n.text("carry.route.address.placeholder")
    }
    public static var confirmTitle: String { L10n.text("carry.route.confirm") }

    // MARK: 出行时间

    public static var departureLabel: String { L10n.text("carry.route.departure.label") }
    public static var departureSelect: String { L10n.text("carry.route.departure.select") }
    public static var arrivalLabel: String { L10n.text("carry.route.arrival.label") }
    public static var arrivalSelect: String { L10n.text("carry.route.arrival.select") }
    public static var arrivalBeforeDeparture: String {
        L10n.text("carry.route.error.arrivalBeforeDeparture")
    }

    /// 时间展开区的取消（T451）：清临时值回未选，与确认并排。
    public static var timeCancelTitle: String { L10n.text("carry.route.time.cancel") }

    // MARK: 容量

    public static var capacityWeightLabel: String {
        L10n.text("carry.route.capacity.weight.label")
    }
    public static var capacityVolumeLabel: String {
        L10n.text("carry.route.capacity.volume.label")
    }
    public static var kilogramUnit: String { L10n.text("carry.route.unit.kg") }
    public static var litreUnit: String { L10n.text("carry.route.unit.litre") }

    // MARK: 底部

    public static var nextTitle: String { L10n.text("carry.route.next") }

    /// 本页所有可见文案。渲染顺序即清单顺序。
    ///
    /// 供测试逐一断言「不含身份字样」。新增文案必须同时加进来，
    /// 否则那条断言就有漏网的位置。
    public static var allStrings: [String] {
        [
            title, subtitle,
            originLabel, originPlaceholder, originHint, originEditHint,
            destinationLabel, destinationPlaceholder, destinationHint, destinationEditHint,
            addressRequired, addressSheetTitle, addressSheetPlaceholder, confirmTitle,
            departureLabel, departureSelect, arrivalLabel, arrivalSelect,
            arrivalBeforeDeparture, timeCancelTitle,
            capacityWeightLabel, capacityVolumeLabel, kilogramUnit, litreUnit,
            nextTitle,
        ]
    }

    /// 出现即违规的身份语义片段（大小写不敏感）。
    ///
    /// 与 `HomeCopy.forbiddenIdentityPhrases` 同一份理由：「同一个 User 账号的两种
    /// 工作流，不是账号属性」（IA-FLOW §3.1）。中文侧允许「承运」作为业务关系名词
    /// （本页标题里就有），禁止的是把它当**人的称呼**用。
    public static let forbiddenIdentityPhrases: [String] = [
        "sender", "carrier",
        "切换身份", "切换模式", "当前身份", "当前模式",
        "你好承运方", "你好，承运方", "承运方",
    ]
}

// MARK: - 编辑目标

/// 当前正在编辑哪个字段。
///
/// 用一个枚举 + 一个 `@State` 驱动四个抽屉，而不是四个独立 `Bool`：
/// 四个 Bool 允许同时为 true，而「同时编辑起点和终点」不是合法状态。
/// 枚举让「同时打开两个」在类型上就不存在。
public enum CarryEditTarget: String, Equatable, Identifiable, CaseIterable {

    case origin
    case destination
    case departure
    case arrival

    public var id: String { rawValue }

    public var sheetTitle: String {
        switch self {
        case .origin:      return CarryRouteCopy.originPlaceholder
        case .destination: return CarryRouteCopy.destinationPlaceholder
        case .departure:   return CarryRouteCopy.departureLabel
        case .arrival:     return CarryRouteCopy.arrivalLabel
        }
    }

    /// 抽屉里输入框 / 选择器的标签。
    public var fieldLabel: String {
        switch self {
        case .origin:      return CarryRouteCopy.originLabel
        case .destination: return CarryRouteCopy.destinationLabel
        case .departure:   return CarryRouteCopy.departureLabel
        case .arrival:     return CarryRouteCopy.arrivalLabel
        }
    }

    /// 是否是地址类（决定抽屉里放输入框还是日期选择器）。
    public var isAddress: Bool {
        switch self {
        case .origin, .destination: return true
        case .departure, .arrival:  return false
        }
    }
}

// MARK: - 内容层

/// C1 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
///
/// 为什么拆：`AppScreen` 内部是 ScrollView 家族，`ImageRenderer` 没有滚动宿主，
/// 整页渲染只剩背景 → 拿不到像素基线（G-16 判 0 张）。内容层是普通 VStack，
/// 可以离屏渲染，所以基线拍的是它。
public struct CarryRouteContent: View {

    // MARK: 状态

    /// 表单草稿。整体一个 Binding 而不是六个散字段：
    /// 校验函数吃的是这个结构，视图与校验共用同一份形状，不会漏字段。
    /// 状态由外壳持有（T609）：Next 要进 AppScreen 的 footer 底栏，
    /// 外壳必须能读到同一份草稿算启用态——两处各存一份的话，footer 的
    /// 按钮启用态与内容层的行内错误会互相矛盾（照 B1 #215 的提升口径）。
    @Binding private var draft: CarryRouteDraft

    /// 是否已经尝试点过「下一步」（外壳持有，T609）。
    ///
    /// 用途：必填提示不能一进页面就红一片——用户还没动手，先被指责一遍。
    /// 点了按钮之后才展示行内错误。
    @Binding private var hasAttemptedNext: Bool

    /// 正在用地图选哪一个地址字段；`nil` = 地图没开。
    ///
    /// 逐字段进地图（T390）：两个地址行各有一个地图键，点哪个就只回填哪个，
    /// 不再有「在地图上选路线」一次填两个的独立入口。
    @State private var mapTarget: CarryEditTarget?

    /// 正在用搜索面板选哪个地址字段（T410）。点地址行开面板（与 B2 同一个
    /// `AddressSearchPanel`），选中即回填单字段并关页；纯手打兜底仅搜索失败时
    /// 由面板自己露出（与 B2 同契约），不再有无联想的纯输入框抽屉（P0-3）。
    @State private var searchingTarget: CarryEditTarget?


    // MARK: 依赖

    /// 定位能力（M-03-02：定位是地图选点的主功能）。
    private let locationProvider: LocationProviding

    /// - Parameters:
    ///   - draft: 表单草稿（外壳持有，T609）。
    ///   - hasAttemptedNext: 是否点过 Next（外壳持有，T609）。
    // Next 与 onNext 不在本层（T609）：按钮进了外壳 footer，回调由外壳持有。
    public init(
        draft: Binding<CarryRouteDraft>,
        hasAttemptedNext: Binding<Bool> = .constant(false),
        locationProvider: LocationProviding = PreviewLocationProvider()
    ) {
        self._draft = draft
        self._hasAttemptedNext = hasAttemptedNext
        self.locationProvider = locationProvider
    }

    /// 无状态便利 init（T609 保留）：快照与预览沿用 `initialDraft:` 口径。
    ///
    /// - Parameter initialDraft: 初始草稿。默认全空（真实入口路径）；
    ///   快照测试传预填值，以便拍到「已选」形态的时间控件与已填地址行。
    public init(
        initialDraft: CarryRouteDraft = CarryRouteDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider()
    ) {
        self.init(
            draft: .constant(initialDraft),
            locationProvider: locationProvider
        )
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppStepBar(current: 3, total: 5)

            // T481 四步化后本步只收地址：时间独立在第 3 步（CarryTimeView，
            // 调用 T478 的 TimeModeContent），容量在第 1 步只读回显。
            // 本步校验只回答「两处地址都填了没有」，不碰时间与容量。
            addressSection

            // Next 在外壳 footer（T609），不在内容流。
            blockerHint
        }
        // T481：本步无真输入框（地址走搜索面板），不再需要点空白收键盘手势。
        .sheet(item: $mapTarget) { target in
            mapSheet(target: target)
        }
        .presentationCornerRadius(AppRadius.sheet)
        .sheet(item: $searchingTarget) { target in
            AddressSearchPanel(
                copy: carrySearchPanelCopy(for: target),
                initialQuery: target == .origin ? draft.origin : draft.destination,
                onPick: { result in
                    applySearchResult(result, to: target)
                    searchingTarget = nil
                },
                onCancel: { searchingTarget = nil }
            )
        }
        .presentationCornerRadius(AppRadius.sheet)
    }

    // MARK: - 地图选点（M-03，逐字段）

    /// 逐字段地图页（T410）：走 MapPicker 单字段入口。
    ///
    /// 旧写法（审计 P0-2）是开双点地图只取一点、另一点丢弃——用户在地图上
    /// 明明选了两个点，回来只认一个。现在锁定字段进单字段模式：只渲染该行、
    /// 落点不切角色、确认只需该点，另一字段在本页不出现，不存在可丢弃的点。
    private func mapSheet(target: CarryEditTarget) -> some View {
        VStack(spacing: 0) {
            Text(mapTitle(for: target))
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.vertical, AppSpacing.md)
                .background(AppColor.surface)

            MapPickerView(
                locationProvider: locationProvider,
                lockedRole: target == .origin ? .pickup : .dropoff,
                onConfirmSingle: { point in
                    applyMapPoint(point, to: target)
                    mapTarget = nil
                },
                onBack: {
                    mapTarget = nil
                }
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }

    /// 地图页标题：From 进写 Pickup，To 进写 Drop-off（卡面验收 4）。
    private func mapTitle(for target: CarryEditTarget) -> String {
        switch target {
        case .origin: return CarryRouteCopy.originLabel
        case .destination: return CarryRouteCopy.destinationLabel
        case .departure, .arrival: return CarryRouteCopy.routeTitle
        }
    }

    /// 只回填目标字段：单字段入口保证这个点就是 target 的字段（T410），
    /// 不再需要按角色从两个点里挑一个。
    private func applyMapPoint(_ point: MapPickerPoint, to target: CarryEditTarget) {
        switch target {
        case .origin:
            draft.origin = point.placeNameText
            draft.originPoint = point.coordinate
        case .destination:
            draft.destination = point.placeNameText
            draft.destinationPoint = point.coordinate
        case .departure, .arrival: break
        }
    }

    // MARK: - 起终点

    private var addressSection: some View {
        // 两行之间不画交换按钮：SCREENS C1 的组件清单里没有它
        // （B2 才有 `arrow.up.arrow.down`）。少一个可点目标，
        // 也是少一个「点了没反应」的位置。
        //
        // V3 版式对齐 B2 单大卡（T422）：外层一张 CardContainer，
        // 内含 pickup 行 / AppFormDivider / dropoff 行。行走共享组件内嵌形态
        // （不自带底/描边），地图 accessory 与主体点击热区布局原样保留。
        CardContainer {
            VStack(spacing: 0) {
                addressRow(kind: .pickup, target: .origin)
                AppFormDivider()
                addressRow(kind: .dropoff, target: .destination)
            }
        }
    }

    private func addressRow(kind: AddressKind, target: CarryEditTarget) -> some View {
        let text = target == .origin ? draft.origin : draft.destination
        let filled = CarryRouteValidation.isAddressFilled(text)

        // error 态只在**点过下一步**且仍未填、且它正是第一个阻塞项时出现——
        // 与 `hasAttemptedNext` 的门控一致，不预先指责用户。
        let showsError = hasAttemptedNext && !filled && isBlockerField(target)

        return AddressInputRow(
            kind: kind,
            title: filled ? text : placeholder(for: target),
            // 副标题必须看 filled（T456 修 bug）：已填地址却还喊「请输入」，
            // 用户会以为回填失败。错误态优先级不变（错误 > 编辑态 > 占位提示）。
            subtitle: showsError
                ? CarryRouteCopy.addressRequired
                : (filled ? editHint(for: target) : hint(for: target)),
            state: showsError ? .error : (filled ? .filled : .placeholder),
            onTap: { searchingTarget = target },
            presentation: .embedded,
            accessory: {
                mapAccessory(for: target)
            }
        )
    }

    /// 地图键（T390 ②）：挂在地址行 accessory 槽，点击只打开地图、不触发整行编辑抽屉
    /// —— 不冒泡靠 AddressInputRow 的布局（手势只加在主体区域，见该文件头）。
    ///
    /// 无 AppIcon.map 常量，按约定用系统 SF Symbol "map"；图标键走 onTapGesture
    /// 是仓内既有范式（HomeContent / OrderProgressView 同一做法），AppButton 是
    /// 全宽标题按钮、画不出图标键。触控区 44pt（AppTouchTarget.minimum）。
    /// T804：三处图标键统一改走 `AppPlainButton`（原生 Button + `.plain`），语义由系统给。
    private func mapAccessory(for target: CarryEditTarget) -> some View {
        AppPlainButton(action: { mapTarget = target }) {
            Image(systemName: "map")
                .font(AppFont.body)
                .foregroundStyle(AppColor.primary)
                .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(mapTitle(for: target))
    }

    private func placeholder(for target: CarryEditTarget) -> String {
        switch target {
        case .destination: return CarryRouteCopy.destinationPlaceholder
        default:           return CarryRouteCopy.originPlaceholder
        }
    }

    /// 已填地址时的副标题：告诉用户这行可以点进去改，而不是再喊一次「请输入」。
    private func editHint(for target: CarryEditTarget) -> String {
        switch target {
        case .destination: return CarryRouteCopy.destinationEditHint
        case .departure, .arrival: return CarryRouteCopy.routeTitle
        default:           return CarryRouteCopy.originEditHint
        }
    }

    private func hint(for target: CarryEditTarget) -> String {
        switch target {
        case .destination: return CarryRouteCopy.destinationHint
        default:           return CarryRouteCopy.originHint
        }
    }

    /// 该目标当前是否正是「第一个阻塞项」。
    ///
    /// 只给第一个阻塞项红框：同时给起点和终点都画红框，用户要先自己判断
    /// 「先改哪个」——而 `firstBlocker` 已经算出来了，界面照它画即可。
    private func isBlockerField(_ target: CarryEditTarget) -> Bool {
        guard let blocker = CarryRouteValidation.firstBlocker(for: draft) else {
            return false
        }
        switch (target, blocker) {
        case (.origin, .originMissing):           return true
        case (.destination, .destinationMissing): return true
        default:                                  return false
        }
    }

    // 底部按钮已迁外壳 footer（T609）：启用态 `isAddressStepValid(draft)`
    // 与 guard 都在外壳算，本层只留 blockerHint（读同一份 hasAttemptedNext）。

    /// 按钮不可点时的**非颜色提示**。
    ///
    /// SCREENS §2.6 Disabled 一行要求「`.disabled(true)` + 必须有非颜色提示」。
    /// 只在还没点过按钮时显示：点过之后行内错误已经把每一项都说清了，
    /// 再挂一条笼统提示是重复噪音。
    @ViewBuilder
    private var blockerHint: some View {
        if !hasAttemptedNext,
           let blocker = CarryRouteValidation.firstAddressBlocker(for: draft) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Image(systemName: AppIcon.Field.info)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
                Text(L10n.text(blocker.messageKey))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 地址搜索（T410，不动）

    // 地址行搜索（T410，审计 P0-3）：与 B2 同一个 AddressSearchPanel，文案在本页注入。
    // 旧 addressSheet 是纯输入框无联想（手打绕过坐标校验），已删；点行直接开此面板。
    private func carrySearchPanelCopy(for target: CarryEditTarget) -> AddressSearchPanelCopy {
        AddressSearchPanelCopy(
            title: target.fieldLabel,
            placeholder: target == .origin ? CarryRouteCopy.originPlaceholder : CarryRouteCopy.destinationPlaceholder,
            hint: target == .origin ? CarryRouteCopy.originHint : CarryRouteCopy.destinationHint,
            searching: SendPlaceCopy.searching,
            noResult: SendPlaceCopy.noResult,
            failed: SendPlaceCopy.searchFailed,
            retry: SendPlaceCopy.retry,
            useTypedPrefix: SendPlaceCopy.useTypedAddress,
            close: SendPlaceCopy.closeSearch
        )
    }

    private func applySearchResult(_ result: AddressSearchResult, to target: CarryEditTarget) {
        // 坐标转换照 `MapPickerView` 现成写法：CLLocationCoordinate2D →
        // GeoPoint（越界即 nil，不伪造）。
        let point = result.coordinate.flatMap {
            GeoPoint(latitude: $0.latitude, longitude: $0.longitude)
        }
        switch target {
        case .origin:
            draft.origin = result.name
            draft.originPoint = point
        case .destination:
            draft.destination = result.name
            draft.destinationPoint = point
        case .departure, .arrival: break
        }
    }

}

// MARK: - 承运时间步（T481 第 3 步）

/// 承运第 3 步的时间草稿映射（T481）。
///
/// 共享组件 `TimeModeContent` 吃的是 `SendTimeDraft`（exact / earliest / latest
/// 三个非可选 Date + mode）。承运历史草稿 `CarryRouteDraft` 是
/// `departure: Date?` / `arrival: Date?` 两个可空点时间，这是编辑回填的唯一来源：
/// - `departure` → `exact`（精确时刻模式）
/// - `arrival` → `latest`（时间段模式的终点；`earliest` 取 departure 或默认 9 点）
/// 这只是**回填展示**，不谎称旧两点语义（出发+到达）还在；提交时按新模式写回：
/// exact 模式 → departure=exact、arrival=latest；window 模式 → departure=earliest、arrival=latest。
public enum CarryTimeMapping {

    public static func draft(from carry: CarryRouteDraft) -> SendTimeDraft {
        if let departure = carry.departure, let arrival = carry.arrival, arrival > departure {
            // 两个点都有且有序 → 回填为时间段（earliest=departure, latest=arrival）
            return SendTimeDraft(mode: .window, exact: departure, earliest: departure, latest: arrival)
        }
        if let departure = carry.departure {
            return SendTimeDraft(mode: .exact, exact: departure, earliest: departure, latest: carry.arrival ?? departure.addingTimeInterval(3600))
        }
        return SendTimeDraft()
    }

    public static func apply(_ time: SendTimeDraft, to carry: inout CarryRouteDraft) {
        switch time.mode {
        case .exact:
            carry.departure = time.exact
            carry.arrival = time.latest
        case .window:
            carry.departure = time.earliest
            carry.arrival = time.latest
        }
    }
}

/// 承运第 3 步：时间。**直接调用 T478 共享组件** `TimeModeContent(role: .carry)`，
/// 不复制一份时间 UI。校验走 `SendTimeDraft.validate()`（latest 必须晚于 earliest），
/// 取代旧两点校验（arrival 必须晚于 departure）——同一语义由新模式接管。
public struct CarryTimeContent: View {

    @Binding private var carryDraft: CarryRouteDraft
    @State private var timeDraft: SendTimeDraft
    private let onNext: (CarryRouteDraft) -> Void

    public init(
        carryDraft: Binding<CarryRouteDraft>,
        onNext: @escaping (CarryRouteDraft) -> Void = { _ in }
    ) {
        self._carryDraft = carryDraft
        self._timeDraft = State(initialValue: CarryTimeMapping.draft(from: carryDraft.wrappedValue))
        self.onNext = onNext
    }

    public init(
        initial: CarryRouteDraft = CarryRouteDraft(),
        onNext: @escaping (CarryRouteDraft) -> Void = { _ in }
    ) {
        self.init(carryDraft: .constant(initial), onNext: onNext)
    }

    public var body: some View {
        // 步条由 TimeModeContent 内置（T625）：此前本层再画一条 (3,4) 与
        // 共享层那条叠成双份（用户亲指「进度条多了一个」），故不在此重复。
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            TimeModeContent(role: .carry, draft: $timeDraft) { draft in
                var updated = carryDraft
                CarryTimeMapping.apply(draft, to: &updated)
                carryDraft = updated
                onNext(updated)
            }
        }
    }
}

/// 承运第 3 步外壳。
public struct CarryTimeView: View {

    @State private var carryDraft: CarryRouteDraft
    private let onNext: (CarryRouteDraft) -> Void

    public init(
        initial: CarryRouteDraft = CarryRouteDraft(),
        onNext: @escaping (CarryRouteDraft) -> Void = { _ in }
    ) {
        self._carryDraft = State(initialValue: initial)
        self.onNext = onNext
    }

    public var body: some View {
        AppScreen(title: CarryRouteCopy.title, subtitle: L10n.text("carry.time.subtitle")) {
            CarryTimeContent(carryDraft: $carryDraft, onNext: onNext)
        }
    }
}

// MARK: - 外壳

/// C1 页面外壳。只套 `AppScreen` 与导航，视觉全在 `CarryRouteContent`。
///
/// 外壳只套 AppScreen。
///
/// 标题形态（T422 V5 → T609）：旧页固定 `.inline` 防「展开时间行时大标题
/// 折叠跳变」。但时间行早已不在本页（T481 四步化只剩地址两行，无展开行），
/// 防跳变收益消失；而 inline 模式下 ScrollView 的底部安全区会被算在内容
/// 之后，footer 永远贴不到底（按钮留在内容流位置，键盘顶起失效）。
/// 故 T609 删掉该参数回默认大标题，与其余三页统一——footer 贴底的前提。
public struct CarryRouteView: View {

    private let locationProvider: LocationProviding
    private let onNext: (CarryRouteDraft) -> Void

    /// - Parameter initialDraft: 进页时回填的草稿（T456）。
    ///   默认全空 = 「发布新路线」；从承运首页的路线行进来时带现有路线内容，
    ///   用户看到的就是他已有那条路线，而不是一片占位。
    public init(
        initialDraft: CarryRouteDraft = CarryRouteDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (CarryRouteDraft) -> Void = { _ in }
    ) {
        self.initialDraft = initialDraft
        self._draft = State(initialValue: initialDraft)
        self.locationProvider = locationProvider
        self.onNext = onNext
    }

    private let initialDraft: CarryRouteDraft

    /// 表单状态（T609：从 Content 提升到外壳，与 B1 同口径）。
    /// initialDraft 只在 init 时种一次，与此前 Content 的 @State(initialValue:)
    /// 时序一致；外壳成为唯一真源，footer 与内容层读到同一份。
    @State private var draft: CarryRouteDraft
    @State private var hasAttemptedNext = false

    /// 与按钮启用态同源：两处地址都填了才可前进。
    private var isNextEnabled: Bool {
        CarryRouteValidation.isAddressStepValid(draft)
    }

    public var body: some View {
        AppScreen(
            title: CarryRouteCopy.title,
            subtitle: CarryRouteCopy.subtitle,
            content: {
                CarryRouteContent(
                    draft: $draft,
                    hasAttemptedNext: $hasAttemptedNext,
                    locationProvider: locationProvider
                )
            },
            footer: {
                // ── 主按钮固定在底栏（T609，照 B1 #215 范例）──
                AppButton(CarryRouteCopy.nextTitle, style: .primary, isEnabled: isNextEnabled) {
                    hasAttemptedNext = true
                    // 双保险：即使有人把按钮的 isEnabled 接错，也不会在非法状态下前进。
                    guard isNextEnabled else { return }
                    onNext(draft)
                }
            }
        )
    }
}

// MARK: - Previews
//
// 只肉眼验；像素基线在 Tests/OnwayUITests/CarryRouteSnapshotTests.swift。

#Preview("C1 · empty") {
    CarryRouteContent()
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

#Preview("C1 · filled") {
    CarryRouteContent(
        initialDraft: CarryRouteDraft(
            origin: "Subang Jaya",
            destination: "Kuala Lumpur",
            departure: Date(),
            arrival: Date().addingTimeInterval(3600),
            capacityWeight: "15",
            capacityVolume: "200"
        )
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}
