// OnwayUI —— B11 订单状态时间线（M-05-06 / M-10-08）
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页的灵魂：已发生的事实，不是预测
// ═══════════════════════════════════════════════════════════════════════════
//
// 设计稿首句注释：
//   「关键：这是**已发生的事实**，不是预测。没有『预计』文案。」
//
// 落到实现上是三条硬约束：
//
//   1. 每条都是**过去时 + 确切时刻**（`at` 是服务端记录的事件发生时间）。
//      绝不出现 `Estimated arrival 16:20` 这类预测。
//      注意 catalog 里有 `orders.note.arrivingToday`（"Arriving today, %@"）——
//      那条是**预测**文案，属于订单列表卡，本页**不用它**。
//
//   2. **不从 status 推断历史。** 页面只渲染传进来的 `[StatusHistoryEvent]`，
//      一条都不自己造。规格里有 `order_status_history` 表、但 12 个接口里没有
//      读取它的 —— 真数据源的定法在 Lead 那边（wiki W9）。
//      推断出来的时间是假的，而这一页的全部价值就是「真的发生过」。
//      **宁可显示少几条，不要编。**
//
//   3. 最新在最上。输入顺序不作保证，本页按 `at` 降序排 —— 排序依据是
//      真实字段，不是推断，属于展示层职责。
//
// ─────────────────────────────────────────────────────────────────
// 状态 → 标题：用的是既有 catalog，没有新增 key
// ─────────────────────────────────────────────────────────────────
//
// 每个事件描述的是「订单流转到了 `toStatus`」，所以标题取 `toStatus` 的过去式名称。
// 两个 key 家族并存，选择依据是**语义**而不是就近：
//
//   `order.detail.milestone.*` —— 名字里就是「里程碑」，是"已经到达的站点"：
//       published / accepted / pickedUp / delivered
//   `order.status.*` —— 是"当前处于什么状态"，含 pending（待接单）/ inTransit / cancelled
//
// 于是映射为：
//   .pending   → order.detail.milestone.published  （已发布；不用 pending 的「待接单」，
//                 那是状态词不是「这件事发生了」）
//   .accepted  → order.detail.milestone.accepted
//   .pickedUp  → order.detail.milestone.pickedUp
//   .inTransit → order.status.inTransit            （milestone 家族没有这一档）
//   .delivered → order.detail.milestone.delivered
//   .cancelled → order.status.cancelled            （milestone 家族没有这一档）
//
// 中文读起来是一致的过去式/完成体：已发布 / 已接单 / 已取件 / 运送中 / 已送达 / 已取消。
//
// ─────────────────────────────────────────────────────────────────
// 为什么分两层（TimelineContent / TimelineView）
// ─────────────────────────────────────────────────────────────────
// 与 CarryAvailableView 同一拆法：`AppScreen` 的 body 是 `ScrollView`，
// `ImageRenderer` 渲染不了 scroll content，整页基线只剩背景。
// 所以快照拍内容层（TimelineContent），整页交真机截图看守。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案

/// B11 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
///
/// key 已按分片结构预置在主干（`localization/pieces/orders.xcstrings`），
/// 本卡**不修改**任何 L10n 文件。
public enum TimelineCopy {
    /// 导航标题。
    public static var title: String { L10n.text("orders.timeline.title") }

    /// 空态。说「还没有记录」，不说「出错」。
    public static var emptyTitle: String { L10n.text("orders.timeline.empty") }
    public static var emptyMessage: String { L10n.text("orders.timeline.empty.message") }

    /// 备注署名：`Note from %@`。
    ///
    /// `%@` 是**备注作者**的显示名（由调用方通过 `actorName` 闭包解析）。
    /// 解析不出来时不显示这一行 —— 宁可只显示备注正文，也不要出现
    /// 「Note from actor-8f2c」这种把 id 当人名的东西。
    public static func noteFrom(_ actor: String) -> String {
        String(format: L10n.text("orders.timeline.noteFrom"), actor)
    }

    /// 事件标题：取 `toStatus` 的过去式名称（映射理由见文件头）。
    public static func eventTitle(for status: OrderStatus) -> String {
        switch status {
        case .pending:
            return L10n.text("order.detail.milestone.published")
        case .accepted:
            return L10n.text("order.detail.milestone.accepted")
        case .pickedUp:
            return L10n.text("order.detail.milestone.pickedUp")
        case .inTransit:
            return L10n.text("order.status.inTransit")
        case .delivered:
            return L10n.text("order.detail.milestone.delivered")
        case .cancelled:
            return L10n.text("order.status.cancelled")
        }
    }

