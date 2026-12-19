// OnwayUI —— 首页 H-01（Tab 1 · Send）：外壳（导航骨架 + 内容编排）
//
// 规格来源：
// - docs/design/glass-shots-v2/04-send-home.png（设计图渲染效果）
// - mobile_app/DesignPreview/DesignPreview/Screens/SendHomeScreen.swift（基准源码）
// - docs/design/SCREENS.md v1.2 H-01
//
// 与 LoginView / RegisterView 同一套拆法：
//
//   HomeContent  ← 纯内容（HomeContent.swift）：可离屏渲染，快照拍的就是它
//   HomeView     ← 外壳（本文件）：AppScreen + 内容编排 + 本 Tab 的导航栈
//
// 为什么内容不在这个文件里：`AppScreen` 的 body 是 `ScrollView`，
// `ImageRenderer` 渲染不了 scroll content，整页只剩背景 → 门禁 G-16 判 0 张。
//
// ═══════════════════════════════════════════════════════════════════════════
// 2026-12-11 修订：删掉页内分段（`AppSegmentedControl` + `initialSegment`）
// ═══════════════════════════════════════════════════════════════════════════
//
// 上一版这里有一个 Send / Carry 分段控件，`HomeView` 用 `@State HomeSegmentState`
// 持有选中态，`initialSegment` 参数留给深链 `/home?segment=carry` 用。
//
// 现在整条链路都不再需要，理由见 `OnwayApp.swift` 顶部那段：
// 「承运」已经是**第二个根 Tab**，不再是本页的一个分段。于是：
//
//   · 分段控件 → 删（Tab Bar 承担了同一件事，留着等于两套并存的切换器）
//   · `HomeSegmentState` → 删（分段没了，状态机无对象可管）
//   · `initialSegment` 参数 → 删（深链改成 `/carry`，落到另一个 Tab，不再进本页）
//   · `HomeSegment.swift` 整个文件 → 删（枚举 + 状态机 + 区块归属一并消失）
//
// 这个文件**没有**引入任何替代品：本页从「两段内容 + 一个切换器」变成
// 「一段内容」，代码是变少的。删东西不需要补偿。
//
// ─────────────────────────────────────────────────────────────────
// 本文件只做三件事
// ─────────────────────────────────────────────────────────────────
//   1. 套 AppScreen 导航骨架（标题 "Onway"）
//   2. 持有本 Tab 的导航路径（`NavigationStack` + 类型化路由）
//   3. 渲染 `HomeContent`
//
// 视觉细节一律在 HomeContent.swift；本文件不写任何卡片布局与字号。

import Foundation
import SwiftUI
import OnwayData
import OnwayDomain
import OnwayUIKit

// MARK: - 首页外壳

/// 首页（Tab 1 · Send）。
///
/// ⚠ 这一页**不是**「寄件人的首页」，它是**寄件这条工作流的首页**。
///   区分很重要：前者暗示「你以寄件人身份登录」，后者只是「你在这里发起寄件」。
///   同一个 User 账号同时拥有本页与 `CarryHomeView`，不存在身份切换
///   （IA-FLOW §3.1）。所以本页没有「当前模式」指示器，也没有切换确认。
// MARK: - 定位注入

/// 把 `LocationProviding` 沿视图树传下去。
///
/// 为什么用 Environment 而不是 init 参数：Tab 根页面必须是**零参构造**
/// （`HomeView()`），G-23 靠「独占一行的零参构造」识别 Tab 上挂了谁。
/// 改成 `HomeView(locationProvider:)` 会让那条门禁认不出任何 Tab 内容 —— 实测踩到过。
///
/// 默认值是 `PreviewLocationProvider`，所以 Preview 与既有测试不用改。
private struct LocationProviderKey: EnvironmentKey {
    static let defaultValue: LocationProviding = PreviewLocationProvider()
}

public extension EnvironmentValues {
    var locationProvider: LocationProviding {
        get { self[LocationProviderKey.self] }
        set { self[LocationProviderKey.self] = newValue }
    }
}

/// 建单前的本地校验失败（T739）：只带一条给用户看的文案。
///
/// 用专用类型而不是 `String` 当 `Result` 的 failure —— `Result` 的 Failure 必须
/// 符合 `Error`，而把文案包一层也让「这是本地校验、不是网络错误」在类型上可辨。
struct SendRequestValidationError: Error {
    let message: String
}

// MARK: - 首页 Send 段：联系人抽屉 / 地图选点目标（T733）

/// 首页 Send 段地址卡打开中的联系人抽屉。
enum HomeContactTarget: String, Identifiable, Equatable {
    /// P 行 → Sender details（预填当前寄件联系人 = 账号本人姓名电话）。
    case sender
    /// D 行 → Recipient details（未填时两栏空白、Save 禁用）。
    case recipient
    var id: String { rawValue }
}

/// 首页 Send 段地图选点目标（P / D 右侧地图圆钮）。
enum HomeMapTarget: String, Identifiable, Equatable {
    case pickup
    case dropoff
    /// T832：Carrier 三步下单的起点 / 终点（同一 `MapPickerView` 单字段入口）。
    case carryOrigin
    case carryDestination
    var id: String { rawValue }
}


// MARK: - T802：联系人弹层文案（下沉后的 AppContactSheet 由本页注入）

/// 联系人弹层的文案。原 `HomeContactSheet` 里直接引用 `HomeCopy`，下沉成 UIKit 原语后
/// 文案改由调用方注入（组件不认页面文案命名空间）。
private enum HomeContactSheetCopy {
    static func value(isSender: Bool) -> AppContactSheetCopy {
        AppContactSheetCopy(
            subtitle: isSender ? HomeCopy.senderSheetSubtitle : HomeCopy.recipientSheetSubtitle,
            nameLabel: HomeCopy.fullNameLabel,
            namePlaceholder: isSender ? "" : HomeCopy.recipientNamePlaceholder,
            phoneLabel: HomeCopy.phoneLabel,
            phonePlaceholder: HomeCopy.phonePlaceholder,
            saveTitle: HomeCopy.contactSave
        )
    }
}

public struct HomeView: View {

    // MARK: 依赖

    private let onSendEntry: () -> Void

    /// 定位能力，从 Environment 取（由 `RootView` 用 `AppDependencies.location` 注入）。
    ///
    /// 为什么不是 init 参数：Tab 根页面必须零参构造，见 `LocationProviderKey` 的注释。
    @Environment(\.locationProvider) private var locationProvider

    /// 本 Tab 内的导航路径。
    ///
    /// 为什么在 `HomeView` 自己身上放 `NavigationStack`，而不是让 `OnwayApp`
    /// 统一管：四个根 Tab 各自是独立的导航栈（IA-FLOW §2.2「Tab 各自一栈」），
    /// 在 `OnwayApp` 里放一个共用栈会让「从订单页返回」回到首页。
    ///
    /// 本卡只挂一条目的：`/send/parcel`（B1）。
    /// 后续 B2–B4 依次压栈即可，不需要改这里的结构。
    @State private var path: [HomeRoute] = []

    /// 当前选中哪个分段。
    ///
    /// 为什么状态放在外壳而不是内容层：内容层要保持无状态才可离屏渲染
    /// 和拍四态基线（`ImageRenderer` 每次渲染一份新的 View，
    /// `@State` 在里面不会被跨次保留，基线就不可复现）。
    /// 外壳持有状态，内容层只按传入的段渲染 —— 与 LoginView/LoginContent 同一拆法。
    ///
    /// 初始 `.send`：寄件是本产品主路径（寄件人发起请求是交易起点）。
    /// 全部订单页的分段（Active / Completed…）。由该页自己的分段控件驱动。
    @State private var ordersSection: OrdersListSection = .active
    @State private var segmentState: HomeSegment = .send

    // MARK: - 首页 Send 段：地址卡 / 联系人 / 服务方式 / 出价（T733 · Sender v3）

    /// 首页 Send 段地址卡 P 行（定稿 01/08/13 帧）。
    ///
    /// **T787：初始为空（设计稿 `01-home-empty-light.png` 的空态）** —— 用户要的是
    /// 「进去就是空态，我自己选地址」。空态由 `HomeSendAddress(name: "")` 触发
    /// （`HomeContent` 判 `name` trim 后为空即该侧未填）。
    /// 之前写死 `.samplePickup`，导致真机永远看不到空态、只有快照里能造。
    ///
    /// 点整块改姓名/电话（Sender details 抽屉），点右侧地图钮走 `MapPickerView` 选点回填地名。
    @State private var pickupAddress = HomeSendAddress(name: "")
    /// 首页 Send 段地址卡 D 行。联系人未填（`contactName/contactPhone == nil`）时
    /// 卡面显示「+ Add recipient details *」；填了显示联系人行（定稿 13 帧）。
    /// T787：同 P 行，初始为空。
    @State private var dropoffAddress = HomeSendAddress(name: "")
    /// Send as 选择（T732 `SendServiceMode`）：Pooled / Charter。
    @State private var sendServiceMode: SendServiceMode = .pooled
    /// 打开中的联系人抽屉：Sender details / Recipient details（`AppSheet`）。
    @State private var contactSheetTarget: HomeContactTarget?
    /// 打开中的地图选点：复用既有 `MapPickerView` 单字段入口。
    @State private var mapPickerTarget: HomeMapTarget?
    /// 复核页 `onAmountChange` 回传整数 RM 换算出的出价。
    /// 走 `SendReviewAmount.offeredPriceMoney` → 既有 `RequestDraft.userOfferedPrice`
    /// 的 `Money(cents: RM×100, "MYR")` 口径（T732 契约；不另造价格类型）。
    @State private var userOfferedPrice: Money?

    // MARK: - 寄件流程草稿
    //
    // 输入沿流程往后传，所以状态提在本页持有。
    // 每一步的 `onNext` 把当前草稿改掉再 push 下一页 —— 不用
    // `@Observable` 模型类：值类型已经够表达，多一层对象只会
    // 让「这一页的数据从哪来」变难追。
    //
    // T733：新建链起终点/联系人在上面的地址卡（不再经 B2 `.sendPlace`）；
    // `sendPlace` 只留给编辑链（B2 编辑页 `SendPlaceView`）与旧编辑回显。
    @State private var sendPlace: SendPlaceDraft = SendPlaceDraft()
    @State private var sendTime: SendTimeDraft = SendTimeDraft()
    /// B1 草稿（T423）：类型 + 自定义品名（仅「其他」时有值）+ 数量/备注（T732）。
    /// 复核页 Order details 回显。
    @State private var sendParcel: SendParcelDraft = SendParcelDraft()

    // MARK: - 承运流程草稿
    @State private var carryCapacity: CarryCapacityDraft = CarryCapacityDraft()
    /// 地址+时间草稿（T481）：第 2 步地址与第 3 步时间共用一份，时间页提交后写回。
    @State private var carryRoute: CarryRouteDraft = CarryRouteDraft()

    // MARK: - Carrier 三步下单草稿（T832 · Sender 同款三步）

    /// 承运主页 / Step 1 运力 / Step 2 时间 / Step 3 核对 四页共用的一份草稿（T830 类型）。
    @State private var carryOrderDraft: CarryOrderDraft = CarryOrderDraft()
    /// 发布成功 → 回承运首页 + Tab bar 上方悬浮卡「正在匹配订单」（T829）。
    @State private var carryMatchingCardVisible = false
    /// 发布请求进行中：Step 3 主按钮换成「发布中…」+ 禁用防连点。
    @State private var isPublishingCarryOrder = false
    /// 发布成功的信号（同 Sender `submittedOrderId` 的根视图退栈口径）：true → 根视图清栈。
    @State private var carryOrderPublished = false
    /// 发布失败：留 Step 3 + 一次性可读 Toast（不伪造成功、不写成功态）。
    @State private var carryPublishErrorMessage: String?
    @State private var showsCarryPublishError = false


    // MARK: 初始化

    /// - Parameter onSendEntry: 点「发布寄件请求」时的外部回调（深链 / 埋点用）。
    ///   内部 push 仍会执行，所以传空闭包时按钮照样能跳。
    /// 正在取消哪一单（`nil` = 抽屉没开）。
    ///
    /// 放在栈宿主里而不是详情页里：抽屉盖住的是整页，且详情页的 `onCancel`
    /// 本来就是回调形态（内容层不持有抽屉状态）。两个入口各自持有一份，
    /// 表现完全一致。
    @State private var cancellingOrderId: CancelTarget?
    /// 取消原因（抽屉里的 4 选 1）。
    ///
    /// **只有这一份**（T538）：T425 时代宿主与抽屉内容层各持一份
    /// `$cancelReason`，两份可能不一致（T509「选 Incorrect details、
    /// 时间线却是 Plans have changed」）。现在 `CancelOrderContent` 的
    /// `onConfirm` 把所选原因传出来，本 @State 只是接收口并原样转发给
    /// 仓储与时间线记账，不再与抽屉内部各选各的。每次打开抽屉时由
    /// `CancelTarget` 的新单号重置为 `.default`（见 `cancelSheet` 的
    /// `.onAppear` 归位与 `confirmCancel` 的入参）。
    @State private var cancelReason: CancelOrderReason = .planChanged

    /// 本次会话刚提交的寄件单号（T424）。`nil` = 还没发过单，小卡不渲染。
    ///
    /// 为什么是会话内状态而不是落库：建单的真实落库在 T425（取消/编辑同一单）。
    /// 本卡只做「提交回主页见小卡 → 点卡进匹配」，小卡只读不操作，
    /// 所以这里只留一个单号做信号，不伪造订单对象、不触碰仓储。
    /// 重启后小卡消失——后端接上后由服务端状态驱动（见 T424 卡面边界）。
    @State private var submittedOrderId: String?

    // MARK: - 建单提交（T739）
    //
    // 新建链 `.sendReview` 的 Submit 走既有 `RequestRepository.createRequest`。
    // 三个状态各自独立：
    //   · isSubmittingOrder  请求在飞 → Review 的按钮转 loading 且禁用（防连点）
    //   · submitErrorMessage 失败原因（可读文案）→ 既有 AppToast 提示、留在 Review 可重试
    //   · submittedOrderId   成功后才写（用服务端返回的 orderId，不再随机）
    /// 建单请求进行中（防连点）。
    @State private var isSubmittingOrder = false
    /// 建单失败的一次性提示文案；nil = 无错误。
    @State private var submitErrorMessage: String?
    /// 控制失败 toast 的显示（`AppToast` 需要 Binding<Bool>）。
    @State private var showsSubmitError = false

    /// 匹配悬浮卡是否收成了左侧小窗（T707）。
    ///
    /// 用户原话：「如果左滑它，就拉到左边，然后出现一个小窗口，一点击又拉大」。
    /// 只活在本会话里（与 submittedOrderId 同寿命）：再次提交新单时回展开态
    /// （见 `.onChange(of: submittedOrderId)`），不落盘、不引新路由。
    @State private var isMatchCardCollapsed = false

    /// 左拖悬浮卡的实时位移（pt，≤0 = 向左，仅跟手反馈）。
    /// 松手时过阈值收成小窗，没过阈值弹回 0（见 `matchCardDragGesture`）。
    @State private var matchCardDragX: CGFloat = 0

    // MARK: T714 M1 呼吸光环动效状态

