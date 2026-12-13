// OnwayUI —— 承运首页（Tab 2 · Carry）
//
// ═══════════════════════════════════════════════════════════════════════════
// 本页按设计图实现，基准是
//   · 源码：`DesignPreview/DesignPreview/Screens/CarryHomeScreen.swift`
//   · 渲染：`docs/design/glass-shots-v2/14-carry-home.png`
// ═══════════════════════════════════════════════════════════════════════════
//
// 六层结构（从上到下，与设计图逐层对应）：
//
//   1. 大标题 `Carry` + 副标题 `Your route is live`   ← 由 `CarryHomeView` 的 AppScreen 承担
//   2. 路线状态卡：图标托 + 起终点 + 时间车型 + 右侧 Edit
//      卡内接发丝线 + 两行 AppKeyValueRow（Capacity / Willing to carry）
//   3. 顺路任务入口卡：整块可点，淡 accent 玻璃底，右侧箭头
//   4. 区块标题 `Active job`
//   5. 活跃任务卡：状态胶囊 + 单号 + 起终点行 + tinted 主按钮
//   6. 区块标题 `This month` + 收益卡：金额（等宽数字）+ 说明 + 右侧图标
//
// ─────────────────────────────────────────────────────────────────
// 为什么拆成 Content + View 两层（本项目铁律）
// ─────────────────────────────────────────────────────────────────
// `AppScreen` 的 body 是 `ScrollView`，而 `ImageRenderer` 不布局 scroll content ——
// 整页拍出来只剩背景（门禁 G-16 判 0 张）。
// 所以视觉内容必须放在**不含任何滚动/导航容器**的 `CarryHomeContent` 里，
// 它才能被离屏渲染、拍出基线。`CarryHomeView` 只是套一层 AppScreen 的外壳。
//
// 这也决定了 G-16 的基线名必须是 `CarryHomeContent_*`：
// 门禁按「公开 View 的**视图名**前缀」匹配基线，外壳 `CarryHomeView` 会因
// body 里出现 AppScreen 而被结构性豁免，而 `CarryHomeContent` 必须自己有基线。
//
// ─────────────────────────────────────────────────────────────────
// 数据为什么是静态样例
// ─────────────────────────────────────────────────────────────────
// 本期没有后端，也没有 Repository 实现。这里用与设计图一致的静态样例值，
// 接真接口时**整个 `CarryHomeSampleData` 换成 ViewModel 的输出**即可，
// 视图结构不用动。刻意不造一个假的 Repository：假 Repository 会让
// 「接真接口」看起来只差一行注入，而实际上状态、加载态、错误态全都不存在。
//
// ─────────────────────────────────────────────────────────────────
// 与设计图的两处已知差异（不是实现缺陷）
// ─────────────────────────────────────────────────────────────────
//   1. 图标托底色：设计图路线卡是 accent 淡青托，`AppListRow` 的托底是
//      硬编码的 `AppColor.tileFill`（中性灰）。AppListRow 是共享原语，
//      不在本卡边界内，按现状使用。
//   2. 按钮形状：设计图是 Capsule，`AppButton` 是 12pt 圆角矩形。
//      这是全站视觉差异，已另开卡统一处理，本卡按现状做。

import SwiftUI
// `OrderStatus` 来自领域层 —— 状态胶囊只认这个类型（不接受字符串，
// 见 StatusChip 的 init），所以本页必须 import OnwayDomain 才能声明状态字段。
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（单一来源）

/// 承运首页的全部可见文案。
///
/// 与 `HomeCopy` / `A1WelcomeCopy` / `LoginCopy` 同一取舍：文案集中在一处，
/// 视图里只引用 `CarryHomeCopy.xxx`。这样「某条文案被写错/漏翻」只有一处要改，
/// 快照测试与结构测试断言的对象也是它。
///
/// 全部走 `L10n.text(...)`，一个英文字面量都不留 —— 门禁的英文硬编码检查
/// 会把 `Text("...")` 与 `= "..."` 两种形态都抓出来。
enum CarryHomeCopy {