    /// 本页所有可见文案（六态标题都算上）。
    ///
    /// 供测试逐一断言「没有预测词」（Estimated / Expected / 预计 / 预计送达）。
    public static var allStrings: [String] {
        var strings = [title, emptyTitle, emptyMessage, noteFrom("Sample")]
        strings += OrderStatus.allCases.map { eventTitle(for: $0) }
        return strings
    }
}

// MARK: - 内容层

/// B11 的内容层。**无状态**（数据全在传入的 `events` 里），可离屏渲染。
///
/// 不含 `AppScreen` / `ScrollView` / 导航 —— 那三样在外壳 `TimelineView`。
public struct TimelineContent: View {

    // MARK: 依赖

    /// 状态历史事件。**只渲染这些，不推断任何历史。**
    private let events: [StatusHistoryEvent]

    /// 把 `actorId` 解析成显示名（备注署名用）。
    ///
    /// 默认返回 nil = 不显示署名。为什么不直接把 id 显示出来：
    /// 那会把 `actor-8f2c` 摆到用户面前，比不署名更糟。
    ///
    /// 为什么做成闭包而不是加 `senderId` / `carrierId` 两个参数：
    /// 本页拿不到订单的归属方 id（那是详情接口的数据），加了也只能传 nil ——
    /// 一个所有调用方都只能传 nil 的参数是死参数，它会让人以为「这里本该显示署名，
    /// 只是没接」。闭包把「谁来解析」明确交给数据层，本页不认识承运方这个概念。
    private let actorName: (String) -> String?

    // MARK: 初始化

    /// - Parameters:
    ///   - events: 状态历史事件（顺序不作保证，本页按 `at` 降序排）
    ///   - actorName: `actorId` → 显示名。默认不解析（不显示备注署名）
    public init(
        events: [StatusHistoryEvent],
        actorName: @escaping (String) -> String? = { _ in nil }
    ) {
        self.events = events
        self.actorName = actorName
    }

    // MARK: - 派生

    /// 按发生时刻**降序**——最新在最上（设计稿要求）。
    ///
    /// 排序依据是 `at` 这个真实字段，不是推断：输入顺序不作保证
    /// （`StatusHistoryEvent` 的契约里没有「已排序」这一条），
    /// 而「最新在上」是视觉规格。两件事都不需要编造任何数据。
    ///
    /// `at` 相等时用 `toStatus.rawValue` 兜底排序，保证渲染顺序**确定** ——
    /// 否则同一份输入两次渲染可能顺序不同，快照基线就会随机失败。
    private var orderedEvents: [StatusHistoryEvent] {
        events.sorted { lhs, rhs in
            if lhs.at != rhs.at { return lhs.at > rhs.at }
            return lhs.toStatus.rawValue > rhs.toStatus.rawValue
        }
    }

    // MARK: - Body

    public var body: some View {
        if orderedEvents.isEmpty {
            // 空态：一条记录都没有。**不是错误**，不给重试 ——
            // 这单确实还没有状态变化。
            EmptyStateView(
                variant: .noData,
                title: TimelineCopy.emptyTitle,
                message: TimelineCopy.emptyMessage
            )
        } else {
            timelineCard
        }
    }

    /// 时间线主体。
    ///
    /// 包一张 `CardContainer`：设计稿里整段时间线就在一张玻璃卡里
    /// （`glassEffect(.regular, in: .rect(...))`），不是散在页面上。
    /// 用原语而不是自己画背景，圆角与材质才不会逐页漂移。
    private var timelineCard: some View {
        CardContainer {
            VStack(spacing: 0) {
                let items = orderedEvents
                // 用 `indices` 而不是 `id: \.element`：`StatusHistoryEvent` 只 conform
                // 到 `Equatable`（Domain 侧的事，不在本卡边界），不满足 `Hashable`。
                // 索引在这里是**稳定**的 —— `orderedEvents` 的排序对相等时刻有确定兜底，
                // 同一份输入永远得到同一顺序，快照基线不会随机漂。
                ForEach(items.indices, id: \.self) { index in
                    row(
                        items[index],
                        index: index,
                        isLast: index == items.count - 1
                    )
                }
            }
        }
    }

    // MARK: - 单行

