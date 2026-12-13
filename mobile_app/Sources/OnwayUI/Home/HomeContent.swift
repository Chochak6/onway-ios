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
//   2. 主操作卡（图标 + 标题 + 说明 + 右箭头，整块可点，accent 淡染玻璃底）
//   3. 区块标题 In progress + See all
//   4. 进行中的订单卡（状态胶囊 + 单号 + 货物/重量/价格 + 起终点）
//   5. 区块标题 Quick actions
//   6. 快捷入口行（AppListRow + AppFormDivider）
//   7. 底部边界说明（Payment is cash on delivery…）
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
//        SectionHeader / StatusChip）。「整块可点」也不自己造按钮样式，交给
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
/// ⚠ 为什么这里有一半是字面量而不是 `L10n.text(...)`：
/// `localization/Localizable.xcstrings` 不在本卡 allowed_files 内，新增 key
/// 会改到别人的边界。已上报（req new）要求补 `home.*` 新 key。
/// 补 key 之后**只需把这里的字面量换成 `L10n.text(...)`**，视图一行都不用动 ——
/// 这正是把文案集中在这里的理由。
///
/// 已经存在的 key（`home.send.entry.title` / `.body`）继续走 L10n，
/// 不重复写字面量：那两条是既有 catalog 的权威值。
public enum HomeCopy {

    // MARK: 主操作卡

    /// 主操作卡标题。
    ///
    /// 设计图写的是 `Send something`，catalog 里既有的是 `Send a parcel`。
    /// 取既有值：它在 catalog 里已有译文，且语义与设计图一致（发起一次寄件）。
    public static var sendEntryTitle: String { L10n.text("home.send.entry.title") }

    /// 主操作卡说明。
    ///
    /// 设计图原文是 `Find a carrier already heading that way`，**不能照抄** ——
    /// `carrier` 是 IA-FLOW §3.1 / §3.2 明令禁止的身份名词（同一个 User 账号的
    /// 两种工作流，不是账号属性）。既有 catalog 里这条已经是被批准的措辞，
    /// 直接用。
    public static var sendEntryBody: String { L10n.text("home.send.entry.body") }

    // MARK: 区块标题

    public static var inProgressTitle: String { L10n.text("home.section.inProgress") }
    public static var seeAllTitle: String { L10n.text("home.section.seeAll") }
    public static var quickActionsTitle: String { L10n.text("home.section.quickActions") }

    // MARK: 快捷入口

    public static var repeatTitle: String { L10n.text("home.quick.repeat") }
    public static var repeatSubtitle: String { L10n.text("home.quick.repeatSample") }
    public static var savedAddressesTitle: String { L10n.text("home.quick.savedAddresses") }

    // MARK: 底部边界说明

    /// 本期只支持货到付款。这是**产品边界**，不是免责声明 ——
    /// 用户必须知道平台不经手资金，否则会以为钱走平台担保。
    public static var paymentNote: String { L10n.text("home.note.cashOnly") }

    // MARK: 空态（你还没有订单）

    /// 空态标题。**说的是「还没有」，不是「出错了」。**
    ///
    /// 这两个措辞的差别不是文风问题：新用户第一次进首页就是空态，
    /// 用错误措辞会让他以为 App 坏了、去点重试，而重试也变不出订单。
    /// 所以空态与失败态各自一套文案，谁也不许复用谁的。
    public static var emptyTitle: String { L10n.text("home.empty.title") }
    public static var emptyMessage: String { L10n.text("home.empty.message") }

    // MARK: 失败态（这次没加载出来）

    public static var errorTitle: String { L10n.text("home.error.title") }
    public static var errorMessage: String { L10n.text("home.error.message") }

    /// 失败态的重试入口文案。空态**没有**这个按钮 ——
    /// 重试一个「确实没有订单」的列表不会变出订单，只会让用户白点。
    public static var errorRetry: String { L10n.text("home.error.retry") }

    // MARK: 加载态

    // MARK: 进行中小卡（T424）

    /// 进行中小卡右半文案。左半复用 `inProgressTitle`（"In progress"）。
    ///
    /// 这条是**卡面定稿文案**，catalog 里原无此 key，T424 新增
    /// `home.active.searching`（en/zh 同步）。文案本身不含身份名词，
    /// 与 `HomeCopy` 的既有纪律一致。
    public static var activeSearching: String { L10n.text("home.active.searching") }

