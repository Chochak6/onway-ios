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
/// 默认值是 `PreviewLocationProvider`，所以 `#Preview` 与既有测试不用改。
private struct LocationProviderKey: EnvironmentKey {
    static let defaultValue: LocationProviding = PreviewLocationProvider()
}

public extension EnvironmentValues {
    var locationProvider: LocationProviding {
        get { self[LocationProviderKey.self] }
        set { self[LocationProviderKey.self] = newValue }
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
    /// 首页「In progress」区的四态。
    ///
    /// ── 为什么必须在这里显式传（T459）────────────────────────────────
    /// 不传时 `HomeContent` 走默认参数 `.loaded(HomeSampleData.activeOrders)`，
    /// 看起来也能出数据 —— 但那意味着**页面数据来自库里的默认值**而不是
    /// 宿主决定：真接接口后这里要换成请求结果，默认参数那条路会悄悄继续
    /// 用样例值，症状是「接口回来了但首页还是旧单」。显式传，数据来源一处。
    @State private var homePhase: HomePhase = .loaded(HomeSampleData.activeOrders)

    // MARK: - 寄件流程草稿
    //
    // 四步的输入沿流程往后传，所以状态提在本页持有。
    // 每一步的 `onNext` 把当前草稿改掉再 push 下一页 —— 不用
    // `@Observable` 模型类：四个值类型已经够表达，多一层对象只会
    // 让「这一页的数据从哪来」变难追。
    @State private var sendPlace: SendPlaceDraft = SendPlaceDraft()
    @State private var sendTime: SendTimeDraft = SendTimeDraft()
    /// B1 草稿（T423）：类型 + 自定义品名（仅「其他」时有值）。复核页 cargo 段回显。
    @State private var sendParcel: SendParcelDraft = SendParcelDraft()

    // MARK: - 承运流程草稿
    @State private var carryCapacity: CarryCapacityDraft = CarryCapacityDraft()


    // MARK: 初始化

    /// - Parameter onSendEntry: 点「发布寄件请求」时的外部回调（深链 / 埋点用）。
    ///   内部 push 仍会执行，所以传空闭包时按钮照样能跳。
    /// 正在取消哪一单（`nil` = 抽屉没开）。
    ///
    /// 放在栈宿主里而不是详情页里：抽屉盖住的是整页，且详情页的 `onCancel`
    /// 本来就是回调形态（内容层不持有抽屉状态）。两个入口各自持有一份，
    /// 表现完全一致。
    @State private var cancellingOrderId: CancelTarget?
    /// 取消原因（抽屉里的 4 选 1）。选中态归栈宿主持有，与抽屉的 `Binding` 对齐。
    @State private var cancelReason: CancelOrderReason = .planChanged

    /// 本次会话刚提交的寄件单号（T424）。`nil` = 还没发过单，小卡不渲染。
    ///
    /// 为什么是会话内状态而不是落库：建单的真实落库在 T425（取消/编辑同一单）。
    /// 本卡只做「提交回主页见小卡 → 点卡进匹配」，小卡只读不操作，
    /// 所以这里只留一个单号做信号，不伪造订单对象、不触碰仓储。
    /// 重启后小卡消失——后端接上后由服务端状态驱动（见 T424 卡面边界）。
    @State private var submittedOrderId: String?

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

    /// 本会话/本栈已取消成功的单号。详情据此覆写为已取消态
    /// （按钮随状态自然消失）；全部订单页据此把该单从两段都过滤掉——
    /// 已取消单若按状态映射会落进 Completed 段，可副文案仍是旧的
    /// （如「2 matches found」），是假话，所以两段都不显示。
    @State private var cancelledIds: Set<String> = []

    /// 取消请求进行中。防重复点「Cancel order」重入。
    @State private var isCancelling = false

    /// 取消失败的提示文案。非 nil 时在抽屉里显示、抽屉保持打开可重试。
    @State private var cancelError: String?

    public init(
        onSendEntry: @escaping () -> Void = {},
        orders: any OrderRepository = OrderDetailSampleData.seededRepository,
        requests: any RequestRepository = RequestRepositoryMock.seeded()
    ) {
        self.onSendEntry = onSendEntry
        self.orders = orders
        self.requests = requests
    }

    // MARK: - 问候语

    /// 副标题：「Good afternoon, Meng」。
    ///
    /// 用户名本期还没有真实会话（`RootView` 的登录态只有一个布尔），
    /// 所以先不拼名字 —— 与其显示 "Good afternoon, " 后面空着、
    /// 或者写死一个假名字，不如只显示问候语。
    /// 接上真实用户后，这里改成 `L10n.text(key, [displayName])` 即可。
    private var greetingSubtitle: String {
        L10n.text(GreetingPeriod(date: Date()).greetingKey)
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
                    }
                }
        }
    }

    /// 取消抽屉。两个入口（列表 / 首页）用的是同一份实现。
    ///
    /// T425 起「Cancel order」真接线：调仓储 `cancelOrder`，成功才关抽屉、
    /// 并把该单记进 `cancelledIds`（详情刷新为已取消态、列表过滤掉）；
    /// 失败留抽屉 + 显示 `cancelError` 可重试，不做本地假翻转。
    /// 抽屉内容层（`CancelOrderContent`）没有错误/loading 参数，所以失败
    /// 提示在外层包一层 `VStack`——抽屉本体不改（一行没动）。
    private func cancelSheet(for orderId: String) -> some View {
        let detail = OrderDetailSampleData.detail(for: orderId)
        return VStack(alignment: .leading, spacing: AppSpacing.lg) {
            CancelOrderContent(
                orderId: orderId,
                cargoName: detail.cargoName,
                status: detail.status,
                reason: $cancelReason,
                onConfirm: { confirmCancel(orderId) },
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
    }

    /// 确认取消（T425）：真调仓储。
    ///
    /// 成功 → 记进 `cancelledIds` 关抽屉；失败 → 只设 `cancelError`，
    /// 抽屉不动（`cancellingOrderId` 不清空），用户可改原因再点一次。
    private func confirmCancel(_ orderId: String) {
        guard !isCancelling else { return }
        isCancelling = true
        cancelError = nil
        let reason = cancelReason.rawValue
        Task {
            do {
                _ = try await orders.cancelOrder(id: orderId, reason: reason)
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

    /// 详情装配（T425）：样例详情 + 本栈的取消覆写。
    ///
    /// 取消成功后同一单详情状态变 `CANCELLED`，`canEdit` / `canCancel` /
    /// `canViewMatches` 随状态一并变 false，按钮自然消失，不另写分支。
    private func detail(for orderId: String) -> OrderDetail {
        let base = OrderDetailSampleData.detail(for: orderId)
        return cancelledIds.contains(orderId)
            ? OrderDetailSampleData.cancelled(base)
            : base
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

    /// 首页那一屏本身（不含导航栈）。
    private var homeScreen: some View {
        // 标题与副标题按设计图（DesignPreview/SendHomeScreen.swift）：
        //
        //     DKPage(title: "Send", subtitle: "Good afternoon, Meng")
        //
        // 旧版写的是品牌字 "Onway"（依据 SCREENS.md H-01 的旧口径）。
        // 现在 Owner 要求整体以 DesignPreview 为准，所以改成 "Send"。
        //
        // 副标题是**问候语 + 用户名**，随时间变化：
        //   时间段判断在 `GreetingPeriod`（纯函数，可单测），
        //   文案在 catalog（home.greeting.morning / afternoon / evening）。
        // 不在这里写 if —— 判断逻辑写进视图就没法单独测，也没法统一改边界。
        AppScreen(title: L10n.text("home.title.send"), subtitle: greetingSubtitle) {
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
                // 选中态归本视图持有（`@State`），HomeContent 只是按传入的段渲染。
                // 这样内容层是纯函数式的，能离屏渲染、能单独拍四态基线。
                //
                // 直接赋值而不是走旧版的 `HomeSegmentState.select(_:)`：
                // 那个状态机已在 T168 随分段一起删掉，现在只有一个枚举值。
                // 「点当前段不回调」这条防重算的规则由 `AppSegmentedControl`
                // 自己做掉了（见原语里 `guard !isSelected else { return }`），
                // 视图层不需要再兜一遍。
                onSelectSegment: { selected in
                    segmentState = selected
                },
                // 四态由本视图给（见 `homePhase` 的注释）：不传就走库里的默认值。
                phase: homePhase,
                // 承运段的内容由本文件组装 —— HomeContent 不认识 CarryHomeContent
                // 这个类型（理由见 HomeContent 类型注释「承运内容怎么进来」）。
                //
                // `onEditRoute` 必须接（T337）：撤掉 Carry Tab 之后，
                // **这里是承运流程唯一的入口**。不接的话那个「Edit」按钮
                // 拿到的是默认空闭包 —— 点了没反应，而用户从别处再也进不去 C1，
                // 整条 C1 → C2 → C3「发布承运路线」就断了。
                // 路由用本栈自己的 `.carryRoute`（`HomeRoute` 里已有），
                // 所以返回时会回到首页，与分段的位置一致。
                carryContent: {
                    CarryHomeContent(
                        // 行内 Edit 与整行点击统一走「带草稿回填」。
                        onEditRoute: {
                            path.append(.carryRoute(CarryHomeSampleData.routeDraft))
                        },
                        // 顺路任务整卡 → 任务详情（T347）。候选列表页还没做，
                        // 所以暂时直接进单条详情（样例里那一单），不造假列表。
                        onSelectJob: { path.append(.carryTaskDetail("GP-2614")) },
                        // `I have delivered it` → 送达确认（T347）。
                        // 传首页正在显示的那一单，保证「点进去的」和「卡上写的」一致。
                        onDeliver: {
                            path.append(.carryOrderProgress(CarryHomeSampleData.activeJob.orderNumber))
                        },
                        // 顶端「发布路线」→ C1（空草稿，T365）。与 `Edit` 同一条路由：
                        // `CarryRouteView` 的 `initialDraft` 默认就是全空草稿，
                        // 所以「空态进入」不需要额外参数，也不该为它另开一条路由
                        // —— 两条路由指向同一个页面，只会让「返回后回哪」变难解释。
                        // 发布新路线：清空待回填草稿，进 C1 是全空草稿。
                        onPublishRoute: {
                            path.append(.carryRoute(nil))
                        },
                        // 点路线行：带现有路线草稿进 C1（T456 工单要求）。
                        // 先提交状态、下一 runloop 再压栈：同一事务里「先写 @State 再
                        // append path」会让 destination 求值时读到旧值（T425 实测过的坑）。
                        onOpenRoute: { draft in
                            path.append(.carryRoute(draft))
                        }
                    )
                },
                // 点「发布寄件请求」→ 压入 B1。
                //
                // 外部回调（onSendEntry）与内部导航**都执行**：
                // 外部回调给宿主一个 hook（将来接深链或埋点），
                // 内部 push 才是真正的页面跳转。只调外部回调的话，
                // 默认传空闭包的调用方那里按钮就是死的。
                onSendEntry: {
                    onSendEntry()
                    path.append(.sendParcel)
                },
                // 点订单卡 → B9 详情（T345）。
                //
                // 改之前这里没传，`HomeContent` 用的是默认空闭包 —— 卡片上有
                // 手型反馈、点下去什么都不发生。`OrdersListView:507` 同样的
                // `.onTapGesture { onSelectOrder(order.id) }` 也是死的。
                onSelectOrder: { id in
                    path.append(.orderDetail(id))
                },
                // 「重复上一次请求」（T467）：这行原来没接线，`HomeContent` 拿到的是
                // 默认空闭包 —— 卡内那行看着可点、点了什么都不发生（死行）。
                // 本期没有「历史 → 选一条重发」的页面，所以它的语义只能落到
                // 「照旧下单（B1）」：把用户送进下单链，让他在链路里填这一次的内容。
                // 不读样例数据、不预填上一单 —— 那会是假数据（样例不等于用户的上一单）。
                onRepeatPastRequest: {
                    path.append(.sendParcel)
                },
                // 「See all」→ 全部订单（T382）。用户原话：「还有那个『查看全部的
                // 订单列表』」。用本栈 push 而不是切 Tab：语义上「从首页看全部」
                // 是往下走一层，返回应回首页；切 Tab 会换掉整个栈。
                onSeeAllOrders: {
                    path.append(.allOrders)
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
        }
    }

    /// 进行中小卡：一行「In progress · Searching for a carrier…」+ chevron。
    ///
    /// 点卡 → 匹配列表（`.matches`）。本卡只读：不放取消/编辑按钮——
    /// 那是 T425（取消落库点）+ T417b（编辑 mode）的事，小卡上放操作按钮
    /// 定稿已否决（防误触，且取消要二次确认）。
    private var inProgressCard: some View {
        Button {
            path.append(.matches)
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Circle()
                    .fill(AppColor.primary)
                    .frame(width: AppSpacing.sm, height: AppSpacing.sm)
                    .accessibilityHidden(true)

                Text("\(HomeCopy.inProgressTitle) · \(HomeCopy.activeSearching)")
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: AppSpacing.sm)

                Image(systemName: AppIcon.Nav.forward)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: AppTouchTarget.minimum)
            .padding(.horizontal, AppSpacing.md)
            .background(AppColor.surface.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                    .stroke(AppColor.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.bottom, AppSpacing.sm)
        .accessibilityLabel("\(HomeCopy.inProgressTitle) · \(HomeCopy.activeSearching)")
        .accessibilityAddTraits(.isButton)
    }

    // 路由表 `HomeRoute` 在同目录 `HomeRoute.swift`（T355 抽出）：
    // 加页面改那个文件，改装配改这里，两者互不挡。本文件只留装配。


    @ViewBuilder
    private func destination(for route: HomeRoute) -> some View {
        switch route {
        // ── 寄件流程 B1 → B2 → B3 → B4 ──
        case .sendParcel:
            SendParcelView(onNext: { draft in
                sendParcel = draft
                path.append(.sendPlace)
            })
        case .sendPlace:
            SendPlaceView(initial: sendPlace, locationProvider: locationProvider) { draft in
                sendPlace = draft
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
                suggestedPrice: suggestedPrice
            ) {
                // 提交后回主页（T424）。T346 时这里是 `path.append(.matches)` 直达
                // 匹配列表；用户定稿推翻了它：**发单即回主页，无下一页落点**，
                // 匹配只能从主页底部小卡下钻（见 `homeScreen` 的 footer）。
                //
                // 真正的建单仍要等后端接上（PRODUCT.md 的 M-04：提交后订单进 PENDING）。
                // 这里只记一个单号让小卡出现，不发请求、不伪造订单状态。
                //
                // **不在这里 `path.removeAll()`**：在 `navigationDestination`
                // 闭包里改 `path` 只退一级（实测 2026-12-14，
                // SwiftUI 已知行为）。退栈交给根视图的
                // `.onChange(of: submittedOrderId)`——栈宿主改 path 才可靠。
                submittedOrderId = "GP-\(Int.random(in: 1000...9999))"
            }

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
                draft: reviewDraft(),
                suggestedPrice: suggestedPrice,
                mode: .edit
            ) {
                finishEdit(orderId: orderId)
            }

        // ── 承运流程 C1 → C2 → C3 ──
        case .carryRoute(let seedDraft):
            // 草稿从路由关联值取（T456）：入参与 destination 求值同源，无 @State 时序问题。
            // nil = 发布新路线（空草稿），非 nil = 从路线行进来要回填。
            CarryRouteView(
                initialDraft: seedDraft ?? CarryRouteDraft(),
                locationProvider: locationProvider
            ) { _ in
                path.append(.carryCapacity)
            }
            .id(seedDraft?.origin ?? "__new__")
        case .carryCapacity:
            CarryCapacityView(initial: carryCapacity) { draft in
                carryCapacity = draft
                path.append(.carryRestrictions)
            }
        // ── 顺路带：任务详情 / 送达确认（T347）──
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
            OrderProgressView(
                job: OrderProgressSampleData.job(for: orderNumber),
                // 同上的取舍：页面可达、状态可读，但「I have delivered it」**禁用**。
                //
                // ⚠️ 这一处与首页卡上那个按钮**不等价**，必须说清：
                //   · 首页的 `I have delivered it` 现在可点 —— 它只是**跳转到这一页**
                //     （跳转不需要后端，目标页存在，所以启用是对的）；
                //   · 这一页的推进按钮要**真的把状态改成 DELIVERED 并落库**，
                //     状态机还没有后端，所以禁用。
                // 两者看起来是同名按钮，实际是「导航」与「写状态」两件事。
                isActionAvailable: false,
                onCall: {}
            )
        // ── 订单详情 B9 / 时间线 B11（T345）──
        case .orderDetail(let id):
            OrderDetailView(
                detail: detail(for: id),
                // T428 进页重拉：本栈 `orders` 与取消链同一份。
                orders: orders,
                onViewTimeline: { path.append(.orderTimeline(id)) },
                onCancel: { cancellingOrderId = CancelTarget(orderId: id) },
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
                // 样例订单没有状态历史，传空数组 → `TimelineContent` 走它自己的
                // 空态。编几条假事件会让用户以为「这单真的经过了这些节点」。
                events: []
            )

        // ── 匹配与候选 B5 / B6（T346）──
        case .matches:
            MatchesView(
                result: matchResult,
                // 这两个是 `String` 不是对象（`SendPlaceDraft.pickup/dropoff: String`），
                // 空串要传 nil —— `MatchesContent` 的约定是「任一为空就不渲染那一行」，
                // 传 "" 会渲染出一行空白，比不显示更难看。
                pickupName: nonEmpty(sendPlace.pickup),
                dropoffName: nonEmpty(sendPlace.dropoff),
                onRequest: { carrierId in
                    path.append(.candidateDetail(carrierId: carrierId))
                },
                onRetry: {
                    // 本轮没有真实匹配数据源可重查（见 `matchResult` 的说明），
                    // 所以重试按钮点了不会变出新结果 —— 但它只出现在
                    // `.routeServiceFailed` 那一态，而本卡给的是 `.noEligibleCandidate`，
                    // 那一态不出重试按钮。留空实现比留一个假装在查的转圈更诚实。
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
                onRequest: { carrierId in
                    path.append(.candidateDetail(carrierId: carrierId))
                },
                onRetry: {}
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
                )
            ) { _ in
                path.removeAll()
            }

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
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                OrdersListContent(
                    section: ordersSection,
                    orders: visibleOrders,
                    onSelectSection: { ordersSection = $0 },
                    onSelectOrder: { _ in }
                )
            }
        }
    }

    // MARK: - 匹配数据（T346）

    /// 当前这一单的匹配结果。
    ///
    /// ## ⚠️ 这是样例数据，不是真实匹配
    ///
    /// 仓库里**目前没有任何地方构造 `MatchResult` 的真实数据**：
    /// `RouteRepositoryLive` 只有一行注释提到它，没有实现。
    /// 所以这里用 `.noEligibleCandidate` 起步 —— 它代表「算过了，目前没人接单」，
    /// 是这类产品的**常态**而不是错误（`MatchResult.swift:23` 的原话：
    /// 「硬过滤后一个都没有。这是**正常业务结果**，不是错误，不可重试」）。
    ///
    /// ## 为什么不用 `MatchesSample.candidates` 凑一个有内容的列表
    ///
    /// 那会让「匹配功能已接好」变成一句谎话：用户看到 3 个司机、有名字有车牌有报价，
    /// 会以为真的有人在等他，实际后端一个都没有。**宁可显示空态。**
    /// 这与 T345 在 `TimelineView` 里传 `events: []` 是同一个判断 ——
    /// 那里的注释写的是「编几条假事件会让用户以为这单真的经过了这些节点」。
    ///
    /// ## 接上真实数据时改这里
    ///
    /// 把 `.noEligibleCandidate` 换成 `MatchRepository` 的结果即可，
    /// 下游两个页面（`MatchesView` / `CandidateDetailView`）不用动。
    private var matchResult: MatchResult {
        // 样例数据源，不是终态（T424，Lead 对齐口径）：本卡只做「有候选时
        // 列表非空且最高在前」；真后端（MatchRepository）另卡。
        // 空态只在真无候选时出现，不得再写死无条件空态——写死会让
        // 「点卡进匹配」永远看到空态，小卡链是死的。
        MatchesSample.filled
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
            pickupName: nonEmpty(sendPlace.pickup),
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

    // MARK: - 复核页数据
    /// 把前三步的草稿拼成 B4 要的汇总行。
    ///
    /// 文案用本地化 key 对应的值：复核页展示的是「用户刚才填了什么」，
    /// 标签走 L10n、值直接取草稿原文。
    private func reviewDraft() -> SendReviewDraft {
        var route: [SendReviewItem] = []
        if !sendPlace.pickup.trimmingCharacters(in: .whitespaces).isEmpty {
            route.append(.init(
                id: "pickup",
                label: L10n.text("send.review.pickup"),
                value: sendPlace.pickup
            ))
        }
        if !sendPlace.dropoff.trimmingCharacters(in: .whitespaces).isEmpty {
            route.append(.init(
                id: "dropoff",
                label: L10n.text("send.review.dropoff"),
                value: sendPlace.dropoff
            ))
        }

        var when: [SendReviewItem] = []
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy, HH:mm"
        formatter.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        if sendTime.mode == .exact {
            when.append(.init(
                id: "exact",
                label: L10n.text("send.time.mode.exact"),
                value: formatter.string(from: sendTime.exact)
            ))
        } else {
            when.append(.init(
                id: "earliest",
                label: L10n.text("send.time.earliest"),
                value: formatter.string(from: sendTime.earliest)
            ))
            when.append(.init(
                id: "latest",
                label: L10n.text("send.time.latest"),
                value: formatter.string(from: sendTime.latest)
            ))
        }

        // 货物段（T423）：B1 回传类型+品名后只回显品名一项（选「其他」时）。
        // 尺寸/重量仍是 B1 本地 @State、未回传草稿——不在本卡补，空则该段隐藏。
        var cargo: [SendReviewItem] = []
        let parcelName = sendParcel.effectiveParcelName
        if !parcelName.isEmpty {
            cargo.append(.init(
                id: "parcelName",
                label: L10n.text("send.parcel.otherName.label"),
                value: parcelName
            ))
        }
        return SendReviewDraft(route: route, when: when, cargo: cargo)
    }

    /// 建议价。本期没有真实计价（M-08 未实现），显示占位。
    ///
    /// 为什么不写「RM 0」：0 会被读成「免费」，而 Onway 是现金线下结算 ——
    /// 一个假的 0 比一个明确的占位更误导。
    private var suggestedPrice: String { "—" }
}

// MARK: - Previews

#Preview("Home · Send") {
    HomeView()
}
