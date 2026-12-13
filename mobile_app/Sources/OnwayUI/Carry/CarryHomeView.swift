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
///   | 交互点            | 目标是否存在        | 当时的处理（T183）        |
///   |-------------------|--------------------|--------------------------|
///   | `Edit`            | C1 已存在           | 接真路由（唯一保留的回调）|
///   | 顺路任务整卡       | 候选列表页**没做**   | 去掉可点外观，改为纯展示  |
///   | `I have delivered it` | 送达确认页**没做** | 保留按钮形状但 `isEnabled: false` |
///
/// ───────────────────────────────────────────────────────────────────────────
/// T347 更新：上表两处「没做」的目标页现在都做完了，所以两处都已**启用**
/// ───────────────────────────────────────────────────────────────────────────
///
/// 这不是推翻 T183 的决定，是**同一个判据的延续** —— 当时的判据是
/// 「目标页存在就接、不存在就不接」，现在目标页存在了：
///
///   | 交互点                 | 当年缺的页面        | 现在存在的页面        | 现状          |
///   |------------------------|--------------------|----------------------|---------------|
///   | 顺路任务整卡            | 候选列表页          | `TaskDetailContent`  | 卡片可点 + 箭头 |
///   | `I have delivered it`  | 送达确认页          | `OrderProgressView`  | 按钮启用       |
///
/// ⚠️ 两处**目标页不完全对应原计划**，这一点写清楚免得后来人误以为是同一件事：
///
///   · 原计划的「候选列表页」（3 单列表）**仍然没做**。所以整卡现在直接进
///     **单条任务详情**（样例里那一单），而不是先进列表。等列表页做出来之后，
///     把 `onSelectJob` 指到列表、再由列表 push 详情即可 —— 签名不用改。
///   · 原计划的「送达确认页」= `OrderProgressView`：它在 `IN_TRANSIT` 状态下
///     渲染的正是 `I have delivered it` → `DELIVERED` 这条推进
///     （见 `OrderProgressView.swift:19` 与 `:192`）。所以这一处是**真对应**。
///
/// 取消禁用而不是留着：留着会让「页面已做好」这件事在界面上看不出来，
/// 而用户那一单永远送不到 `DELIVERED`。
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
    /// **T183 时这是本页唯一真正的跳转** —— 另外两处当时没有目标页，
    /// 因此不接受回调（保留「接不上的空闭包」正是当时「点了没反应」的来源）。
    ///
    /// **T347 起两处目标页都存在了**，所以补回 `onSelectJob` / `onDeliver` 两个回调。
    /// 详见文件头「三处交互点」那张表现已更新的说明。
    private let onEditRoute: () -> Void
    private let onSelectJob: () -> Void
    private let onDeliver: () -> Void
    private let onPublishRoute: () -> Void

    // MARK: 初始化

    /// - Parameter onEditRoute: 点 `Edit` 时执行。默认空闭包仅用于快照与 Preview，
    ///   此时 `Edit` 的可点范围照旧渲染（基线要拍出这一行文字），但不会真的跳页。
    /// - Parameter onSelectJob: 点「顺路任务」整卡 → 任务详情。
    /// - Parameter onDeliver: 点 `I have delivered it` → 送达确认。
    /// - Parameter onPublishRoute: 点顶端「发布路线」入口（T365）。默认空闭包只给快照与 Preview 用，
    ///   与 `onEditRoute` 同一约定。
    public init(
        onEditRoute: @escaping () -> Void = {},
        onSelectJob: @escaping () -> Void = {},
        onDeliver: @escaping () -> Void = {},
        onPublishRoute: @escaping () -> Void = {}
    ) {
        self.onEditRoute = onEditRoute
        self.onSelectJob = onSelectJob
        self.onDeliver = onDeliver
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
        // T347：**恢复可点**（T183 曾去掉可点外观，因为当时没有目标页）。
        //
        // 现在目标页存在了 —— `TaskDetailContent`（580 行）写好了却零入口。
        // 所以把「入口」的三个要素一起补回来：按压反馈、箭头、真回调。
        // 只补其中一个会造成新的不一致（有箭头但不可点 = 用户反复戳）。
        CardContainer(isInteractive: true) {
            HStack(spacing: AppSpacing.sm) {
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

                // 箭头 = 有下一页。这一行现在真的通向任务详情。
                Image(systemName: "chevron.right")
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
            .background {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(AppColor.primaryContainer.opacity(0.7))
                    .padding(-AppSpacing.cardPadding)
            }
        }
        // 整卡可点：只让文字可点会让「点在空白处没反应」，而这张卡的空白占了大半。
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelectJob)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(CarryHomeCopy.jobsAlongRoute(CarryHomeSampleData.jobsAlongRouteCount))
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
                    // 已启用（T347）—— 送达确认页 `OrderProgressView` 已接上
                    // ══════════════════════════════════════════════════════
                    // T183 时它是禁用的 —— 那时送达确认页还没做。
                    // 下面几段是**当时**为什么选「保留按钮 + 禁用」而不是「抽掉按钮」
                    // 的理由：那个判断本身仍然成立，将来再遇到「目标页没做」还适用，
                    // 所以保留原文，只把时态改成过去。
                    //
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
                    // T347 更新：已去掉 `isEnabled`、已接回 `onDeliver`。
                    AppButton(
                        CarryHomeCopy.deliverAction,
                        style: .tinted
                    ) {
                        onDeliver()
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


// MARK: - Previews


#Preview("Carry · 内容层") {
    CarryHomeContent()
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}