    // MARK: 加载态

    /// 加载态的无障碍朗读文案（页面上**不显示**任何字，见文件头「加载态」一节）。
    ///
    /// 视觉上只有骨架块，但读屏用户必须知道「正在加载」而不是「页面是空的」，
    /// 所以这一条只进 `accessibilityLabel`，不进 `allStrings` ——
    /// 后者是「屏幕上看得到的文案」的清单，混进来会让那条断言的含义变模糊。
    public static var loadingAccessibilityLabel: String { L10n.text("a11y.list.loading") }

    /// 本页所有可见文案。渲染顺序即清单顺序。
    ///
    /// 供测试逐一断言「不含身份字样」。新增文案必须同时加进来，
    /// 否则那条断言就有漏网的位置。
    ///
    /// 注意：`loadingAccessibilityLabel` 刻意**不在**这里 —— 它不出现在屏幕上，
    /// 由 `testLoadingHasNoVisibleCopy` 单独钉住「加载态屏幕上没有字」这条。
    public static var allStrings: [String] {
        [
            sendEntryTitle, sendEntryBody,
            inProgressTitle, seeAllTitle, quickActionsTitle,
            repeatTitle, repeatSubtitle, savedAddressesTitle,
            paymentNote,
            emptyTitle, emptyMessage,
            errorTitle, errorMessage, errorRetry,
            activeSearching,
        ]
    }

    /// 出现即违规的身份语义片段（大小写不敏感）。
    ///
    /// 为什么是这几个词：
    ///   · sender / carrier —— 名词，听起来像账号身份。本项目明确规定
    ///     「同一个 User 账号的两种工作流，不是账号属性」（IA-FLOW §3.1）。
    ///   · 「切换身份 / 切换模式」—— IA-FLOW §3.2 第 2 条禁止项。
    ///   · 「当前身份 / 当前模式」—— 同上，任何「当前模式」指示器都不许有。
    ///   · 「你好承运方」—— 把工作流当身份打招呼的典型错法。
    ///
    /// 中文侧注意：允许出现「承运」这个词本身（它是业务关系名词，
    /// 例如「承运路线」），禁止的是把它当作**人的身份**来称呼。
    /// 所以这里只钉「你好承运方」「承运方」这类**称呼**，而不是「承运」二字。
    public static let forbiddenIdentityPhrases: [String] = [
        "sender", "carrier",
        "切换身份", "切换模式", "当前身份", "当前模式",
        "你好承运方", "你好，承运方", "承运方",
    ]
}

// MARK: - 首页样例数据（骨架展示数据，接真接口时替换）

// MARK: - 页面状态

/// 首页的四种形态。
///
/// ── 为什么必须是穷尽 enum，而不是几个 Bool ─────────────────────────────
/// `isLoading` + `isEmpty` + `hasError` 三个 Bool 有 8 种组合，其中 4 种是
/// **不可能也不该存在**的状态（「正在加载且已出错」「已出错且列表为空」…）。
/// 每多写一个分支，就得猜一次这些矛盾组合该渲染成什么，猜错的形态没人测。
///
/// 用 enum 之后矛盾组合**在类型层面构造不出来**：同一时刻只有一个 case，
/// 编译器的穷尽性检查逼着每个 case 都被渲染。这与 `AppError` / `OrderStatus`
/// 同一取舍 —— 本项目反复用的是「用类型把错法堵死」，不是「用注释提醒别写错」。
///
/// ── 四种形态各自的语义 ────────────────────────────────────────────────
///   · loading  还没有结果，**不是**「没有数据」。骨架块 + 无文字
///   · loaded   有结果。**列表可能非空**，这就是现在的默认形态
///   · empty    请求成功了，但确实一条都没有。说「你还没有订单」，不给重试
///   · failed   请求没成功。说「加载失败」，**给**重试
///
/// `empty` 与 `failed` 必须分开：把它们合成一个「没内容」会把新用户第一次进
/// 首页看到的正常空列表，显示成一处需要点重试的故障。
public enum HomePhase: Equatable {
    /// 加载中。页面上不出现任何文字，只出现骨架块（见 `HomeContent` 文件头）。
    case loading

    /// 加载完成，带本次结果。空数组按「没有进行中的订单」处理，
    /// 走与 `.empty` 相同的渲染 —— 见 `HomeContent.inProgressSection`。
    case loaded([HomeSampleOrder])

