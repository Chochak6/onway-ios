// OnwayUI —— C1 路线起终点与出行时间（发布承运路线第一步，`/carry/route/places`）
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
    /// 终点地址原文。空串表示未填。
    public var destination: String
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
        destination: String = "",
        departure: Date? = nil,
        arrival: Date? = nil,
        capacityWeight: String = "",
        capacityVolume: String = ""
    ) {
        self.origin = origin
        self.destination = destination
        self.departure = departure
        self.arrival = arrival
        self.capacityWeight = capacityWeight
        self.capacityVolume = capacityVolume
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

    /// 当前步是否合法（决定「下一步」按钮是否可用）。
    ///
    /// 容量**不参与**这个判断。依据是 SCREENS C1 的 S3 落格：
    /// 「未选点 → `Next` 禁用；到达早于出发 → 行内拦；坐标越界 → 行内」——
    /// 列举的拦截项里没有容量。容量填了就必须合法（行内即时报错），
    /// 但空着不挡路：C2 才是容量正式入口，C1 这里只是顺带收一次。
    public static func isStepValid(_ draft: CarryRouteDraft) -> Bool {
        firstBlocker(for: draft) == nil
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

    /// 表单草稿。整体一个 `@State` 而不是六个散字段：
    /// 校验函数吃的是这个结构，视图与校验共用同一份形状，不会漏字段。
    @State private var draft: CarryRouteDraft

    /// 正在行内展开的时间字段。`nil` = 两个时间行都收着（T413）。
    @State private var expandedTimeTarget: CarryEditTarget?

    /// 展开区里拨轮的临时值。只有「收起确认」时才落 draft；
    /// 拨轮中途未确认 = 丢弃。展开时以现值为起点，没值时用当前时刻
    /// 只作控件起点（并不写 draft，未选态不会被假值污染）。
    @State private var expandedTimeValue: Date = Date()

    /// 是否已经尝试点过「下一步」。
    ///
    /// 用途：必填提示不能一进页面就红一片——用户还没动手，先被指责一遍。
    /// 点了按钮之后才展示行内错误。
    @State private var hasAttemptedNext = false

    /// 正在用地图选哪一个地址字段；`nil` = 地图没开。
    ///
    /// 逐字段进地图（T390）：两个地址行各有一个地图键，点哪个就只回填哪个，
    /// 不再有「在地图上选路线」一次填两个的独立入口。
    @State private var mapTarget: CarryEditTarget?

    /// 正在用搜索面板选哪个地址字段（T410）。点地址行开面板（与 B2 同一个
    /// `AddressSearchPanel`），选中即回填单字段并关页；纯手打兜底仅搜索失败时
    /// 由面板自己露出（与 B2 同契约），不再有无联想的纯输入框抽屉（P0-3）。
    @State private var searchingTarget: CarryEditTarget?

    /// 容量输入焦点（T416）：两格容量各绑自己的焦点（Bool 会互相顶回）。
    enum CapacityField: Hashable { case weight, space }
    @FocusState private var capacityFocus: CapacityField?

    // MARK: 依赖

    private let onNext: (CarryRouteDraft) -> Void

    /// 定位能力（M-03-02：定位是地图选点的主功能）。
    private let locationProvider: LocationProviding

    /// - Parameters:
    ///   - initialDraft: 初始草稿。默认全空（真实入口路径）；
    ///     快照测试传预填值，以便拍到「已选」形态的时间控件与已填地址行。
    ///   - onNext: 点「下一步」→ C2。只有在 `isStepValid` 为真时才会被调用。
    public init(
        initialDraft: CarryRouteDraft = CarryRouteDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (CarryRouteDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initialDraft)
        self.locationProvider = locationProvider
        self.onNext = onNext
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppStepBar(current: 1, total: 3)

            // ── 一张卡片装下整张表单 ──────────────────────────────────
            //
            // 设计图 C1 是**一块玻璃面板**里放完所有字段（路由两行 + 出发时间 +
            // Continue），不是「每类字段一张卡」。给容量单开一张卡会把面板拆成两层，
            // 而且多出一圈卡片内边距 + 一层卡间距 ≈ 48pt —— 这一屏原本就贴着
            // 测试画布底边，那 48pt 正好把底部那句阻塞提示挤出画面。
            //
            // 地址与时间是只读展示 / 行内展开日期控件（`AddressInputRow`），
            // 容量是真输入（`AppFormRow`）。两种形态同处一张卡是设计图本来的样子；
            // 容量那两行上方用一条发丝线跟时间区隔开，读起来仍是两组。
            CardContainer {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    addressSection
                    timeSection
                    capacitySection
                }
            }

            nextButton
            blockerHint
        }
        // 表单页点空白收键盘（T416 口径②）：只挂在表单容器、不挂地图页。
        // 必须用 simultaneousGesture：卡片/行是子视图，普通 onTapGesture 会被
        // 子视图的点击（如地址行展开面板）吃掉且互斥——实测点空白不收。
        // simultaneous 与子视图点击同发：收键盘的同时行点击照常，
        // 而容量字段自己的 onTapGesture 抢焦点在外层先判——字段误收后
        // 内层再把焦点抢回（容量字段点击实测仍可聚焦）。
        .simultaneousGesture(
            TapGesture().onEnded { capacityFocus = nil }
        )
        .sheet(item: $mapTarget) { target in
            mapSheet(target: target)
        }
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
        case .origin: draft.origin = point.displayText
        case .destination: draft.destination = point.displayText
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
    private func mapAccessory(for target: CarryEditTarget) -> some View {
        Image(systemName: "map")
            .font(AppFont.body)
            .foregroundStyle(AppColor.primary)
            .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
            .contentShape(Rectangle())
            .onTapGesture { mapTarget = target }
            .accessibilityLabel(mapTitle(for: target))
            .accessibilityAddTraits(.isButton)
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

    // MARK: - 出行时间

    private var timeSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            departureField
            arrivalField
        }
    }

    // 时间行与寄件 B3 同款（T451）：`AppFormRow` + 行内紧凑 `DatePicker`
    // （`labelsHidden`，默认轮子样式，禁 graphical 大日历展开）。
    // 差别只剩语义：B3 草稿恒有Date 直绑即生效；C1 出发/到达可空，
    // 故已选显示格式化时间，未选显示灰占位「Select …」不预填——
    // 不能把紧凑 DatePicker 直塞行内冒充已选（文件头已钉此坑）。
    // 展开区绑临时值，拨轮不碰 draft；点「确认」落值收起，点「取消」
    // 只清临时值收起、draft 不变（未选仍未选）；点另一行走同一确认口。
    // Next 前仍先确认展开行（见 nextButton），不会把拨轮半截值丢页外。
    private var departureField: some View {
        timeField(.departure)
    }

    private var arrivalField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            timeField(.arrival)
            if let arrivalErrorMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.warning)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .accessibilityHidden(true)
                    Text(arrivalErrorMessage)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                }
                .padding(.leading, 20 + AppSpacing.sm)
            }
        }
    }

    /// 出发/到达共用一行：收起显值（或灰占位）、展开显 B3 同款紧凑行。
    private func timeField(_ target: CarryEditTarget) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            AppValueRow(
                icon: AppIcon.Field.clock,
                label: target.fieldLabel,
                value: currentValue(of: target).map { Self.formattedTime($0) },
                placeholder: target == .departure
                    ? CarryRouteCopy.departureSelect
                    : CarryRouteCopy.arrivalSelect,
                onTap: { toggleTimeField(target) }
            )
            if expandedTimeTarget == target {
                timePickerRow(for: target)
            }
        }
    }

    /// 行内展开的日期选择器（T451）：与寄件 B3 同款 `AppFormRow` +
    /// 紧凑 `DatePicker`（`labelsHidden`，不写 `.graphical`），只绑临时值；
    /// 下方确认/取消两键是 C1 特有语义（B3 直绑草稿无取消）。
    private func timePickerRow(for target: CarryEditTarget) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            AppFormRow(icon: AppIcon.Field.clock, label: target.fieldLabel) {
                DatePicker(
                    "",
                    selection: $expandedTimeValue,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .labelsHidden()
                .accessibilityLabel(target.fieldLabel)
            }
            HStack(spacing: AppSpacing.sm) {
                AppButton(CarryRouteCopy.timeCancelTitle, style: .text) {
                    cancelExpandedTime()
                }
                AppButton(CarryRouteCopy.confirmTitle, style: .primary) {
                    confirmExpandedTime()
                }
            }
            .padding(.leading, 20 + AppSpacing.sm)
        }
    }

    /// 点时间行：本行已展开 → 确认落值并收起；另一行展开中 → 先确认那一行，
    /// 再以本行现值（或当前时刻作起点）展开本行。
    ///
    /// 展开前先收键盘（V4）：键盘若留在容量格，选择器下半会被键盘盖住。
    /// 走 T416 已合入的 `capacityFocus` 失焦口，不写 resign 野路子。
    private func toggleTimeField(_ target: CarryEditTarget) {
        capacityFocus = nil
        if expandedTimeTarget == target {
            commitExpandedTime()
            expandedTimeTarget = nil
            return
        }
        if expandedTimeTarget != nil {
            commitExpandedTime()
        }
        expandedTimeValue = currentValue(of: target) ?? Date()
        expandedTimeTarget = target
    }

    private func currentValue(of target: CarryEditTarget) -> Date? {
        switch target {
        case .departure: return draft.departure
        case .arrival: return draft.arrival
        case .origin, .destination: return nil
        }
    }

    /// 展开区「确认」：落临时值到 draft 并收起。
    private func confirmExpandedTime() {
        commitExpandedTime()
        expandedTimeTarget = nil
    }

    /// 展开区「取消」：只清临时值收起，draft 一行不碰——
    /// 未选仍未选、已选仍是原值，绝不留拨轮半截假值。
    private func cancelExpandedTime() {
        guard let target = expandedTimeTarget else { return }
        expandedTimeValue = currentValue(of: target) ?? Date()
        expandedTimeTarget = nil
    }

    /// 收起确认才落 draft。拨轮过程中 draft 不变（验收「拨轮不即提交」）。
    private func commitExpandedTime() {
        guard let target = expandedTimeTarget else { return }
        switch target {
        case .departure: draft.departure = expandedTimeValue
        case .arrival: draft.arrival = expandedTimeValue
        case .origin, .destination: break
        }
    }

    /// 与 AppDatePicker 相同的展示格式（dd MMM yyyy, HH:mm / Asia/Kuala_Lumpur），
    /// 保证行上显示的时间与抽屉里看到的一致。
    private static func formattedTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_MY")
        formatter.dateFormat = "dd MMM yyyy, HH:mm"
        formatter.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        return formatter.string(from: date)
    }

    /// 到达早于出发时的行内提示。
    ///
    /// 只在**两个**时间都填了之后才可能非 nil —— `isArrivalBeforeDeparture`
    /// 对缺一个的情况返回 false，所以这里不会出现「还没填就报顺序错」。
    private var arrivalErrorMessage: String? {
        CarryRouteValidation.isArrivalBeforeDeparture(draft)
            ? CarryRouteCopy.arrivalBeforeDeparture
            : nil
    }

    // MARK: - 容量

    /// 可载重量 / 可载空间。
    ///
    /// ─────────────────────────────────────────────────────────────────
    /// 2026-12-11：从「两个并排的描边输入框」改成「卡内两行」
    /// ─────────────────────────────────────────────────────────────────
    ///
    /// 旧版是一个 `HStack` 里放两个 `AppTextField`：每个自带 1pt 描边 + 外置标签，
    /// 落在这张卡片里就成了「卡片里套两个白框」，而登录页 / 注册页 / 寄件页
    /// 早就是「卡内行式」（`AppFormRow` + `AppFormDivider`）。
    /// 同一个 app 出现两种输入形态，是 Owner 说过的那句「不协调」的真正来源。
    ///
    /// 现在收口到 `AppFormRow`：
    ///   · 无描边 —— 行的外框就是卡片本身，不再套第二层框
    ///   · 图标槽统一 20pt（`AppIcon.Field.weight` / `.capacity`）
    ///   · 标签始终可见（HIG），错误挂在行内而不是框下
    ///   · 行间用 `AppFormDivider`，它的左缩进与图标槽同源，不会从图标底下穿过
    ///
    /// 为什么改成**上下两行**而不是继续并排：行式表单的阅读顺序是纵向下扫，
    /// 一行一个字段；并排会在窄屏把两个数字压到只剩两位宽。
    /// 代价是纵向多占一行——这一屏放得下（见 `CarryRouteSnapshotTests` 的基线）。
    private var capacitySection: some View {
        VStack(spacing: 0) {
            // 与上方的时间区分隔：容量这一组是「你真能带走多少」，
            // 与「什么时候走」不是同一件事。发丝线的左缩进与图标槽同源，
            // 不会从图标底下穿过（`AppFormDivider` 保证）。
            AppFormDivider()

            AppFormRow(
                icon: AppIcon.Field.weight,
                label: CarryRouteCopy.capacityWeightLabel,
                errorMessage: capacityErrorText(draft.capacityWeight, isWeight: true)
            ) {
                measuredInput(
                    field: .weight,
                    text: $draft.capacityWeight,
                    unit: CarryRouteCopy.kilogramUnit
                )
            }

            AppFormDivider()

            AppFormRow(
                icon: AppIcon.Field.capacity,
                label: CarryRouteCopy.capacityVolumeLabel,
                errorMessage: capacityErrorText(draft.capacityVolume, isWeight: false)
            ) {
                measuredInput(
                    field: .space,
                    text: $draft.capacityVolume,
                    unit: CarryRouteCopy.litreUnit
                )
            }
        }
    }

    /// 带单位后缀的数字输入行内控件。
    ///
    /// 单位为什么由页面拼而不是给 `bareInput` 加参数：`bareInput` 的契约是
    /// 「**只产出输入控件本身**」，标签 / 错误 / 单位都属于容器（见它的文档注释）。
    /// 给共享原语加一个单位参数，等于让「哪种形态有单位」这件事在组件层分叉。
    ///
    /// 单位用 `caption` 而不是跟输入同字号：它是注解不是内容，
    /// 与 `AppTextField` 原来的处理一致（AX3 下那边会挪到下一行，
    /// 这里行内右侧本来就有空间，不额外分支）。
    private func measuredInput(field: CapacityField, text: Binding<String>, unit: String) -> some View {
        HStack(spacing: AppSpacing.sm) {
            AppTextField.bareInput(
                kind: .decimal,
                text: text,
                isFocused: Binding(
                    get: { capacityFocus == field },
                    set: { if $0 { capacityFocus = field } else if capacityFocus == field { capacityFocus = nil } }
                )
            )
            Text(unit)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
        }
    }

    /// 容量的行内错误。
    ///
    /// 空着不报错（非必填）；填了就必须合法。
    /// **不受 `hasAttemptedNext` 门控**：容量不是必填项，写错了要立刻说，
    /// 而不是等用户点「下一步」——点了也过不去，那才是真的卡住。
    private func capacityErrorText(_ raw: String, isWeight: Bool) -> String? {
        guard let issue = CarryRouteValidation.capacityIssue(raw, isWeight: isWeight) else {
            return nil
        }
        return L10n.text(issue.messageKey, issue.arguments)
    }

    // MARK: - 底部按钮

    private var isNextEnabled: Bool {
        CarryRouteValidation.isStepValid(draft)
    }

    private var nextButton: some View {
        AppButton(CarryRouteCopy.nextTitle, style: .primary, isEnabled: isNextEnabled) {
            // 延后一轮再收：字段的 onTapGesture 抢焦点在同轮执行，
            // 同步置 nil 会被抢回（实测键盘不收）；下一轮写入才稳。
            DispatchQueue.main.async { capacityFocus = nil }
            hasAttemptedNext = true
            // 点 Next 时若还有行内展开未确认，先收起落值再校验（「确认后才生效」的收起面）。
            if expandedTimeTarget != nil {
                commitExpandedTime()
                expandedTimeTarget = nil
            }
            // 双保险：即使有人把按钮的 isEnabled 接错，这里也不会在非法状态下前进。
            guard isNextEnabled else { return }
            onNext(draft)
        }
    }

    /// 按钮不可点时的**非颜色提示**。
    ///
    /// SCREENS §2.6 Disabled 一行要求「`.disabled(true)` + 必须有非颜色提示」。
    /// 只在还没点过按钮时显示：点过之后行内错误已经把每一项都说清了，
    /// 再挂一条笼统提示是重复噪音。
    @ViewBuilder
    private var blockerHint: some View {
        if !hasAttemptedNext,
           let blocker = CarryRouteValidation.firstBlocker(for: draft) {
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
        switch target {
        case .origin: draft.origin = result.name
        case .destination: draft.destination = result.name
        case .departure, .arrival: break
        }
    }

}

// MARK: - 外壳

/// C1 页面外壳。只套 `AppScreen` 与导航，视觉全在 `CarryRouteContent`。
///
/// 外壳只套 AppScreen。
///
/// V5 标题跳变（T422）：AppScreen 默认 `.large`，展开时间行时导航栏由大标题
/// 折叠为居中小标题、形态跳变。本页固定 `.inline`（见 body 的 titleDisplayMode），
/// 展开前后同一形态；其余页面默认 `.large` 不变。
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
        self.locationProvider = locationProvider
        self.onNext = onNext
    }

    private let initialDraft: CarryRouteDraft

    public var body: some View {
        AppScreen(
            title: CarryRouteCopy.title,
            subtitle: CarryRouteCopy.subtitle,
            // V5：本页固定内联标题，展开/收起时间行时标题形态不再跳变。
            titleDisplayMode: .inline
        ) {
            CarryRouteContent(
                initialDraft: initialDraft,
                locationProvider: locationProvider,
                onNext: onNext
            )
        }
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