    /// 一个时间线条目：图标 + 竖线 + （标题 / 时间 / 备注）。
    ///
    /// - Parameters:
    ///   - event: 这一条事件
    ///   - index: 在**已排序**结果里的下标。0 = 最新
    ///   - isLast: 是否为最后一条（最后一条不画竖线，否则线会断在半空）
    private func row(_ event: StatusHistoryEvent, index: Int, isLast: Bool) -> some View {
        let isLatest = index == 0

        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            rail(for: event, isLatest: isLatest, isLast: isLast)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                // 标题 + 时间。时间右对齐。
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(TimelineCopy.eventTitle(for: event.toStatus))
                        // 最新一条加粗：它是「现在到哪了」，一眼要能看到
                        .font(isLatest ? AppFont.headline : AppFont.body)
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: AppSpacing.sm)

                    Text(Self.timeText(event.at))
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }

                // 备注署名 + 备注正文（只有数据里有才显示）。
                if let note = event.note, !note.isEmpty {
                    noteBlock(note, actorId: event.actorId)
                }
            }
            // 最后一条不需要底部留白把竖线「续」到下一行
            .padding(.bottom, isLast ? 0 : AppSpacing.lg)
        }
        // ⚠️ 这一行不能省（设计稿源码里也有它）。
        //
        // rail 里的竖线是 `.frame(maxHeight: .infinity)` —— 它的本意是
        // 「填满这一行剩余的高度」。但 HStack 默认会接受父级给出的全部高度提议，
        // 于是 `maxHeight: .infinity` 变成了「撑满整块画布」，三条事件被拉开成
        // 三屏距离（实测第一版就是这个症状：卡片 560pt 高、行间距 100pt+）。
        //
        // `fixedSize(horizontal: false, vertical: true)` 让 HStack 按**内容的理想高度**
        // 布局，竖线才只填「本行内容高度」，正好把上下两个圆点连起来。
        .fixedSize(horizontal: false, vertical: true)
        // 每行整体是一个朗读单元：读屏按「已取件，今天 14:32，备注…」念，
        // 而不是把标题、时间、备注拆成三段互不相关的碎片。
        .accessibilityElement(children: .combine)
    }

    /// 图标 + 竖线。
    ///
    /// 竖线的宽度必须走 `AppStroke.hairline`（1pt token），
    /// **不能**写 `frame(width: 1)` —— 门禁 G-15 会拦，而且裸数值会让
    /// 线条在 2x/3x 屏上粗细不一。
    private func rail(
        for event: StatusHistoryEvent,
        isLatest: Bool,
        isLast: Bool
    ) -> some View {
        VStack(spacing: 0) {
            Image(systemName: AppIcon.symbol(for: event.toStatus))
                .font(AppFont.caption.weight(AppIcon.weightSmall))
                // 第一项用 accent（当前所在），其余用次要色：
                // 时间线上只有「现在到哪了」需要被强调
                .foregroundStyle(isLatest ? AppColor.primary : AppColor.textSecondary)
                .frame(width: Self.dotSize, height: Self.dotSize)
                .background(AppColor.tileFill, in: Circle())
                .accessibilityHidden(true)

            if !isLast {
                Rectangle()
                    .fill(AppColor.border)
                    // 宽度 = 1pt 描边 token；高度由内容撑开，把上下两个圆点连起来
                    .frame(width: AppStroke.hairline)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
        }
        // 圆点固定占 26pt 宽，保证标题左边缘在所有行对齐
        .frame(width: Self.dotSize)
    }

    /// 备注块：署名（可选）+ 正文。
    @ViewBuilder
    private func noteBlock(_ note: String, actorId: String) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            // 署名只在能解析出显示名时才画。解析不出来就不画 ——
            // 把 actorId 摆上屏比不署名更糟。
            if let name = actorName(actorId), !name.isEmpty {
                Text(TimelineCopy.noteFrom(name))
                    .font(AppFont.captionSmall)
                    .foregroundStyle(AppColor.textDisabled)
            }
            Text(note)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 时间格式

    /// 圆点尺寸。
    ///
    /// 26pt 是设计稿给的视觉尺寸，走 `AppSpacing.xl`(24) + `AppSpacing.xs`(4) 拼不合适，
    /// 所以收成本文件的一个具名常量并在注释里说明来源 —— 比在布局里散写 26 好，
    /// 也让「为什么是这个数」有处可查。
    private static let dotSize: CGFloat = 26

    /// 时刻文案：`14:32`。
    ///
    /// 设计稿每个条目右侧只有**时刻**，没有日期（同一天的事件时间线上很常见）。
    /// 但跨天时只显示时刻会让人读错顺序 —— 所以：**同一天只给时刻，
    /// 跨天补上日期**。判断依据是事件本身与「最新一条」是否同一天，
    /// 不引入 `Date()`（那会让快照依赖运行时刻，基线永远不稳定）。
    static func timeText(_ date: Date, relativeTo reference: Date? = nil) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")

        guard let reference else {
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: date)
        }

        let calendar = Calendar(identifier: .gregorian)
        if calendar.isDate(date, inSameDayAs: reference) {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.dateFormat = "dd MMM, HH:mm"
        }
        return formatter.string(from: date)
    }
}