    /// 加载成功但没有任何订单。
    case empty

    /// 加载失败。`message` 是给用户看的原因摘要（已经过 `ErrorMapper` 转义），
    /// 不是原始 HTTP 错误 —— 门禁 G-05 禁止 UI 层碰状态码。
    case failed(message: String)

    /// 进度性：只有 `.loaded` 拿到结果。四处的骨架/空/失败判断都从这里读，
    /// 不在视图里各自 `if case` 一遍。
    public var isLoaded: Bool {
        if case .loaded = self { return true }
        return false
    }
}

/// 进行中订单的一行展示数据。
///
/// `public` 是被 `HomePhase.loaded([HomeSampleOrder])` 需要的：公开 enum 的
/// 关联值不能用 internal 类型。
///
/// 只开放「读」：`id` 必须是 public（`Identifiable` 的公开要求），其余字段与
/// 构造器保持 internal。外面的模块拿得到这个类型，但**造不出一条假订单** ——
/// 「本期没有数据源」这条边界因此落在类型层面，而不是靠注释提醒。
public struct HomeSampleOrder: Identifiable, Equatable {
    /// 单号，设计图右上角。
    ///
    /// `Identifiable` 要求 `id` 与协议同可见性，所以它不能是 internal。
    public let id: String
    /// 六值状态，直接喂给 `StatusChip`
    let status: OrderStatus
    /// 是否有候选（只对 PENDING 生效，见 StatusChip）
    let hasCandidates: Bool
    /// 货物类型
    let cargo: String
    /// 重量文案（含单位）
    let weight: String
    /// 价格文案（含币种）
    let price: String
    /// 取件地
    let pickup: String
    /// 送达地
    let dropoff: String
}

/// 首页的静态样例值。数值与 `04-send-home.png` 逐项一致。
///
/// **这是 SDK 骨架的展示数据，接真接口时替换。**
/// 刻意不做成 Repository：见文件头「订单数据为什么是静态样例」。
///
/// `public` 是因为它出现在 `HomeContent.init` 的**默认参数**里，
/// 而默认参数在公开 API 上只能用公开符号。数据本身仍是静态常量，
/// 没有任何读网络/读文件的路径。
public enum HomeSampleData {

