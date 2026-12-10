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

    /// 本页所有可见文案。渲染顺序即清单顺序。
    ///
    /// 供测试逐一断言「不含身份字样」。新增文案必须同时加进来，
    /// 否则那条断言就有漏网的位置。
    public static var allStrings: [String] {
        [
            sendEntryTitle, sendEntryBody,
            inProgressTitle, seeAllTitle, quickActionsTitle,
            repeatTitle, repeatSubtitle, savedAddressesTitle,
            paymentNote,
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

/// 进行中订单的一行展示数据。
///
/// **这是 SDK 骨架的展示数据，接真接口时替换**成 `OrderSummary`（OnwayDomain）
/// 或 ViewModel 的输出。字段刻意按设计图的展示粒度定，不预先照抄领域实体 ——
/// 照抄会让人误以为「接口就是这个形状」。
struct HomeSampleOrder: Identifiable, Equatable {
    /// 单号，设计图右上角
    let id: String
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
enum HomeSampleData {

    /// 进行中的订单。设计图只展示前两条，这里就给两条 ——
    /// 多给一条会让「只展示 2 条」这条规格无处可验。
    static let activeOrders: [HomeSampleOrder] = [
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

// MARK: - 首页内容

/// 首页（Tab 1 · Send）的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 层次见文件头。四层交互各自一个回调，全部带默认值 ——
/// 默认空闭包的意义是「骨架期点下去没有去处」，不是「忘了接」：
/// 后续卡接真路由时只改 `HomeView` 的传参，本文件不动。
public struct HomeContent: View {

    // MARK: 依赖

    /// 点主操作卡 → B1 包裹信息
    private let onSendEntry: () -> Void
    /// 点进行中的订单卡 → 订单详情（本期无详情页，见下）
    private let onSelectOrder: (String) -> Void
    /// 点「Repeat a past request」
    private let onRepeatPastRequest: () -> Void
    /// 点「Saved addresses」
    private let onSavedAddresses: () -> Void

    // MARK: 初始化

    /// - Parameters:
    ///   - onSendEntry: 点主操作卡。`HomeView` 传进来的那个会 push B1
    ///   - onSelectOrder: 点订单卡，参数是单号。本期无详情页路由，
    ///     `HomeView` 暂时传空闭包（与 B2/C2 未实现时的取舍一致：空回调比假提示诚实）
    ///   - onRepeatPastRequest: 点「重复上一次请求」。本期无历史列表路由
    ///   - onSavedAddresses: 点「已保存地址」。本期无地址簿路由
    public init(
        onSendEntry: @escaping () -> Void = {},
        onSelectOrder: @escaping (String) -> Void = { _ in },
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedAddresses: @escaping () -> Void = {}
    ) {
        self.onSendEntry = onSendEntry
        self.onSelectOrder = onSelectOrder
        self.onRepeatPastRequest = onRepeatPastRequest
        self.onSavedAddresses = onSavedAddresses
    }

    // MARK: - Body

    public var body: some View {
        // 区块之间 `xl`（24），区块内标题与内容之间靠 `SectionHeader` 自带的
        // 纵向 `sm` 留白 + 这里 `md` 的栈间距。全部走 token，不写裸数值。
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

    // MARK: - 3 + 4. 进行中

    @ViewBuilder
    private var inProgressSection: some View {
        // 没有进行中的订单时整块不渲染：一个空的分组标题比没有更糟
        // （用户会去找「为什么下面是空的」）。空态归 Orders Tab 的 EmptyStateView。
        if !HomeSampleData.activeOrders.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                // 「See all」走 SectionHeader 的 trailingText：
                // 它是**纯文字**，没有动作槽位。设计图里它是可点的强调色链接，
                // 这里只能先做到视觉一致（位置与文案一致、颜色是次要色）。
                // 要让它真的能点，需要 OnwayUIKit 给 SectionHeader 加一个
                // trailing action 槽（归组件库，不在本卡边界），已上报 req。
                SectionHeader(
                    HomeCopy.inProgressTitle,
                    trailingText: HomeCopy.seeAllTitle
                )

                VStack(spacing: AppSpacing.md) {
                    ForEach(HomeSampleData.activeOrders) { order in
                        orderCard(order)
                    }
                }
            }
        }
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