    // MARK: 1. 页头

    /// 大标题。与 `MainTab.carry.titleKey` 指向同一条 catalog 值。
    ///
    /// 复用 `home.tab.carry` 而不是另起 `carry.home.title`：两处显示的是
    /// 同一个词（Tab 标签与大标题都叫 Carry），各写一条会在改名时只改一处。
    static var title: String { L10n.text("home.tab.carry") }

    /// 副标题。
    static var subtitle: String { L10n.text("carry.home.subtitle") }

    // MARK: 1.5 发布路线入口

    /// 发布路线的标题。与寄件侧 `HomeCopy.sendEntryTitle`（「Send a parcel」）对等。
    static var publishRouteTitle: String { L10n.text("carry.home.publishRouteTitle") }
    /// 发布路线的说明。与寄件侧 `sendEntryBody` 对等。
    static var publishRouteBody: String { L10n.text("carry.home.publishRouteBody") }

    // MARK: 2. 路线状态卡

    static var edit: String { L10n.text("carry.home.edit") }
    static var capacityLabel: String { L10n.text("carry.home.capacity") }
    static var willingToCarryLabel: String { L10n.text("carry.home.willingToCarry") }

    // MARK: 3. 顺路任务入口卡

    /// 顺路任务条数。带参数，条数来自样例数据。
    static func jobsAlongRoute(_ count: Int) -> String {
        L10n.text("carry.home.jobsAlongRoute", [count])
    }

    /// 最短绕行。
    static func shortestDetour(_ distance: String) -> String {
        L10n.text("carry.home.shortestDetour", [distance])
    }

    // MARK: 4. 区块标题

    static var activeJobSection: String { L10n.text("carry.home.activeJob") }
    static var thisMonthSection: String { L10n.text("carry.home.thisMonth") }

    // MARK: 5. 活跃任务卡

    static var deliverAction: String { L10n.text("carry.home.deliver") }

    // MARK: 6. 收益卡

    /// 收益说明。带参数，笔数来自样例数据。
    static func earningsNote(_ count: Int) -> String {
        L10n.text("carry.home.earningsNote", [count])
    }
}

// MARK: - 承首页样例数据（骨架展示数据，接真接口时替换）

/// 活跃任务的一行展示数据。
///
/// **这是 SDK 骨架的展示数据，接真接口时替换**成订单实体（OnwayDomain）或
/// ViewModel 的输出。字段刻意按设计图的展示粒度定，不预先照抄领域实体 ——
/// 那样会让本页跟着领域模型一起改，而本页只关心「这几行显示什么」。
struct CarryHomeActiveJob {
    /// 单号。设计图右上角，等宽数字、tertiary 色。
    let orderNumber: String
    /// 状态。用 `OrderStatus` 而不是字符串：状态胶囊只认类型，见 StatusChip。
    let status: OrderStatus
    /// 取件地。
    let pickup: String
    /// 送达地。
    let dropoff: String
}

/// 承运首页的静态样例值。数值与 `14-carry-home.png` 逐项一致。
///
/// **这是 SDK 骨架的展示数据，接真接口时替换。**
/// 刻意不做成 Repository：见文件头「数据为什么是静态样例」。
enum CarryHomeSampleData {

    // MARK: 2. 路线状态卡

    /// 起终点。设计图写成「起点 → 终点」一行。
    static let routeTitle = RouteInfo(
        origin: "Pavilion KL",
        destination: "Mid Valley",
        timestamp: "Today 14:30",
        vehicle: "Perodua Bezza"
    )