    /// 进行中的订单。设计图只展示前两条，这里就给两条 ——
    /// 多给一条会让「只展示 2 条」这条规格无处可验。
    public static let activeOrders: [HomeSampleOrder] = [
        HomeSampleOrder(
            id: "GP-2614",
            status: .inTransit,
            hasCandidates: false,
            cargo: "Small parcel",
            weight: "2 kg",
            price: "RM 18.00",
            pickup: "Pavilion KL",
            dropoff: "Mid Valley Megamall"
        ),
        HomeSampleOrder(
            id: "GP-2609",
            status: .accepted,
            hasCandidates: false,
            cargo: "Documents",
            weight: "0.5 kg",
            price: "RM 12.00",
            pickup: "KL Sentral",
            dropoff: "Bangsar South"
        ),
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

// MARK: - 首页内容

/// 首页（Tab 1）的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 层次见文件头。四层交互各自一个回调，全部带默认值 ——
/// 默认空闭包的意义是「骨架期点下去没有去处」，不是「忘了接」：
/// 后续卡接真路由时只改 `HomeView` 的传参，本文件不动。
///
/// ── 承运内容怎么进来（T191 的设计选择）──────────────────────────────
/// `CarryHomeContent` 住在 `Carry/CarryHomeView.swift`，本卡不许改那个文件、
/// 也不许把它的代码搬过来。两条路：
///
///   A. 本文件 import 并直接构造 `CarryHomeContent()` —— 依赖方向成立
///      （同在 OnwayUI 模块内），但会让「HomeContent 认识承运页」变成硬编码，
///      将来承运页换成别的实现就得回来改这里。
///   B. 承运内容作为**参数**传进来（`@ViewBuilder` 闭包），本文件不认识
///      `CarryHomeContent` 这个类型，由 `HomeView` 在外层组装。
///
/// **选了 B。** 理由：
///   1. 本文件已经 730 行，是一个纯「寄件首页」的内容层。让它 import 承运页，
///      等于把两页耦在一个文件里 —— 而这正是 T168 当初拆开它们要避免的。
///   2. B 让「承运段渲染什么」变成调用方的决定。将来承运内容改版（换页、换参数、
///      加回调），本文件一行不用动；A 则每次都要回来改。
///   3. B 天然支持快照：测试可以传一个占位视图进来，单独验分段控件与寄件段，
///      不必连带渲染 607 行的承运页。
///
/// 代价：默认值得给一个「讲清楚为什么空」的占位，不能悄悄渲染空白。
public struct HomeContent<CarryContent: View>: View {

    // MARK: 依赖

    /// 当前分段。默认 `.send` —— 与加分段之前**完全一致**，
    /// 这是本卡硬约束：现有 `HomeContent_redesign_default(_dark)` 必须仍然通过。
    private let segment: HomeSegment

    /// 点另一个分段。默认空闭包 = 分段控件可点但由外部持有状态；
    /// 不传时 `HomeView` 之外的地方（快照、Preview）仍能正常渲染。
    private let onSelectSegment: (HomeSegment) -> Void

    /// 承运段的内容。由调用方组装（见类型注释「承运内容怎么进来」）。
    private let carryContent: CarryContent

    /// 当前处于四态里的哪一种。默认 `.loaded(样例数据)` —— 与加状态之前**完全一致**，
    /// 这是本卡的硬约束：现有 `HomeContent_redesign_default(_dark)` 基线必须仍然通过。
    private let phase: HomePhase

    /// 点主操作卡 → B1 包裹信息
    private let onSendEntry: () -> Void
    /// 点进行中的订单卡 → 订单详情（本期无详情页，见下）
    private let onSelectOrder: (String) -> Void
    /// 点「Repeat a past request」
    private let onRepeatPastRequest: () -> Void
    /// 点「Saved addresses」
private let onSavedAddresses: () -> Void
    /// 点「See all」→ 看全部订单（T382）。
    private let onSeeAllOrders: () -> Void
    /// 失败态点「重试」。默认空闭包：骨架期没有数据源可重拉，
    /// 但按钮**必须在**（用户要有一个「再试一次」的出口）。
    private let onRetry: () -> Void

    // MARK: 初始化

    /// - Parameters:
    ///   - segment: 当前分段。不传就是 `.send`，与加分段前行为相同
    ///   - onSelectSegment: 点了另一个分段。选中态归调用方持有，本视图不存状态
    ///   - phase: 四态。不传就是 `.loaded(样例数据)`，与加状态前的行为相同
    ///   - carryContent: 承运段的内容，由调用方组装（本视图不认识承运页的类型）
    ///   - onSendEntry: 点主操作卡。`HomeView` 传进来的那个会 push B1
    ///   - onSelectOrder: 点订单卡，参数是单号。本期无详情页路由，
    ///     `HomeView` 暂时传空闭包（与 B2/C2 未实现时的取舍一致：空回调比假提示诚实）
    ///   - onRepeatPastRequest: 点「重复上一次请求」。本期无历史列表路由
    ///   - onSavedAddresses: 点「已保存地址」。本期无地址簿路由
    ///   - onRetry: 失败态点重试。本期无数据源，空闭包
    public init(
        segment: HomeSegment = .send,
        onSelectSegment: @escaping (HomeSegment) -> Void = { _ in },
        phase: HomePhase = .loaded(HomeSampleData.activeOrders),
        @ViewBuilder carryContent: () -> CarryContent,
        onSendEntry: @escaping () -> Void = {},
        onSelectOrder: @escaping (String) -> Void = { _ in },
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedAddresses: @escaping () -> Void = {},
        onSeeAllOrders: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {}
    ) {
        self.segment = segment
        self.onSelectSegment = onSelectSegment
        self.phase = phase
        self.carryContent = carryContent()
        self.onSendEntry = onSendEntry
        self.onSelectOrder = onSelectOrder
        self.onRepeatPastRequest = onRepeatPastRequest
        self.onSavedAddresses = onSavedAddresses
        self.onSeeAllOrders = onSeeAllOrders
        self.onRetry = onRetry
    }

    // MARK: - Body

    public var body: some View {
        // 分段控件与内容之间用 `xl`，与区块之间同一节奏。
        //
        // 分段控件**在四态之外**：它切换的是「看哪一段」，与订单数据的状态无关。
        // 把它放进某个 phase 分支里，会让加载中时切换器消失、数据到了又出现 ——
        // 那是比布局跳动更糟的事（用户会以为切换器坏了）。
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            segmentControl
            content
        }
    }

    /// 当前分段对应的内容。
    ///
    /// 用 `switch` 而不是 `if segment == .send`：将来加第三段时编译器会报错，
    /// 逼着人回来把那一支补上；`if/else` 会让第三段静默落进 else 分支。
    @ViewBuilder
    private var content: some View {
        switch segment {
        case .send:
            sendContent
        case .carry:
            carryContent
        }
    }

    // MARK: - 分段控件

    private var segmentControl: some View {
        AppSegmentedControl(
            // options 由 `HomeSegment.allCases` 生成：「有哪些分段」只有一处权威。
            // 标签走既有 key（home.segment.send / home.segment.carry），
            // 值就是动词 Send / Carry —— 名词 Sender / Carrier 在这里构造不出来。
            options: HomeSegment.allCases.map {
                AppSegmentedControl<HomeSegment>.Option(
                    id: $0,
                    label: L10n.text($0.labelKey)
                )
            },
            selection: segment,
            onSelect: onSelectSegment
        )
        // 两段等宽由原语负责（每段 `.frame(maxWidth: .infinity)`），
        // 这里再撑满一次是为了让分段控件在页面里占满内容宽度，不按文案长短收缩。
        .frame(maxWidth: .infinity)
    }

    // MARK: - 寄件段内容

    /// 寄件首页的全部内容（设计图的 7 层里第 2–7 层）。
    private var sendContent: some View {
        // 区块之间 `xl`（24），区块内标题与内容之间靠 `SectionHeader` 自带的
        // 纵向 `sm` 留白 + 这里 `md` 的栈间距。全部走 token，不写裸数值。
        //
        // 主操作卡与快捷入口**四态都渲染**：它们不依赖订单列表，
        // 加载中把它们藏起来反而会造成「加载完了页面突然长出一大截」的跳动。
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            mainActionCard
            inProgressSection
            quickActionsSection
            paymentNote
        }
    }

