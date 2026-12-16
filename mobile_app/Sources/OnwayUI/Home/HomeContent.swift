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
//   4. 进行中的订单卡（T713：单号 + 四态描边签 + 金额 + 路线，在途时间另起小字）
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

    // MARK: 下单路口卡内的入口行（T467）
    //
    // 这三行原属底部独立的「快捷入口」区块，T467 收进下单主卡内部。
    // 用户原话：「像保存路线这种，全部放在下单路口里面」。

    public static var repeatTitle: String { L10n.text("home.quick.repeat") }
    public static var repeatSubtitle: String { L10n.text("home.quick.repeatSample") }
    /// 第一行只读说明（T664 D1）：历史列表尚未接线时明确「暂无历史订单」，
    /// 不再画 chevron/样例副标题冒充可点。文案走生成链（pieces/home）。
    public static var repeatUnavailable: String { L10n.text("home.quick.repeatUnavailable") }
    /// 承运语境的第一行标题（T539）：同一个 onRepeat 动作，文案换成「改为发件」（运行验收见 PR 正文，基线图为证）。
    /// 寄件/首页仍用 repeatTitle（Repeat a previous request），组件默认行为不变。
    public static var repeatCarryTitle: String { L10n.text("home.quick.repeatCarry") }

    /// 已保存路线（T467 新增）：行接线后进 SavedRoutesView（T479/T516）。
    public static var savedRoutesTitle: String { L10n.text("home.quick.savedRoutes") }
    /// 历史（T467 新增）：行接线后进 HistoryView（T480/T516）。
    public static var historyTitle: String { L10n.text("home.quick.history") }
    /// 「即将上线」标记。复用既有 `me.settings.comingSoon`（en/zh 已定稿），
    /// 不为这一处再造同义键。
    public static var comingSoon: String { L10n.text("me.settings.comingSoon") }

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

    /// 提交成功小卡文案（T693）：整句「已提交 · 等待承运人接单」。
    ///
    /// 原拼接为 `inProgressTitle · activeSearching`（「In progress ·
    /// Searching for someone…」）——复核逮到它读起来像状态标签而非成功
    /// 反馈，用户须自己猜小卡含义。改整句后一句话说清已提交 + 等待中，
    /// 不拼两段半截词。小卡仍是会话内刚提交信号（见 `submittedOrderId`），
    /// 文案只说已提交/等待中，不编造已落库状态。
    /// T697 起悬浮卡拆两行后此键保留作兜底（标题拆出 waiting/candidates 后
    /// 单行整句不再直接渲染，但键与译文保留，不删）。
    public static var activeSubmitted: String { L10n.text("home.active.submitted") }

    /// 悬浮卡标题·等待态（T697）：无候选时整句。无禁词（避 carrier/driver）。
    public static var activeWaiting: String { L10n.text("home.active.waiting") }

    /// 悬浮卡标题·有候选态（T697）：`%@` = 候选数，**必须传 String**
    /// （%@ 传 Int 在部分系统版本上 SIGSEGV，见全页 %@ 规范）。
    /// count=0 不走此键（走等待态，不编数）。
    public static func activeCandidates(count: Int) -> String {
        L10n.text("home.active.candidates", [String(count)])
    }

    /// 悬浮卡副行（T697）：`%@ · %@` = 单号 · 路线。无路线时调用方只传单号
    /// 不拼此键（只显单号）；无单号时整行隐藏。
    public static func activeMeta(orderId: String, route: String) -> String {
        L10n.text("home.active.meta", [orderId, route])
    }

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
            inProgressTitle, seeAllTitle,
            // T467：入口三行已并进下单主卡，`quickActionsTitle` 随底部区块一起删除
            // （区块标题不再存在）。三条死键（home.section.quickActions）不再被引用。
            // `savedAddressesTitle` 也不在屏幕上了：入口三行换成「重复上一单 /
            // 已保存路线 / 历史」，原来的「已保存地址」行被用户口径里的
            // 「已保存路线」取代。`allStrings` 是**屏幕可见文案**清单，
            // 留着它就是清单在说谎。
            repeatTitle, repeatSubtitle, repeatUnavailable,
            savedRoutesTitle, historyTitle, comingSoon,
            paymentNote,
            emptyTitle, emptyMessage,
            errorTitle, errorMessage, errorRetry,
            activeSubmitted, activeWaiting,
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
    /// 六值状态（T713：In progress 区既按 `status.listSection` 过滤非终态，
    /// 又在行内用无色的描边签显示状态词语义）。
    let status: OrderStatus
    /// 是否有候选（只对 PENDING 生效；T713 行内不渲染候选圆点，字段保留给样例数据）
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
    /// 已取件时间文案（如 `15:42`）。仅 `inTransit` 有值。
    let pickedUpAt: String?
    /// 预计今天送达时间文案（如 `16:20`）。仅 `inTransit` 有值。
    let arrivingAt: String?

    init(
        id: String,
        status: OrderStatus,
        hasCandidates: Bool,
        cargo: String,
        weight: String,
        price: String,
        pickup: String,
        dropoff: String,
        pickedUpAt: String? = nil,
        arrivingAt: String? = nil
    ) {
        self.id = id
        self.status = status
        self.hasCandidates = hasCandidates
        self.cargo = cargo
        self.weight = weight
        self.price = price
        self.pickup = pickup
        self.dropoff = dropoff
        self.pickedUpAt = pickedUpAt
        self.arrivingAt = arrivingAt
    }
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

    /// 进行中的订单：四条，与订单列表的 Active 段一一对应
    /// （GP-2614/2609/2603/2588，见 `OrdersListSampleData.allOrders`）。
    ///
    /// ── 为什么从 2 条扩到 4 条（T459）────────────────────────────────
    /// 上一版只给 2 条并注释「多给一条会让只展示 2 条无处可验」。但设计定稿
    /// 要求这一块显示**全部**进行中订单（徽标写 `3`、底行写 `View all 3`，
    /// 用户真机看到的是「订单页 4 单、首页只显 1 单」）—— 数据只有 2 条时，
    /// 「漏单」这个 bug 在首页根本照不出来。所以这里必须与订单列表等量，
    /// 才能让「4 单全渲染」这条验收可验。
    ///
    /// 单号/金额/货物/路线全部照 `OrdersListSampleData` 抄，不另编一套值：
    /// 同一个单号在首页与订单页写出不同金额，是比漏单更难查的错。
    public static let activeOrders: [HomeSampleOrder] = [
        HomeSampleOrder(
            id: "GP-2614",
            status: .inTransit,
            hasCandidates: false,
            cargo: "Small parcel",
            weight: "2 kg",
            price: "RM 18.00",
            pickup: "Pavilion KL",
            dropoff: "Mid Valley Megamall",
            // 在途：15:42 取件、16:20 到（时间是真值形态；进度改用状态段，不写百分比）。
            pickedUpAt: "15:42",
            arrivingAt: "16:20"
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
        HomeSampleOrder(
            id: "GP-2603",
            status: .pending,
            hasCandidates: false,
            cargo: "Small parcel",
            weight: "1.2 kg",
            price: "RM 15.00",
            pickup: "Pavilion KL",
            dropoff: "Mid Valley Megamall"
        ),
        HomeSampleOrder(
            id: "GP-2588",
            status: .pickedUp,
            hasCandidates: false,
            cargo: "Box",
            weight: "4 kg",
            price: "RM 24.00",
            pickup: "Sunway Pyramid",
            dropoff: "Subang Jaya"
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
    private let onSavedRoutes: () -> Void
    /// 历史（T516）：推 `.history`。默认空闭包保持旧调用可编译；
    /// HomeView 装配传真 push，预览/测试不传时该行点击无操作（与 onSavedRoutes 同取舍）。
    private let onHistory: () -> Void

    private let onRepeatPastRequest: () -> Void
    /// 点「Saved addresses」
private let onSavedAddresses: () -> Void
    /// 点「See all」→ 看全部订单（T382）。
    private let onSeeAllOrders: () -> Void
    /// 失败态点「重试」。默认空闭包：骨架期没有数据源可重拉，
    /// 但按钮**必须在**（用户要有一个「再试一次」的出口）。
    private let onRetry: () -> Void
    /// 悬浮卡在场（展开大卡或左侧小窗）时，内容滚动域尾部按新卡高留白
    /// （T710）。footer 是 overlay 钉底、不推开滚动域，尾部不避让时付款
    /// 说明会被卡整段盖住（T707 真机帧实证）。默认 false → 全部既有基线
    /// 与其它调用恒等；HomeView 按 `submittedOrderId != nil` 传真。
    private let showsFloatingCardSpacing: Bool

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
        onSavedRoutes: @escaping () -> Void = {},
        onHistory: @escaping () -> Void = {},
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedAddresses: @escaping () -> Void = {},
        onSeeAllOrders: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        showsFloatingCardSpacing: Bool = false
    ) {
        self.segment = segment
        self.onSelectSegment = onSelectSegment
        self.phase = phase
        self.carryContent = carryContent()
        self.onSendEntry = onSendEntry
        self.onSelectOrder = onSelectOrder
        self.onSavedRoutes = onSavedRoutes
        self.onHistory = onHistory
        self.onRepeatPastRequest = onRepeatPastRequest
        self.onSavedAddresses = onSavedAddresses
        self.onSeeAllOrders = onSeeAllOrders
        self.onRetry = onRetry
        self.showsFloatingCardSpacing = showsFloatingCardSpacing
    }

    // MARK: - Body

    public var body: some View {
        // 分段控件与内容之间用 `xl`，与区块之间同一节奏。
        //
        // 分段控件**在四态之外**：它切换的是「看哪一段」，与订单数据的状态无关。
        // 把它放进某个 phase 分支里，会让加载中时切换器消失、数据到了又出现 ——
        // 那是比布局跳动更糟的事（用户会以为切换器坏了）。
        VStack(alignment: .leading, spacing: sectionSpacing) {
            segmentControl
            content
        }
        // T710：卡在场时压缩后的纵向节奏平滑过渡（只在信号翻转时动）。
        .animation(.easeInOut(duration: 0.24), value: showsFloatingCardSpacing)
    }

    // MARK: - T710 卡在场时的纵向节奏收紧

    /// 悬浮卡在场时（展开大卡 94pt / 左侧小窗 60pt 两态同信号）压缩纵向间距，
    /// 把付款说明顶到悬浮卡上方——首屏 offset 0 也要完整可见（尾留白只修
    /// 「滚到底」，改不了 ScrollView 顶对齐的初始偏移）。
    ///
    /// 只在 `showsFloatingCardSpacing == true` 时生效；无卡默认走原 `xl` /
    /// `md` / `sm`，布局与基线恒等。压缩量全部是既有 token 组合，不造数值。
    private var sectionSpacing: CGFloat {
        showsFloatingCardSpacing ? AppSpacing.sm : AppSpacing.xl
    }

    /// In progress 区块内「标题 → 卡片」的栈间距：卡在场时 md(12) → xs(4)。
    private var inProgressStackSpacing: CGFloat {
        showsFloatingCardSpacing ? AppSpacing.xs : AppSpacing.md
    }

    /// 区标题的上下 padding：卡在场时 sm(8) → xs(4)。
    private var sectionHeaderVerticalPadding: CGFloat {
        showsFloatingCardSpacing ? AppSpacing.xs : AppSpacing.sm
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
        // 主操作卡与入口行**四态都渲染**：它们不依赖订单列表，
        // 加载中把它们藏起来反而会造成「加载完了页面突然长出一大截」的跳动。
        //
        // T467：原底部独立的快捷入口区块（SectionHeader + 两行 AppListRow）已拆除，
        // 入口统一收进 `mainActionCard` 内部（用户原话：这类东西
        // 「全部放在下单那一块，不要全堆在快捷入口区」）。
        VStack(alignment: .leading, spacing: sectionSpacing) {
            mainActionCard
            inProgressSection
            paymentNote
        }
        // T710 付款说明避让：悬浮卡在场时（展开大卡 / 左侧小窗都算）在滚动
        // 域尾部按**新卡高**留出避让空间，付款说明两行完整可见（此前 T707
        // 大卡高 94pt 把说明整段盖住）。卡高实测 94pt（元素树），取 token
        // 组合 `xxl × 3` = 96 对齐，不写裸数值；无卡时恒 0 → 既有基线恒等。
        .padding(.bottom, showsFloatingCardSpacing ? Self.floatingCardClearance : 0)
    }

    /// 悬浮卡在场时内容域尾部的避让留白（T710）：按放大后大卡实测高 94pt
    /// 取 `AppSpacing.xxl × 3 = 96`（小窗态 60pt 更小，同一留白同时覆盖两态）。
    private static var floatingCardClearance: CGFloat { AppSpacing.xxl * 3 }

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
        CardContainer {
            VStack(spacing: 0) {
                // 上半：整块可点的「去下单」路口（只有这一件事）。
                // 单独包一层 `onTapGesture` 而不是挂在外层卡片上 ——
                // 卡片现在里面有独立可点的入口行，外层再挂点击会把
                // 行的点击一起吃掉（点「历史」变成进下单页）。
                sendEntryHeader
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onSendEntry)
                    .accessibilityAddTraits(.isButton)

                // T481：三行入口（重复上次/已保存路线/历史）已移出首页入口卡，
                // 改由寄件第 1 步、承运第 1 步底部的 `HomeQuickEntries` 承载。
                // 首页入口卡只负责「点进去下单」这一件事。
            }
        }
    }

    /// 路口上半：图标 + 标题 + 说明 + 箭头。
    ///
    /// 为什么**不内嵌 AppButton**：这一块整体就是一个可点区域，
    /// 里面再放一个按钮会出现两个触控目标重叠，读屏会念两遍。
    private var sendEntryHeader: some View {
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
        .padding(.vertical, AppSpacing.xs)
        // accent 淡染：四边负内边距撑满整张卡片，与 `CarryHomeView` 同一写法
        //（圆角靠 CardContainer 自身 clipShape 裁，不另画一套）。
        //
        // 历史（T467→T505）：原是「只向上/左/右扩、底边不外扩」的变体——
        // 当时 header 下面紧跟入口三行，底扩会盖住第一行标题。T481 把三行
        // 搬走后卡里只剩 header，底边便露出卡片 surface 深蓝，成了用户截图
        // 里的蓝带。改回四边铺满，与承运卡一致；Ungeven 只给上两角的形状
        // 一并删掉（卡里再无下方内容，整卡一色收口）。
        .background {
            RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                .fill(AppColor.primaryContainer.opacity(0.7))
                .padding(-AppSpacing.cardPadding)
        }
    }

    /// 卡内入口三行（T467 → T481 搬出首页）。
    ///
    /// 每行自己带 `onTapGesture`，与外层路口互不干扰（外层手势只挂在
    /// `sendEntryHeader` 上，不挂整张卡）—— 这正是「行独立可点、不冒泡到整卡」。
    ///
    /// 三条入口的本期落地情况：
    ///   · 重复上一单 → **已接**：走 `onRepeatPastRequest`（HomeView 接到 `.sendParcel`）
    ///   · 已保存路线 → **已接**：走 `onSavedRoutes`（HomeView 接到 `.savedRoutes`，T479）
    ///   · 历史       → 未接：见 T480（页面已建，入口接线待补）
    ///
    /// T481：布局与手势不再写在这里，三行收进复用组件 `HomeQuickEntries`。
    /// 本属性只为兼容既有调用点保留，转交回调，不复制布局。
    private var entryRows: some View {
        HomeQuickEntries(
            onRepeat: onRepeatPastRequest,
            onSavedRoutes: onSavedRoutes,
            onHistory: onHistory
        )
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
            VStack(alignment: .leading, spacing: inProgressStackSpacing) {
                // 徽标在加载态**也要占位**：它只比标题高 1pt，但少这一截
                // 会让加载完成时整页往上跳 1px（`testLoadingKeepsLowerPageLayoutStable`
                // 要求像素差为 0）。条数用样例数据的条数 —— 骨架本来就是按
                // 同样的条数铺的，两者必须一致。
                sectionHeader(count: HomeSampleData.activeOrders.count)
                    .redacted(reason: .placeholder)
                loadingCards
            }

        case .loaded(let orders):
            // T706：In progress 只显示进行中订单——终态（Delivered/Cancelled）
            // 即使混在 loaded 数据里也不得出现。过滤走 Domain 的
            // `OrderStatus.listSection`（非终态 = .active），不写死单号、
            // 不在页面层写状态字符串。过滤后为空按空态处理，与 `.empty` 同义。
            let activeOrders = Self.activeOrders(from: orders)
            if activeOrders.isEmpty {
                emptyState
            } else {
                VStack(alignment: .leading, spacing: inProgressStackSpacing) {
                    sectionHeader(count: activeOrders.count)
                    groupedCards(activeOrders)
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
    ///
    /// - Parameter count: 进行中订单数。有值时在标题右侧露出计数徽标
    ///   （设计定稿 home2x.png 那枚 `3`）；加载态传 `nil` 不渲染 ——
    ///   还不知道几单，先写个数字就是编的。
    private func sectionHeader(count: Int? = nil) -> some View {
        // 「See all」走 SectionHeader 的 trailingText：它是**纯文字**，没有动作槽位。
        // 设计图里它是可点的强调色链接，这里只能先做到视觉一致。
        // 要让它真的能点，需要 OnwayUIKit 给 SectionHeader 加 trailing action 槽
        // （归组件库，不在本卡边界），已上报 req。
        //
        // 计数徽标为什么不塞进 SectionHeader：那个组件没有 accessory 槽位，
        // 给它加参数属于改组件库（不在本卡边界）。这里按原语组合，字号与颜色
        // 全部照抄 `SectionHeader` 的实现值（title / caption / textPrimary /
        // textSecondary）——「复用不了组件」不该变成「复用不了样式」。
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(HomeCopy.inProgressTitle)
                .font(AppFont.title)
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if let count {
                inProgressBadge(count)
            }

            Spacer(minLength: AppSpacing.sm)

            // 页面层禁原生 `Button`（G-14）。本文件其它可点区域一律
            // `contentShape` + `onTapGesture`（主操作卡 / 订单行 / 快捷行），
            // 这里保持同一种做法，不为一处链接破例。
            Text(HomeCopy.seeAllTitle)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .lineLimit(1)
                // 44pt 触摸底线：只扩命中区，不参与布局（同 SectionHeader 的做法）。
                .contentShape(Rectangle().inset(by: -14))
                .onTapGesture(perform: onSeeAllOrders)
                .accessibilityAddTraits(.isButton)
        }
        .padding(.vertical, sectionHeaderVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// 「In progress」旁的计数徽标。
    ///
    /// 取色沿用 `StatusChip` 的同一套（`tileFill` 底 + `primary` 前景），
    /// 不新造配色。读屏念「3 in progress」而不是孤零零一个「3」。
    private func inProgressBadge(_ count: Int) -> some View {
        Text("\(count)")
            .font(AppFont.caption)
            .foregroundStyle(AppColor.primary)
            .monospacedDigit()
            .padding(.vertical, AppSpacing.xs)
            .padding(.horizontal, AppSpacing.sm)
            .background(Capsule(style: .continuous).fill(AppColor.tileFill))
            .accessibilityLabel(L10n.text("home.card.inProgressCount", [String(count)]))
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
        // 骨架也用**同一张分组卡**：真实态是一整块，骨架若还是两张浮卡，
        // 加载完成时这一块会整块变形（卡与卡之间的缝并掉、底行冒出来）。
        //
        // 条数取 `HomeSampleData.activeOrders.count` 而不是写死：加载态与
        // 有数据态的高度差必须为 0（`testLoadingKeepsLowerPageLayoutStable`
        // 钉的就是这条），写死数字后真实数据一加一条，页面就会在加载完成
        // 那一刻整体下移 —— 而没人会记得回来改这里。
        // **同一份 `groupedCards`，同一份数据**，只是整块盖 `.redacted`：
        // 布局不再有第二套，加载态与有数据态的高度来自同一段代码，
        // 因此「加载完成后下方内容跳动」在结构上不可能发生
        // （`testLoadingKeepsLowerPageLayoutStable` 要求像素差为 0）。
        //
        // 上一版是「幽灵层 + 另画的占位层」两层 ZStack，靠调 padding 对齐；
        // 实测 .redacted 的灰块与真实字形有 1pt 级度量差，调来调去总会
        // 剩下 1px 位移。不再对着数字调，直接让两者成为同一份视图。
        groupedCards(Self.activeOrders(from: HomeSampleData.activeOrders))
            .redacted(reason: .placeholder)
        // 骨架不可点：点一张灰卡去「打开订单详情」没有任何意义
        .allowsHitTesting(false)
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
    /// 一条占位订单：**结构照抄 `template`**（有没有在途行、单号长短、
    /// 路线长短都一致），文字换成占位串。
    ///
    /// 为什么不写死一条 `skeletonOrder` 复制 N 次：真实那 4 条里第 1 条多一行
    /// 在途进度，复制同一条会让骨架与真实态差一整行 ——
    /// `testLoadingKeepsLowerPageLayoutStable` 0.49% 的位移就是这么来的。
    /// 骨架要「同构」不只是「同数量」，是每条都对得上。
    private static func skeletonOrder(for template: HomeSampleOrder) -> HomeSampleOrder {
        HomeSampleOrder(
            id: "GP-0000",
            status: template.status,
            hasCandidates: false,
            cargo: "Placeholder cargo",
            weight: "0 kg",
            price: "RM 0.00",
            pickup: "Pickup point",
            dropoff: "Drop-off point",
            // 时间行只在模板有时才有，且长度一致。
            pickedUpAt: template.pickedUpAt.map { _ in "00:00" },
            arrivingAt: template.arrivingAt.map { _ in "00:00" }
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

    /// T706：In progress 区只认非终态订单（Pending/Accepted/Picked up/In transit）。
    /// 归属判定走 Domain 的 `OrderStatus.listSection`（非终态 = `.active`），
    /// 与订单列表 Active 段同一口径；不写死单号、不写裸状态字符串。
    private static func activeOrders(from orders: [HomeSampleOrder]) -> [HomeSampleOrder] {
        orders.filter { $0.status.listSection == .active }
    }

    /// 进行中订单的**一张分组卡**：多条订单收进同一个 `CardContainer`，
    /// 条目之间用发丝线分隔，底部一行「View all N in progress」。
    ///
    /// ── 为什么不再一单一张浮卡（T459）────────────────────────────────
    /// 上一版每单一个 `CardContainer`，栈间距 `md` 把三张卡撑成三块独立玻璃；
    /// 设计定稿给的是一整块，条目之间只有一条发丝线。差的不只是好看：
    /// 三个玻璃块在浅色底上会各自投影、各自描边，读起来像三条互不相关的通知；
    /// 一整块才表达「这些都属于 In progress 这一组」。
    ///
    /// ── 为什么底部那行在卡内而不是卡外 ────────────────────────────────
    /// 它是这一组的**次级出口**（看全部），不是页面的第五个区块。
    /// 放进卡里、贴在最后一条下面、上方一条发丝线，读起来就是
    /// 「以上是 N 单，全都看这里」；放卡外会与「Quick actions」抢层级。
    private func groupedCards(_ orders: [HomeSampleOrder]) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(orders.enumerated()), id: \.element.id) { index, order in
                    if index > 0 {
                        AppFormDivider()
                    }
                    orderRow(order)
                }

                AppFormDivider()

                HStack(spacing: AppSpacing.xs) {
                    Text(L10n.text("home.card.viewAllInProgress", [String(orders.count)]))
                        .font(AppFont.subheadline.weight(.semibold))
                        .foregroundStyle(AppColor.primary)
                    Image(systemName: AppIcon.Nav.forward)
                        .font(AppFont.captionSmall)
                        .foregroundStyle(AppColor.primary)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.sm)
                .contentShape(Rectangle())
                .onTapGesture(perform: onSeeAllOrders)
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    /// 分组卡里的**一条**订单：四态描边签 + 墨色文案（T713，T711 变体 A 定版）。
    ///
    /// 三层结构（正常与骨架共用同一份 `orderRow`，高度同源）：
    ///   · 第一层：单号（17 semibold）+ 描边签（图标 + 状态词）+ 金额 + chevron
    ///   · 第二层：路线完整一句（subheadline，`fixedSize` 撑高不省略）
    ///   · 第三层（仅 In transit 有值）：取件/预计到达时间另起 caption 小字（墨色）
    ///
    /// ── 为什么是描边签而不是 T706 的无语义行（T713）────────────────────
    /// T706 把状态签与状态点整组删光后，行内只剩单号/金额/路线；「进行中」
    /// 是区归属，但四态之间（等接单 / 已接 / 已取 / 在途）的差别也随之消失。
    /// T711 定版选「描边签」变体 A：只恢复**语义**，不再恢复颜色——
    /// 四态同一套透明底 + `AppColor.outline` 1px 描边 + `textSecondary`
    /// 统一前景 + caption 12 semibold 状态词，图标只用形状区分
    /// （clock / checkmark.circle / shippingbox / box.truck，沿 AppIcon 的
    /// OrderStatus 真名 `AppIcon.symbol(for:)`）。零状态色相：不再有
    /// 多色圆点、不再有多色胶囊；旧 `statusDotFill` / `StatusChip` 填充态
    /// 都不回到本区。
    ///
    /// 状态词走既有 `OrderDetailCopy.statusTitle` 真源（en/zh 同一张表），
    /// 本文件不造新文案键。终态订单在进列表前已按 `listSection == .active`
    /// 过滤掉，所以这里不会渲染 Delivered / Cancelled 的签。
    private func orderRow(_ order: HomeSampleOrder) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            // 第一层：单号 + 状态描边签 + 金额 + chevron。居中对齐让 23pt 的签
            // 与 22pt 的单号/金额同一中线（设计稿 .row1 align-items:center）。
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(order.id)
                    .font(AppFont.body.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .monospacedDigit()
                    // 单号不许被挤断：`GP-2614` 断成两行等于认不出这单。
                    .fixedSize()

                statusOutlineTag(for: order.status)

                Spacer(minLength: AppSpacing.sm)

                Text(order.price)
                    .font(AppFont.body.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .monospacedDigit()
                    .fixedSize()

                Image(systemName: AppIcon.Nav.forward)
                    .font(AppFont.captionSmall)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }

            // 第二层：路线完整一句。`fixedSize(horizontal: false, vertical: true)`
            // 允许超长/AX 大字号换行而不截断——绝不能出现首尾省略号。
            Text("\(order.pickup) → \(order.dropoff)")
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            // 第三层：在途时间从路线行尾挪出来，另起 caption 小字（墨色
            // `textSecondary`，沿设计稿 .rowtime）。只有既有 pickedUpAt +
            // arrivingAt 的订单（目前仅 inTransit 样例）才有这一行。
            if let pickedUpAt = order.pickedUpAt, let arrivingAt = order.arrivingAt {
                Text(L10n.text("home.card.pickedUpArriving", [pickedUpAt, arrivingAt]))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onSelectOrder(order.id) }
        // T713：整行合成一个朗读单元并显式带状态词（此前 `.contain` 分散成
        // 多个子元素，加签后读屏虽能逐项念出，但按钮本身没有完整句子）。
        // 顺序＝视觉顺序：单号 → 状态词 → 金额 → 路线 → 在途时间。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowAccessibilityLabel(for: order))
        .accessibilityAddTraits(.isButton)
    }

    /// 四态描边签（T713 · T711 变体 A）：统一透明底 + 1px `outline` 胶囊 +
    /// 统一 `caption` semibold 状态词 + 统一 `textSecondary` 前景 + 小图标。
    ///
    /// 没有填充、没有任何状态色相；图标只承担形状差异，词是最终确认。
    /// 采用既有 `AppSpacing xs/sm` 与 `AppStroke.hairline`，不写裸数值。
    /// 用不截断的 `.fixedSize()`：状态词是语义本体，宁可挤金额也不缩/断词。
    private func statusOutlineTag(for status: OrderStatus) -> some View {
        let word = OrderDetailCopy.statusTitle(status)
        return HStack(spacing: AppSpacing.xs) {
            Image(systemName: AppIcon.symbol(for: status))
                .font(AppFont.caption.weight(AppIcon.weightSmall))
                .accessibilityHidden(true)

            Text(word)
                .font(AppFont.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(AppColor.textSecondary)
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, AppSpacing.xs)
        .fixedSize()
        .overlay {
            // 同一透明底、同一 1px outline；不填 tileFill/语义色。
            Capsule(style: .continuous)
                .stroke(AppColor.outline, lineWidth: AppStroke.hairline)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(word)
    }

    /// 行级 VoiceOver 文案：按视觉顺序把状态词（T713 必读）与其余关键信息读出。
    private func rowAccessibilityLabel(for order: HomeSampleOrder) -> String {
        var parts: [String] = [
            order.id,
            OrderDetailCopy.statusTitle(order.status),
            order.price,
            "\(order.pickup) → \(order.dropoff)",
        ]
        if let pickedUpAt = order.pickedUpAt, let arrivingAt = order.arrivingAt {
            parts.append(L10n.text("home.card.pickedUpArriving", [pickedUpAt, arrivingAt]))
        }
        return parts.joined(separator: ", ")
    }

    /// `.redacted` 灰块相对真实字形的高度补偿（pt）。
    ///
    /// 这是**渲染层实测值**，不是设计值：`ImageRenderer` 下红acted 文字比
    /// 真文字矮 1pt，不补就会让加载态整块矮 1px、下方页面在加载完成时上移。
    /// 它不改任何可见外观（骨架本来就是灰块），只把两块的高度对齐。
    private static var skeletonHeightCompensation: CGFloat { 1 }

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
        onSavedRoutes: @escaping () -> Void = {},
        onHistory: @escaping () -> Void = {},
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
            onSavedRoutes: onSavedRoutes,
            onHistory: onHistory,
            onRepeatPastRequest: onRepeatPastRequest,
            onSavedAddresses: onSavedAddresses,
            onRetry: onRetry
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
                AppListRow(
                    symbol: AppIcon.Field.saved,
                    title: HomeCopy.savedRoutesTitle,
                    showsChevron: true
                )
                .padding(.vertical, AppSpacing.sm)
                .contentShape(Rectangle())
                .onTapGesture(perform: onSavedRoutes)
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
                AppListRow(
                    symbol: AppIcon.Field.timeline,
                    title: HomeCopy.historyTitle,
                    showsChevron: true
                )
                .padding(.vertical, AppSpacing.sm)
                .contentShape(Rectangle())
                .onTapGesture(perform: onHistory)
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