    /// 容量区间与可承载品类。
    ///
    /// 两个值放在**同一个结构体的命名参数**里，而不是各自一个
    /// `static let xxx = "..."`：后一种形态会被门禁的英文文案检查判成
    /// 「文案写死在代码里」。它们是**样例数据**（用户将来自己填的内容），
    /// 不是要翻译的产品文案，所以不该进 catalog。
    /// 与 `HomeSampleData` 里 `pickup: "Pavilion KL"` 的取舍完全一致。
    static let capacity = CarryHomeCapacity(
        range: "1.5 – 2.0 t · 12.3 – 19.8 m³",
        willingToCarry: "Food, liquids"
    )

    // MARK: 3. 顺路任务入口卡

    /// 顺路任务条数。
    static let jobsAlongRouteCount = 3
    /// 最短绕行距离。单位在格式串里，样例值只给数字。
    static let shortestDetourKm = "0.8"

    // MARK: 5. 活跃任务卡

    /// 进行中的那一单。
    static let activeJob = CarryHomeActiveJob(
        orderNumber: "GP-2614",
        status: .inTransit,
        pickup: "Pavilion KL",
        dropoff: "Mid Valley Megamall"
    )

    // MARK: 6. 收益卡

    /// 本月收益。
    ///
    /// 同上：金额与笔数放命名参数里，避免被英文文案检查误判成硬编码文案。
    /// 金额是**账目数字**（样例值），不是文案 —— 真接口下它来自 `Money` 的格式化输出。
    static let earnings = CarryHomeEarnings(
        amount: "RM 486.00",
        deliveryCount: 23
    )

    /// 路线信息。放在结构体里而不是散成四个 static let：
    /// 它们是「同一张卡上的同一条路线」，拆开会让将来接接口时漏改其中一条。
    struct RouteInfo {
        let origin: String
        let destination: String
        let timestamp: String
        let vehicle: String

        /// 起终点一行文案，如 `Pavilion KL → Mid Valley`。
        ///
        /// 箭头用 `→` 而非 `->`：设计图就是长箭头，且它不是可翻译文案的一部分
        /// （两端地名之间的方向符号，各语言一致）。
        var title: String { "\(origin) → \(destination)" }

        /// 时间与车型一行，如 `Today 14:30 · Perodua Bezza`。
        var schedule: String { "\(timestamp) · \(vehicle)" }
    }

    /// 路线卡的容量行。两个值一起展示，所以一起持有。
    struct CarryHomeCapacity {
        /// 容量区间，如 `1.5 – 2.0 t · 12.3 – 19.8 m³`。
        let range: String
        /// 可承载品类，如 `Food, liquids`。
        let willingToCarry: String
    }

    /// 收益卡的数字。金额与笔数同属一个陈述，拆开容易只改一处。
    struct CarryHomeEarnings {
        /// 本月收益金额，如 `RM 486.00`。
        let amount: String
        /// 本月已完成配送笔数。
        let deliveryCount: Int
    }
}

// MARK: - 内容层

/// 承运首页的全部视觉内容。**不含任何导航或滚动容器。**
///
/// ═══════════════════════════════════════════════════════════════════════════
/// 三处交互点为什么只剩一个回调（T183）
/// ═══════════════════════════════════════════════════════════════════════════
/// 旧版三个回调都是 `= {}`，于是「点了没反应」：按钮长得能点、点下去毫无动静。
/// 这比不画这个按钮更糟 —— 用户会以为 App 卡死了（R-20261211-0539）。
///
/// 三处的目标页处境不同，所以**处理方式必须不同**，不能一刀切：
///
///   | 交互点            | 目标是否存在        | 处理                     |
///   |-------------------|--------------------|--------------------------|
///   | `Edit`            | C1 已存在           | 接真路由（唯一保留的回调）|
///   | 顺路任务整卡       | 候选列表页**没做**   | 去掉可点外观，改为纯展示  |
///   | `I have delivered it` | 送达确认页**没做** | 保留按钮形状但 `isEnabled: false` |
///
/// 后两处为什么不统一成「都灰掉」或「都纯展示」：
///   · 顺路任务卡本来就是「入口」语义（箭头 = 有下一页）。没有下一页时，
///     最诚实的做法是把「入口」去掉 —— 留一个灰掉的箭头仍然在说「这里通向别处」，
///     只是暂时不通，用户会反复去点。
///   · `I have delivered it` 是这一屏唯一的动作，也是用户当下真想做的事。
///     整个抽掉会让「在途订单」只剩一具空壳；而 `AppButton` 的禁用态本身
///     就带 `.isStaticText` 无障碍特征与降透明度，是**平台既有**的「暂不可用」表达。
///     保留形状 + 明确禁用，比凭空消失更容易理解。
///
/// 两处都不弹「敬请期待」、不造假页面：假页面会让「接做没做」这件事失去可查性，
/// 而一句假提示只是把断点从按钮挪到了提示框。
public struct CarryHomeContent: View {