// MARK: - 外壳

/// B11 的外壳：`AppScreen` + 导航标题 + 副标题（订单摘要）。
///
/// 副标题回答「这是哪一单的时间线」，如 `GP-2614 · Small parcel`。
/// 只有订单号时不拼那半截分隔符。
public struct TimelineView: View {

    private let orderId: String
    private let cargoSummary: String?
    private let content: TimelineContent

    /// - Parameters:
    ///   - orderId: 订单号，如 `GP-2614`
    ///   - cargoSummary: 货物摘要，如 `Small parcel`。nil 时副标题只显示订单号
    ///   - events: 状态历史事件（**真实发生过的**，不是推断的）
    ///   - actorName: `actorId` → 显示名，用于备注署名。默认不解析
    public init(
        orderId: String,
        cargoSummary: String? = nil,
        events: [StatusHistoryEvent],
        actorName: @escaping (String) -> String? = { _ in nil }
    ) {
        self.orderId = orderId
        self.cargoSummary = cargoSummary
        self.content = TimelineContent(events: events, actorName: actorName)
    }

    public var body: some View {
        // **不自带 NavigationStack**（T345）：本页由 `HomeView` / `OrdersListView`
        // 那一栈 push 进来，父栈已经给了栈祖先。再套一层会出现第二个返回键。
        // 理由与 `OrderDetailView.body` 上方那段相同 —— 包括**不传那个「显示返回键」开关**：
        // 传了会和父栈的返回键并排成两个（T345 返工，评审实拍）。
        AppScreen(
            title: TimelineCopy.title,
            subtitle: subtitle
        ) {
            content
        }
    }

    /// `GP-2614 · Small parcel`。货物摘要为空时不拼中间那个分隔符。
    private var subtitle: String {
        guard let cargoSummary, !cargoSummary.isEmpty else { return orderId }
        // 分隔符是排版标点，不是可翻译文案（与日期里的 `,` 同一类），
        // 所以不走 L10n；两种语言下「订单号 · 货物」的顺序都成立。
        return "\(orderId) · \(cargoSummary)"
    }
}

// MARK: - Previews 与样例

#Preview("B11 · 三事件") {
    TimelineContent(events: TimelineSample.events)
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.background)
}

#Preview("B11 · 空态") {
    TimelineContent(events: [])
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.background)
}

/// 预览与快照用的样例事件。
///
/// **不是产品数据源**：本页不接仓储（卡面明确「页面收 `[StatusHistoryEvent]` 参数」）。
/// 这里只给 Preview 与快照一份**确定**的输入。
///
/// 时间用**固定基准点**硬编码，不用 `Date()` —— 否则每次运行基线都不一样，
/// 快照永远红。基准点取一个真实过期订单的合理时刻。
enum TimelineSample {

    /// 固定基准：2026-06-27 14:32（+08:00）。
    ///
    /// 用 `DateComponents` + 显式时区构造，不写时间戳字面量 ——
    /// 时间戳读不出「这是几点」，改一次就要算一次。
    static let reference: Date = {
        var components = DateComponents()
        components.year = 2026
        components.month = 6
        components.day = 27
        components.hour = 14
        components.minute = 32
        components.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        // Calendar.date(from:) 可失败；失败时退回 epoch 会让基线明显异常，
        // 比崩掉更容易被发现。不用 `!`（门禁 G-01）。
        return Calendar(identifier: .gregorian).date(from: components) ?? Date(timeIntervalSince1970: 0)
    }()

