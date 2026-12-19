// OnwayUI —— 首页（Tab 1 · Send）：可离屏渲染的内容层
//
// 规格来源：
// - docs/design/glass-shots-v2/04-send-home.png（渲染效果，本文件的肉眼验收基准）
// - DesignPreview/DesignPreview/Screens/SendHomeScreen.swift（基准源码）
// - docs/design/SCREENS.md H-01
//
// 与 LoginContent / RegisterContent 同一套拆法（全项目 25 个页面都要遵守）：
//
//   HomeContent  ← 纯内容（本文件）：无 AppScreen、无 ScrollView、无导航，可离屏渲染
//   HomeView     ← 外壳（HomeView.swift）：AppScreen { HomeContent(...) } + 本 Tab 的导航栈
//
// 为什么必须拆：`AppScreen` 的 body 是 `ScrollView`，`ImageRenderer` 没有滚动宿主、
// 不布局 scroll content，整页渲染只剩背景 → 拿不到像素基线 → 门禁 G-16 判 0 张。
// 抽成普通 VStack 才能离屏渲染。
//
// ═══════════════════════════════════════════════════════════════════════════
// 2026-12-11 重做：从「单张入口卡」改成设计图的 7 层
// ═══════════════════════════════════════════════════════════════════════════
//
// 旧版只有「一张卡 + 图标 + 标题 + 说明 + 一个主按钮」，与设计图完全不是一回事。
// 设计图的实际层次（自上而下）：
//
//   1. 大标题 Send + 问候副标题        ← **不在本文件**，见下
//   2. 主操作卡（图标 + 标题 + 右箭头，整块可点，accent 淡染玻璃底）
//   3. 区块标题 In progress + 普通数字计数 + View all（纯文字，不带数）
//   4. 进行中的订单卡（T713：单号 + 四态描边签 + 金额 + 路线，在途时间另起小字）
//   （T719 减法：第 5/6 层 Quick actions/入口早随 T481 移出；第 7 层付款长句
//     整段移出首页常驻位——键 home.note.cashOnly 保留、B4/B9 价区既有口径未动。）
//
// ── 第 1 层为什么不在本文件 ───────────────────────────────────────────────
// 大标题与副标题由外壳的 `AppScreen(title:subtitle:)` 承担（与 LoginView /
// RegisterView 同一约定：内容层不画导航标题）。`HomeView` 目前传的是
// `title: "Onway"`、没有 subtitle，与设计图的 `Send` + `Good afternoon, Meng`
// 不一致。那一处归 T168 的 `HomeView.swift`，不在本卡 allowed_files 内，
// 已按团队规矩上报（req new），**不在本文件里重复画一遍标题** ——
// 重复画会让页面上出现两个标题，比不一致更难收拾。
//
// ── 第 2 层的「accent 淡染玻璃底」怎么落 ─────────────────────────────────
// `CardContainer` 只提供玻璃材质，没有「染色」参数。染色用一层 `primaryContainer`
// 的淡染放在内容层背后，再用负内边距把这一层撑到卡片边缘（卡片自身会
// `clipShape` 到圆角，所以不会溢出）。不这么做的话，染色只覆盖文字区、
// 卡片四周留一圈无色边，看起来像两个叠错的圆角矩形。
//
// ── 订单数据为什么是静态样例 ─────────────────────────────────────────────
// 本期没有后端，也没有 Repository 实现。这里用与设计图一致的静态样例值，
// 接真接口时**整个 `HomeSampleData` 换成 ViewModel 的输出**即可，
// 视图结构不用动。刻意不造一个假的 Repository：假 Repository 会让
// 「接真接口」看起来只差一行注入，而实际上状态、加载态、错误态全都不存在。
//
// ─────────────────────────────────────────────────────────────────
// 两条门禁（G-13 / G-14）在这个文件里的落点
// ─────────────────────────────────────────────────────────────────
//
//   G-13 页面不得自绘样式：本文件不出现裸 Button / TextField / Color( / Font.system(size:)，
//        一切视觉部件都从 OnwayUIKit 取（CardContainer / AppListRow / AppFormDivider /
//        SectionHeader）。「整块可点」也不自己造按钮样式，交给
//        CardContainer(isInteractive:) + onTapGesture（与 OrderCard 同一做法）。
//
//   G-14 不写裸数值：间距只走 AppSpacing.*，圆角只走 AppRadius.*，
//        字号只走 AppFont.*。文件里找不到 4 / 8 / 12 / 16 这类字面量。
//
// 本文件**不得**出现：AppScreen、ScrollView、navigationTitle、toolbar。
// 也不得出现 sender / carrier 身份字样（见下方「身份语义」一节）。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 首页的全部可见文案与样例数据文案。
///
/// 与 `LoginCopy` / `CarryRouteCopy` 同一取舍：文案集中在一处，
/// 快照测试与 `allStrings` 比对的就是它。这样「不得出现身份语义文案」
/// 这条禁止项可以被机器断言，而不是靠 review 时人眼扫一遍。
///
/// 本类型的成员一律走 `L10n.text(...)`，不写字面量：key 是 catalog 的权威值。
///
/// T733 减法：旧 Send 段专用的 `home.send.entry.*`、`home.section.seeAll`、
/// `home.empty.*`、`home.section.quickActions` 六条已随首页重做从 catalog 删除
/// （pieces → merge → gen-strings → keys-baseline 链路，基线留删除履历）。
public enum HomeCopy {

    // MARK: Sender v3 首页 Send 段（T733）