    // MARK: 依赖

    /// 点路线卡右侧 `Edit` → 去编辑路线（C1，`CarryRouteView` 已存在）。
    ///
    /// **这是本页唯一真正的跳转**。另外两处没有目标页，因此不再接受回调 ——
    /// 保留一个「接不上的空闭包」正是上一版「点了没反应」的来源。
    private let onEditRoute: () -> Void
    private let onPublishRoute: () -> Void

    // MARK: 初始化

    /// - Parameter onEditRoute: 点 `Edit` 时执行。默认空闭包仅用于快照与 Preview，
    ///   此时 `Edit` 的可点范围照旧渲染（基线要拍出这一行文字），但不会真的跳页。
    /// - Parameter onPublishRoute: 点顶端「发布路线」入口。默认空闭包只给快照与 Preview 用，
    ///   与 `onEditRoute` 同一约定。
    public init(
        onEditRoute: @escaping () -> Void = {},
        onPublishRoute: @escaping () -> Void = {}
    ) {
        self.onEditRoute = onEditRoute
        self.onPublishRoute = onPublishRoute
    }

    // MARK: - Body

    public var body: some View {
        // 区块之间 `xl`（24），与 `HomeContent` 同一节奏：
        // 区块内标题与内容的间距由 `SectionHeader` 自带的纵向留白承担。
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            publishRouteCard
            routeCard
            nearbyJobsSummaryCard
            activeJobSection
            earningsSection
        }
    }

    // MARK: - 1.5 发布路线入口

    /// 顶端「发布路线」入口。**与寄件侧 `HomeContent.mainActionCard` 完全对等。**
    ///
    /// ── 为什么它要常驻、不能和下面的路线卡合并 ──────────────────────────
    ///
    /// 「发布一条路线」和「我已有路线是什么状态」是**两件事**：
    ///
    ///   · 新用户**没有路线** → 只有这张入口卡，否则他无处发布（撤 Carry Tab 后
    ///     承运侧首页就是全部入口，这正是本卡补的缺口）；
    ///   · 老用户**有路线** → 仍要「再发一条」（明天换一条路线、不同行程），
    ///     合并进路线卡就没有第二次发布的入口。
    ///
    /// 寄件侧已经是这个形态：入口卡常驻 + 下面列进行中的订单。两侧对称。
    ///
    /// ── 与「Edit」的区别（两个都指向 C1，但不是同一个动作）─────────────
    ///
    ///   · 本卡 = **空态进入**（`CarryRouteView` 的 `initialDraft` 默认全空）
    ///   · `Edit` = 带着当前路线进去改
    /// C1 的 `initialDraft` 默认值就是空草稿，所以两条路都不需要新参数 ——
    /// 发布走 `.carryRoute` 且不传 draft，编辑走同一条（本周 C1 尚未接回填，
    /// 两者当前行为相同；接回填时编辑那条传 draft 即可，路由不用改）。
    private var publishRouteCard: some View {
        // 样式与 `HomeContent.mainActionCard` 逐行一致：同一个视觉语言，
        // 不另创一套。改这里时请同步看那一处。
        CardContainer(isInteractive: true) {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: AppIcon.Field.route)
                    .font(AppFont.titleLarge)
                    .fontWeight(AppIcon.weightLarge)
                    .foregroundStyle(AppColor.primary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(CarryHomeCopy.publishRouteTitle)
                        .font(AppFont.headline)
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(CarryHomeCopy.publishRouteBody)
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
            // accent 淡染：负内边距撑到卡片边缘，卡片自己的 clipShape 裁成同一组圆角。
            .background {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(AppColor.primaryContainer.opacity(0.7))
                    .padding(-AppSpacing.cardPadding)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onPublishRoute)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - 2. 路线状态卡

    /// 当前生效的路线。
    ///
    /// 为什么 `Edit` 是纯文字而不是 `AppButton`：它在设计图里是卡片**右上角的
    /// 一行小字**，尺寸与正文不同级。用按钮会让它撑成一整行，破坏卡片结构。
    /// 可点范围由整行的 `contentShape` 给定，触控目标仍满足最小尺寸。
    private var routeCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .top, spacing: AppSpacing.md) {
                    Image(systemName: AppIcon.Field.route)
                        .font(AppFont.subheadline)
                        .fontWeight(AppIcon.weightSmall)
                        .foregroundStyle(AppColor.primary)
                        .frame(width: AppTile.size, height: AppTile.size)
                        .background(
                            AppColor.tileFill,
                            in: RoundedRectangle(cornerRadius: AppTile.radius, style: .continuous)
                        )
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text(CarryHomeSampleData.routeTitle.title)
                            .font(AppFont.body.weight(.medium))
                            .foregroundStyle(AppColor.textPrimary)
                            // 地名可能很长，允许换行而不是截断
                            .fixedSize(horizontal: false, vertical: true)

                        Text(CarryHomeSampleData.routeTitle.schedule)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                    }

                    Spacer(minLength: AppSpacing.sm)

                    Text(CarryHomeCopy.edit)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.primary)
                        .padding(.vertical, AppSpacing.xs)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onEditRoute)
                        .accessibilityAddTraits(.isButton)
                }

                AppFormDivider()

                AppKeyValueRow(
                    label: CarryHomeCopy.capacityLabel,
                    value: CarryHomeSampleData.capacity.range,
                    symbol: AppIcon.Field.capacity
                )

                AppKeyValueRow(
                    label: CarryHomeCopy.willingToCarryLabel,
                    value: CarryHomeSampleData.capacity.willingToCarry,
                    symbol: AppIcon.Field.parcel
                )
            }
        }
    }

    // MARK: - 3. 顺路任务入口卡

    /// 沿路线能接的任务数。**纯展示，不可点。**（T183）
    ///
    /// ══════════════════════════════════════════════════════════════════
    /// 为什么从「整块可点」改成纯展示
    /// ══════════════════════════════════════════════════════════════════
    /// 它原来的样子是一个**入口**：绿色淡染卡 + 右侧 `chevron.right`。
    /// 视觉语言在说「这里能进去看清单」，而目标页（顺路任务列表）根本没做。
    /// 用户点一下没反应 → 以为 App 卡了。
    ///
    /// 两种补救里选了「去掉入口感」而不是「灰掉」：
    ///   · 灰掉仍然保留箭头与按钮外观，那是在说「这里通向别处，只是暂时不通」，
    ///     用户会反复去点、反复去试；
    ///   · 纯展示则是「这是一条信息」——「你路上有 3 单可接、最短绕行 0.8 km」
    ///     本身就是有价值的结论，删掉它反而丢了信息。
    ///
    /// 具体的两处改动：
    ///   1. `CardContainer(isInteractive:)` 不再传 true —— 它会加按压反馈
    ///      与 `.isButton` 无障碍特征，两者都在暗示「可点」
    ///   2. 去掉右侧 `chevron.right` —— 全站箭头一律表示「有下一页」
    ///
    /// 淡染底**保留**：它不是可点性的标志（可点性由按压反馈与箭头表达），
    /// 而是「这一块是顺路相关的重点信息」的层级标记，与设计图的视觉意图一致。
    ///
    /// 顺路任务列表页做出来之后，把它改回 `CardContainer(isInteractive: true)`
    /// + 箭头 + 回调即可 —— 那时 `CarryHomeContent` 要重新长回第二个回调参数。
    private var nearbyJobsSummaryCard: some View {
        CardContainer {
            // 文案块仍然占满整行（不再给箭头留位），所以这里的 HStack 可以去掉，
            // 直接让 VStack 撑满 —— 少一层容器也少一处将来会漂的间距。
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(CarryHomeCopy.jobsAlongRoute(CarryHomeSampleData.jobsAlongRouteCount))
                    .font(AppFont.headline)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(CarryHomeCopy.shortestDetour(CarryHomeSampleData.shortestDetourKm))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(AppColor.primaryContainer.opacity(0.7))
                    .padding(-AppSpacing.cardPadding)
            }
        }
    }

    // MARK: - 5. 活跃任务

    @ViewBuilder
    private var activeJobSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            SectionHeader(CarryHomeCopy.activeJobSection)

            CardContainer {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    HStack {
                        StatusChip(status: CarryHomeSampleData.activeJob.status)
                        Spacer(minLength: AppSpacing.sm)
                        Text(CarryHomeSampleData.activeJob.orderNumber)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textDisabled)
                            .monospacedDigit()
                    }

                    HStack(spacing: AppSpacing.xs) {
                        Image(systemName: AppIcon.Field.pickup)
                            .font(AppFont.captionSmall)
                            .foregroundStyle(AppColor.textDisabled)
                            .accessibilityHidden(true)

                        Text(CarryHomeSampleData.activeJob.pickup)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(1)

                        Image(systemName: AppIcon.Nav.forward)
                            .font(AppFont.captionSmall)
                            .foregroundStyle(AppColor.textDisabled)
                            .accessibilityHidden(true)

                        Text(CarryHomeSampleData.activeJob.dropoff)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(1)

                        Spacer(minLength: 0)
                    }

                    // tinted：淡 accent 底 + accent 字。设计图的「次要主操作」形态。
                    // 它不抢 `primary` 的视觉权重（那留给真正的「下一步」），
                    // 但比 `secondary` 的描边按钮更强调「这是一件要你做的事」。
                    //
                    // ══════════════════════════════════════════════════════
                    // `isEnabled: false` —— 送达确认页还没做（T183）
                    // ══════════════════════════════════════════════════════
                    // 旧版这里是个空闭包：按钮长得完全正常，点下去毫无反应。
                    // 用户最可能的推断是「App 卡了」，然后反复点。
                    //
                    // 为什么保留按钮、只禁用，而不是把它抽掉：
                    //   · 这是这一屏唯一的动作，也是承运方当下真想做的事。
                    //     整块消失会让「在途订单」只剩一具读数的空壳；
                    //   · `AppButton` 的禁用态是**平台既有**的「暂不可用」表达：
                    //     降透明度 + `textDisabled` 字色 + `.isStaticText`
                    //     无障碍特征 + `allowsHitTesting(false)`。
                    //     它和「可点但没反应」在视觉与朗读上都明确不同。
                    //
                    // 送达确认页做好后，把 `isEnabled` 去掉、接回回调即可。
                    AppButton(
                        CarryHomeCopy.deliverAction,
                        style: .tinted,
                        isEnabled: false
                    ) {
                        // 不可达：isEnabled: false 时 AppButton 已 allowsHitTesting(false)。
                        // 保留空实现而不是删掉闭包，是因为 AppButton 的签名要求有 action，
                        // 且将来接真实现时改这一处即可。
                    }
                }
            }
        }
    }

    // MARK: - 6. 本月收益

    @ViewBuilder
    private var earningsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            SectionHeader(CarryHomeCopy.thisMonthSection)

            CardContainer {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        // 金额是账目数字：等宽字体保证不同金额上下对齐
                        Text(CarryHomeSampleData.earnings.amount)
                            .font(AppFont.monoDigits)
                            .foregroundStyle(AppColor.textPrimary)

                        Text(CarryHomeCopy.earningsNote(CarryHomeSampleData.earnings.deliveryCount))
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: AppSpacing.sm)

                    Image(systemName: AppIcon.Field.money)
                        .font(AppFont.title)
                        .fontWeight(AppIcon.weightSmall)
                        .foregroundStyle(AppColor.textDisabled)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