    /// 入场驱动位（T714）：首次出现时由 onAppear 置 true，驱动
    /// spring(.48,.80) 的 scale 0.94→1（anchor .bottom）/ y +18→0 / opacity 0→1。
    @State private var matchCardEntranceOn = false
    /// 入场只播一次（T714）：收窗后再点开走「回弹」，不重播入场。
    @State private var matchCardHasEntered = false
    /// 无框呼吸相位（T720）：true = 外扩态——整卡 1.000 ↔ 1.012，且软阴影
    /// 半径同相位轻微脉动（不是描边，不画任何轮廓）。
    @State private var matchCardBodyBreathing = false
    /// 点小窗展开时的阴影 bloom（T720 无框语言，替代 halo flash）：
    /// 1 → 0 / 240ms easeOut，阴影半径短暂 +6pt 再回落。
    @State private var matchCardShadowBloom: Double = 0

    /// 系统「减弱动态效果」（T714）：true 时取消光环 / 整卡呼吸 / 过冲，
    /// 入场与收展改为 200ms crossfade（状态切换与全部功能保留）。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 订单仓储（T425）：取消真接线的调用对象，不再只关抽屉。
    ///
    /// 默认值是与样例单号对齐的种子仓储（`OrderDetailSampleData.seededRepository`）：
    /// Tab 根必须零参构造（G-23），不能从 `AppDependencies` 注入全局仓储，
    /// 局限见种子那份注释。后端接上后改根注入、删这里的默认。
    private let orders: any OrderRepository

    /// 承运接单仓储（T428）：司机在任务详情点 Accept 真调 `acceptRequest` 落库。
    ///
    /// 注入方式与 `orders` 同口径（T425）：init 默认参数兜底，
    /// `OnwayApp` 的 Tab 壳构造时传入 `AppDependencies.requests`，
    /// 这样 `HomeView()` 仍可零参构造（G-23 不破）。
    /// 默认值取与样例单号对齐的种子仓储，预览与既有测试不受影响。
    private let requests: any RequestRepository

    /// 匹配仓储（T464）：匹配页真刷新与进页加载的调用对象。
    ///
    /// 为什么必须注入：`matchResult` 之前是写死的样例值
    /// （`MatchesSample.filled`），下拉刷新拿不到任何新东西 —— 那正是
    /// 「假接线」。本卡把 `matchCandidates(requestId:)` 接进来，刷新才
    /// 真的重新问一次，结果才可能变。
    ///
    /// 注入方式与 `orders` / `requests` 同口径（T425 / T428）：
    /// init 默认参数兜底（种子 Mock），`OnwayApp` 的 Tab 壳构造时传
    /// `AppDependencies.routes`，`HomeView()` 仍可零参构造（G-23 不破）。
    private let routes: any RouteRepository

    /// 任务详情接单状态机（T428）。
    ///
    /// 状态放在栈宿主（HomeView）而不是详情页内容层：内容层要保持
    /// 无状态才可离屏渲染拍基线（`@State` 在 `ImageRenderer` 里不跨次保留）。
    /// `destination(for:)` 是本文件唯一挂路由处，装配时把这一份状态
    /// 传给 `TaskDetailView`，再由它透传给内容层。
    @State private var acceptState: AcceptState = .idle

    /// 正在接哪一单（requestId）。`nil` = 没有进行中的接单请求。
    ///
    /// 与 `acceptState` 分开存：状态机只回答「现在什么阶段」，
    /// 不回答「哪一单」——成功后要 push 的是这单一单的详情。
    @State private var acceptingRequestId: String?

    // MARK: - 承运发布状态（T579）

    /// 第 4 步 Publish 正在发（`true` 时按钮转 loading、不可再点）。
    /// 状态放宿主而不是内容层：内容层保持无状态，发布结果由这里回填。
    @State private var carryPublishing = false

    /// 本次发布已成功。成功后成功横幅停留当前页（不清栈、不闪退）；
    /// 同时 `CarryRestrictionsView` 的连点防护读这一份，防重复发。
    @State private var carryPublishSucceeded = false

    /// 发布失败信息（4xx / 网络 / 坐标缺失等）。非 nil 时第 4 步留页展示，
    /// 用户可改完重试；`nil` 表示无错误（初态或已成功）。
    @State private var carryPublishError: String?

    /// 匹配结果（T464）。原来是**写死的样例值**，现在由仓储驱动。
    ///
    /// 初值取 `MatchesSample.filled` 而不是空态，有两条理由：
    ///   1. 首帧不该空着 —— 进页会立刻发查询，但那次查询要等一个
    ///      网络往返；空态闪一下会让用户以为「这单没人接」。
    ///   2. 与 T460 的骨架配合：`isLoading` 期间盖住正文，
    ///      查询回来再替换，用户看不到中间的错值。
    ///
    /// 为什么是 `@State` 而不是 `let`：刷新要能替换它。
    /// 状态住在栈宿主（HomeView）而不是 `MatchesView`，
    /// 与 `acceptState` 同一取舍 —— 内容层保持无状态才可离屏渲染拍基线。
    @State private var matchResult: MatchResult = MatchesSample.filled

    /// 匹配结果是否正在加载（T464）。驱动 T460 的骨架分支。
    ///
    /// 只在**首次进页**时为 true：刷新已有数据时用户手上有一份能看的列表，
    /// 用骨架整页盖掉反而像「页面重载了」。下拉刷新有自己的系统指示器
    /// （`.refreshable`），两者不重复。
    @State private var isLoadingMatches = false

    /// 匹配结果已加载过（T464）。避免每次重绘都发一次查询。
    @State private var hasLoadedMatches = false

    /// 当前用于查询匹配的请求号（T464）。
    ///
    /// `matchCandidates(requestId:)` 必须带一个能定位「哪一单」的 id。
    /// 主线（`.matches`）从刚填的寄件草稿推；订单链（`.orderMatches`）
    /// 用订单号。两者都拿不到时退回 DEBUG 种子 id —— 见 `matchRequestId`。
    @State private var matchRequestId: String = ""

    /// 匹配刷新失败的一次性轻提示（T464）。
    ///
    /// 第 ④ 条口径：失败**保留原结果**、只轻提示。所以这里只置这个 Bool，
    /// 绝不动 `matchResult` —— 用户手上那份列表原样留着。
    @State private var showMatchRefreshFailed = false

    /// 本会话/本栈已取消成功的单号。详情据此覆写为已取消态
    /// （按钮随状态自然消失）；全部订单页据此把该单从两段都过滤掉——
    /// 已取消单若按状态映射会落进 Completed 段，可副文案仍是旧的
    /// （如「2 matches found」），是假话，所以两段都不显示。
    @State private var cancelledIds: Set<String> = []

    /// 每次取消的入口状态与所选原因（T538），供时间线生成连贯链。
    ///
    /// `cancelledIds` 只回答「这单取消了」，时间线还需要「从哪个状态取消、
    /// 因为什么」：Accepted 取消应是 Published→Accepted→Cancelled(原因)，
    /// 写死的 pending 入口链会把已接单的单画成没接过单（T509 Bug2）。
    /// 只在本栈取消成功的单上有记录；样例里本来就 cancelled 的单
    /// （GP-2540）不在表中，走 DemoHistory 的默认入口。
    @State private var cancelledFrom: [String: OrderStatus] = [:]
    @State private var cancelReasons: [String: CancelOrderReason] = [:]

    /// 取消请求进行中。防重复点「Cancel order」重入。
    @State private var isCancelling = false

    /// 取消失败的提示文案。非 nil 时在抽屉里显示、抽屉保持打开可重试。
    @State private var cancelError: String?

    /// 任务进度推进成功后的最新状态（T586），按订单号记。
    ///
    /// 进度页的 `job` 来自 `OrderProgressSampleData` 样例（状态固定
    /// `inTransit`，与仓储脱钩）——推进成功后若不覆写，返回这一页状态
    /// 原地不动（与 T556 修的「首页列表不跟随取消」同形）。与
    /// `cancelledIds` 同一取舍：宿主持覆写、内容层保持无状态。
    @State private var advancedStatusByOrder: [String: OrderStatus] = [:]

    /// 推进请求进行中。防连点重复提交（契约要求重复推进返回 409，
    /// 不是幂等成功，所以前端必须拦住第二次点击）。
    @State private var isAdvancing = false

    /// 推进失败提示（T591）。非 nil 时在进度页按钮卡上方留页展示
    /// 错误横幅；每次新推进开始先清空，避免上一单的失败留在下一单。
    @State private var advanceError: String?

    public init(
        onSendEntry: @escaping () -> Void = {},
        orders: any OrderRepository = OrderDetailSampleData.seededRepository,
        requests: any RequestRepository = RequestRepositoryMock.seeded(),
        routes: any RouteRepository = RouteRepositoryMock.seeded()
    ) {
        self.onSendEntry = onSendEntry
        self.orders = orders
        self.requests = requests
        self.routes = routes
    }

    // MARK: - Send 段·联系人抽屉 / 地图选点（T733）

    /// 联系人抽屉配置（`AppSheet`）：标题按当前目标切换；定稿 10/12 帧无关闭叉（只有 grabber）。
    private var contactSheetConfig: AppSheetConfig {
        let isSender = (contactSheetTarget ?? .sender) == .sender
        return AppSheetConfig(
            title: isSender ? HomeCopy.senderSheetTitle : HomeCopy.recipientSheetTitle,
            detents: [.medium, .large],
            showsCloseButton: false
        )
    }

    /// 联系人抽屉内容：预填/空白取当前地址行，Save 写回（去空白后姓名/电话均非空才可点）。
    @ViewBuilder
    private var contactSheetContent: some View {
        let target = contactSheetTarget ?? .sender
        let isSender = target == .sender
        let address = isSender ? pickupAddress : dropoffAddress
        AppContactSheet(
            copy: HomeContactSheetCopy.value(isSender: isSender),
            initialName: address.contactName ?? "",
            initialPhone: address.contactPhone ?? "",
            onSave: { name, phone in
                if isSender {
                    pickupAddress.contactName = name
                    pickupAddress.contactPhone = phone
                } else {
                    dropoffAddress.contactName = name
                    dropoffAddress.contactPhone = phone
                }
                contactSheetTarget = nil
            }
        )
        .id(target)
    }