    /// 地址卡正下方主按钮（定稿 01/08/13 帧）：`Next`（T731 落库键）。
    public static var nextTitle: String { L10n.text("home.send.next") }
    /// T860：玻璃重设计页面大标题（`home.title.send` = `Send`，与设计板 `04-send-home` 的
    /// 大号页题同位）。复用既有键，不新增文案。
    public static var pageTitle: String { L10n.text("home.title.send") }
    /// D 行未填联系人时的动作行：`Add recipient details`（定稿 01 帧的 `+ Add recipient details *`；
    /// `+` 图标与 `*` 必填标由视图排出）。
    public static var addRecipient: String { L10n.text("home.send.recipient.add") }
    /// `Send as` 行标签（T731 落库键 `send.mode.label`）。
    public static var sendAsLabel: String { L10n.text("send.mode.label") }

    // MARK: T787 空态（设计稿 `01-home-empty-light.png`）

    /// P 行空态占位主行：`Pickup location`。
    public static var pickupPlaceholder: String { L10n.text("home.send.pickup.placeholder") }
    /// P 行空态引导副行：`Search for a place, or pick it on the map`。
    public static var pickupHint: String { L10n.text("home.send.pickup.hint") }
    /// D 行空态占位主行：`Drop-off location`。
    public static var dropoffPlaceholder: String { L10n.text("home.send.dropoff.placeholder") }
    /// D 行空态引导副行：`Where should this parcel be delivered?`。
    public static var dropoffHint: String { L10n.text("home.send.dropoff.hint") }
    /// 空态 Next 下方提示（两侧都空）：`Add a pickup and a drop-off to continue.`。
    public static var emptyHint: String { L10n.text("home.send.empty.hint") }
    /// T789：只缺取件地时的提示：`Add a pickup location to continue.`。
    public static var emptyHintPickup: String { L10n.text("home.send.empty.hint.pickup") }
    /// T789：只缺送达地时的提示：`Add a drop-off location to continue.`。
    public static var emptyHintDropoff: String { L10n.text("home.send.empty.hint.dropoff") }

    // 联系人抽屉（Sender details / Recipient details）：T731 落库的 send.contact.* 键

    public static var senderSheetTitle: String { L10n.text("send.contact.sender.title") }
    public static var senderSheetSubtitle: String { L10n.text("send.contact.sender.subtitle") }
    public static var recipientSheetTitle: String { L10n.text("send.contact.recipient.title") }
    public static var recipientSheetSubtitle: String { L10n.text("send.contact.recipient.subtitle") }
    public static var fullNameLabel: String { L10n.text("send.contact.fullName") }
    public static var phoneLabel: String { L10n.text("send.contact.phoneNumber") }
    public static var phonePlaceholder: String { L10n.text("send.contact.phonePlaceholder") }
    public static var recipientNamePlaceholder: String { L10n.text("send.contact.recipient.namePlaceholder") }
    public static var contactSave: String { L10n.text("send.contact.save") }

    // MARK: 复用组件（CarryHomeView / HomeQuickEntries）仍在使用

    public static var repeatTitle: String { L10n.text("home.quick.repeat") }
    public static var repeatSubtitle: String { L10n.text("home.quick.repeatSample") }
    public static var repeatUnavailable: String { L10n.text("home.quick.repeatUnavailable") }
    public static var repeatCarryTitle: String { L10n.text("home.quick.repeatCarry") }
    public static var savedRoutesTitle: String { L10n.text("home.quick.savedRoutes") }
    public static var historyTitle: String { L10n.text("home.quick.history") }
    public static var comingSoon: String { L10n.text("me.settings.comingSoon") }

    /// 底部边界说明（账户子页 `AccountSubpages` 仍引用 `paymentNote`）。
    public static var paymentNote: String { L10n.text("home.note.cashOnly") }

    // MARK: 悬浮小卡（HomeView 在用）

    public static var activeSubmitted: String { L10n.text("home.active.submitted") }
    public static var activeWaiting: String { L10n.text("home.active.waiting") }
    /// `%@` = 候选数，必须传 String。
    public static func activeCandidates(count: Int) -> String {
        L10n.text("home.active.candidates", [String(count)])
    }
    /// `%@ · %@` = 单号 · 路线。
    public static func activeMeta(orderId: String, route: String) -> String {
        L10n.text("home.active.meta", [orderId, route])
    }

    // MARK: 失败态（SavedRoutesLoader / HomeView 在用）

    public static var errorTitle: String { L10n.text("home.error.title") }
    public static var errorMessage: String { L10n.text("home.error.message") }
    public static var errorRetry: String { L10n.text("home.error.retry") }

    /// 出现即违规的身份语义片段（大小写不敏感）。
    ///
    /// 为什么是这几个词：sender / carrier 听起来像账号身份，而本项目明确规定
    /// 「同一个 User 账号的两种工作流，不是账号属性」（IA-FLOW §3.1）。
    /// 中文侧允许「承运」这个词本身（业务关系名词），钉的是把它当**称呼**的用法。
    /// 注：设计稿指定的联系人抽屉标题 `Sender details` / `Recipient details`
    /// 是 T731 已落库的正式文案（自身即 "sender" 字样），不在此清单口径内。
    public static let forbiddenIdentityPhrases: [String] = [
        "sender", "carrier",
        "切换身份", "切换模式", "当前身份", "当前模式",
        "你好承运方", "你好，承运方", "承运方",
    ]
}

// MARK: - 分段