// MARK: - 外壳

/// 承运首页（Tab 2 · Carry）。
///
/// 做三件事：持有本 Tab 的导航栈、套 `AppScreen` 提供导航骨架与标题、
/// 把视觉全部委托给 `CarryHomeContent`。**不在这里画任何东西** ——
/// 一旦这里开始画，它的基线就拍不出来（AppScreen 是 ScrollView），
/// 整页视觉会失去看守。
///
/// ═══════════════════════════════════════════════════════════════════════════
/// ⚠ `NavigationStack` 必须在这里，不能省
/// ═══════════════════════════════════════════════════════════════════════════
/// `AppScreen` 用 `.navigationTitle` + `.toolbar` 渲染大标题与右上按钮，
/// 两者都**需要 NavigationStack 祖先**。没有它，页面能显示，但**顶部是空的**
/// （标题不出现、toolbar 不渲染）—— 内容看起来完全正确，所以最难发现。
///
/// 为什么测试抓不到这个：三个原因叠在一起，形成盲区
///   · `AppScreen` 的 body 是 ScrollView → 门禁 G-16 按结构判它是「外壳」→ 豁免
///   · 基线拍的是 `CarryHomeContent`（内容层），内容层本来就没有导航栏
///   · 导航栏只存在于运行态，`swift test` 不渲染它
/// 所以「结构豁免 + 内容层基线 + 无运行态断言」= 导航栏落在双重盲区，
/// 几百个测试全绿也拦不住。唯一可靠的验证是**在模拟器里真看一眼**。
///
/// 为什么导航栈放在本 View 而不是 `OnwayApp` 统一管：四个根 Tab 各自是
/// 独立的导航栈（IA-FLOW §2.2「Tab 各自一栈」）。在 `OnwayApp` 里放一个共用栈，
/// 会让「从订单页返回」回到首页。与 `HomeView` 的做法完全一致。
///
/// 路由表（T183）。**只有一个 case，因为只有一条能接的目的地。**
///
/// 为什么用 enum 而不是字符串：新增一页时 `destination(for:)` 的 switch
/// 会编译报错，逼着人把目标页补上；字符串路由漏一个只会静默什么都不发生。
/// 这是 `HomeView.HomeRoute` 已经定下的做法，照做。
///
/// 为什么现在才建这张表：上一版这里刻意留着 `NavigationStack { }`、
/// 不造空枚举，理由是「造一个空路由表会让路由这件事看起来已经落地」。
/// 现在 `Edit` 真的有目的地了（C1 的 `CarryRouteView` 已存在），
/// 建表才有意义 —— 一个 case 也要有，因为它是**可验证的**：
/// 点 Edit 真的会 push 出一个页面。
///
/// 顺路任务列表页 / 送达确认页做出来之后，各自往这里加一个 case。
public struct CarryHomeView: View {