    /// 地图选点（复用既有 `MapPickerView` 单字段入口：`lockedRole` + `onConfirmSingle`）：
    /// 确认后把 `point.displayText`（有反查地址用地址，否则坐标串）回填地名，区域清空
    /// （新地点没有区域数据，不保留旧地点的区域造成错配）。
    @ViewBuilder
    private func mapPickerSheet(for target: HomeMapTarget) -> some View {
        switch target {
        case .pickup, .dropoff:
            let address = target == .pickup ? pickupAddress : dropoffAddress
            MapPickerView(
                locationProvider: locationProvider,
                lockedRole: target == .pickup ? .pickup : .dropoff,
                // T737：该字段已在地图上选过点 → 带着坐标重开，落点回到用户上次选的位置
                // （地名一并带上，反查前就能显示上次选的地名）。没有坐标时 nil，行为同旧版。
                initialPoint: address.coordinate.map {
                    MapPickerPoint(coordinate: $0, address: address.name)
                },
                onConfirmSingle: { point in
                    let name = point.displayText
                    // displayText 回填地名、清空旧区域（新地点没有区域数据）；
                    // 坐标一并存下（T737），供重开地图与互换使用。
                    if target == .pickup {
                        pickupAddress.name = name
                        pickupAddress.region = ""
                        pickupAddress.coordinate = point.coordinate
                    } else {
                        dropoffAddress.name = name
                        dropoffAddress.region = ""
                        dropoffAddress.coordinate = point.coordinate
                    }
                    mapPickerTarget = nil
                },
                onBack: {
                    mapPickerTarget = nil
                }
            )
            .ignoresSafeArea(edges: .bottom)

        case .carryOrigin, .carryDestination:
            // T832：Carrier 三步下单的起/终点点位。同一 `MapPickerView` 单字段入口
            // （lockedRole 复用取件/送达语义：起=取件徽章色、终=送达徽章色）；
            // 确认后回填「展示名 + 坐标」到共享草稿 `carryOrderDraft`。
            let isOrigin = target == .carryOrigin
            let name = isOrigin ? carryOrderDraft.origin : carryOrderDraft.destination
            let coordinate = isOrigin ? carryOrderDraft.originPoint : carryOrderDraft.destinationPoint
            MapPickerView(
                locationProvider: locationProvider,
                lockedRole: isOrigin ? .pickup : .dropoff,
                initialPoint: coordinate.map {
                    MapPickerPoint(coordinate: $0, address: name)
                },
                onConfirmSingle: { point in
                    let pickedName = point.displayText
                    if isOrigin {
                        carryOrderDraft.origin = pickedName
                        carryOrderDraft.originPoint = point.coordinate
                    } else {
                        carryOrderDraft.destination = pickedName
                        carryOrderDraft.destinationPoint = point.coordinate
                    }
                    mapPickerTarget = nil
                },
                onBack: {
                    mapPickerTarget = nil
                }
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: - Body

    public var body: some View {
        // NavigationStack 包在外面：AppScreen 的 `.navigationTitle` 需要栈祖先，
        // 否则标题不会出现（与 OnwayApp 里那段注释是同一件事）。
        //
        // `path` 是类型化路由（数组），不走字符串硬编码——IA-FLOW §2.3
        // 明确要求「路由要有唯一事实来源，禁止字符串硬编码」。
        NavigationStack(path: $path) {
            homeScreen
                .navigationDestination(for: HomeRoute.self) { route in
                    destination(for: route)
                }
                // 取消抽屉挂在栈根上：`detail.onCancel` 只负责把单号放进
                // `cancellingOrderId`，抽屉本身由这一层弹。
                //
                // `item:` 而不是 `isPresented:` —— 抽屉需要单号来渲染摘要行，
                // 布尔开关表达不了「哪一单」。
                .sheet(item: $cancellingOrderId) { target in
                    cancelSheet(for: target.orderId)
                }
                // 提交后退回主页（T424）：根视图监听 `submittedOrderId`，
                // 从 nil 变有值时清栈。destination 闭包里 `path.removeAll()`
                // 实测只退一级，栈宿主改 path 才是可靠路径。
                .onChange(of: submittedOrderId) { _, newValue in
                    if newValue != nil {
                        path.removeAll()
                        // T707：新单从展开大卡起步（上一单收成的小窗不复用）。
                        isMatchCardCollapsed = false
                    }
                }
                // T832：Carrier 三步发布成功 → 清栈回承运首页，并亮出悬浮卡「正在匹配订单」。
                // 在根视图改 `path`（同 T424 口径）：destination 闭包里清栈只能退一级。
                .onChange(of: carryOrderPublished) { _, published in
                    guard published else { return }
                    path.removeAll()
                    carryMatchingCardVisible = true
                    carryOrderPublished = false
                }
        }
        // 进匹配页时查一次（T464，卡面「进页与下拉各刷一次」）。
        //
        // `task(id:)` 的 id 用**导航栈深度**：从首页 push 进 `.matches`
        // 时 path 变长，id 变了就重跑；返回时也重跑（那时查询是廉价的，
        // 且能让返回后看到的列表是最新的）。
        //
        // ⚠️ 只在这一页真的在栈上时才查：`path.last` 判一下，
        // 首页根视图不该在每次重绘时发匹配查询 —— 那会把「匹配」变成
        // 一个进首页就要付的成本。
        .task(id: matchTaskKey) {
            guard isOnMatchesPage else { return }
            // 进页查询也要按**当前是哪一页**选单号（T464 修正）：
            //   · `.matches`      → 寄件草稿口径（`effectiveMatchRequestId`）
            //   · `.orderMatches` → 该订单号
            // 之前这里一律走草稿口径，订单链于是查了 `REQ-SEED-1`
            // （「算过了没候选」），进页就显示空态 —— 实机实测抓到的。
            // 已经加载过就不再盖骨架（返回时重查，用户手上还有列表）。
            await loadMatches(requestId: pendingMatchRequestId, showSkeleton: !hasLoadedMatches)
        }
        // 刷新失败的一次性轻提示（T464）：复用 AppToast，
        // 与 T460 的 `MatchesView` 里那条同语义 —— 保留旧列表，只说一句。
        .appToast(
            isPresented: $showMatchRefreshFailed,
            message: L10n.text("common.loadFailed"),
            tone: .info
        )
        // T739：建单失败的一次性提示（留在 Review、不写单号、可重试）。
        // 用 `.info`：`AppToast` 目前只有 success/info 两档（加 error 档要改
        // OnwayUIKit 的 AppToast，不在 T739 allowed 内），失败文案本身已说明问题。
        .appToast(
            isPresented: $showsSubmitError,
            message: submitErrorMessage ?? L10n.text("send.review.submitFailed"),
            tone: .info
        )
        // T832：Carrier 发布失败的一次性提示（文案与 interaction-spec §6 一致：路线没发出去，请重试）。
        .appToast(
            isPresented: $showsCarryPublishError,
            message: carryPublishErrorMessage ?? L10n.text("carry.order.publishFailed"),
            tone: .info
        )
        // T733：地图选点（复用既有 MapPickerView，单字段锁 P 或 D）。
        .sheet(item: $mapPickerTarget) { target in
            mapPickerSheet(for: target)
        }
        // T733：联系人抽屉（Sender details / Recipient details，走既有 AppSheet）。
        .appSheet(
            isPresented: Binding(
                get: { contactSheetTarget != nil },
                set: { if !$0 { contactSheetTarget = nil } }
            ),
            config: contactSheetConfig,
            onClose: { contactSheetTarget = nil }
        ) {
            contactSheetContent
        }
    }

    /// 当前是否停在匹配页（`.matches` 或 `.orderMatches`）。
    private var isOnMatchesPage: Bool {
        switch path.last {
        case .matches, .orderMatches: return true
        default: return false
        }
    }

    /// 进页那一刻该查哪一单（T464）。
    ///
    /// `nil` = 交给 `effectiveMatchRequestId`（草稿口径，`.matches` 用）；
    /// 订单链返回订单号，避免查成另一单。
    private var pendingMatchRequestId: String? {
        if case .orderMatches(let orderId) = path.last { return orderId }
        return nil
    }

    /// `task(id:)` 的触发键：栈深度 + 当前页身份。
    ///
    /// 用「深度 + 是否在匹配页」而不是直接拿 `path`：
    /// `HomeRoute` 是 `Hashable`，把它整个当 id 也能用，但那样
    /// 「换个订单号」和「同一个页面重进」都会触发重查 —— 后者是浪费。
    /// 现在只有「进入了匹配页」或「换了一单」才会真正变。
    private var matchTaskKey: String {
        guard let last = path.last else { return "root" }
        switch last {
        case .matches: return "matches-\(path.count)"
        case .orderMatches(let id): return "orderMatches-\(id)-\(path.count)"
        default: return "idle-\(path.count)"
        }
    }

    /// 取消抽屉。两个入口（列表 / 首页）用的是同一份实现。
    ///
    /// T425 起「Cancel order」真接线：调仓储 `cancelOrder`，成功才关抽屉、
    /// 并把该单记进 `cancelledIds`（详情刷新为已取消态、列表过滤掉）；
    /// 失败留抽屉 + 显示 `cancelError` 可重试，不做本地假翻转。
    /// 抽屉内容层（`CancelOrderContent`）没有错误/loading 参数，所以失败
    /// 提示在外层包一层 `VStack`——抽屉本体不改（一行没动）。
    ///
    /// T538：原因只用抽屉传出的所选值（`onConfirm(selected)`）。本文件
    /// 的 `@State cancelReason` 只是该传出值的接收口；每次打开新单的
    /// 抽屉先归位 `.default`，与抽屉内部每开必默认一条口径一致。
    private func cancelSheet(for orderId: String) -> some View {
        let detail = OrderDetailSampleData.detail(for: orderId)
        return VStack(alignment: .leading, spacing: AppSpacing.lg) {
            CancelOrderContent(
                orderId: orderId,
                cargoName: detail.cargoName,
                status: detail.status,
                reason: $cancelReason,
                onConfirm: { selected in
                    cancelReason = selected
                    confirmCancel(orderId, reason: selected)
                },
                onKeep: {
                    cancelError = nil
                    cancellingOrderId = nil
                }
            )
            if let cancelError {
                Text(cancelError)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear {
            // 新单开抽屉：原因归位默认项（与 CancelOrderSheetModifier
            // 「每次重新打开都回到默认值」同一口径）。失败留抽屉重试时
            // 不走这里（sheet 没关），所选值保持。
            if cancelReason != .default {
                cancelReason = .default
            }
        }
    }

    /// 确认取消（T425）：真调仓储。
    ///
    /// 成功 → 记进 `cancelledIds` 关抽屉；失败 → 只设 `cancelError`，
    /// 抽屉不动（`cancellingOrderId` 不清空），用户可改原因再点一次。
    /// 成功时同时记入口状态 + 所选原因（T538），供时间线生成
    /// Published→Accepted→Cancelled(原因) 的连贯链。
    private func confirmCancel(_ orderId: String, reason selected: CancelOrderReason) {
        guard !isCancelling else { return }
        isCancelling = true
        cancelError = nil
        let fromStatus = detail(for: orderId).status
        let reason = selected.rawValue
        Task {
            do {
                _ = try await orders.cancelOrder(id: orderId, reason: reason)
                cancelledFrom[orderId] = fromStatus
                cancelReasons[orderId] = selected
                cancelledIds.insert(orderId)
                cancellingOrderId = nil
            } catch {
                cancelError = L10n.text("order.cancel.failed")
            }
            isCancelling = false
        }
    }

    /// 司机接单提交（T428）：真调 `RequestRepository.acceptRequest`。
    ///
    /// 状态流转（卡面第 2 条）：
    ///   `idle/failed → submitting → accepted(orderId)`（push 详情）
    ///                            `↘ takenByOther`（409，留页）
    ///                            `↘ gone`（404，留页提示返回）
    ///                            `↘ failed`（网络/500，可重试）
    ///
    /// 防连点：首请发出即置 `.submitting`，`AcceptState.isButtonDisabled`
    /// 让按钮在 submitting/终态下不可点 —— 这是 M-09-12 的唯一防线，
    /// 不再额外加 Bool 守卫（两个守卫会打架，见 Domain 层注释）。
    ///
    /// 409 不改本地态：`takenByOther` 只替换详情内容区（被抢界面），
    /// 原任务字段不被「假装已接」污染，与 M-09-11 一致。
    /// 成功落点：push 本栈的 `.orderDetail(orderId)`（拍板口径），
    /// 不切 Tab —— 从承运详情接单后看自己那单的进展，返回应回任务列表。
    private func confirmAccept(requestId: String) {
        guard acceptState != .submitting else { return }
        acceptState = .submitting
        acceptingRequestId = requestId
        Task {
            do {
                let accepted = try await requests.acceptRequest(id: requestId)
                acceptState = .accepted(orderId: accepted.orderId)
                path.append(.orderDetail(accepted.orderId))
            } catch AppError.conflict {
                // 409 已被别人原子抢占：留页，内容替换为被抢界面。
                acceptState = .takenByOther
            } catch AppError.notFound {
                // 404 已下架：留页提示返回，不弹错、不假装成功。
                acceptState = .gone
            } catch {
                // 网络/500：可重试（failed 态给 Retry，已接线）。
                acceptState = .failed
            }
        }
    }

    /// 接单失败重试（T428）：从 `.failed` 回到提交。
    private func retryAccept() {
        guard let requestId = acceptingRequestId else { return }
        confirmAccept(requestId: requestId)
    }

    /// 任务进度推进（T586）：内容层本地预检通过后回调到这里，真调仓储落库。
    ///
    /// 链路：`OrderStateMachine.validate`（内容层已做）→ 本函数守卫连点 →
    /// `orders.updateStatus`（Live 先拉详情再预检、Mock 同样双查）。
    ///   成功 → 覆写 `advancedStatusByOrder`，本页按钮/状态卡随新状态变；
    ///          详情装配的 `detail(for:)` 与时间线 `timelineEvents(for:)`
    ///          同读这张表，返回即联动（与取消链同口径）。
    ///   失败 → 设 `advanceError`（T591 的 `carry.progress.advance.failed`）：
    ///          状态不变、按钮恢复可点、留页可重试，横幅由内容层画。
    ///   409（已被别人推进）→ 走 `refreshAdvancedStatus` 拉最新状态覆写，
    ///          不重发原请求（06-order-status 的 409 口径）。
    private func confirmAdvance(orderNumber: String, to target: OrderStatus) {
        guard !isAdvancing else { return }
        isAdvancing = true
        advanceError = nil
        Task {
            do {
                let result = try await orders.updateStatus(id: orderNumber, to: target, remark: nil)
                advancedStatusByOrder[orderNumber] = result.order.status
            } catch AppError.conflict {
                await refreshAdvancedStatus(orderNumber: orderNumber)
            } catch {
                // 留页可重试：状态不变，只挂失败横幅，按钮恢复可点。
                advanceError = OrderProgressCopy.advanceFailed
            }
            isAdvancing = false
        }
    }

    /// 预检失败/409 时的刷新（T586）：拉仓储最新状态覆写集合。
    ///
    /// 拉不到（404/网络）就保持原样——这一页没有错误展示位，
    /// 静默失败比弹一个无文案的提示更诚实；状态仍由下一次推进纠正。
    private func refreshAdvancedStatus(orderNumber: String) async {
        guard let fresh = try? await orders.fetchOrderDetail(id: orderNumber) else { return }
        advancedStatusByOrder[orderNumber] = fresh.status
    }

    /// 详情装配（T425）：样例详情 + 本栈的取消覆写。
    ///
    /// 取消成功后同一单详情状态变 `CANCELLED`，`canEdit` / `canCancel` /
    /// `canViewMatches` 随状态一并变 false，按钮自然消失，不另写分支。
    private func detail(for orderId: String) -> OrderDetail {
        let base = OrderDetailSampleData.detail(for: orderId)
        if cancelledIds.contains(orderId) {
            return OrderDetailSampleData.cancelled(base)
        }
        // T586：本栈刚推进成功的单，详情状态跟随覆写（否则推进后回详情
        // 仍是旧状态，与进度页打架——与 `cancelledIds` 覆写同口径）。
        // 全参重建照 `OrderDetailSampleData.cancelled(_:)` 同款写法：
        // 逐字段搬运、只换 status，statusText 是旧状态的服务端副文案
        // （如「Arriving today」），推进后已过期，故置 nil 不假装新鲜。
        if let advanced = advancedStatusByOrder[orderId], advanced != base.status {
            return OrderDetail(
                orderId: base.orderId,
                status: advanced,
                statusText: nil,
                pickupLabel: base.pickupLabel,
                dropoffLabel: base.dropoffLabel,
                distanceText: base.distanceText,
                windowText: base.windowText,
                cargoName: base.cargoName,
                serviceType: base.serviceType,
                weightText: base.weightText,
                itemNote: base.itemNote,
                carrier: base.carrier,
                totalAmount: base.totalAmount
            )
        }
        return base
    }

    /// 进度页的 job 装配（T586）：样例字段 + 本栈推进覆写后的最新状态。
    ///
    /// 状态只从覆写表现取，样例里的其余字段（起终点/金额/寄件人）仍是
    /// 展示样例——真实订单数据接 `fetchOrderDetail` 是另一条链（见
    /// `OrderDetailView` 的进页重拉），不在本卡范围。
    private func progressJob(for orderNumber: String) -> OrderProgressJob {
        let sample = OrderProgressSampleData.job(for: orderNumber)
        // T591 DEBUG 接缝：`-uitest-progress-status accepted|pickedUp|inTransit`
        // 只在无覆写时给 GP-2614 一个同态初值，使真机能从 Accepted 起走完
        // 四态（推进仍真调 `orders.updateStatus`）。种子订单同态在
        // `OrderDetailSampleData.seededRepository` 同参同步。Release 编译期剔除。
        #if DEBUG
        let seededStatus: OrderStatus? = orderNumber == "GP-2614"
            ? UITestProgressStatus.requested
            : nil
        #else
        let seededStatus: OrderStatus? = nil
        #endif
        guard let latest = advancedStatusByOrder[orderNumber] ?? seededStatus,
              latest != sample.status else {
            return sample
        }
        return OrderProgressJob(
            orderNumber: sample.orderNumber,
            status: latest,
            pickup: sample.pickup,
            dropoff: sample.dropoff,
            parcel: sample.parcel,
            collectCash: sample.collectCash,
            senderName: sample.senderName,
            senderDetail: sample.senderDetail,
            senderPhone: sample.senderPhone,
            arrivalText: sample.arrivalText
        )
    }

    /// 编辑回填种子（T425）：用该单详情回填寄件三步草稿后由调用方压栈。
    ///
    /// 有源填、无源留空重选，不假装全字段：
    ///   · 起终点：详情的 `pickupLabel` / `dropoffLabel` 填 B2 文本框；
    ///   · 品名：`cargoName` 按 `SendParcelDraft(cargoName:)` 的标签映射进 B1；
    ///   · 时间窗：详情只有 `windowText` 文案、无结构化时刻，重置为默认草稿重选；
    ///   · 重量：草稿本身无重量字段（B1 校验正整数 kg，`1.2 kg` 这类
    ///     文案补不进去），留空重填。
    private func seedEditDrafts(for orderId: String) {
        let detail = OrderDetailSampleData.detail(for: orderId)
        sendPlace = SendPlaceDraft(pickup: detail.pickupLabel, dropoff: detail.dropoffLabel)
        sendParcel = SendParcelDraft(cargoName: detail.cargoName)
        sendTime = SendTimeDraft()
    }

    /// 编辑保存后退栈（T425）：移除本单的四个编辑页，停回详情。
    ///
    /// 不写 `submittedOrderId`（那是新建链发单小卡的信号），不发任何请求——
    /// 编辑接口后端未定稿（U-2：`docs/backend/02-delivery-create.md`
    /// 没有 `PUT/PATCH /delivery-requests/{id}`），定稿前只退栈停预览。
    private func finishEdit(orderId: String) {
        path.removeAll { route in
            switch route {
            case .editParcel(let id), .editPlace(let id),
                 .editTime(let id), .editReview(let id):
                return id == orderId
            default:
                return false
            }
        }
    }

    /// 全部订单页可见订单（T425）：样例订单去掉本栈已取消成功的单。
    private var visibleOrders: [OrdersListOrder] {
        OrdersListSampleData.orders(in: ordersSection)
            .filter { !cancelledIds.contains($0.id) }
    }

    /// 时间线页的事件集（T463）：按订单当前状态取演示历史。
    ///
    /// 用 `allOrders` 而不是 `visibleOrders`：取消成功的单已从列表过滤掉，
    /// 但它的时间线仍应能打开（详情刷新为已取消态后点进时间线），事件集要
    /// 按它**取消后的**状态给。状态口径与 `detail(for:)` 一致（`cancelledIds`）。
    ///
    /// 查不到该单 → 返回 `[]` 走空态（真正无事件的场景，不硬塞假事件）。
    ///
    /// T538：本栈刚取消的单还要带上入口状态与所选原因，否则已接单取消
    /// 会被画成「发布→取消」（缺 Accepted 站、原因写死）。没记账的单
    /// （样例里本来就 cancelled 的 GP-2540）走默认入口生成器。
    private func timelineEvents(for orderId: String) -> [StatusHistoryEvent] {
        guard let order = OrdersListSampleData.allOrders.first(where: { $0.id == orderId }) else {
            return []
        }
        let status: OrderStatus = cancelledIds.contains(orderId)
            ? .cancelled
            : (advancedStatusByOrder[orderId] ?? order.status)
        if let from = cancelledFrom[orderId], let reason = cancelReasons[orderId] {
            return TimelineDemoHistory.events(
                for: status,
                orderId: orderId,
                cancelledFrom: from,
                cancelReason: reason
            )
        }
        return TimelineDemoHistory.events(for: status, orderId: orderId)
    }

    /// 首页那一屏本身（不含导航栈）。
    private var homeScreen: some View {
        // **没有大标题**（T487，用户两轮拍板后的最终口径）。
        //
        // 第一轮用户说「在 Home 就是 Home，你搞个 Send 是什么意思」，我以为是改名；
        // 紧接着用户又说「首页标题不要了」「没必要搞一个左上角标题」。
        // 所以最终口径不是把 "Send" 改成 "Home"，也不是用大标题换小标题，
        // 而是**彻底不传**。
        //
        // 写法：整段隐藏导航栏（`.toolbar(.hidden, for: .navigationBar)`）。
        // 实测了「`title: ""` + `.inline`」的退路 —— 它会留一条系统发丝分界线
        // 和一段标准栏高，用户明确要求「没有线、不留空白、不留半透明位」，
        // 所以退路不成立。真正的「没有导航栏」只能藏栏本身。
        //
        // 问候语副标题：T733 起按 Sender v3 定稿 01/08/13 帧**已移除** ——
        // 首页顶部只有 `Send / Carry` 分段，不再有问候语行（`subtitle: nil`）。
        AppScreen(title: "", subtitle: nil, titleDisplayMode: .inline) {
            // ─────────────────────────────────────────────────────────────
            // ⚠ 与 T170 的交接契约（本卡先按目标形态写，见下）
            // ─────────────────────────────────────────────────────────────
            // 这里调的是 **T170 落地后的** `HomeContent` 契约：
            //
            //     public init(onSendEntry: @escaping () -> Void = {})
            //
            // 两个变化，都由「承运变成第二个 Tab」直接推出：
            //
            //   1. `segment:` 消失 —— 分段不存在了，内容层不该再被问「你是哪一段」。
            //      内容层只剩一种内容：寄件首页。
            //
            //   2. `onCarryEntry` 消失 —— 本页**没有**承运入口了（它在 Carry Tab）。
            //      一个所有调用方都只能传 `{}` 的参数是死参数：它不表达任何意图，
            //      却会让人以为「这里本该有承运入口，只是没接」。
            //      按「用类型把错法堵死」的口径，它必须删掉而不是留着占位。
            //
            // 当前 `HomeContent.swift` 仍是旧签名（`segment:` + `onCarryEntry`），
            // 所以本文件与它在 T170 落地前**编不过**。这是卡面明确接受的中间态：
            // 本卡负责的范围内（`HomeView` / `OnwayApp` / `CarryHomeView` / Tests）
            // 不存在任何残留的分段引用；唯一编不过的位置在 T170 的 `HomeContent.swift`。
            //
            // 为什么不在本卡顺手把 `HomeContent` 也改了：它正被 T170 并行改造，
            // 两边同时改同一个文件必然互相覆盖。
            HomeContent(
                segment: segmentState,
                onSelectSegment: { selected in
                    segmentState = selected
                },
                carryContent: {
                    // T832：承运 Tab 可见路径全部走新三步下单（Sender 同款）：
                    // 主页 → Step 1 运力 → Step 2 时间 → Step 3 核对 → 发布回首页 + 悬浮卡。
                    // 旧 `CarryHomeContent` 及其 C1–C4 页面文件保留（其它入口还在用），
                    // 但承运 Tab 里不再渲染旧主页。
                    CarryOrderHomeContent(
                        draft: carryOrderDraft,
                        onSwap: {
                            // 互换起点/终点（含各自落点坐标）。
                            let previousOrigin = carryOrderDraft.origin
                            let previousOriginPoint = carryOrderDraft.originPoint
                            carryOrderDraft.origin = carryOrderDraft.destination
                            carryOrderDraft.originPoint = carryOrderDraft.destinationPoint
                            carryOrderDraft.destination = previousOrigin
                            carryOrderDraft.destinationPoint = previousOriginPoint
                        },
                        onTapOrigin: { mapPickerTarget = .carryOrigin },
                        onTapDestination: { mapPickerTarget = .carryDestination },
                        onSelectDispatchMode: { mode in
                            carryOrderDraft.dispatchMode = mode
                        },
                        // 方法引用而非字面量 `onNext: {` —— 既有结构测试按第一个
                        // `onNext: {` 定位寄件段 Next 闭包（SendParcelStructureTests），
                        // 这里不抢那个锚点；行为不变：未落点拦截（双保险），落点齐 → push Step 1。
                        onNext: advanceToCarryOrderCapacity
                    )
                },
                // ── T733（Sender v3 · 3/3）：地址卡数据 + 接线 ──
                pickup: pickupAddress,
                dropoff: dropoffAddress,
                serviceMode: sendServiceMode,
                onTapPickup: { contactSheetTarget = .sender },
                onTapDropoff: { contactSheetTarget = .recipient },
                onPickupMap: { mapPickerTarget = .pickup },
                onDropoffMap: { mapPickerTarget = .dropoff },
                onSwap: {
                    // 互换圆钮（定稿 01 帧）：P/D 两行整组对调（地名 / 区域 / 联系人 / 地图坐标）。
                    let previousPickup = pickupAddress
                    pickupAddress = dropoffAddress
                    dropoffAddress = previousPickup
                },
                onSelectServiceMode: { mode in
                    sendServiceMode = mode
                },
                // Next（地址卡下方约 16pt）：保留外部回调 hook，然后压入 B1。
                // 外部回调（onSendEntry）与内部导航都执行（同旧主操作卡口径）。
                onNext: {
                    onSendEntry()
                    path.append(.sendParcel)
                }
            )
        } footer: {
            // 进行中小卡（T424）：刚提交完一单时贴在 TabBar 上方浮一层。
            //
            // 形态按用户最新定稿：**透明原生底栏上的浮层**，不加灰底横条——
            // 底栏本身的透明化由 T427 恢复系统半透明材质，本卡不碰。
            // 小卡只做轻浮层：半透明材质底 + 一行文案 + chevron，高度 ≤44。
            // `AppScreen` 的 footer 走 `safeAreaInset(.bottom)`，内容自动避让、
            // 键盘弹起时一起上顶，不需要手算避让高度。
            //
            // 没有在途单（`submittedOrderId == nil`）时整条不渲染：
            // 小卡是「我刚发了单」的信号，不是常驻入口。
            if submittedOrderId != nil {
                inProgressCard
            }
            // T832/T829：发布成功后回承运首页 + Tab bar 上方悬浮卡「正在匹配订单」
            // （只在承运段显示；Sender 的浮卡与它互不抢：各自按各自信号出现）。
            if carryMatchingCardVisible, segmentState == .carry {
                CarryMatchingCard(draft: carryOrderDraft)
            }
        }
        // 整段藏起导航栏（T487）：大标题与导航栏底线、标准栏高都不留。
        // 子页面（push 进来）会按自己的需要恢复导航栏 ——
        // `.toolbar(.hidden)` 只在这一页生效，push 后子页有自己的栏。
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    /// 匹配悬浮卡（T697 拆层，T707 放大/可收窗）：状态标题 + 单号路线副行。
    ///
    /// 点卡 → 匹配列表（`.matches`）。本卡只读：不放取消/编辑按钮——
    /// 那是 T425（取消落库点）+ T417b（编辑 mode）的事，小卡上放操作按钮
    /// 定稿已否决（防误触，且取消要二次确认）。
    /// 标题按候选数分流：`matchResult` 为 `.candidates` 且非空 → 有候选态
    /// （✓ 图标 + `home.active.candidates` %@ count，传 String），
    /// 其余（空/未查/失败）→ 等待态（◷ 图标 + `home.active.waiting`），不编数。
    /// 副行 `home.active.meta`（单号 · 路线）：无路线只显单号，无单号隐藏副行。
    /// 单行整句键 `home.active.submitted` 保留作兜底不删（T693）。
    ///
    /// T707（用户亲口）：卡片放大一点、路线名要完整显示、左滑收成左侧小窗
    /// 点击展开。实现口径：
    ///   · 展开态：标题 body semibold、副行 subheadline 并允许折两行完整显示
    ///     取送地（不再 `.truncationMode(.head)`）；内边距 lg、去掉了本卡
    ///     自带的一圈横向 padding（AppFooterBar 已给 pageHorizontal），
    ///     卡面更宽更高；
    ///   · 左拖：`matchCardDragX` 跟手（只许向左），松手位移过
    ///     `matchCardCollapseThreshold` 收成左侧小窗，未过阈值弹回；
    ///     `DragGesture(minimumDistance:)` 确保轻点不会被认成拖动；
    ///   · 小窗：仍是同一图标态（clock / checkmark.circle）+ chevron，
    ///     贴左（footer 槽内 leading），点按区 ≥ `AppTouchTarget.minimum`，
    ///     点它 → withAnimation 展开回大卡；不消失、不走路由；
    ///   · 展开态轻点仍 `path.append(.matches)`；无障碍 label 都读全量
    ///     （标题 + 完整副行，不读被截断的视觉片段）。
    @ViewBuilder
    private var inProgressCard: some View {
        let candidateCount: Int = {
            if case .candidates(let pool) = matchResult { return pool.count }
            return 0
        }()
        let hasCandidates = candidateCount > 0
        let titleText = hasCandidates
            ? HomeCopy.activeCandidates(count: candidateCount)
            : HomeCopy.activeWaiting
        let metaText: String? = {
            guard let orderId = submittedOrderId, !orderId.isEmpty else { return nil }
            let routeParts = [pickupAddress.name, dropoffAddress.name]
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let route = routeParts.joined(separator: " → ")
            return route.isEmpty
                ? orderId
                : HomeCopy.activeMeta(orderId: orderId, route: route)
        }()
        let fullLabel = metaText.map { "\(titleText) · \($0)" } ?? titleText

        if isMatchCardCollapsed {
            collapsedMatchCard(hasCandidates: hasCandidates, label: fullLabel)
        } else {
            expandedMatchCard(
                hasCandidates: hasCandidates,
                titleText: titleText,
                metaText: metaText,
                label: fullLabel
            )
            // T714 M1 入场：spring(.48,.80) scale .94→1（anchor .bottom）
            // / y +18→0 / opacity 0→1。Reduce Motion → 只走 opacity 200ms。
            .scaleEffect(
                reduceMotion ? 1 : (matchCardEntranceOn ? 1 : Self.matchCardEnterScaleFrom),
                anchor: .bottom
            )
            .offset(y: reduceMotion ? 0 : (matchCardEntranceOn ? 0 : Self.matchCardEnterOffsetY))
            .opacity(matchCardEntranceOn ? 1 : 0)
            // T720 无框呼吸：整卡轻微 scale 1.000 ↔ 1.012（easeInOut 1.6s
            // autoreverse）；同相位的阴影半径脉动在卡身 shadow 里读
            // `matchCardBodyBreathing`——无描边、无 overlay。
            .scaleEffect(reduceMotion ? 1 : (matchCardBodyBreathing ? Self.matchCardBreathScaleTo : 1))
            // 拖动跟手（T707）：只改 x，不动布局。
            // T804：卡身换成原生 Button（`AppPlainButton`）后，普通 `.gesture` 抢不过
            // Button 的内部手势 —— 左拖会被当成点按（进匹配列表、卡不收窗）。
            // 用 `.highPriorityGesture`：位移 ≥ minimumDistance 由拖动接管，
            // 小于阈值的轻点仍落给 Button。
            .offset(x: matchCardDragX)
            .highPriorityGesture(matchCardDragGesture)
            .transition(expandedMatchCardTransition)
            .onAppear { matchCardDidAppear() }
        }
    }

    // MARK: - T714 M1 动效（T720 去框后：不再有 halo 描边层）

    /// 展开卡过渡（T714）：scale .55 anchor .leading + opacity（收窗 .34/.86、
    /// 展开 .34/.76 的 spring 自然带 1.035 级过冲）；Reduce Motion → opacity。
    private var expandedMatchCardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: Self.matchCardCollapseScale, anchor: .leading)
                .combined(with: .opacity),
            removal: .scale(scale: Self.matchCardCollapseScale, anchor: .leading)
                .combined(with: .opacity)
        )
    }

    /// 小窗过渡（T714）：与展开卡对称；Reduce Motion → opacity。
    private var collapsedMatchCardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: Self.matchCardCollapseScale, anchor: .leading)
                .combined(with: .opacity),
            removal: .opacity
        )
    }