/// 首页顶部的两个视图。
///
/// ── 为什么叫 `send` / `carry` 而不是 `sender` / `carrier` ────────────────
/// 名词听起来像**账号身份**，而本项目明确规定「同一个 User 账号的两种工作流，
/// 不是账号属性」（IA-FLOW §3.1）。用动词从命名上就不容易滑向「我是承运方」
/// 那个错误。分段标签同理只用 `Send` / `Carry`（SCREENS.md 禁止项）。
///
/// ── 这与 2026-12-11 删掉的那个 `HomeSegment` 是什么关系 ──────────────────
/// 同名不同物，值得写清楚免得下一个人以为是回滚：
///
///   · 旧的 `HomeSegment`（已删）带一个 `HomeSegmentState` 状态机与
///     `HomeSection.allCasesFor(_:)` 的区块归属表。那套东西的前提是
///     「首页内容由数据决定渲染哪些块」，而 T170 之后首页内容是一段固定的视图，
///     那个归属表没有对象可管了。
///   · 现在这个 `HomeSegment` 只有两个 case，没有任何状态机 ——
///     选中态由调用方（`HomeView` 的 `@State`）持有。
///     视图层只负责「按传入的段渲染」，不持有状态，因此可离屏渲染、可拍快照。
///
/// 两者都叫 HomeSegment 是命名上的必然（「首页的两个段」），不是复刻。
public enum HomeSegment: Hashable, Sendable, CaseIterable {
    /// 寄件：我要发一个寄送请求
    case send
    /// 承运：我要发布一条顺路带货路线
    case carry

    /// 分段标签的本地化 key。key 在 catalog 里已存在，值就是动词 Send / Carry。
    public var labelKey: String {
        switch self {
        case .send:  return "home.segment.send"
        case .carry: return "home.segment.carry"
        }
    }
}

// MARK: - 首页 Send 段地址数据（T733）

/// 首页 Send 段地址卡一侧（P / D）的数据（Sender v3 定稿 01/08/13 帧）。
///
/// 状态由外壳 `HomeView` 持有（与 `segmentState` 同口径）；内容层只按传入值渲染，
/// 可离屏渲染、可拍快照。
public struct HomeSendAddress: Equatable, Sendable {

    /// 地名（大号主行，如 `Pavilion Kuala Lumpur`）。
    public var name: String
    /// 区域小字（如 `Bukit Bintang, Kuala Lumpur`）；空串 = 不渲染该行。
    public var region: String
    /// 联系人姓名（Full name）；nil / 空 = 未填。
    public var contactName: String?
    /// 联系人电话（Phone number）；nil / 空 = 未填。
    public var contactPhone: String?
    /// 地图选点得到的坐标（T737）；nil = 还没在地图上选过点。
    ///
    /// 只在 `MapPickerView` 确认后写入，**样例地址不预置坐标**（不编造位置）。
    /// 再次打开该字段的地图时用它作 `initialPoint`，回到用户上次选的位置。
    public var coordinate: GeoPoint?
    /// 楼层 / 单元号（选填，T842 地址详情弹窗新增）。
    ///
    /// 之前 `HomeSendAddress` 没有这个字段，T796 的详情弹窗草稿也就无处写回；
    /// 现在随地址详情 `Confirm` 一起保存、随首页 ↔ 详情往返原样带回（默认空串，
    /// 既有样例与快照的渲染不受影响——首页地址卡不显示这一行）。
    public var floorUnit: String

    public init(
        name: String,
        region: String = "",
        contactName: String? = nil,
        contactPhone: String? = nil,
        coordinate: GeoPoint? = nil,
        floorUnit: String = ""
    ) {
        self.name = name
        self.region = region
        self.contactName = contactName
        self.contactPhone = contactPhone
        self.coordinate = coordinate
        self.floorUnit = floorUnit
    }

    /// 地址卡联系人行（`姓名 · 电话`）。姓名或电话任一为空 → nil（不造假行）。
    public var contactLine: String? {
        let name = contactName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let phone = contactPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty, !phone.isEmpty else { return nil }
        return "\(name) · \(phone)"
    }

    /// 定稿 01 帧默认样例：P = Pavilion Kuala Lumpur + 账号本人联系人预填；
    /// D = Mid Valley Megamall，联系人未填（D 行显示 `+ Add recipient details *`）。
    public static let samplePickup = HomeSendAddress(
        name: "Pavilion Kuala Lumpur",
        region: "Bukit Bintang, Kuala Lumpur",
        contactName: "Meng Gzuze",
        contactPhone: "+60 12-345 6789",
        // T746（真机缺陷）：样例地名是**真实地点**，补上它的真实坐标 ——
        // 这不是「编造位置」，而是让默认样例也能直接建单。
        //
        // 为什么必须补：T739 的 `makeRequestDraft` 要求 pickup/destination 都有
        // `coordinate` 才发请求（无坐标 → 本地拦「先去地图选点」）。样例地址此前
        // 恒为 nil，用户不动地图就永远提交不了（真机反馈）。
        // `GeoPoint.init` 是可失败初始化器（越界返回 nil），这里不写 `!`：
        // 坐标确定合法，万一将来被改坏也只会退化成 nil（回到「先选点」），不会崩。
        coordinate: GeoPoint(latitude: 3.1491, longitude: 101.7135)
    )
    public static let sampleDropoff = HomeSendAddress(
        name: "Mid Valley Megamall",
        region: "Lingkaran Syed Putra, Kuala Lumpur",
        // 同上（T746）：Mid Valley Megamall 的真实坐标。
        coordinate: GeoPoint(latitude: 3.1186, longitude: 101.6761)
    )
}

// MARK: - 首页内容