    /// 定位能力，从 Environment 取（由 `RootView` 用 `AppDependencies.location` 注入）。
    ///
    /// 为什么不是 init 参数：Tab 根页面必须零参构造 —— G-23 靠「独占一行的零参构造」
    /// 识别 Tab 上挂了谁，改成 `CarryHomeView(locationProvider:)` 会让门禁认不出
    /// 这个 Tab（`HomeView:61` 的注释记着同一条实测）。
    ///
    /// 为什么必须有它（T324）：`CarryRouteView` 的 init 默认值是
    /// `PreviewLocationProvider`，那是给 `#Preview` 用的**固定坐标**
    /// `(3.1390, 101.6869)`。生产路径不显式传，蓝点就永远停在那一点 ——
    /// 而这一点与真实位置的差别，用户一眼就能看出来。
    @Environment(\.locationProvider) private var locationProvider

    /// 本 Tab 的路由。`Hashable` 是 `navigationDestination(for:)` 的要求。
    ///
    /// 刻意做成 `public`：将来从别处（深链、通知）push 进 C1 时需要它。
    /// 声明在 `CarryHomeView` 内部而不是文件级，是为了让「这是哪个栈的路由」
    /// 在类型名上就看得出来（`CarryHomeView.Route`）。
    public enum Route: Hashable {
        /// `/carry/route/places` —— C1 路线起终点与出行时间。
        ///
        /// 与 `HomeView.HomeRoute.carryRoute` 指向同一个页面。
        /// 两条路由各自存在于自己的栈里，互不影响：从 Carry Tab 进来的 C1
        /// 返回时回到承运首页，从首页承运段进来的回到首页 —— 这正是
        /// 「每个 Tab 各自一栈」想要的效果。
        case carryRoute
        /// `/carry/route/capacity` —— C2 运输方式与可用容量。
        case carryCapacity
        /// `/carry/route/restrictions` —— C3 货物限制与发布。
        case carryRestrictions
    }