    /// 展开卡出现（T714）：首次播入场 spring；每次出现都重启呼吸光环
    /// （repeatForever 需重新置位才会重新起转）。
    private func matchCardDidAppear() {
        if !matchCardHasEntered {
            matchCardHasEntered = true
            if reduceMotion {
                withAnimation(.easeInOut(duration: Self.matchCardCrossfadeDuration)) {
                    matchCardEntranceOn = true
                }
            } else {
                withAnimation(.spring(
                    response: Self.matchCardEnterResponse,
                    dampingFraction: Self.matchCardEnterDamping
                )) {
                    matchCardEntranceOn = true
                }
            }
        }
        guard !reduceMotion else { return }
        matchCardBodyBreathing = false
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: Self.matchCardBodyBreathPeriod).repeatForever(autoreverses: true)) {
                matchCardBodyBreathing = true
            }
        }
    }

    // MARK: - T707 悬浮卡两态（展开大卡 / 左侧小窗）

    /// 悬浮卡图标托（两态共用）：有候选 ✓ / 等待 ◷，主色 16pt 档、28pt 托。
    private func matchCardIcon(hasCandidates: Bool) -> some View {
        Image(systemName: hasCandidates ? AppIcon.Field.checkmarkCircle : AppIcon.Field.clock)
            .font(AppFont.body)
            .foregroundStyle(AppColor.primary)
            .frame(width: AppTile.size, height: AppTile.size)
            .background(
                AppColor.tileFill,
                in: RoundedRectangle(cornerRadius: AppTile.radius, style: .continuous)
            )
            .accessibilityHidden(true)
    }

    /// 展开大卡（T707）：标题 + 完整副行（最多两行，不截断）。
    private func expandedMatchCard(
        hasCandidates: Bool,
        titleText: String,
        metaText: String?,
        label: String
    ) -> some View {
        AppPlainButton(action: {
            // 展开态轻点仍进匹配列表（T424 原口径）；拖动在
            // DragGesture(minimumDistance:) 处被拿走，不会走到这里。
            path.append(.matches)
        }) {
            HStack(alignment: .top, spacing: AppSpacing.md) {
                matchCardIcon(hasCandidates: hasCandidates)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(titleText)
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let metaText {
                        Text(metaText)
                            .font(AppFont.subheadline)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                }

                Spacer(minLength: AppSpacing.xs)

                Image(systemName: AppIcon.Nav.forward)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: AppTouchTarget.minimum, alignment: .leading)
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, AppSpacing.lg)
            // T720 无框语言（用户原话「悬浮卡片怎么还有框」）：不画 border 描边、
            // 不画 halo 轮廓线——只靠不透明 surface 底 + AppShadow.md 软阴影浮起。
            .background(AppColor.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
            .shadow(
                color: AppShadow.mdColor,
                radius: expandedMatchCardShadowRadius,
                x: 0,
                y: AppShadow.mdOffsetY
            )
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
        }
        .padding(.bottom, AppSpacing.sm)
        .accessibilityLabel(label)
    }

    /// 左侧小窗（T707）：收窗后贴左的胶囊，图标态 + chevron 保留点击入口。
    /// 点它 → 展开回大卡（不进 Matches）。
    private func collapsedMatchCard(hasCandidates: Bool, label: String) -> some View {
        AppPlainButton(action: { expandMatchCard() }) {
            HStack(spacing: AppSpacing.xs) {
                matchCardIcon(hasCandidates: hasCandidates)

                Image(systemName: AppIcon.Nav.forward)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
            .frame(minWidth: AppTouchTarget.minimum, minHeight: AppTouchTarget.minimum)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.sm)
            // T720 无框：小窗同样不画 border 描边，只留 surface 底 + 软阴影。
            .background(AppColor.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
            .shadow(
                color: AppShadow.mdColor,
                radius: AppShadow.mdRadius,
                x: 0,
                y: AppShadow.mdOffsetY
            )
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
        }
        .padding(.bottom, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(label)
        .transition(collapsedMatchCardTransition)
    }

    /// 左拖收窗手势（T707）：只认向左的位移；松手过阈值收成小窗，否则回弹。
    private var matchCardDragGesture: some Gesture {
        DragGesture(minimumDistance: Self.matchCardDragMinimum)
            .onChanged { value in
                matchCardDragX = min(0, value.translation.width)
            }
            .onEnded { value in
                if value.translation.width <= -Self.matchCardCollapseThreshold {
                    collapseMatchCard()
                } else {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                        matchCardDragX = 0
                    }
                }
            }
    }

    /// 收成左侧小窗（T707）：spring(.34,.86)；Reduce Motion → 200ms crossfade。
    private func collapseMatchCard() {
        if reduceMotion {
            withAnimation(.easeInOut(duration: Self.matchCardCrossfadeDuration)) {
                isMatchCardCollapsed = true
                matchCardDragX = 0
            }
            return
        }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            isMatchCardCollapsed = true
            matchCardDragX = 0
        }
    }

    /// 从小窗展开回大卡（T714 M1 回弹 / T720 去框）：spring(.34,.76) 回弹
    /// （.55→1 的 transition 带过冲 ~1.035，anchor .leading）+ 阴影 bloom
    /// （半径短暂 +6pt 后 240ms easeOut 回落，替代原 halo flash）；
    /// Reduce Motion → 200ms crossfade、无 bloom。
    private func expandMatchCard() {
        if reduceMotion {
            withAnimation(.easeInOut(duration: Self.matchCardCrossfadeDuration)) {
                isMatchCardCollapsed = false
                matchCardDragX = 0
            }
            return
        }
        matchCardShadowBloom = 1
        withAnimation(.easeOut(duration: Self.matchCardBloomDuration)) {
            matchCardShadowBloom = 0
        }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
            isMatchCardCollapsed = false
            matchCardDragX = 0
        }
    }

    /// 展开大卡的软阴影半径（T720 无框语言）：基础档 `AppShadow.mdRadius`
    /// （12）；等待/有候选呼吸时随整卡 scale 同相位 +4（12→16）；点小窗展开
    /// 的 bloom 再 +6 并 240ms 回落。Reduce Motion 恒为基础档、不动。
    /// 只调半径、颜色始终 `AppShadow.mdColor`（同一 md 口径，不新造色）。
    private var expandedMatchCardShadowRadius: CGFloat {
        guard !reduceMotion else { return AppShadow.mdRadius }
        let breath: CGFloat = matchCardBodyBreathing ? Self.matchCardShadowBreathDelta : 0
        let bloom: CGFloat = CGFloat(matchCardShadowBloom) * Self.matchCardShadowBloomDelta
        return AppShadow.mdRadius + breath + bloom
    }

    // MARK: T714 M1 动效参数（照 T711 README §3.1，全部具名）

    /// 入场起始 scale / 下移量。
    private static var matchCardEnterScaleFrom: CGFloat { 0.94 }
    private static var matchCardEnterOffsetY: CGFloat { 18 }
    /// 入场 spring(response:dampingFraction:)。
    private static var matchCardEnterResponse: Double { 0.48 }
    private static var matchCardEnterDamping: Double { 0.80 }
    /// 整卡呼吸（T720 无框语言）：1.000 ↔ 1.012，easeInOut 1.6s autoreverse。
    private static var matchCardBreathScaleTo: CGFloat { 1.012 }
    private static var matchCardBodyBreathPeriod: Double { 1.6 }
    /// 呼吸时软阴影半径的同相位脉动增量（pt）：AppShadow.mdRadius 12 → 16。
    private static var matchCardShadowBreathDelta: CGFloat { 4 }
    /// 点小窗展开的阴影 bloom：半径 +6pt → 240ms easeOut 回落。
    private static var matchCardShadowBloomDelta: CGFloat { 6 }
    private static var matchCardBloomDuration: Double { 0.24 }
    /// Reduce Motion 的 crossfade 时长（200ms）。
    private static var matchCardCrossfadeDuration: Double { 0.2 }

    /// 左拖收窗的位移阈值（pt）：xxl×2 = 64，过此松手才收成小窗。
    private static var matchCardCollapseThreshold: CGFloat { AppSpacing.xxl * 2 }

    /// 拖动手势最小位移（pt）：轻点低于此值不启动拖动（避免轻点被认成拖）。
    private static var matchCardDragMinimum: CGFloat { AppSpacing.lg }

    /// 收/展过渡的缩放起点（小窗 ↔ 大卡的形变幅度）。
    private static var matchCardCollapseScale: CGFloat { 0.55 }

    // 路由表 `HomeRoute` 在同目录 `HomeRoute.swift`（T355 抽出）：
    // 加页面改那个文件，改装配改这里，两者互不挡。本文件只留装配。


    @ViewBuilder
    private func destination(for route: HomeRoute) -> some View {
        switch route {
        // ── 寄件流程 B1 → B2 → B3 → B4 ──
        case .sendParcel:
            // T685：新建链把当前 sendParcel 草稿种回去——返回再进时
            // 尺寸/重量从草稿恢复（此前恒空起步、往返全丢）。
            // T733：旧三行入口参数已废（T732 起 B1 不再渲染 HomeQuickEntries），清掉 call site；
            // B1 的 Next 直接进 B3 `.sendTime`（新建链跳过旧 B2 `.sendPlace`，该 case 已删）。
            SendParcelView(
                initial: sendParcel
            ) { draft in
                sendParcel = draft
                path.append(.sendTime)
            }
        case .sendTime:
            SendTimeView(initial: sendTime) { draft in
                sendTime = draft
                path.append(.sendReview)
            }
        case .sendReview:
            SendReviewView(
                draft: reviewDraft(),
                isSubmitting: isSubmittingOrder,
                // T747：Review 要「一屏看完」——大标题会把导航栏撑成展开态（约 96pt），
                // 三张卡 + 底栏在 402×874 上放不下。改 inline 后标题只占导航栏一行，
                // 省下的高度正好让三卡与 Submit 同屏（内容层仍是同一个 AppScreen，
                // 键盘/滚动口径不变）。
                titleDisplayMode: .inline,
                onAmountChange: { amountRM in
                    // T733：金额步进回调（整数 RM）→ 既有 userOfferedPrice（Money，分=RM×100）。
                    userOfferedPrice = SendReviewAmount.offeredPriceMoney(amountRM)
                }
            ) {
                // T739：真实建单（`POST /delivery-requests`）。
                //
                // 成功：用服务端返回的 `order.orderId` 作为 `submittedOrderId`
                // （不再随机 GP-xxxx），走既有 `.onChange(of: submittedOrderId)`
                // 回主页 + 悬浮小卡逻辑。**不在这里 `path.removeAll()`**：在
                // `navigationDestination` 闭包里改 `path` 只退一级（实测 2026-12-14），
                // 退栈交给根视图的 `.onChange`。
                //
                // 失败：留在 Review、不写单号、不伪造成功，用既有 AppToast 给可读文案。
                submitSendRequest()
            }
            // T747：推入页不显示 TabBar（定稿「推入页无底栏」）。
            // 只挂在 Review 这一个 destination 上：首页根视图不加，返回后系统自动恢复。
            // `.tabBar` 是 iOS 专有 ToolbarPlacement，macOS 宿主（快照/测试）编不过，
            // 与 AppScreen 里 `.navigationBarTitleDisplayMode` / `.toolbar` 同一 `#if os(iOS)` 惯例。
            .modifier(HidesTabBarOnPush())

        // ── 编辑寄件单 B1 → B2 → B3 → B4（T425，仅 PENDING）──
        // 页面与新建链共用同一批外壳，草稿由详情回填（`seedEditDrafts`）、
        // B4 走 `.edit` 模式（按钮文案 Save changes）。Save 只退栈到详情，
        // 不发请求、不写单号——编辑接口后端未定稿（U-2）。
        case .editParcel(let orderId):
            // initial 按单号现算、不读 `sendParcel`：点 Edit 的同一事务里
            // 先种 @State 再压栈时，destination 求值可能先于状态提交、读到旧草稿
            // （T425 实测：种子已算出 other，B1 却拿到默认 parcel）。现算与
            // `seedEditDrafts` 同源（同一份详情、同一映射），结果一致；
            // `.id(orderId)` 保证换单编辑时是新视图身份、种子重新生效，
            // 同一单内返回 B1 时身份不变、用户已改的选择不被种子覆盖。
            SendParcelView(
                initial: SendParcelDraft(
                    cargoName: OrderDetailSampleData.detail(for: orderId).cargoName
                )
            ) { draft in
                sendParcel = draft
                path.append(.editPlace(orderId: orderId))
            }
            .id(orderId)
        case .editPlace(let orderId):
            // initial 按单号现算、不读 `sendPlace`：同 B1 的时序问题
            // （点 Edit 同一事务里先种 @State 再压栈，destination 可能先求值）。
            // `.id(orderId)` 保证换单是新身份；同一单内返回 B2 不被种子覆盖已改值。
            SendPlaceView(
                initial: SendPlaceDraft(
                    pickup: OrderDetailSampleData.detail(for: orderId).pickupLabel,
                    dropoff: OrderDetailSampleData.detail(for: orderId).dropoffLabel
                ),
                locationProvider: locationProvider
            ) { draft in
                sendPlace = draft
                path.append(.editTime(orderId: orderId))
            }
            .id(orderId)
        case .editTime(let orderId):
            SendTimeView(initial: sendTime) { draft in
                sendTime = draft
                path.append(.editReview(orderId: orderId))
            }
        case .editReview(let orderId):
            SendReviewView(
                draft: editReviewDraft(),
                mode: .edit
            ) {
                finishEdit(orderId: orderId)
            }

        // ── 承运流程 C1 → C2 → C3 ──
        case .carryRoute(let seedDraft):
            // T481 四步链第 2 步（地址）：只收地址两项，时间在第 3 步独立页。
            // 草稿从路由关联值取（T456）：入参与 destination 求值同源，无 @State 时序问题。
            CarryRouteView(
                initialDraft: seedDraft ?? CarryRouteDraft(),
                locationProvider: locationProvider
            ) { draft in
                carryRoute = draft
                path.append(.carryTime(draft))
            }
            .id(seedDraft?.origin ?? "__new__")
        case .carryCapacity:
            // T658 五步链第 1 步（运力）：选完车先去「可带什么」（第 2 步，
            // 可空过），再由那页进地址步——不在选车页塞可带三段。
            // T685：改 @Binding 直连 $carryCapacity（与可带页同口径）——
            // 本页不再整份写回，返回再点 Next 不再盖掉可带页已写的值。
            CarryCapacityView(draft: $carryCapacity) {
                path.append(.carryCanCarry)
            }
        case .carryCanCarry:
            // T658 五步链第 2 步（可带什么）：复用同一份 carryCapacity 草稿的
            // carry* 七字段（不新建第二份草稿类）。T678 改 Binding 直连：
            // 本页字段变更即写回 carryCapacity，返回再进不丢（原本地副本只在
            // Next 写回，返回丢 501）。全空放行（validateCanCarry）。
            CarryCanCarryView(draft: $carryCapacity) {
                path.append(.carryRoute(carryRoute))
            }
        case .carryTime(let draft):
            // T481 四步链第 3 步（时间）：直接调用 T478 共享组件（role:.carry）。
            CarryTimeView(initial: draft) { updated in
                carryRoute = updated
                path.append(.carryRestrictions)
            }
        // ── 顺路带：可接任务列表 C4 / 任务详情 / 送达确认 ──
        case .carryAvailable:
            // T585 接线：C4 内容层（已验收规格）此前只有快照测试在拍，
            // 真实 App 零调用。取数走种子样例口径（与快照测试
            // `CarryAvailableSnapshotTests` 同源两条），不走仓储：
            // `CarryAvailableJob` 是展示模型（detour/payout 已拼好），
            // 走 `fetchAvailableRequests` 要在本文件再拼一遍格式化，
            // 等于把 C4 的格式化逻辑搬进来。后端接线时整段换仓储，
            // 路由与页面签名不变。Route 头与首页承运段显示的是同一条路线。
            CarryAvailableView(
                state: .loaded(
                    route: CarryCurrentRoute(
                        summary: "Pavilion KL → Mid Valley",
                        detail: "Departing 14:30 · Perodua Bezza"
                    ),
                    jobs: [
                        CarryAvailableJob(
                            id: "GP-2614",
                            cargo: "Small parcel · Express",
                            spec: "2 kg · 30×20×10 cm",
                            payout: "RM 18.00",
                            detour: "0.8 km",
                            pickup: "Pavilion KL",
                            dropoff: "Mid Valley",
                            timing: "Pickup in 35 min"
                        ),
                        CarryAvailableJob(
                            id: "GP-2609",
                            cargo: "Documents · Same day",
                            spec: "0.5 kg · 30×22×3 cm",
                            payout: "RM 12.00",
                            detour: "1.2 km",
                            pickup: "KL Sentral",
                            dropoff: "Bangsar South",
                            timing: "Tomorrow morning"
                        ),
                    ]
                ),
                // 路线头「Change」→ C1 改路线（IA：C4 在承运链内，改路线回 C1）。
                onChangeRoute: { path.append(.carryRoute(carryRoute)) },
                // 点单条 → 既有 C5 任务详情（按 id 取数）。
                onSelectJob: { id in path.append(.carryTaskDetail(id)) }
            )
        case .carryTaskDetail(let requestId):
            TaskDetailView(
                task: TaskDetailSampleData.task(for: requestId),
                // T428 真接线：`isActionAvailable: true` + 真调仓储落库。
                //
                // 之前这里传 `false`（承运侧无仓储、按钮明确禁用），
                // 那是 T183 缺陷形态（点了没反应）的对治。现在
                // `RequestRepository.acceptRequest` 已落地 Live+Mock，
                // 按钮启用、状态机 `acceptState` 由本宿主持有：
                //   submitting 防连点 → accepted push `.orderDetail`
                //   takenByOther(409)/gone(404) 留页替换内容区
                //   failed 可重试
                // 自单硬挡在仓储层（Mock `available` 排除 +
                // `accept` 抛 `forbidden`，已核），前端 TaskDetail
                // 本期不补 `senderId` 再挡 —— PR 正文如实写明。
                state: acceptState,
                isActionAvailable: true,
                onAccept: { confirmAccept(requestId: requestId) },
                onRetry: { retryAccept() },
                onBackToJobs: { path.removeAll() }
            )
        case .carryOrderProgress(let orderNumber):
            // T586 真接线：`updateStatus` 的 Live+Mock 都已实现（契约
            // `docs/backend/06-order-status.md` 无缺口），按钮启用、
            // `onAdvance` 经 `confirmAdvance` 真调仓储：
            //   连点守卫 `isAdvancing`、失败留页可重试、
            //   成功覆写状态并联动详情/时间线（读同一张覆写表）。
            //
            OrderProgressView(
                job: progressJob(for: orderNumber),
                //
                // ⚠️ 这一处与首页卡上那个按钮**仍不等价**，必须说清：
                //   · 首页的 `I have delivered it` 现在可点 —— 它只是**跳转到这一页**
                //     （跳转不需要后端，目标页存在，所以启用是对的）；
                //   · 这一页的推进按钮**真的把状态写进仓储**（T586 已接线）：
                //     点一次推进一态，终态换「Job completed」卡。
                // 两者看起来是同名按钮，实际是「导航」与「写状态」两件事。
                isActionAvailable: !isAdvancing,
                onAdvance: { confirmAdvance(orderNumber: orderNumber, to: $0) },
                onInvalidAdvance: {
                    Task { await refreshAdvancedStatus(orderNumber: orderNumber) }
                },
                onCall: { phone in
                    // 真拨号（T594）：号码只在已接单后由服务端下发，空号时内容层
                    // 不渲染 Call 行，这里收到的必是非空号。URL 走 `if let` 不强解包。
                    #if os(iOS)
                    if let url = URL(string: "tel://\(phone)") {
                        UIApplication.shared.open(url)
                    }
                    #endif
                },
                errorMessage: advanceError
            )
        // ── 订单详情 B9 / 时间线 B11（T345）──
        case .orderDetail(let id):
            OrderDetailView(
                detail: detail(for: id),
                // T428 进页重拉：本栈 `orders` 与取消链同一份。
                orders: orders,
                onViewTimeline: { path.append(.orderTimeline(id)) },
                onCancel: { cancellingOrderId = CancelTarget(orderId: id) },
                // 致电承运方（T664 D3）：与 T594 承运进度页同一实现——
                // 号码取 detail.carrier.phone（已接单后下发），空号时内容层
                // 不渲染该行，这里收到的必是非空号。URL 走 `if let` 不强解包，
                // 不另写第二份拨号逻辑。
                onCallCarrier: { phone in
                    #if os(iOS)
                    if let url = URL(string: "tel://\(phone)") {
                        UIApplication.shared.open(url)
                    }
                    #endif
                },
                // 查看匹配（T424 订单链）：进同一栈的订单匹配页。
                // 按钮只在 PENDING 时渲染（`canViewMatches`），这里不用再判状态。
                onViewMatches: { path.append(.orderMatches(orderId: id)) },
                // 编辑（T425）：按钮只在 PENDING 时渲染（`canEdit`）。
                // 先回填三步草稿再压栈，Save 的退栈在 `finishEdit`。
                onEdit: {
                    seedEditDrafts(for: id)
                    path.append(.editParcel(orderId: id))
                }
            )
        case .orderTimeline(let id):
            TimelineView(
                orderId: id,
                // 按该单当前状态取演示事件集（T463）。
                //
                // 查不到该单（不在样例订单里）→ 空数组走 `TimelineContent`
                // 自己的空态，不硬塞假事件：见 `timelineEvents`。
                events: timelineEvents(for: id)
            )

        // ── 匹配与候选 B5 / B6（T346）──
        case .matches:
            MatchesView(
                result: matchResult,
                // 这两个是 `String` 不是对象（`SendPlaceDraft.pickup/dropoff: String`），
                // 空串要传 nil —— `MatchesContent` 的约定是「任一为空就不渲染那一行」，
                // 传 "" 会渲染出一行空白，比不显示更难看。
                pickupName: nonEmpty(pickupAddress.name),
                dropoffName: nonEmpty(dropoffAddress.name),
                // T464：首次进页盖骨架，查回来再替换正文。
                isLoading: isLoadingMatches,
                // T464 真接线：下拉重新问一次仓储（不是空闭包）。
                // 返回值给 `MatchesView` 判断要不要弹「刷新失败」——
                // 失败时不改 `matchResult`，旧列表留着。
                onRefresh: { await loadMatches(showSkeleton: false) },
                onRequest: { carrierId in
                    path.append(.candidateDetail(carrierId: carrierId))
                },
                // Retry 与下拉走同一个动作：路线服务失败时点重试
                // 本来就是「再查一次」，不该有第二套语义。
                onRetry: {
                    Task { await loadMatches(showSkeleton: false) }
                }
            )
        case .orderMatches(let orderId):
            // 订单链匹配页（T424）：摘要行取**该单**的起终点，不复用刚发单的
            // `sendPlace` 草稿口径——那是另一单的值，串单会让用户对着错单挑人。
            let detail = OrderDetailSampleData.detail(for: orderId)
            MatchesView(
                result: matchResult,
                pickupName: nonEmpty(detail.pickupLabel),
                dropoffName: nonEmpty(detail.dropoffLabel),
                isLoading: isLoadingMatches,
                // T464：订单链同样是真刷新。查询单号用该订单号 ——
                // 与上面 `.matches` 的草稿口径分开，互不串单。
                onRefresh: {
                    await loadMatches(requestId: orderId, showSkeleton: false)
                },
                onRequest: { carrierId in
                    path.append(.candidateDetail(carrierId: carrierId))
                },
                onRetry: {
                    Task { await loadMatches(requestId: orderId, showSkeleton: false) }
                }
            )

        case .candidateDetail(let carrierId):
            // 按 id 从当前结果里查回候选。查不到就不渲染详情页 ——
            // 路由理论上可被构造成任意 id，渲染一个空详情比停在列表更糟。
            if let candidate = candidate(withCarrierId: carrierId) {
                CandidateDetailView(
                    candidate: candidate,
                    context: candidateContext(),
                    onRequest: {
                        // 本轮不发真实请求：向承运方发请求要后端接口
                        // （与 `.sendReview` 的建单同理）。这里回到列表，
                        // 让用户能继续挑其他人，而不是停在一个死按钮上。
                        path.removeAll()
                    },
                    // 只读详情（T424）：本期 Request 不实现（M-08），
                    // 不给一个点了回首页的假按钮。
                    showsRequestButton: false
                )
            } else {
                EmptyView()
            }

        case .carryRestrictions:
            CarryRestrictionsView(
                initial: CarryRestrictionsDraft(
                    capacitySummary: carryCapacity.capacityText.isEmpty
                        ? ""
                        : "\(carryCapacity.capacityText) kg"
                ),
                isPublishing: carryPublishing,
                summary: carryPublishSummary,
                publishSucceeded: $carryPublishSucceeded,
                errorMessage: carryPublishError,
                // 发布人本人（T632）：当前用户就是发布人，格内标 You；
                // 承运方未接单前 carrier 留 nil，整块单格渲染。
                sender: PartyBrief(
                    displayName: CarryRestrictionsCopy.youLabel,
                    avatarSymbol: AppIcon.Field.person
                )
            ) { draft in
                publishCarryRoute(restrictionsDraft: draft)
            }

        // ── Carrier 下单三步（T832 · Sender 同款）──
        // 运力 → 时间 → 核对：与 Sender B1→B3→Review 同一台交互机，输入换成 Carrier 字段。
        case .carryOrderCapacity:
            // initial 取共享草稿：返回再进时已选（车型/类型/容量/件数/备注）不丢。
            CarryOrderStep1View(initial: carryOrderDraft) { draft in
                carryOrderDraft = draft
                path.append(.carryOrderTime)
            }
        case .carryOrderTime:
            CarryOrderStep2View(initial: carryOrderDraft) { draft in
                carryOrderDraft = draft
                path.append(.carryOrderReview)
            }
        case .carryOrderReview:
            // 核对页只读渲染 draft；金额 ± 回调写回共享草稿（T830 offeredPriceRM）；
            // 发布走 `publishCarryOrder()`（复用 RouteRepository.publishRoute）。
            CarryOrderStep3View(
                draft: carryOrderDraft,
                isPublishing: isPublishingCarryOrder,
                onAmountChange: { amount in
                    carryOrderDraft.offeredPriceRM = amount
                },
                onSubmit: {
                    publishCarryOrder()
                }
            )

        // ── 全部订单（T382）──
        case .allOrders:
            // ⚠️ **不要 push `OrdersListView`**：它自带
            // `NavigationStack(path: $path)`（它是 Orders Tab 的根页）。
            // 被 push 进本栈 = 栈中栈 → 两个返回键，与 MatchesView 那个
            // 缺陷（#132）同一类。
            //
            // 所以这里直接用**内容层** `OrdersListContent`（无栈、无 AppScreen），
            // 外面套 `AppScreen(showsBack: false)`：
            //   · 不加自有 NavigationStack → 本栈提供唯一返回键
            //   · `showsBack: false` 也重要：`AppScreen` 在 `true` 时会在
            //     `.topBarLeading` 自绘一个返回键，叠上系统那个又是两个
            allOrdersView
        case .savedRoutes:
            // 已保存路线（T479）：内容层 `SavedRoutesView` 自持 AppScreen
            // （默认 showsBack:false，靠本栈系统返回键，不叠自绘键）。
            // 数据在页面 .task 里走 routes.fetchMyRoutes() 取（GET /routes/mine 口径），
            // 不在 destination 里预取——预取会让 push 的那一帧先渲染空态再跳变。
            SavedRoutesLoader(repository: routes)
        case .history:
            // 历史（T480 页，T516 接线）：只看已完成订单，与订单页 Completed 段同一份样例数据。
            // HistoryView 自持 AppScreen（默认 showsBack:false 靠本栈返回键），不另套 NavigationStack。
            HistoryView(orders: OrdersListSampleData.orders(in: .completed))
        }
    }

    /// 全部订单页（无自有栈）。
    private var allOrdersView: some View {
        AppScreen(
            title: OrdersListCopy.title,
            subtitle: OrdersListCopy.countSubtitle(
                visibleOrders.count
            )
        ) {
            // 与 Orders 栈同构（T660）：内容层直挂 AppScreen，不再多套一层
            // VStack —— 实测多套一层时卡片 onTapGesture 在本栈不触发
            // （Orders 栈同卡可点、首页卡可点，唯独这里点不动）。
            OrdersListContent(
                section: ordersSection,
                orders: visibleOrders,
                onSelectSection: { ordersSection = $0 },
                // 点一行 → B9 详情（与 Orders 栈 `OrdersListView:984` 同口径，
                // T660）。改之前这里是空闭包 `{ _ in }`，点下去什么都不发生。
                onSelectOrder: { id in path.append(.orderDetail(id)) }
            )
        }
    }

    // MARK: - 匹配数据（T346 / T464 接真数据源）

    /// 本次要查哪一单的匹配。
    ///
    /// `matchCandidates(requestId:)` 需要一个能定位「哪一单」的 id。
    /// 优先级：
    ///   1. 显式传入的 `matchRequestId`（订单链 `orderMatches` 用订单号）
    ///   2. 刚填的寄件草稿有没有可辨别的内容 —— 有就走 DEBUG 种子
    ///      `REQ-SEED-2`（`RouteRepositoryMock` 里对应「三候选 96/88/74」）
    ///   3. 都没有时退回 `REQ-SEED-1`（「算过了，没有候选」）
    ///
    /// ⚠️ 为什么用种子 id 而不是真单号：本 App 还没有「建单 → 拿到真实
    /// requestId」这条链落库（T424 的 `submittedOrderId` 是样例串）。
    /// 与其伪造一个看起来真实的单号去查，不如显式用 DEBUG 种子并在
    /// PR 里写明 —— 这样刷新真的是「重新问一次仓储」，只是仓储那头
    /// 是种子实现。等真实单号落地，把这里换成那串即可，其余一行不用动。
    private var effectiveMatchRequestId: String {
        if !matchRequestId.isEmpty { return matchRequestId }
        // T733：新建链草稿在首页地址卡（不再走 `sendPlace`）。
        let hasDraft = !pickupAddress.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !dropoffAddress.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasDraft ? "REQ-SEED-2" : "REQ-SEED-1"
    }

    /// 查一次匹配（T464）。
    ///
    /// - Parameters:
    ///   - requestId: 查哪一单。`nil` = 用 `effectiveMatchRequestId`（草稿口径）；
    ///     订单链传订单号，避免复用寄件草稿把两单串在一起。
    ///   - showSkeleton: 首次进页传 true（盖骨架）；
    ///     下拉刷新传 false（用系统刷新指示器，不拿骨架盖掉能看的旧数据）。
    ///
    /// 失败处理（卡面第 ④ 条）：**不动 `matchResult`**，只置轻提示。
    /// 用户手上那份列表原样留着 —— 刷新失败最坏是「还是刚才那份」，
    /// 比清空或换成错误页友好得多。
    @discardableResult
    private func loadMatches(requestId: String? = nil, showSkeleton: Bool) async -> Bool {
        if showSkeleton { isLoadingMatches = true }
        defer { if showSkeleton { isLoadingMatches = false } }

        let targetId = requestId ?? effectiveMatchRequestId
        do {
            let result = try await routes.matchCandidates(requestId: targetId)
            matchResult = result
            hasLoadedMatches = true
            return true
        } catch {
            showMatchRefreshFailed = true
            return false
        }
    }

    /// 按 `carrierId` 从当前结果里查回候选。
    ///
    /// 查不到返回 `nil` —— 路由理论上可被构造成任意 id（比如深链接），
    /// 那时应该停在列表而不是渲染一个空详情页。
    private func candidate(withCarrierId id: String) -> MatchCandidate? {
        guard case .candidates(let pool) = matchResult else { return nil }
        return pool.first { $0.carrierId == id }
    }

    /// 详情页要展示、但候选对象自身没有的信息。
    ///
    /// 只填**这单确实有的**：取件地来自 `SendPlaceDraft`。
    /// 其余三项本卡拿不到可信的值，传 `nil` 让对应行不渲染 ——
    /// 宁可不显示，也不显示 `--` 或编一个数字。
    /// （`CandidateDetailContent` 的约定就是「有内容才渲染那一行」。）
    private func candidateContext() -> CandidateDetailContext {
        CandidateDetailContext(
            pickupName: nonEmpty(pickupAddress.name),
            tripDistance: nil,
            yourWindow: nil,
            carrierRun: nil
        )
    }

    /// 空串（或全空白）归一为 `nil`。
    ///
    /// 两个下游约定都要求这样：`MatchesContent` 的「任一为空就不渲染那一行」、
    /// `CandidateDetailContext` 的「有内容才渲染那一行」。
    /// 传 `""` 会让它们渲染出一行空白 —— 看起来像界面少了一块。
    private func nonEmpty(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - 承运发布（T579）

    /// 第 5 步复核区汇总：起终点（文字）/ 出发到达 / 容量 / 可带（T659）。
    ///
    /// 字段取草稿实值：地址空串 → nil（整行不渲染）；时间 nil → 时段文案
    /// 走空串；容量取型号区间文本；可带取第 2 步草稿已填项拼串（见
    /// `carryCanCarrySummary`，全空 → nil 整行不渲染）。不造数——草稿没填的就不显示。
    private var carryPublishSummary: CarryPublishSummary {
        let departureText = carryRoute.departure.map { carryTimeText($0) } ?? ""
        let arrivalText = carryRoute.arrival.map { carryTimeText($0) } ?? ""
        return CarryPublishSummary(
            origin: carryRoute.origin.isEmpty ? nil : carryRoute.origin,
            destination: carryRoute.destination.isEmpty ? nil : carryRoute.destination,
            departure: departureText.isEmpty ? nil : departureText,
            arrival: arrivalText.isEmpty ? nil : arrivalText,
            capacity: carryCapacity.dimensions?.volume,
            canCarry: carryCanCarrySummary
        )
    }

    /// 「可带」复核行拼串（T659）：读 `carryCapacity` 草稿已填项——
    /// 尺寸（preset 档三维优先，无预设时手填非空项）、重量（kg）、物品类型
    /// （本地化标签；Other 显示品名）。全空返回 nil（整行不渲染，不造占位）。
    private var carryCanCarrySummary: String? {
        var parts: [String] = []

        if let preset = carryCapacity.carryPreset, let dims = preset.dimensions {
            parts.append("\(dims.length)×\(dims.width)×\(dims.height) cm")
        } else {
            let filled = [carryCapacity.carryLength, carryCapacity.carryWidth, carryCapacity.carryHeight]
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if !filled.isEmpty {
                parts.append(filled.joined(separator: "×") + " cm")
            }
        }

        let weight = carryCapacity.carryWeight.trimmingCharacters(in: .whitespaces)
        if !weight.isEmpty {
            parts.append("\(weight) kg")
        }

        let kindRaw = carryCapacity.carryKindRaw.trimmingCharacters(in: .whitespaces)
        if !kindRaw.isEmpty {
            if kindRaw == ParcelKind.other.rawValue {
                let name = carryCapacity.carryOtherName.trimmingCharacters(in: .whitespaces)
                parts.append(name.isEmpty ? L10n.text(ParcelKind.other.titleKey) : name)
            } else if let kind = ParcelKind(rawValue: kindRaw) {
                parts.append(L10n.text(kind.titleKey))
            }
        }

        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 时间窗展示文字（复核区用）。用本地化短格式，不自拼上午下午。
    private func carryTimeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }

    /// 第 4 步 Publish：组 `RouteDraft` → 真发布（Mock/Live 同一注入仓储）。
    ///
    /// - 坐标缺失（手输地址 / 搜索解析失败）→ 直接拦，留页给明确错误，
    ///   让用户回上一步用地图重新选点；绝不伪造坐标。
    /// - 成功 → 回填 `carryPublishSucceeded`（横幅停留当前页，不清栈）；
    /// - 失败 → 留页错误态可重试（按钮不锁死，改完再点）。
    private func publishCarryRoute(restrictionsDraft: CarryRestrictionsDraft) {
        guard !carryPublishing, !carryPublishSucceeded else { return }

        guard let origin = carryRoute.originPoint,
              let destination = carryRoute.destinationPoint else {
            carryPublishError = L10n.text("carry.restrictions.publishError.noCoordinate")
            return
        }
        guard let departure = carryRoute.departure,
              let arrival = carryRoute.arrival else {
            carryPublishError = L10n.text("carry.restrictions.publishError.noTime")
            return
        }
        guard let liters = carryCapacityLiters else {
            carryPublishError = L10n.text("carry.restrictions.publishError.noCapacity")
            return
        }

        let restrictions = restrictionsDraft.selected.compactMap { item -> String? in
            switch item {
            case .smallCargo: return "SMALL_CARGO"
            case .coldChain: return "COLD_CHAIN"
            case .noFragile: return "NO_FRAGILE"
            case .other, .noLimit: return nil
            }
        }

        let routeDraft = RouteDraft(
            origin: origin,
            destination: destination,
            departureTime: departure,
            arrivalWindow: DateInterval(start: departure, end: arrival),
            transportMode: carryTransportMode,
            capacityLiters: liters,
            restrictions: restrictions
        )

        carryPublishing = true
        carryPublishError = nil
        Task {
            do {
                _ = try await routes.publishRoute(routeDraft)
                carryPublishSucceeded = true
            } catch {
                carryPublishError = L10n.text("carry.restrictions.publishError.failed")
            }
            carryPublishing = false
        }
    }

    /// 车型 → 运输方式（`RouteDraft.transportMode`）。
    private var carryTransportMode: TransportMode {
        switch carryCapacity.vehicle {
        case .motorcycle: return .motorcycle
        case .car, .small, .fourWheel, .miniVan, .van, .medium, .large, .iveco:
            return .car
        case .microCargo: return .bicycle
        }
    }

    /// 容量换算：型号体积区间文本（如 "4.0–6.0m³"）→ 升取**下限**。
    ///
    /// 口径说明：区间下限是「至少能装这么多」，取它不会对寄件方承诺
    /// 超过车辆实际能装的量；解析不出的任意文本返回 nil 走错误态，
    /// 不猜。上限口径若有产品定夺再改这一处。
    private var carryCapacityLiters: PositiveInt? {
        guard let volume = carryCapacity.dimensions?.volume else { return nil }
        let lower = volume
            .components(separatedBy: "–")
            .first?
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "m³", with: "")
            .replacingOccurrences(of: ",", with: "")
        guard let lower, let value = Double(lower) else { return nil }
        let liters = Int((value * 1000).rounded(.down))
        return PositiveInt(liters)
    }

    // MARK: - Carrier 三步下单发布（T832 · 复用既有 publishRoute）

    /// 承运主页「下一步」→ Step 1 运力。按钮已按 `isHomeValid` 置灰；这里再守一道
    /// （同 Sender `guard isNextEnabled` 双保险口径）。
    private func advanceToCarryOrderCapacity() {
        guard carryOrderDraft.isHomeValid else { return }
        path.append(.carryOrderCapacity)
    }

    /// 新草稿 → 既有发布契约 `RouteDraft` 的适配（纯函数，便于单测）。
    ///
    /// 字段映射（T832 取舍，全部写在此处供审）：
    ///   · `origin` / `destination`：草稿落点坐标（未落点 → nil 不发）；
    ///   · `departureTime` / `arrivalWindow`：
    ///       `.exact` → 出发时刻 `exact`，窗口 `[exact, exact + 1h]`（同 Sender `expectedPickupWindow`
    ///                   的 exact → [t, t+1h] 口径）；
    ///       `.window` → 出发 `earliest`，窗口 `[earliest, latest]`（校验已保证 strict >）；
    ///   · `transportMode`：`RouteDraft` 只有 car/motorcycle/van/bicycle/walking 五档 ——
    ///       轿车 → `.car`；摩托车 → `.motorcycle`；四轮 / 厢货 / 小厢货 → `.van`（最接近的载货档）；
    ///   · `capacityLiters`：既有契约只收正整数升数，新流程收的是「可载容量」kg 档位 ——
    ///       `<1 kg` → 1 L、`5 kg` → 5 L、`20 kg` → 20 L、自定义 → 合法数值向上取整（至少 1 L）。
    ///       **1 kg ≈ 1 L 的名义换算**，待后端补容量字段后替换本适配；不伪造 0 或随机值。
    ///   · `restrictions`：与旧 `publishCarryRoute` 同一 tag 口径（NO_LIMIT/其他 → 不提交）。
    func makeCarryOrderRouteDraft(from draft: CarryOrderDraft) -> RouteDraft? {
        guard draft.isReadyToPublish,
              let origin = draft.originPoint,
              let destination = draft.destinationPoint else { return nil }

        let departure: Date
        let window: DateInterval
        switch draft.timeMode {
        case .exact:
            guard let exact = draft.exact else { return nil }
            departure = exact
            window = DateInterval(start: exact, duration: 3600)
        case .window:
            guard let earliest = draft.earliest, let latest = draft.latest, latest > earliest else { return nil }
            departure = earliest
            window = DateInterval(start: earliest, end: latest)
        }

        guard let capacity = draft.capacity,
              let liters = Self.carryOrderCapacityLiters(capacity) else { return nil }

        let restrictions = draft.restrictions.selected.compactMap { item -> String? in
            switch item {
            case .smallCargo: return "SMALL_CARGO"
            case .coldChain: return "COLD_CHAIN"
            case .noFragile: return "NO_FRAGILE"
            case .other, .noLimit: return nil
            }
        }

        return RouteDraft(
            origin: origin,
            destination: destination,
            departureTime: departure,
            arrivalWindow: window,
            transportMode: Self.carryOrderTransportMode(draft.vehicleType),
            capacityLiters: liters,
            restrictions: restrictions
        )
    }

    /// 车辆类型 → `TransportMode`（既有契约五档；详见 `makeCarryOrderRouteDraft` 注释）。
    private static func carryOrderTransportMode(_ type: CarryOrderVehicleType?) -> TransportMode {
        switch type {
        case .motorcycle: return .motorcycle
        case .sedan: return .car
        default: return .van
        }
    }

    /// 可载容量档 → 正整数升数（名义换算，contract 适配；详见 `makeCarryOrderRouteDraft` 注释）。
    private static func carryOrderCapacityLiters(_ option: CarryOrderCapacityOption) -> PositiveInt? {
        switch option {
        case .under1kg: return PositiveInt(1)
        case .kg5: return PositiveInt(5)
        case .kg20: return PositiveInt(20)
        case .custom:
            guard let kilograms = option.customKilograms else { return nil }
            let roundedUp = Int(kilograms.rounded(.up))
            return PositiveInt(max(1, roundedUp))
        }
    }

    /// Step 3 「发布路线」：复用既有 `routes.publishRoute(_:)`（`RouteRepository` 同一注入实例）。
    ///
    /// - 成功：写 `carryOrderPublished = true` → 根视图 onChange 清栈回承运首页 +
    ///   `carryMatchingCardVisible = true` 显示悬浮卡（T829；不 push 独立结果页）。
    /// - 失败：留 Step 3、`isPublishingCarryOrder` 复位、AppToast 给「路线没发出去，请重试」，
    ///   草稿原样保留可重试；不写成功态、不编造成功。
    private func publishCarryOrder() {
        guard !isPublishingCarryOrder, !carryOrderPublished else { return }
        guard let routeDraft = makeCarryOrderRouteDraft(from: carryOrderDraft) else {
            // 按钮本就按 `isReadyToPublish` 置灰；双保险：不完整不发请求、给通用失败提示。
            carryPublishErrorMessage = L10n.text("carry.order.publishFailed")
            showsCarryPublishError = true
            return
        }

        isPublishingCarryOrder = true
        carryPublishErrorMessage = nil
        Task {
            do {
                _ = try await routes.publishRoute(routeDraft)
                isPublishingCarryOrder = false
                carryOrderPublished = true
            } catch {
                isPublishingCarryOrder = false
                carryPublishErrorMessage = L10n.text("carry.order.publishFailed")
                showsCarryPublishError = true
            }
        }
    }

    // MARK: - 建单提交（T739）

    /// 把当前四步草稿装配成 `RequestDraft`（`POST /delivery-requests` 的请求体来源）。
    ///
    /// 字段映射（权威 `docs/backend/02-delivery-create.md` §「创建寄件请求」）：
    ///
    /// | RequestDraft | 来源 | 说明 |
    /// |---|---|---|
    /// | `parcelName` | `sendParcel.effectiveParcelName`（`other` 时为手输品名） | trim 后 1–80；空 → 本地拦 |
    /// | `parcelType` | `sendParcel.kind.rawValue`（documents/parcel/box/fragile/other） | `CreateRequestBody` 统一 `uppercased()` 发；**与 spec 五枚举非一一对应，见 PR 待确认项** |
    /// | `weightKg` | `sendParcel.weightText` → Int | 必须正整数（spec 1–500；非整数本地拦，不四舍五入） |
    /// | `dimensions` | `sendParcel.dimensions` 三边 → Int | 必须都在 1–300，否则 `PackageDimensions` 构造为 nil → 本地拦 |
    /// | `pickup` | `pickupAddress.coordinate` | T737 起地图选点才有坐标；样例地址无坐标 → 本地拦（**不编造**） |
    /// | `destination` | `dropoffAddress.coordinate` | 同上 |
    /// | `expectedPickupWindow` | `sendTime`（exact → [t, t+1h]；window → [earliest, latest]） | `DateInterval`，由 `CreateRequestBody` 转 ISO8601 UTC |
    /// | `userOfferedPrice` | `userOfferedPrice`（仅用户 ± 调过金额时非 nil） | `Money(cents: RM×100, "MYR")`；未调 → nil，不发该字段 |
    ///
    /// 返回 `Result`：失败时带一条**可读文案**（本地校验缺项用 `send.review.submitIncomplete`，
    /// 请求失败用 `send.review.submitFailed`），由调用方统一 toast，不伪造成功。
    private func buildRequestDraft() -> Result<RequestDraft, SendRequestValidationError> {
        Self.makeRequestDraft(
            parcel: sendParcel,
            pickup: pickupAddress,
            dropoff: dropoffAddress,
            time: sendTime,
            offeredPrice: userOfferedPrice
        )
    }

    /// 纯装配（internal static，便于单测直接断言映射）。
    ///
    /// 不读任何 `@State`：五个入参就是全部输入，因此可以在测试里逐字段断言
    /// 「UI 到底会发什么上去」，不需要起 SwiftUI 宿主。
    static func makeRequestDraft(
        parcel: SendParcelDraft,
        pickup: HomeSendAddress,
        dropoff: HomeSendAddress,
        time: SendTimeDraft,
        offeredPrice: Money?
    ) -> Result<RequestDraft, SendRequestValidationError> {
        // 包裹名（spec：trim 后 **1–80**）与「其他」说明（≤500）是**两个字段、两套口径**。
        //
        // T743 返修（T744 复审发现的真缺陷）：此前 `.other` 把用户手输品名同时当作
        // `parcelName` 与 `otherNote`，而 `parcelName` 只实现了下界（非空）、没有 80 上界 ——
        // 输入 81–500 字符会一路成功发出，切 `.live` 后后端按 1–80 拒（400），
        // 用户在界面上只看到通用失败。
        //
        // 现在按 spec 的分工收敛（方案 A）：
        //   · `parcelName` = **包裹名称**，恒取本地化品类标签（`Documents` / `Parcel` / … / `Other`），
        //     天然落在 1–80；不再让用户手输的长文本挤进这个字段。
        //   · `otherNote` = 「其他」的**手输说明**（≤500），只在 `.other` 时有值。
        // 这样「其他」既满足 `parcelName` 的 1–80，又让 `otherNote` 真正发挥 ≤500 的作用；
        // 也不会出现「500 字符说明被 80 上界拦掉」的自相矛盾。
        let typedName = parcel.parcelName.trimmingCharacters(in: .whitespacesAndNewlines)
        let parcelName = L10n.text(parcel.kind.titleKey)
        guard Self.isValidParcelName(parcelName) else {
            // 标签本身异常（空/超 80）说明文案表坏了 —— 不发请求，避免把脏值推到后端。
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
        }

        // 「其他」的手输说明（U-3 定稿）：只在 `.other` 时随请求发出，
        // 其余类型整字段不出现。空白 → 本地拦（不编造、不发空串）；>500 → 本地拦。
        let otherNote: String?
        if parcel.kind == .other {
            guard Self.isValidOtherNote(typedName) else {
                return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
            }
            otherNote = typedName
        } else {
            otherNote = nil
        }

        guard let weight = Int(parcel.weightText.trimmingCharacters(in: .whitespaces)),
              let weightKg = PositiveInt(weight) else {
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
        }

        let dims = parcel.dimensions
        guard let length = Int(dims.length.trimmingCharacters(in: .whitespaces)),
              let width = Int(dims.width.trimmingCharacters(in: .whitespaces)),
              let height = Int(dims.height.trimmingCharacters(in: .whitespaces)),
              let dimensions = PackageDimensions(length: length, width: width, height: height) else {
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
        }

        // 坐标：T737 起只有「在地图上选过点」才有；样例地址没有坐标。
        // 这里不编造位置（KL 中心点之类）—— 没有坐标就明确拦下并提示去选点。
        guard let pickupPoint = pickup.coordinate,
              let dropoffPoint = dropoff.coordinate else {
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitNeedMapPin")))
        }

        return .success(
            RequestDraft(
                parcelName: parcelName,
                parcelType: Self.parcelType(for: parcel.kind),
                weightKg: weightKg,
                dimensions: dimensions,
                pickup: pickupPoint,
                destination: dropoffPoint,
                expectedPickupWindow: expectedPickupWindow(from: time),
                userOfferedPrice: offeredPrice,
                otherNote: otherNote
            )
        )
    }

    /// 客户端品类 → 服务端 `parcelType` 的**显式映射表**（T743）。
    ///
    /// 依据 `docs/backend/02-delivery-create.md` §「创建寄件请求」：
    /// `parcelType` 是**封闭五枚举** `DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL`
    /// （大小写敏感），枚举外值后端一律 400。所以 UI 的五个品类不能直接 `rawValue` 上去
    /// （`parcel` / `box` / `fragile` / `other` 都不是合法值）。
    ///
    /// | UI 品类 | `parcelType` | 理由 |
    /// |---|---|---|
    /// | `.documents` | `DOCUMENT` | 语义一一对应 |
    /// | `.parcel` | `GENERAL` | spec 无「包裹」品类；UI 的 parcel 是包装形态，归通用件 |
    /// | `.box` | `GENERAL` | 同上（箱子是包装，不是货物类别） |
    /// | `.fragile` | `GENERAL` | spec 无「易碎」品类；易碎是处理要求，不是货物类别 |
    /// | `.other` | `GENERAL` | 不新增 `OTHER` 枚举；「其他」的语义由 `otherNote` 文本承载 |
    ///
    /// `ELECTRONICS` / `FOOD` / `APPAREL` 本期 UI 不提供对应品类，故不产生这三个值 ——
    /// 不是漏映射，是产品上没有入口。
    static func parcelType(for kind: ParcelKind) -> String {
        switch kind {
        case .documents: return "DOCUMENT"
        case .parcel, .box, .fragile, .other: return "GENERAL"
        }
    }

    /// 「其他」说明的长度上限（`docs/backend/10-data-dictionary.md` §6.1：≤500 字符）。
    static let maxOtherNoteLength = 500

    /// 包裹名称的长度上限（`docs/backend/02-delivery-create.md`：`parcelName` trim 后 1–80）。
    ///
    /// 与 `otherNote` 的 500 是**两个字段各自的约束**，不要合并成一个上限：
    /// 名称进 `parcelName`，说明进 `otherNote`，混用会一边越界、一边浪费额度。
    static let maxParcelNameLength = 80

    /// `parcelName` 是否合法：trim 后 1...80。
    static func isValidParcelName(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count <= maxParcelNameLength
    }

    /// 「其他」说明是否合法：trim 后 1...500。
    static func isValidOtherNote(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count <= maxOtherNoteLength
    }

    /// B3 时间草稿 → 期望取件窗口（纯函数，同口径可单测）。
    ///
    /// - `.exact`：单点时刻 → `[t, t + 1 小时]`（spec 要求 `end > start`，不能相等）。
    /// - `.window`：`[earliest, latest]` 原样；若两端相同则补 1 小时，避免被后端以
    ///   「end 必须晚于 start」拒绝。
    ///
    /// 不做时区换算：`sendTime` 的 `Date` 已是绝对时刻，`CreateRequestBody.WindowBody`
    /// 负责按 ISO8601 UTC 编码（Asia/Kuala_Lumpur 只在展示层出现）。
    static func expectedPickupWindow(from time: SendTimeDraft) -> DateInterval {
        switch time.mode {
        case .exact:
            return DateInterval(start: time.exact, duration: 3600)
        case .window:
            if time.latest > time.earliest {
                return DateInterval(start: time.earliest, end: time.latest)
            }
            return DateInterval(start: time.earliest, duration: 3600)
        }
    }

    /// Review 页 Submit：真实调用 `requests.createRequest`。
    ///
    /// - 防连点：`isSubmittingOrder` 为真直接返回（Review 的按钮同时转 loading 且禁用）。
    /// - 成功：`submittedOrderId = summary.orderId`（服务端单号，**不再随机**），
    ///   回主页与悬浮小卡由既有 `.onChange(of: submittedOrderId)` 承担。
    /// - 失败：留在 Review（不 append / 不 removeAll）、不写单号、toast 可读文案，可重试。
    private func submitSendRequest() {
        guard !isSubmittingOrder else { return }

        let draft: RequestDraft
        switch buildRequestDraft() {
        case .success(let value):
            draft = value
        case .failure(let validation):
            submitErrorMessage = validation.message
            showsSubmitError = true
            return
        }

        isSubmittingOrder = true
        Task {
            defer { isSubmittingOrder = false }
            do {
                let summary = try await requests.createRequest(draft)
                submittedOrderId = summary.orderId
            } catch let error as AppError {
                submitErrorMessage = Self.submitFailureMessage(for: error)
                showsSubmitError = true
            } catch {
                submitErrorMessage = L10n.text("send.review.submitFailed")
                showsSubmitError = true
            }
        }
    }

    /// `AppError` → 可读文案。只区分**用户能据此行动**的几类，其余统一一句。
    /// 不把状态码/原始错误暴露给用户（G-05）。
    private static func submitFailureMessage(for error: AppError) -> String {
        switch error {
        case .dependencyUnavailable:
            return L10n.text("send.review.submitOffline")
        case .unauthenticated:
            return L10n.text("send.review.submitNeedSignIn")
        default:
            return L10n.text("send.review.submitFailed")
        }
    }

    // MARK: - 复核页数据（T733 接线）

    /// 推荐金额（整数 RM）。设计稿 06 帧样例值 RM 20；本期没有真实计价
    /// （M-08 未实现），计价接口就绪后换数据源。下限/步进/夹值/无推荐值
    /// 的口径全在 `SendReviewAmount`（T732）。
    private static let sampleRecommendedAmountRM = 20

    /// 复核页数据装配（T733 · 新建链）：把首页 Send 段（地址卡、Send as）+ B1
    /// （Parcel 尺寸/重量/类型/数量/备注）+ B3（取件时间）的草稿拼成 B4 `SendReviewDraft`
    /// （T732 新字段全部接上）。
    ///
    ///   · Address 卡：`pickupAddress/dropoffAddress` 的 name + region（`SendReviewItem.detail`
    ///     渲染为区域小字）；联系人行 `contactLine` → `senderContact/recipientContact`
    ///   · Order details：Item（类型 · 尺寸档 · 重量 kg；数量 >1 由 `SendReviewContent`
    ///     自动追加 ` × n`）、Note（`sendParcel.note`）、Send as（`sendServiceMode.title`）、
    ///     Pickup（B3 时间）
    ///   · Recommended amount：`sampleRecommendedAmountRM`（用户步进调整经 `onAmountChange`
    ///     回传 → `userOfferedPrice`）
    private func reviewDraft() -> SendReviewDraft {
        var route: [SendReviewItem] = []
        if let name = nonEmpty(pickupAddress.name) {
            route.append(.init(
                id: "pickup",
                label: L10n.text("send.review.pickup"),
                value: name,
                icon: AppIcon.Field.pickup,
                detail: nonEmpty(pickupAddress.region)
            ))
        }
        if let name = nonEmpty(dropoffAddress.name) {
            route.append(.init(
                id: "dropoff",
                label: L10n.text("send.review.dropoff"),
                value: name,
                icon: AppIcon.Field.dropoff,
                detail: nonEmpty(dropoffAddress.region)
            ))
        }

        return SendReviewDraft(
            route: route,
            when: [pickupTimeItem()],
            cargo: parcelCargoItems(),
            senderContact: pickupAddress.contactLine,
            recipientContact: dropoffAddress.contactLine,
            serviceMode: sendServiceMode,
            quantity: sendParcel.quantity,
            note: sendParcel.note,
            recommendedAmount: Self.sampleRecommendedAmountRM
        )
    }

    /// 编辑链复核回显（旧口径保留）：编辑链草稿仍住 `sendPlace/sendTime/sendParcel`
    /// （`seedEditDrafts` 与编辑链各页 onNext 写入），不读首页新建链的地址卡状态。
    /// 金额未接推荐值（`recommendedAmount: nil` → 金额区显示 `—`、步进禁用）。
    private func editReviewDraft() -> SendReviewDraft {
        var route: [SendReviewItem] = []
        if let pickup = nonEmpty(sendPlace.pickup) {
            route.append(.init(
                id: "pickup",
                label: L10n.text("send.review.pickup"),
                value: pickup,
                icon: AppIcon.Field.pickup
            ))
        }
        if let dropoff = nonEmpty(sendPlace.dropoff) {
            route.append(.init(
                id: "dropoff",
                label: L10n.text("send.review.dropoff"),
                value: dropoff,
                icon: AppIcon.Field.dropoff
            ))
        }

        return SendReviewDraft(
            route: route,
            when: [pickupTimeItem()],
            cargo: parcelCargoItems(),
            quantity: sendParcel.quantity,
            note: sendParcel.note
        )
    }

    /// B3 取件时间 → 复核 Pickup 行（`dd MMM yyyy, HH:mm`，Asia/Kuala_Lumpur 时区）。
    /// `.window` 合并成单个 `最早 – 最晚` 值（复核页 Pickup 只读 `when` 首值）。
    private func pickupTimeItem() -> SendReviewItem {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy, HH:mm"
        formatter.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        let value: String
        switch sendTime.mode {
        case .exact:
            value = formatter.string(from: sendTime.exact)
        case .window:
            value = "\(formatter.string(from: sendTime.earliest)) – \(formatter.string(from: sendTime.latest))"
        }
        return .init(
            id: "pickupTime",
            label: L10n.text("send.review.pickup"),
            value: value,
            icon: AppIcon.Field.clock
        )
    }

    /// B1 草稿 → 复核 Item 行（`Parcel · M · 3 kg`）：类型名 · 尺寸档字母 · 重量。
    /// 尺寸档按预设三边（`ParcelSizePreset.dimensions`）对回推短码；三边合法但不对应
    /// 任何预设 → `Custom`；尺寸未填齐不拼这一段。重量空不拼（不编数字）。
    private func parcelCargoItems() -> [SendReviewItem] {
        var parts: [String] = [L10n.text(sendParcel.kind.titleKey)]
        if let size = sizeLabel(for: sendParcel.dimensions) {
            parts.append(size)
        }
        let weight = sendParcel.weightText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !weight.isEmpty {
            parts.append("\(weight) kg")
        }
        return [.init(
            id: "item",
            label: L10n.text("send.review.item"),
            value: parts.joined(separator: " · "),
            icon: AppIcon.Field.parcel
        )]
    }

    /// 草稿尺寸 → 预设短码（S/M/L）/ `Custom`；三边不齐或非法 → nil。
    private func sizeLabel(for dimensions: ParcelDimensions) -> String? {
        guard let parsed = dimensions.parsed else { return nil }
        for preset in ParcelSizePreset.allCases {
            if let dims = preset.dimensions,
               dims.length == String(parsed.length),
               dims.width == String(parsed.width),
               dims.height == String(parsed.height) {
                return preset.shortLabel
            }
        }
        return "Custom"
    }
}