/// 首页（Tab 1 · Send）的全部视觉内容。**不含任何导航或滚动容器。**
///
/// Sender v3 定稿（T733，帧 `01-home-send` / `08` / `13`）：
///   · 顶部 Send / Carry 分段（沿用 `AppSegmentedControl`，选中态由外壳持有）
///   · Send 段只留一张 **地址卡**（`CardContainer` 内组合，不新增公共组件）：
///       P 行（圆标 + 地名 + 区域小字 + 联系人行 + 右侧地图钮）
///       → 左侧竖向点线 + 水平居中的互换圆钮（`AppIcon.Field.swap`）
///       → D 行（未填联系人时 `+ Add recipient details *`；已填时联系人行；右侧地图钮）
///       → 发丝分隔线 → 卡底内嵌 `Send as [Pooled | Charter]`
///   · 地址卡正下方约 16pt：`Next` 全宽主按钮（深底胶囊，`AppButton.primary`）。
///     **不再沉底**（T733 用户反馈），也不再有问候语 / 旧入口卡 / 进行中订单列表。
///   · Carry 段内容由调用方传入（本文件不认识具体内容类型）。
///
/// 文本边界（plan §4）：地名 / 区域 `lineLimit(2)` + 纵向 `fixedSize`；联系人行
/// `lineLimit(1)` + `.truncationMode(.tail)` + `.layoutPriority(1)`；圆标 28pt
/// （`AppTile.size`）与地图钮 44pt（`AppTouchTarget.minimum`）定宽不压缩。
/// T767 设计稿常量（`.tile` / `.mark` / `.threadwrap` / `.swap`），集中命名，不散落裸数值。
private enum AddressTileSpec {

    /// `.hintline{margin-top:10px;text-align:center;font-size:13px;color:var(--ink2)}`
    static let emptyHintTopGap: CGFloat = 10
    /// `.tile{background:var(--tile)}`。
    ///
    /// tile 底色用 `AppColor.addressTileFill`（#E9EBF1，比页面背景 #F2F2F7 深，灰底可见）。
    /// T773/#278 已修值，**不要退回 `tileFill`**（0x767680@10% 渲染 #E6E6EB，偏暗，与设计稿不符）。
    /// `.tile{border-radius:20px;padding:12px 13px;gap:11px}`
    static let radius: CGFloat = 20
    static let paddingVertical: CGFloat = 12
    static let paddingHorizontal: CGFloat = 13
    static let contentGap: CGFloat = 11
    /// `.mark{width:28px;height:28px;font-size:12px;font-weight:700;margin-top:1px}`
    static let markSize: CGFloat = 28
    static let markTopInset: CGFloat = 1
    /// `.threadwrap{height:30px}` / `.dash{left:27px;border-left:2px dotted}`
    static let threadHeight: CGFloat = 30
    static let threadInset: CGFloat = 27
    static let threadWidth: CGFloat = 2
    /// `.mapbtn{width:40px;height:40px;border-radius:13px}` / `.mapbtn svg{width:22px;height:22px}`
    static let mapSize: CGFloat = 40
    static let mapRadius: CGFloat = 13
    static let mapIconSize: CGFloat = 22
    /// `.swap{width:36px;height:36px;border:1px solid;shadow 0 3px 8px rgba(15,23,42,.09)}`
    static let swapSize: CGFloat = 36
    static let swapShadowRadius: CGFloat = 8
    static let swapShadowY: CGFloat = 3
}

public struct HomeContent<CarryContent: View>: View {

    // MARK: 依赖（全部由 HomeView 装配；默认值＝定稿样例，便于预览与快照）

    private let segment: HomeSegment
    private let onSelectSegment: (HomeSegment) -> Void
    private let carryContent: CarryContent

    // 地址卡数据（T733）
    private let pickup: HomeSendAddress
    private let dropoff: HomeSendAddress
    private let serviceMode: SendServiceMode

    // 回调（T733）：来源由 HomeView 接线（sheet / 地图 / 互换 / Next）
    private let onTapPickup: () -> Void
    private let onTapDropoff: () -> Void
    private let onPickupMap: () -> Void
    private let onDropoffMap: () -> Void
    private let onSwap: () -> Void
    private let onSelectServiceMode: (SendServiceMode) -> Void
    private let onNext: () -> Void