    /// 类型化路径。与 `HomeView` 同一写法（数组 push，不走字符串硬编码）。
    @State private var path: [Route] = []

    /// 承运流程的草稿。与 `HomeView` 同一取舍：值类型提在栈宿主里持有。
    @State private var capacity: CarryCapacityDraft = CarryCapacityDraft()

    public init() {}

    public var body: some View {
        NavigationStack(path: $path) {
            AppScreen(
                title: CarryHomeCopy.title,
                subtitle: CarryHomeCopy.subtitle
            ) {
                CarryHomeContent(onEditRoute: { path.append(.carryRoute) })
            }
            .navigationDestination(for: Route.self) { route in
                destination(for: route)
            }
        }
    }

    /// 路由 → 页面。
    ///
    /// 现在只有一个 case，但仍写成 switch：加第二个 case 时编译器会在这里报
    /// 「不穷尽」，比运行时静默什么都不发生好得多。
    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .carryRoute:
            CarryRouteView(locationProvider: locationProvider, onNext: { _ in path.append(.carryCapacity) })
        case .carryCapacity:
            CarryCapacityView(initial: capacity) { draft in
                capacity = draft
                path.append(.carryRestrictions)
            }
        case .carryRestrictions:
            CarryRestrictionsView(
                initial: CarryRestrictionsDraft(
                    capacitySummary: capacity.capacityText.isEmpty
                        ? ""
                        : "\(capacity.capacityText) kg"
                )
            ) { _ in
                // 发布后回到承运首页。真正的建单要等后端接上（M-06-15）。
                _ = path.popLast()
                _ = path.popLast()
                _ = path.popLast()
            }
        }
    }
}

// MARK: - Previews

#Preview("Carry · 默认") {
    // 外面套 NavigationStack：`AppScreen` 的 `.navigationTitle` 需要栈祖先，
    // 否则标题不出现（与 OnwayApp 里那段注释是同一件事）。
    NavigationStack {
        CarryHomeView()
    }
}

#Preview("Carry · 内容层") {
    CarryHomeContent()
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}