// MARK: - Previews

#Preview("Home · Send") {
    HomeView()
}

/// 已保存路线页的取数外壳（T479/T492）。
///
/// 走协议 `fetchMyRoutes()` 取数（T492 已补进协议，Mock 与 Live 都实现）：
/// - 成功 → `SavedRoutesView`（含真空态，那是「确实没有路线」）
/// - 失败 → `.routeFailure` 错误态 + 可重试按钮。**失败绝不进空态**：
///   Live 在后端接口未就绪时抛 `dependencyUnavailable`，画空态等于假装没数据。
/// - 加载中 → ProgressView（不抢先画空态，与首页 skeleton 同一纪律）
struct SavedRoutesLoader: View {
    let repository: any RouteRepository

    // 不能叫 State：会遮蔽 SwiftUI.State 属性包装器（CI 实测编译红）。
    private enum LoadState {
        case loading
        case loaded([RouteSummary])
        case failed
    }

    init(repository: any RouteRepository) {
        self.repository = repository
    }

    @State private var state: LoadState = .loading
    /// task 触发计数：重试按钮每次递增，驱动重新取数。
    @State private var attempt = 0

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
            case .loaded(let routes):
                SavedRoutesView(routes: routes)
            case .failed:
                EmptyStateView(
                    variant: .routeFailure,
                    title: HomeCopy.errorTitle,
                    message: HomeCopy.errorMessage,
                    primaryAction: EmptyAction(
                        title: HomeCopy.errorRetry,
                        handler: { attempt += 1 }
                    )
                )
            }
        }
        .task(id: attempt) {
            do {
                state = .loaded(try await repository.fetchMyRoutes())
            } catch {
                state = .failed
            }
        }
    }
}