    public init(
        segment: HomeSegment = .send,
        onSelectSegment: @escaping (HomeSegment) -> Void = { _ in },
        @ViewBuilder carryContent: () -> CarryContent,
        pickup: HomeSendAddress = .samplePickup,
        dropoff: HomeSendAddress = .sampleDropoff,
        serviceMode: SendServiceMode = .pooled,
        onTapPickup: @escaping () -> Void = {},
        onTapDropoff: @escaping () -> Void = {},
        onPickupMap: @escaping () -> Void = {},
        onDropoffMap: @escaping () -> Void = {},
        onSwap: @escaping () -> Void = {},
        onSelectServiceMode: @escaping (SendServiceMode) -> Void = { _ in },
        onNext: @escaping () -> Void = {}
    ) {
        self.segment = segment
        self.onSelectSegment = onSelectSegment
        self.carryContent = carryContent()
        self.pickup = pickup
        self.dropoff = dropoff
        self.serviceMode = serviceMode
        self.onTapPickup = onTapPickup
        self.onTapDropoff = onTapDropoff
        self.onPickupMap = onPickupMap
        self.onDropoffMap = onDropoffMap
        self.onSwap = onSwap
        self.onSelectServiceMode = onSelectServiceMode
        self.onNext = onNext
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            segmentControl
            content
        }
    }

    // MARK: - 分段 / 段内容

    private var segmentControl: some View {
        AppSegmentedControl(
            options: HomeSegment.allCases.map {
                AppSegmentedControl<HomeSegment>.Option(
                    id: $0,
                    label: L10n.text($0.labelKey),
                    // 定稿 01 帧：Send = 包裹、Carry = 货车（AppIcon 既有登记名，不裸写符号）。
                    icon: $0 == .send ? AppIcon.Cargo.box : AppIcon.Vehicle.van
                )
            },
            selection: segment,
            glass: true,
            onSelect: onSelectSegment
        )
    }

    @ViewBuilder
    private var content: some View {
        switch segment {
        case .send: sendContent
        case .carry: carryContent
        }
    }

    // MARK: - Send 段（T733）

    private var sendContent: some View {
        // T760：改成 inset-grouped 语汇（T753 帧1）。
        // 分组容器用 `AppInsetGroupedSection`（不是系统 `List` —— ImageRenderer
        // 渲染 List 会整屏退化成黄底占位图，那样基线就是假网）。
        // T860（玻璃重设计 ④）：分段 → 大标题 → 玻璃地址 tile 组 → Send as → Next。
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            titleBlock
            addressSection
            nextButton
        }
    }

    /// 页面大标题（设计板 `04-send-home` / `05-send-home-filled` 的 `寄件` 位）。
    /// 走 `AppGlassType.t40`（40/700，tracking −0.8）+ `AppGlassColor.ink`。
    private var titleBlock: some View {
        Text(HomeCopy.pageTitle)
            .appGlassType(.t40)
            .foregroundStyle(AppGlassColor.ink)
            .accessibilityAddTraits(.isHeader)
    }

    /// **P/D 两行同在一张浅灰圆角 tile 里**，中间是 30pt thread 槽（2pt 点线 + 36pt 浮层互换钮）；
    /// Send as 行在 tile 之外（设计稿里它与 tile 同为页面级块）。
    private var addressSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            addressTileGroup
            sendAsRow
        }
    }

    /// 设计稿 `home()`（`~/.dsh/evidence/T767/src/render.py`）：P、D 是**两块独立的 `.tile`**，
    /// 中间夹一个 `.threadwrap` —— 点线与互换钮都落在**页面背景**上，不在灰底上。
    ///
    /// ```
    /// [灰 tile ①] P 行（圆角 20 / #E9EBF1 / padding 12×13）
    ///    ↕ 背景 + 2pt 点线 + 36pt 互换钮
    /// [灰 tile ②] D 行
    /// ```
    private var addressTileGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            addressTile(
                letter: "P",
                address: pickup,
                isPickup: true,
                onTapRow: onTapPickup,
                onTapMap: onPickupMap
            )
            swapThread
            addressTile(
                letter: "D",
                address: dropoff,
                isPickup: false,
                onTapRow: onTapDropoff,
                onTapMap: onDropoffMap
            )
        }
    }

    /// 一块独立灰 tile：`.tile{background:var(--tile);border-radius:20px;padding:12px 13px}`。
    private func addressTile(
        letter: String,
        address: HomeSendAddress,
        isPickup: Bool,
        onTapRow: @escaping () -> Void,
        onTapMap: @escaping () -> Void
    ) -> some View {
        addressRowContent(
            letter: letter,
            address: address,
            isPickup: isPickup,
            onTapRow: onTapRow,
            onTapMap: onTapMap
        )
        .padding(.vertical, AddressTileSpec.paddingVertical)
        .padding(.horizontal, AddressTileSpec.paddingHorizontal)
        .frame(maxWidth: .infinity, alignment: .leading)
        // T860：旧浅灰实底 tile → L1 毛玻璃卡（圆角 28、1pt 玻璃描边、内高光、轻投影）。
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    /// `.threadwrap{height:30px;position:relative;display:flex;justify-content:center}`：
    /// 竖向 2pt 点线 + 36pt 白圆互换钮。
    ///
    /// T784 ③（用户：「互换钮被两块卡片挤住了」）：设计稿 `.swap` 是 `position:absolute;
    /// top:50%;translate(-50%,-50%);z-index:3` —— **绝对定位浮层，允许溢出槽外、压在上下 tile 之上**。
    /// SwiftUI 里 `.frame(height:30)` 只决定**布局占位**，圆要溢出就必须：
    ///   · 用 `.overlay` 让 36pt 圆脱离 30pt 的布局约束（不参与高度计算）；
    ///   · 加 `.zIndex(1)` 让它在绘制顺序上高于上下两块 tile；
    ///   · 外层 VStack 用 `alignment: .leading`（非 `.top`），overlay 才能自由越界。
    private var swapThread: some View {
        ZStack {
            HStack(spacing: 0) {
                // `.dash{position:absolute;left:27px;top:0;bottom:0;border-left:2px dotted}`
                // 27pt 是相对 tile 内容盒左缘（= 圆标直径 28 的中点，视觉压在 P/D 圆心连线上）。
                verticalThread
                    .padding(.leading, AddressTileSpec.threadInset - AddressTileSpec.threadWidth / 2)
                Spacer(minLength: 0)
            }
        }
        .frame(height: AddressTileSpec.threadHeight)
        .frame(maxWidth: .infinity)
        // 36pt 圆作为 overlay：不占 30pt 布局高度，允许上下各溢出 3pt。
        .overlay(swapButton)
        // 绘制顺序高于相邻两块 tile，溢出部分不被它们盖住。
        .zIndex(1)
    }

    /// `.swap{width:36px;height:36px;border-radius:50%;background:var(--surface);
    /// border:1px solid var(--line);box-shadow:0 3px 8px rgba(15,23,42,.09);color:var(--brand)}`
    /// —— 白圆底 + 发丝边 + 主色箭头；原用 Image + onTapGesture（页面层禁裸 Button，G-14）。
    /// T804：改走 `AppPlainButton`（原生 Button + `.buttonStyle(.plain)`），按钮语义由系统给。
    private var swapButton: some View {
        AppPlainButton(action: onSwap) {
            // T860：白圆 → L2 强调玻璃圆钮；图标走 AppGlyphView（以后换图标只改语义层）。
            AppGlyphView(.swap, size: 18, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: AddressTileSpec.swapSize, height: AddressTileSpec.swapSize)
                .glassSurface(.glassStrong, radius: AppRadius.capsule)
                .contentShape(Circle())
        }
        .accessibilityLabel(L10n.text("send.place.swap"))
    }

    /// 2pt 竖线：D 未填 → 虚线（`primaryBorderSoft`），已填 → 点线（`primary`）。
    private var verticalThread: some View {
        // T787：整卡空态时是**虚线**（`.threadwrap.blank .dash{border-left:2px dashed var(--dim)}`）；
        // 已填态是点线（`dotted` + `primary`）。
        let isBlank = isEmptyAddressCard
        return Path { path in
            path.move(to: CGPoint(x: AddressTileSpec.threadWidth / 2, y: 0))
            path.addLine(to: CGPoint(x: AddressTileSpec.threadWidth / 2, y: AddressTileSpec.threadHeight))
        }
        .stroke(
            isBlank ? AppGlassColor.ink3.opacity(0.45) : AppGlassColor.teal,
            style: StrokeStyle(
                lineWidth: AddressTileSpec.threadWidth,
                lineCap: .round,
                dash: isBlank ? [4, 4] : [0.01, 4]
            )
        )
        .frame(width: AddressTileSpec.threadWidth, height: AddressTileSpec.threadHeight)
        .accessibilityHidden(true)
    }

    /// 一侧地址行（tile 内的一行）：28pt 圆标 + 地名 / 区域 / 联系人（或「+ Add recipient details *」）+ 右地图钮。
    private func addressRowContent(
        letter: String,
        address: HomeSendAddress,
        isPickup: Bool,
        onTapRow: @escaping () -> Void,
        onTapMap: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: AddressTileSpec.contentGap) {
            AppPlainButton(action: onTapRow) {
                HStack(alignment: .top, spacing: AddressTileSpec.contentGap) {
                    addressBadge(letter: letter, isPickup: isPickup)
                        .fixedSize()
                        .layoutPriority(0)

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        if isEmpty(address) {
                            // T787 空态（设计稿 `01-home-empty-light.png` / `render.py` `filled=False`）：
                            // 主行是**占位文案** `Pickup location` / `Drop-off location`，
                            // `.tx b.ph{color:var(--ink3);font-weight:500}` —— ink3 色 + 500 字重
                            //（已填态是 ink + 600）。副行是引导句。空态**没有**联系人行。
                            Text(isPickup ? HomeCopy.pickupPlaceholder : HomeCopy.dropoffPlaceholder)
                                .appGlassType(.t17)
                                .fontWeight(.medium)
                                .foregroundStyle(AppGlassColor.ink3)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)

                            Text(isPickup ? HomeCopy.pickupHint : HomeCopy.dropoffHint)
                                .appGlassType(.t15)
                                .foregroundStyle(AppGlassColor.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        } else {
                            Text(address.name)
                                .appGlassType(.t17)
                                .fontWeight(.semibold)
                                .foregroundStyle(AppGlassColor.ink)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)

                            if let region = trimmed(address.region) {
                                Text(region)
                                    .appGlassType(.t15)
                                    .foregroundStyle(AppGlassColor.ink2)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }

                            contactRow(for: address, isPickup: isPickup)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                }
                .contentShape(Rectangle())
            }

            mapButton(action: onTapMap)
        }
    }

    /// `.mark{width:28px;height:28px;border-radius:50%;background:var(--brand-soft);
    /// color:var(--brand);font-size:12px;font-weight:700;margin-top:1px}`；
    /// D = `primary` 实底 + 白字（`02-home-filled`）。
    private func addressBadge(letter: String, isPickup: Bool) -> some View {
        Text(letter)
            .font(AppGlassType.t13.font.weight(.bold))
            .foregroundStyle(isPickup ? AppGlassColor.teal : AppGlassColor.btnInk)
            .frame(width: AddressTileSpec.markSize, height: AddressTileSpec.markSize)
            .background {
                Circle().fill(isPickup ? AppGlassColor.soft : AppGlassColor.teal)
            }
            .padding(.top, AddressTileSpec.markTopInset)
            .accessibilityHidden(true)
    }

    /// 联系人行（`姓名 · 电话`，1 行 tail 截断、`layoutPriority(1)`、不被地图钮/圆标压缩）；
    /// D 行未填时显示 `+ Add recipient details *`（主色动作行，不编姓名）。
    @ViewBuilder
    private func contactRow(for address: HomeSendAddress, isPickup: Bool) -> some View {
        if let line = address.contactLine {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                AppGlyphView(.user, size: 13, weight: .regular)
                    .foregroundStyle(AppGlassColor.ink2)
                    .accessibilityHidden(true)
                Text(line)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
            }
        } else if !isPickup {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                AppGlyphView(.plus, size: 15, weight: .semibold)
                    .foregroundStyle(AppGlassColor.teal)
                    .accessibilityHidden(true)
                Text("\(HomeCopy.addRecipient) *")
                    .appGlassType(.t15)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.teal)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(HomeCopy.addRecipient) *")
        }
    }

    /// 行右侧地图钮（T784 ①：用户「要上下居中，然后小一点点这个边框，太大了」）。
    ///
    /// 设计稿 `render.py` `.mapbtn`（权威）：`width:40px;height:40px;border-radius:13px;
    /// border:1px solid var(--line)`、`svg{width:22px;height:22px}`、`.tile .mapbtn{margin-top:2px}`。
    /// → 视觉 **40×40、圆角 13、图标 22×22**；边框仍是 `AppStroke.hairline` 发丝边
    ///   （「边框太大」指方框整体尺寸，不是线宽）。
    /// 无障碍：视觉 40pt < 44pt 最小触控目标 → **热区按 44pt**（`.frame(44)` + `contentShape`）。
    /// 垂直居中：行内 `alignment: .center`，不顶到上边缘。
    private func mapButton(action: @escaping () -> Void) -> some View {
        // T860：裸 Button + 实底小方块 → AppPlainButton（原生 Button + .plain）+ L2 玻璃图标钮；
        // 图标走 AppGlyphView（语义 `.map`），以后换图标只改语义层。
        AppPlainButton(action: action) {
            // 视觉 40×40（方框），图标 22×22 居中；热区用 contentShape 扩到 44pt，
            // 但**不再套一层 44 的 frame**（那会把 40 的方框居中裁掉一圈背景）。
            AppGlyphView(.map, size: AddressTileSpec.mapIconSize, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: AddressTileSpec.mapSize, height: AddressTileSpec.mapSize)
                .glassSurface(.glassStrong, radius: AppGlassRadius.iconButton)
                .contentShape(Rectangle().inset(by: -(AppTouchTarget.minimum - AddressTileSpec.mapSize) / 2))
        }
        .fixedSize()
        .layoutPriority(0)
        .accessibilityLabel(L10n.text("send.place.pickOnMap"))
    }



    /// 卡底内嵌 `Send as [Pooled | Charter]`：复用 `AppSegmentedControl` + `SendServiceMode`（T732）。
    private var sendAsRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(HomeCopy.sendAsLabel)
                .appGlassType(.t17)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink)
                .fixedSize(horizontal: true, vertical: false)

            AppSegmentedControl(
                options: SendServiceMode.allCases.map {
                    AppSegmentedControl<SendServiceMode>.Option(
                        id: $0,
                        label: $0.title,
                        // 定稿 01 帧：Pooled = 包裹、Charter = 货车（与 Send/Carry 同图标语言）。
                        icon: $0 == .pooled ? AppIcon.Cargo.box : AppIcon.Vehicle.van
                    )
                },
                selection: serviceMode,
                glass: true,
                onSelect: onSelectServiceMode
            )
            .frame(maxWidth: .infinity)
        }
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.xs)
    }

    /// 紧贴地址卡下方约 16pt 的 `Next`（全宽深底胶囊；`AppScreen` 内容槽可滚，不沉底）。
    /// 主按钮。T787：整卡空态时**禁用**（设计稿 `.next.dis{background:var(--dis);color:var(--dis-ink)}`），
    /// 下方 10pt 处跟一行居中提示（`.hintline{margin-top:10px;font-size:13px;color:var(--ink2)}`）。
    /// 禁用交给 `AppButton` 的 `.disabled(...)`：系统自动处理灰态与命中，不再自造第二套。
    private var nextButton: some View {
        VStack(alignment: .leading, spacing: 0) {
            AppButton(HomeCopy.nextTitle, style: .primary, glass: true) {
                onNext()
            }
            .disabled(isEmptyAddressCard)

            if isEmptyAddressCard {
                Text(addressHint)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, AddressTileSpec.emptyHintTopGap)
            }
        }
    }

    /// 该侧地址是否未填（`name` trim 后为空）。T787 空态判据。
    private func isEmpty(_ address: HomeSendAddress) -> Bool {
        trimmed(address.name) == nil
    }

    /// 地址是否不完整：**任一侧**未填（T789）。
    ///
    /// 原先是 `&&`（只有两侧都空才算空态）→ 实测漏洞：只填 P、D 仍空时 Next 可点，
    /// 用户一路填到包裹/时间，最后在 Review 提交才被 `sendNeedMapPin` 拦下，白填一遍。
    /// 改成 `||` 让用户**在首页就被拦住**。
    /// （`buildRequestDraft` / `sendNeedMapPin` 那道最后防线保留不动 —— 本卡只是提前拦。）
    private var isEmptyAddressCard: Bool {
        isEmpty(pickup) || isEmpty(dropoff)
    }

    /// 底部提示行文案（T789 细分）：两侧都空用设计稿原句；只缺一侧时给准确的一句，
    /// 避免「取件已经有了却说『添加取件和送达地点』」的别扭措辞。
    private var addressHint: String {
        switch (isEmpty(pickup), isEmpty(dropoff)) {
        case (true, true): return HomeCopy.emptyHint
        case (true, false): return HomeCopy.emptyHintPickup
        case (false, true): return HomeCopy.emptyHintDropoff
        case (false, false): return ""
        }
    }

    private func trimmed(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

// MARK: - 无承运内容的构造（快照 / Preview / 测试）

extension HomeContent where CarryContent == EmptyView {
    /// 不传承运段（Carry 段渲染空白）；Send 段参数与主构造一致，全部带默认值。
    public init(
        segment: HomeSegment = .send,
        onSelectSegment: @escaping (HomeSegment) -> Void = { _ in },
        pickup: HomeSendAddress = .samplePickup,
        dropoff: HomeSendAddress = .sampleDropoff,
        serviceMode: SendServiceMode = .pooled,
        onTapPickup: @escaping () -> Void = {},
        onTapDropoff: @escaping () -> Void = {},
        onPickupMap: @escaping () -> Void = {},
        onDropoffMap: @escaping () -> Void = {},
        onSwap: @escaping () -> Void = {},
        onSelectServiceMode: @escaping (SendServiceMode) -> Void = { _ in },
        onNext: @escaping () -> Void = {}
    ) {
        self.init(
            segment: segment,
            onSelectSegment: onSelectSegment,
            carryContent: { EmptyView() },
            pickup: pickup,
            dropoff: dropoff,
            serviceMode: serviceMode,
            onTapPickup: onTapPickup,
            onTapDropoff: onTapDropoff,
            onPickupMap: onPickupMap,
            onDropoffMap: onDropoffMap,
            onSwap: onSwap,
            onSelectServiceMode: onSelectServiceMode,
            onNext: onNext
        )
    }
}

/// 三行入口复用组件（T481）：重复上次 / 已保存路线 / 历史。
///
/// 寄件第 1 步（SendParcelContent）与承运第 1 步（CarryCapacityContent）
/// 底部各调一份，布局与手势只有这一份实现。
/// 已保存路线/历史在对应页面（#175 / T480）合入主干前保持 Coming soon
/// （无 chevron、`announcesAsButton: false`），不以空闭包冒充可用。
///
/// T664 D1：第一行「重复上一次请求」历史列表尚未接线，落点只是新建链，
/// 名实不符。组件级去伪可点：去 chevron、去 onTap、右侧只读说明
/// （`HomeCopy.repeatUnavailable`），无障碍不报按钮；三处装配一致。
/// `onRepeat` 参数保留仅为兼容既有调用签名，不再挂到第一行手势上。
public struct HomeQuickEntries: View {

    private let onRepeat: () -> Void
    /// 已保存路线：T479 已合入主干。nil 表示调用方尚未接线，
    /// 此时该行保持 Coming soon（不画 chevron、不挂空闭包）。
    private let onSavedRoutes: (() -> Void)?
    /// 历史：T480 页已落地（T516 接线）。nil 时该行保持 Coming soon
    ///（不画 chevron、不挂空闭包），与已保存路线行同一处理。
    private let onHistory: (() -> Void)?
    /// 第一行语境文案（T539）：默认寄件原文案（标题+副标题）；
    /// 承运调用点传新标题且副标题 nil —— 无副标题不占位（AppListRow 条件渲染），
    /// 该行高度与另两行一致。动作/路由不变（仍 onRepeat）。
    private let repeatTitle: String
    private let repeatSubtitle: String?

    public init(
        onRepeat: @escaping () -> Void = {},
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil,
        repeatTitle: String = HomeCopy.repeatTitle,
        repeatSubtitle: String? = HomeCopy.repeatSubtitle
    ) {
        self.onRepeat = onRepeat
        self.onSavedRoutes = onSavedRoutes
        self.onHistory = onHistory
        self.repeatTitle = repeatTitle
        self.repeatSubtitle = repeatSubtitle
    }

    public var body: some View {
        VStack(spacing: 0) {
            // T664 D1：历史列表未接线前第一行只读——不画 chevron、不挂 onTap，
            // 右侧说明「暂无历史订单」，读屏不报按钮（announcesAsButton: false）。
            // 样例副标题（repeatSubtitle）不再渲染，避免暗示真有一条可重复的请求。
            AppListRow(
                symbol: AppIcon.Field.retry,
                title: repeatTitle,
                value: HomeCopy.repeatUnavailable,
                announcesAsButton: false
            )
            .padding(.vertical, AppSpacing.sm)

            AppFormDivider()

            if let onSavedRoutes {
                AppPlainButton(action: onSavedRoutes) {
                    AppListRow(
                        symbol: AppIcon.Field.saved,
                        title: HomeCopy.savedRoutesTitle,
                        showsChevron: true,
                        announcesAsButton: false
                    )
                    .padding(.vertical, AppSpacing.sm)
                    .contentShape(Rectangle())
                }
            } else {
                AppListRow(
                    symbol: AppIcon.Field.saved,
                    title: HomeCopy.savedRoutesTitle,
                    value: HomeCopy.comingSoon,
                    announcesAsButton: false
                )
                .padding(.vertical, AppSpacing.sm)
            }

            AppFormDivider()

            if let onHistory {
                AppPlainButton(action: onHistory) {
                    AppListRow(
                        symbol: AppIcon.Field.timeline,
                        title: HomeCopy.historyTitle,
                        showsChevron: true,
                        announcesAsButton: false
                    )
                    .padding(.vertical, AppSpacing.sm)
                    .contentShape(Rectangle())
                }
            } else {
                AppListRow(
                    symbol: AppIcon.Field.timeline,
                    title: HomeCopy.historyTitle,
                    value: HomeCopy.comingSoon,
                    announcesAsButton: false
                )
                .padding(.vertical, AppSpacing.sm)
            }
        }
    }
}

// MARK: - Previews

#Preview("Home · 设计图形态") {
    HomeContent()
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.background)
}

#Preview("Home · 深色") {
    HomeContent()
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.background)
        .preferredColorScheme(.dark)
}