    /// 三条事件：已取件 → 已接单 → 已发布，时间递减。
    ///
    /// 故意**按时间升序给入**（最早的在前），用来验证内容层会自己排成最新在上 ——
    /// 若直接给降序，「排序生效」这件事就测不出来了。
    static let events: [StatusHistoryEvent] = {
        // (分钟前, from, to, actorId, note)
        let specs: [(Int, OrderStatus, OrderStatus, String, String?)] = [
            (120, .pending, .accepted, "carrier-1", "On my way to the pickup point."),
            (60, .accepted, .pickedUp, "carrier-1", nil),
            (0, .pickedUp, .inTransit, "carrier-1", "Heavy traffic on the Federal Highway."),
        ]
        return specs.compactMap { minutesAgo, from, to, actorId, note in
            let at = reference.addingTimeInterval(TimeInterval(-minutesAgo * 60))
            // 初始那条的起点没有「从哪来」，用 pending → pending 表达
            // 「订单被创建」；真正的 fromStatus 由服务端给，样例不编造别的值。
            return StatusHistoryEvent(
                orderId: "GP-2614",
                fromStatus: from,
                toStatus: to,
                actorId: actorId,
                at: at,
                note: note
            )
        }
    }()

    /// 带署名的解析器：把 `carrier-1` 解析成一个显示名。
    /// 用来看「Note from …」那一行的版式（默认不解析，不显示署名）。
    static func actorName(_ actorId: String) -> String? {
        actorId == "carrier-1" ? "Amir Rahman" : nil
    }
}

// MARK: - 按订单状态生成的状态历史（样例数据）

/// 按订单**当前状态**反推一条合理的状态历史，给「View timeline」页用。
///
/// ═══════════════════════════════════════════════════════════════════════════
/// 这与本文件头部第 2 条铁律的关系（必须说清，否则下一个人会以为这是违例）
/// ═══════════════════════════════════════════════════════════════════════════
///
/// 头部写的是「**不从 status 推断历史**」，那是针对**生产数据通路**：真数据源
/// （`order_status_history` 表）12 个接口里还没开放，此刻若由 status 推断，
/// 用户看到的时间就是编的 —— 这一页的全部价值是「真的发生过」。
///
/// 但本期订单本身也是**样例数据**（`OrdersListSampleData`），页面上的金额、
/// 路线、状态全是硬编码。用户定稿要求「时间线给一些」，所以这里给的是
/// **与样例数据同级的演示历史**，不是生产数据通路。
///
/// 分界线因此很明确，且由调用方守：
///   · **样例订单**（`OrdersListSampleData` 里查得到的）→ 用本生成器；
///   · **查不到的订单 / 真实数据** → 仍传 `[]` 走空态（`homeTimelineEvents` /
///     `ordersTimelineEvents` 在查不到时返回空数组，不硬塞）。
///
/// 接真数据那天，删掉本枚举、把调用方换成仓储即可，页面层一行都不用改。
///
/// ## 时间为什么不用 `Date()`
///
/// 与 `TimelineSample` 同一做法：所有时刻从 `TimelineSample.reference`
/// （2026-06-27 14:32 +08:00）按固定分钟数偏移。用 `Date()` 会让基线每次运行
/// 都不一样（快照永远红），也会让「两条事件相隔 30 分钟」这种展示逻辑变得
/// 不可复现。
public enum TimelineDemoHistory {

    /// 一条规格：(几分钟前, 从, 到, 备注 key 或 nil)。
    ///
    /// note 存的是**文案 key**而不是字面量：本文件不写字面量文案（见
    /// `TimelineCopy` 头部），取消原因复用既有的 `order.cancel.reason.*`。
    private typealias Spec = (minutesAgo: Int, from: OrderStatus, to: OrderStatus, noteKey: String?)