// MARK: - UI 自动化进度态接缝（T591）

#if DEBUG
/// DEBUG-only 启动参数：`-uitest-progress-status accepted|pickedUp|inTransit`
/// （或环境变量 `ONWAY_UITEST_PROGRESS_STATUS`）。只给进度页样例单 GP-2614
/// 与其种子订单一个同态初值，供真机端到端从 Accepted 起走完四态；推进仍真调
/// `OrderRepository.updateStatus`。无参/非法值返回 nil，默认行为不变
/// （GP-2614=inTransit）。Release 编译期剔除（见 `UITestAutoLogin` 同款先例）。
enum UITestProgressStatus {
    static let argument = "-uitest-progress-status"
    static let environmentKey = "ONWAY_UITEST_PROGRESS_STATUS"

    static var requested: OrderStatus? {
        let raw = ProcessInfo.processInfo.environment[environmentKey]
            ?? valueAfterArgument
        guard let raw else { return nil }
        switch raw.lowercased() {
        case "accepted": return .accepted
        case "pickedup", "picked_up": return .pickedUp
        case "intransit", "in_transit": return .inTransit
        default: return nil
        }
    }

    private static var valueAfterArgument: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument) else { return nil }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else { return nil }
        return arguments[valueIndex]
    }
}
#endif

// MARK: - 推入页隐藏 TabBar（T747）

/// 推入页隐藏底部 TabBar（定稿「推入页无底栏」）。
///
/// 为什么包一层 modifier 而不是直接写 `.toolbar(.hidden, for: .tabBar)`：
/// `ToolbarPlacement.tabBar` 是 iOS 专有 API，`swift test` 在 macOS 宿主上跑，
/// 直接写会让整个包在那里编不过 —— 与 `AppScreen` 里 `.navigationBarTitleDisplayMode`
/// 的处理同一取舍。iOS 上真的隐藏；其它平台是空操作。
///
/// 只挂在**推入页**上（本卡是 Review）：Tab 根视图不加，所以首页仍显示原生 TabBar，
/// 返回时系统自动恢复 —— 不需要手动写「显示」的对称代码。
struct HidesTabBarOnPush: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbar(.hidden, for: .tabBar)
        #else
        content
        #endif
    }
}