    // MARK: - 2. 主操作卡

    /// 整块可点的主操作卡。
    ///
    /// 为什么**不内嵌 AppButton**：设计图里这块整体就是一个可点区域，
    /// 里面再放一个按钮会出现两个触控目标重叠，读屏会念两遍
    /// （「Send something」+「Create a send request」），用户点哪个都只是猜。
    ///
    /// 可点的做法与 `OrderCard` 完全一致：`CardContainer(isInteractive:)`
    /// 负责把内部元素合成一个朗读单元，`contentShape` + `onTapGesture` 负责触控。
    private var mainActionCard: some View {
        CardContainer(isInteractive: true) {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: AppIcon.Cargo.box)
                    .font(AppFont.titleLarge)
                    .fontWeight(AppIcon.weightLarge)
                    .foregroundStyle(AppColor.primary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(HomeCopy.sendEntryTitle)
                        .font(AppFont.headline)
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(HomeCopy.sendEntryBody)
                        .font(AppFont.subheadline)
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AppSpacing.sm)

                Image(systemName: AppIcon.Nav.forward)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
            // accent 淡染：撑到卡片边缘（负内边距抵消 CardContainer 的内边距），
            // 卡片自己的 clipShape 会把它裁成同一组圆角。
            .background {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(AppColor.primaryContainer.opacity(0.7))
                    .padding(-AppSpacing.cardPadding)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onSendEntry)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - 3 + 4. 进行中（四态在这里分发）
    //
    // 这一块是**整页唯一依赖订单数据的区域**。主操作卡、快捷入口、底部说明
    // 都与数据无关，四态都照常渲染 —— 所以「加载完成会不会跳」这个问题，
    // 答案就落在这个函数里：只要这里四种形态的**高度**一致，页面就不会跳。
    //
    // 具体做法见 `loadingCards` 的注释：骨架不是另画一套方块，
    // 而是复用真实卡片本身（`.redacted` 盖成灰块）—— 高度不是在两个地方
    // 各调一次调平的，而是**同一份布局**算出来的，改一处两边一起变。

    @ViewBuilder
    private var inProgressSection: some View {
        switch phase {
        case .loading:
            // 标题行照常渲染：加载中就把标题藏起来，数据到了标题会「长出来」，
            // 下面所有内容跟着下移一截 —— 正是要避免的那种跳。
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                sectionHeader
                loadingCards
            }

        case .loaded(let orders):
            // 空数组按空态处理：`.loaded([])` 与 `.empty` 在视觉上必须同义，
            // 否则调用方传空数组过来会得到一块空白（没有卡片也没有说明）。
            if orders.isEmpty {
                emptyState
            } else {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    sectionHeader
                    VStack(spacing: AppSpacing.md) {
                        ForEach(orders) { order in
                            orderCard(order)
                        }
                    }
                }
            }

        case .empty:
            emptyState

        case .failed(let message):
            failedState(message)
        }
    }

    /// 「In progress + See all」标题行。加载与有数据两态共用同一条，
    /// 保证两态之间标题的位置、字号、高度完全一致。
    private var sectionHeader: some View {
        // 「See all」走 SectionHeader 的 trailingText：它是**纯文字**，没有动作槽位。
        // 设计图里它是可点的强调色链接，这里只能先做到视觉一致。
        // 要让它真的能点，需要 OnwayUIKit 给 SectionHeader 加 trailing action 槽
        // （归组件库，不在本卡边界），已上报 req。
        SectionHeader(
            HomeCopy.inProgressTitle,
            trailingText: HomeCopy.seeAllTitle,
            trailingAction: onSeeAllOrders
        )
    }

    // MARK: 加载态

    /// 加载态的订单区：两张与真实卡**同构同高**的骨架卡。
    ///
    /// ── 为什么不用一个居中 spinner / 一排手画的灰方块 ────────────────────
    /// 首页这一块是「两张订单卡」，每张 3 行（状态+单号 / 货物+价格 / 起终点）。
    /// 如果加载时画一个 80pt 高的 spinner，加载完成时这块会从 80pt 变成两张卡
    /// 的高度（约 200pt），**页面下方所有内容整体下移** —— 用户看到的是
    /// 「刚才那页不是这个」，会以为自己点错了。这正是本卡要消除的跳动。
    ///
    /// ── 为什么骨架复用 `orderCard` 而不是另写一套占位块 ──────────────────
    /// 另写一套就得靠人把两边的内边距、行高、行间距调成一样，而人会忘：
    /// 以后有人给订单卡加一行（比如「预计送达」），骨架不会跟着变，
    /// 跳动就悄悄回来了，且没有任何测试会红。
    ///
    /// ── 为什么还要叠加一层「只参与布局」的幽灵卡 ─────────────────────────
    /// `.redacted(reason: .placeholder)` 用灰块替换文字与图标、**基本**保留布局，
    /// 但实测灰块的度量与字形不完全一致：每张卡比真实卡矮 1pt
    /// （实测 99 vs 100，两张累积 2pt 位移 —— `testLoadingKeepsLowerPageLayoutStable`
    /// 第一版就是这么红的）。
    ///
    /// 「差 1pt 忍一下」不行：这个差值随卡片行数与字号漂移，大字号下会放大，
    /// 而且没人会记得它存在。所以这里把高度**钉死**：
    ///
    ///   · 第一层：真实卡片，`opacity(0)` —— 只参与布局，不画
    ///   · 第二层：同一张卡 + `.redacted` —— 画出来给人看
    ///
    /// ZStack 取两者高度的较大值，于是「骨架高度 == 真实卡高度」是
    /// **同一份布局算出来的结果**，不是两个地方各调一次调平的。
    private var loadingCards: some View {
        VStack(spacing: AppSpacing.md) {
            // 两张：与设计图的订单条数一致。条数在这里是布局常量而不是数据 ——
            // 加载中本来就不知道会有几条，取设计图的条数让最常见的情况零跳动。
            ForEach(0..<2, id: \.self) { _ in
                ZStack(alignment: .top) {
                    orderCard(Self.skeletonOrder)
                        .opacity(0)
                        .accessibilityHidden(true)

                    orderCard(Self.skeletonOrder)
                        .redacted(reason: .placeholder)
                }
                // 骨架不可点：点一张灰卡去「打开订单详情」没有任何意义
                .allowsHitTesting(false)
            }
        }
        // 骨架里的文字对读屏是噪音（念出来是占位文案），整块合成一句「正在加载」
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeCopy.loadingAccessibilityLabel)
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// 撑骨架用的占位行。
    ///
    /// **不是样例数据**：它的文字一个像素都不会显示出来（整块被 `.redacted` 盖住）。
    /// 放在视图里而不是 `HomeSampleData` 里，是因为它表达的是**布局形状**
    /// （一张订单卡有几行、每行什么结构），与「示例订单是什么」是两件事。
    /// 混进样例数据会让人以为加载态要读数据。
    ///
    /// ⚠️ 必须是 `static var`（计算属性）而不是 `static let`：
    /// T191 把 `HomeContent` 改成了泛型（承运内容作为参数进来），
    /// 而 Swift **不允许泛型类型有静态存储属性**（每个泛型实参都得有一份，
    /// 编译器拒绝为此分配）。写成计算属性即可 —— 它每次构造一个新值，
    /// 但 `HomeSampleOrder` 是轻量值类型，且这段只在加载态被调用。
    private static var skeletonOrder: HomeSampleOrder {
        HomeSampleOrder(
            id: "GP-0000",
            status: .pending,
            hasCandidates: false,
            cargo: "Placeholder cargo",
            weight: "0 kg",
            price: "RM 0.00",
            pickup: "Pickup point",
            dropoff: "Drop-off point"
        )
    }

    // MARK: 空态

    /// 空态：请求成功、但一条进行中的订单都没有。
    ///
    /// 用 `.noData` 而**不是** `.routeFailure`：后者会带一个「重试」按钮，
    /// 而这里重试不会变出订单 —— 新用户第一次进首页就会看到一个按了没用的按钮。
    /// 文案走 `home.empty.*`（「你还没有订单」），不是「出错了」。
    private var emptyState: some View {
        EmptyStateView(
            variant: .noData,
            title: HomeCopy.emptyTitle,
            message: HomeCopy.emptyMessage
        )
    }

    // MARK: 失败态

    /// 失败态：这次没加载出来。
    ///
    /// 与空态的差别只有两处，两处都必须是**语义**差别而不是配色差别：
    ///   1. 变体是 `.routeFailure`（「没算出来，可重试」），不是 `.noData`
    ///   2. **带重试按钮** —— 失败是有出口的，空列表没有
    ///
    /// `message` 优先用调用方给的具体原因（已经过 `ErrorMapper` 转义，
    /// 不带 HTTP 状态码，见门禁 G-05）；没给就退回通用文案。
    private func failedState(_ message: String) -> some View {
        EmptyStateView(
            variant: .routeFailure,
            title: HomeCopy.errorTitle,
            message: message.isEmpty ? HomeCopy.errorMessage : message,
            primaryAction: EmptyAction(
                title: HomeCopy.errorRetry,
                handler: onRetry
            )
        )
    }

    /// 一张进行中的订单卡。
    ///
    /// 为什么不用 `OrderCard` 组件：那个组件的行序是
    /// 「货物类型 + 状态 + chevron / 时间副标 / 地址 / 金额」，
    /// 而设计图这一张是「状态 + 单号 / 货物·重量 + 价格 / 起终点」——
    /// 结构不同，硬套会得到一张既不像设计图、又和订单列表页不一致的卡。
    /// 所以这里用 `CardContainer` + 既有 `StatusChip` 按设计图的行序拼，
    /// 不新造任何视觉部件。
    private func orderCard(_ order: HomeSampleOrder) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                // 第一行：状态胶囊 + 单号
                HStack(spacing: AppSpacing.sm) {
                    StatusChip(status: order.status, hasCandidates: order.hasCandidates)
                    Spacer(minLength: AppSpacing.sm)
                    Text(order.id)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textDisabled)
                        .monospacedDigit()
                }

                // 第二行：货物 · 重量 —— 价格
                HStack(spacing: AppSpacing.xs) {
                    Text(order.cargo)
                        .font(AppFont.body.weight(.medium))
                        .foregroundStyle(AppColor.textPrimary)
                    Text("·")
                        .font(AppFont.subheadline)
                        .foregroundStyle(AppColor.textDisabled)
                    Text(order.weight)
                        .font(AppFont.subheadline)
                        .foregroundStyle(AppColor.textSecondary)
                    Spacer(minLength: AppSpacing.sm)
                    Text(order.price)
                        .font(AppFont.headline)
                        .foregroundStyle(AppColor.textPrimary)
                        .monospacedDigit()
                }

                // 第三行：起终点
                routeRow(pickup: order.pickup, dropoff: order.dropoff)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onSelectOrder(order.id) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
    }

    /// 起终点一行。窄屏时两端各自截断，不换行 ——
    /// 换行会把这张卡撑高，两张卡的高度就不一致了。
    private func routeRow(pickup: String, dropoff: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: AppIcon.Field.pickup)
                .font(AppFont.captionSmall)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)
            Text(pickup)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .lineLimit(1)
            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.captionSmall)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)
            Text(dropoff)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    // MARK: - 5 + 6. 快捷入口

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            SectionHeader(HomeCopy.quickActionsTitle)

            // 紧凑内边距：两行贴在一起看成一整块，与设计图一致。
            CardContainer(padding: .compact) {
                VStack(spacing: 0) {
                    AppListRow(
                        symbol: AppIcon.Field.retry,
                        title: HomeCopy.repeatTitle,
                        subtitle: HomeCopy.repeatSubtitle,
                        showsChevron: true
                    )
                    .padding(.vertical, AppSpacing.sm)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onRepeatPastRequest)

                    // 行间发丝线。`AppFormDivider` 的左缩进是 20 + sm = 28，
                    // 恰好等于 `AppListRow` 图标底托的 `AppTile.size`（28），
                    // 线条正好从文字列起头，不会从图标底下穿过。
                    AppFormDivider()

                    AppListRow(
                        symbol: AppIcon.Field.saved,
                        title: HomeCopy.savedAddressesTitle,
                        showsChevron: true
                    )
                    .padding(.vertical, AppSpacing.sm)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onSavedAddresses)
                }
            }
        }
    }

    // MARK: - 7. 底部边界说明

    /// 本期只支持货到付款的说明。
    ///
    /// 用 `textSecondary` 而不是设计图里更浅的那档：
    /// 设计图这一行在浅色下对比度已经接近 AA 边缘，再浅一层就不可读了。
    /// 「形态一致」不该以牺牲可读性为代价。
    private var paymentNote: some View {
        HStack(alignment: .top, spacing: AppSpacing.xs) {
            Image(systemName: AppIcon.Field.info)
                .font(AppFont.captionSmall)
                .accessibilityHidden(true)
            Text(HomeCopy.paymentNote)
                .font(AppFont.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(AppColor.textSecondary)
        .padding(.horizontal, AppSpacing.xs)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 无承运内容的构造（快照 / Preview / 旧调用方）

extension HomeContent where CarryContent == EmptyView {

    /// 不传承运内容时的构造。
    ///
    /// ── 为什么需要这个重载 ──────────────────────────────────────────────
    /// 主 init 要求调用方把承运段内容传进来（`HomeView` 会传真的
    /// `CarryHomeContent()`）。但另外两处调用方传不了、也不该传：
    ///
    ///   · **快照测试**：`HomeContentRedesignSnapshotTests` 拍的是寄件段的四态，
    ///     它不该为了拍一张寄件页面而去渲染 607 行的承运页。而且那个测试文件
    ///     不在本卡的 `allowed_files` 里 —— 主 init 若强制传参，测试当场编不过。
    ///   · **Preview**：只关心寄件形态时，传一个假承运页没有意义。
    ///
    /// 把 `CarryContent == EmptyView` 收成一个条件重载，而不是给主 init 加
    /// 默认参数：Swift 无法从默认参数推出泛型实参（会报
    /// `generic parameter 'CarryContent' could not be inferred`），
    /// 那种写法的错误信息离根因很远，下一个人会在这里耗很久。
    ///
    /// ⚠️ 用这个重载构造出来的视图，`.carry` 段是**空的**。这不是 bug，
    /// 是「调用方没给承运内容」的直接结果。真页面必须走 `HomeView`
    /// 那个传了 `CarryHomeContent()` 的构造。
    public init(
        segment: HomeSegment = .send,
        onSelectSegment: @escaping (HomeSegment) -> Void = { _ in },
        phase: HomePhase = .loaded(HomeSampleData.activeOrders),
        onSendEntry: @escaping () -> Void = {},
        onSelectOrder: @escaping (String) -> Void = { _ in },
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedAddresses: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {}
    ) {
        self.init(
            segment: segment,
            onSelectSegment: onSelectSegment,
            phase: phase,
            carryContent: { EmptyView() },
            onSendEntry: onSendEntry,
            onSelectOrder: onSelectOrder,
            onRepeatPastRequest: onRepeatPastRequest,
            onSavedAddresses: onSavedAddresses,
            onRetry: onRetry
        )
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