    /// 给指定状态的订单生成状态历史。**升序给入**（最早的在前），
    /// 与 `TimelineSample.events` 一致 —— 排序由内容层负责，这里不替它排。
    ///
    /// 状态链（每一步都是「订单流转到了 toStatus」）：
    ///
    /// | 当前状态 | 生成的事件（升序） |
    /// |---|---|
    /// | `.pending` | 已发布 |
    /// | `.accepted` | 已发布 → 已接单 |
    /// | `.pickedUp` | 已发布 → 已接单 → 已取件 |
    /// | `.inTransit` | 已发布 → 已接单 → 已取件 → 运送中 |
    /// | `.delivered` | 上列 + 已送达 |
    /// | `.cancelled` | 按入口生成（见下） |
    ///
    /// 取消分支（T538）：链条按**入口状态**生成，不再写死两条——
    /// 从 `.pending` 取消：已发布 → 已取消（原因）；
    /// 从 `.accepted` 取消：已发布 → 已接单 → 已取消（原因）。
    /// 参数缺省时（样例里本来就 cancelled 的单，如 GP-2540）保持旧行为：
    /// pending 入口 + `.planChanged`，两条链。**绝不**编 pickedUp/inTransit
    /// 等入口之后的站点——取件后不可取消（Domain `canCancel`），链到
    /// accepted 为止是状态机允许的上限，不假装没发生过的流转。
    ///
    /// - Parameters:
    ///   - cancelledFrom: 取消发生时的状态（仅 `.pending` / `.accepted`
    ///     合法；其余值按 `.pending` 处理，见 `specs`）
    ///   - cancelReason: 用户所选原因（仅 cancelled 分支用）；
    ///     与状态同理给**所选枚举**而不是译文串：备注要在生成时按 key
    ///     落成本地化文本，与其它事件同一路径。
    public static func events(
        for status: OrderStatus,
        orderId: String,
        cancelledFrom: OrderStatus = .pending,
        cancelReason: CancelOrderReason = .planChanged
    ) -> [StatusHistoryEvent] {
        let reference = TimelineSample.reference
        return specs(for: status, cancelledFrom: cancelledFrom, cancelReason: cancelReason).map { spec in
            StatusHistoryEvent(
                orderId: orderId,
                fromStatus: spec.from,
                toStatus: spec.to,
                actorId: actorId(for: spec.to),
                at: reference.addingTimeInterval(TimeInterval(-spec.minutesAgo * 60)),
                // 备注的 key 在规格里存的是文案 key；`StatusHistoryEvent.note`
                // 是已本地化的纯文本（内容层直接渲染），所以在这里落成文本。
                note: spec.noteKey.map { L10n.text($0) }
            )
        }
    }

    /// 各状态对应的事件规格。分钟数是「距 `reference` 多少分钟之前」，
    /// 步长取 20~30 分钟，读起来像真实流转节奏。
    ///
    /// `cancelledFrom` / `cancelReason` 只影响 `.cancelled` 分支（T538）；
    /// 其余状态传入的值被忽略。cancelled 分支按入口生成：
    /// `.accepted` 入口补「已接单」站并从 accepted 流转到 cancelled，
    /// 其余（含非法入口值）回落 pending 入口的两条链。
    private static func specs(
        for status: OrderStatus,
        cancelledFrom: OrderStatus,
        cancelReason: CancelOrderReason
    ) -> [Spec] {
        // 订单被发布：起点用 pending → pending 表达「创建」，与 TimelineSample 一致
        // （`StatusHistoryEvent` 的契约里 fromStatus 由服务端给，样例不编造别的值）。
        let published: Spec = (180, .pending, .pending, nil)
        let accepted: Spec = (120, .pending, .accepted, nil)
        let pickedUp: Spec = (60, .accepted, .pickedUp, nil)
        let departed: Spec = (20, .pickedUp, .inTransit, nil)

        switch status {
        case .pending:
            return [published]
        case .accepted:
            return [published, accepted]
        case .pickedUp:
            return [published, accepted, pickedUp]
        case .inTransit:
            return [published, accepted, pickedUp, departed]
        case .delivered:
            let delivered: Spec = (0, .inTransit, .delivered, nil)
            return [published, accepted, pickedUp, departed, delivered]
        case .cancelled:
            // T538：按入口生成。原因用既有键映射——`CancelOrderReason.titleKey`
            // 是唯一来源，这里不另拼字符串（拼错了界面直接显示 key）。
            // 合法入口只有 pending/accepted（Domain canCancel）；pickedUp
            // 之后不可取消，传进来的非法入口回落 pending 链，不编造站点。
            let noteKey = cancelReason.titleKey
            switch cancelledFrom {
            case .accepted:
                // 已发布 → 已接单 → 已取消（所选原因）。分钟数比 pending
                // 链晚 30 分钟（取消发生在接单之后），仍保持升序间距。
                let cancelled: Spec = (60, .accepted, .cancelled, noteKey)
                return [published, accepted, cancelled]
            default:
                let cancelled: Spec = (90, .pending, .cancelled, noteKey)
                return [published, cancelled]
            }
        }
    }

    /// 事件署名用的 actor。寄件方发起、承运方接单之后的事都记在承运方名下。
    ///
    /// 用固定 id（`sender-1` / `carrier-1`），不用人名 —— 显示名由
    /// `TimelineContent` 的 `actorName` 闭包解析，解析不出来就不显示署名。
    private static func actorId(for status: OrderStatus) -> String {
        switch status {
        case .pending, .cancelled:
            return "sender-1"
        case .accepted, .pickedUp, .inTransit, .delivered:
            return "carrier-1"
        }
    }
}
