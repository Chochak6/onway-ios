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
public struct CarryRouteDraft: Equatable, Sendable {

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

    public static var destinationLabel: String { L10n.text("carry.route.destination.label") }
    public static var destinationPlaceholder: String {
        L10n.text("carry.route.destination.placeholder")
    }
    public static var destinationHint: String { L10n.text("carry.route.destination.hint") }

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
            originLabel, originPlaceholder, originHint,
            destinationLabel, destinationPlaceholder, destinationHint,
            addressRequired, addressSheetTitle, addressSheetPlaceholder, confirmTitle,
            departureLabel, departureSelect, arrivalLabel, arrivalSelect,
            arrivalBeforeDeparture,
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

    /// 当前打开哪个编辑抽屉。`nil` = 都关着。
    @State private var editing: CarryEditTarget?

    /// 抽屉里那一个地址输入框的临时内容。
    ///
    /// 为什么不直接绑 `draft.origin`：抽屉里打字要能取消。
    /// 直接绑的话点关闭也已经改掉了草稿——用户会以为自己没保存。
    @State private var addressDraft = ""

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
            // 地址与时间是只读展示 / 日期控件（`AddressInputRow` / `AppDatePicker`），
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
        .appSheet(
            isPresented: sheetBinding,
            config: sheetConfig,
            onClose: { editing = nil }
        ) {
            sheetContent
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
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            addressRow(kind: .pickup, target: .origin)
            addressRow(kind: .dropoff, target: .destination)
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
            subtitle: showsError
                ? CarryRouteCopy.addressRequired
                : hint(for: target),
            state: showsError ? .error : (filled ? .filled : .placeholder),
            onTap: { searchingTarget = target },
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

    // 时间行始终是可点的一行（T390 ①）：未选显示灰字「Select …」，选完显示
    // 格式化时间（与 AppDatePicker 同一格式 dd MMM yyyy, HH:mm / KL 时区），
    // 点任意一态都打开时间抽屉改。不再用内联 AppDatePicker + 未选灰按钮的两态切换。
    private var departureField: some View {
        AppValueRow(
            icon: AppIcon.Field.clock,
            label: CarryRouteCopy.departureLabel,
            value: draft.departure.map { Self.formattedTime($0) },
            placeholder: CarryRouteCopy.departureSelect,
            onTap: { openSheet(.departure) }
        )
    }

    private var arrivalField: some View {
        AppValueRow(
            icon: AppIcon.Field.clock,
            label: CarryRouteCopy.arrivalLabel,
            value: draft.arrival.map { Self.formattedTime($0) },
            placeholder: CarryRouteCopy.arrivalSelect,
            onTap: { openSheet(.arrival) }
        )
        .overlay(alignment: .bottomLeading) {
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
                .offset(y: AppSpacing.sm)
            }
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
    private func measuredInput(text: Binding<String>, unit: String) -> some View {
        HStack(spacing: AppSpacing.sm) {
            AppTextField.bareInput(kind: .decimal, text: text)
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
            hasAttemptedNext = true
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

    // MARK: - 抽屉

    private var sheetBinding: Binding<Bool> {
        Binding(
            get: { editing != nil },
            set: { isPresented in
                if !isPresented { editing = nil }
            }
        )
    }

    private var sheetConfig: AppSheetConfig {
        AppSheetConfig(
            title: editing?.sheetTitle ?? CarryRouteCopy.addressSheetTitle,
            detents: [.medium, .large]
        )
    }

    @ViewBuilder
    private var sheetContent: some View {
        switch editing {
        case .origin, .destination:
            // 地址改走搜索面板（T410），此分支不再由行点击进入；保留为空避免误开旧抽屉。
            EmptyView()
        case .departure, .arrival:
            timeSheet
        case nil:
            EmptyView()
        }
    }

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

    /// 抽屉里该用哪个图标：与页面上那张地址行的图标保持一致。
    ///
    /// 起点 `mappin.and.ellipse` / 终点 `flag.checkered` —— 与
    /// `AddressInputRow` 的 `AddressKind` 映射同源（`AppIcon.Field.pickup` / `.dropoff`）。
    /// 不是新挑的图标：抽屉开着时用户刚点过那一行，图标变了会觉得进了另一个字段。
    private var addressSheetIcon: String {
        editing == .destination ? AppIcon.Field.dropoff : AppIcon.Field.pickup
    }

    private var timeSheet: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppDatePicker(
                label: editing?.fieldLabel ?? CarryRouteCopy.departureLabel,
                selection: Binding(
                    get: { currentSheetDate ?? defaultSheetDate },
                    set: { commitTime($0) }
                ),
                mode: .dateTime
            )

            AppButton(CarryRouteCopy.confirmTitle, style: .primary) {
                commitTime(currentSheetDate ?? defaultSheetDate)
            }
        }
    }

    /// 当前正在编辑的那个时间字段的现值。
    private var currentSheetDate: Date? {
        switch editing {
        case .departure: return draft.departure
        case .arrival:   return draft.arrival
        default:         return nil
        }
    }

    /// 抽屉里日期控件的起点值。
    ///
    /// 取「下一个整点」而不是 `Date()`：用户点开抽屉看到 14:37 这种陌生时刻，
    /// 得先自己抹掉分钟。整点更接近他要选的东西。
    ///
    /// 这**不是**替用户做决定：抽屉没点确认就关掉，字段仍是 `nil`（未选）。
    private var defaultSheetDate: Date {
        let calendar = Calendar.current
        let now = Date()
        guard let nextHour = calendar.date(byAdding: .hour, value: 1, to: now) else {
            return now
        }
        return calendar.date(bySetting: .minute, value: 0, of: nextHour) ?? nextHour
    }

    // MARK: - 抽屉动作

    private func openSheet(_ target: CarryEditTarget) {
        if target.isAddress {
            // 预填当前值：用户改一半取消，已有内容不丢。
            addressDraft = target == .origin ? draft.origin : draft.destination
        }
        editing = target
    }

    private func commitAddressDraft() {
        let trimmed = addressDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        switch editing {
        case .origin:      draft.origin = trimmed
        case .destination: draft.destination = trimmed
        case .departure, .arrival, nil: break
        }
        editing = nil
    }

    private func commitTime(_ date: Date) {
        switch editing {
        case .departure: draft.departure = date
        case .arrival:   draft.arrival = date
        case .origin, .destination, nil: break
        }
        editing = nil
    }
}

// MARK: - 外壳

/// C1 页面外壳。只套 `AppScreen` 与导航，视觉全在 `CarryRouteContent`。
///
/// `scrolls: false`：一块卡片 + 一个按钮，iPhone 一屏放得下；
/// 且不滚动才能离屏渲染出基线（与 HomeView / LoginStepView / SendParcelView 同一理由）。
///
/// `titleDisplayMode: .inline`：本页**有输入框且内容不滚动**。T162 的真机实测说明
/// 大标题在键盘弹出时不参与推挤，会和上移的内容重叠；`.inline` 的小标题属于
/// 导航栏本身，随导航栏一起移动，不重叠。
///
/// `keyboardPadding` 保持默认 `true`：本页在 Tab 内，底部那 96pt 是 Tab Bar 高度，
/// 不是白占（与全屏模态的认证页不同）。
public struct CarryRouteView: View {

    private let locationProvider: LocationProviding
    private let onNext: (CarryRouteDraft) -> Void

    public init(
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (CarryRouteDraft) -> Void = { _ in }
    ) {
        self.locationProvider = locationProvider
        self.onNext = onNext
    }

    public var body: some View {
        AppScreen(
            title: CarryRouteCopy.title,
            subtitle: CarryRouteCopy.subtitle
        ) {
            CarryRouteContent(locationProvider: locationProvider, onNext: onNext)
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
