// OnwayUI —— C5 可接任务详情（`/carry/available/:requestId`）
//
// 来源：
// - docs/design/SCREENS.md C5
// - mobile_app/DesignPreview/DesignPreview/Screens/C5TaskDetailScreen.swift（视觉基准）
// - PRD M-09-01 ~ M-09-13
//
// ═══════════════════════════════════════════════════════════════════════════
// 本页存在的意义：交易闭环的最后一环
// ═══════════════════════════════════════════════════════════════════════════
// 发请求 → 匹配 → **接单** → 订单归属。前面所有页面都在准备这一步，
// 这一步做完，订单才第一次真正属于某个承运方。
//
// 所以本页的失败分支比成功分支更需要认真设计 —— 见下面「被抢态」。
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么 takenByOther 是独立界面，不是通用错误组件
// ═══════════════════════════════════════════════════════════════════════════
// 用户刚决定要接，点下去，结果被别人抢先。这一刻他需要知道两件事：
//
//   1. **不是你操作错了，是这单没了** —— 否则他会怀疑自己点错了/网络坏了，
//      反复重试，然后去投诉。
//   2. **下一步点哪里** —— 「回到可接任务」。
//
// 所以设计稿给了一整屏（`Someone got there first` + `Back to available jobs`），
// 而不是一个 toast 或行内红字。
//
// 两条配套决定：
//   · **不给 Retry**。重试永远不会成功（这单已经有主），给一个必然失败的按钮
//     比不给更糟 —— 用户会以为下次可能成功，于是反复点。
//   · **与 `gone`（404）文案必须不同**。404 可能是寄件方自己取消了，
//     把它说成「别人抢走了」是在编造原因；用户会据此学到「我要更快」，
//     而真实原因是「寄件方改主意了」。编造原因比不解释更糟。
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么按钮禁用态读 AcceptState.isButtonDisabled 而不是自己判
// ═══════════════════════════════════════════════════════════════════════════
// `AcceptState.isButtonDisabled` 的注释写清了：`submitting` / `accepted` /
// `takenByOther` / `gone` 都是「不该再点」，`idle` / `failed` 可点。
// 页面自己写 `if state == .submitting || ...` 的话，将来加一个 case 时
// 这里不会报错，只会静默漏掉 —— 枚举已经把四种终态算好了，就用它。
//
// 本文件**不得**出现：裸 Button / TextField、Color(...)、Font.system(size:)、
// 裸数值间距、sender / carrier 身份名词。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// C5 全部可见文案。key 由 Lead 2026-12-12 预置进 catalog（25 条）。
public enum TaskDetailCopy {

    // 主态 —— 底部动作
    public static var accept: String { L10n.text("carry.task.accept") }
    public static var acceptNote: String { L10n.text("carry.task.accept.note") }

    /// 禁用理由（T665，D6/§1.6：禁用必须附文字理由，按原因分句）：
    /// 仓储未落地（`isActionAvailable == false`）与不顺路（`canAccept == false`）
    /// 是两件不同的事，混成一句用户分不清是「系统没通」还是「这单不顺路」。
    public static var acceptNoteUnavailable: String { L10n.text("carry.task.accept.note.unavailable") }
    public static var acceptNoteNotOnRoute: String { L10n.text("carry.task.accept.note.notOnRoute") }

    // 顺路判定
    public static var fitsRoute: String { L10n.text("carry.task.fitsRoute") }
    public static var fitsRouteYes: String { L10n.text("carry.task.fitsRoute.yes") }

    // 路线
    public static var pickup: String { L10n.text("carry.task.pickup") }
    public static var deliver: String { L10n.text("carry.task.deliver") }
    public static var window: String { L10n.text("carry.task.window") }
    public static var sender: String { L10n.text("carry.task.sender") }

    // 价格
    public static var senderBid: String { L10n.text("carry.task.senderBid") }
    public static var bidNone: String { L10n.text("carry.task.bid.none") }
    public static var noExtraFees: String { L10n.text("carry.task.noExtraFees") }

    // 补充
    public static var cargoInfo: String { L10n.text("carry.task.cargoInfo") }
    public static var orderNote: String { L10n.text("carry.task.orderNote") }

    // 被抢态（独立界面）
    public static var takenTitle: String { L10n.text("carry.task.taken.title") }
    public static var takenMessage: String { L10n.text("carry.task.taken.message") }
    public static var takenBack: String { L10n.text("carry.task.taken.back") }
    public static var takenFootnote: String { L10n.text("carry.task.taken.footnote") }

    // 任务已不存在（404）—— 文案刻意与被抢不同
    public static var goneTitle: String { L10n.text("carry.task.gone.title") }
    public static var goneMessage: String { L10n.text("carry.task.gone.message") }
    public static var goneBack: String { L10n.text("carry.task.gone.back") }

    // 其它失败（可重试）
    public static var failedTitle: String { L10n.text("carry.task.failed.title") }
    public static var failedMessage: String { L10n.text("carry.task.failed.message") }
    public static var failedRetry: String { L10n.text("carry.task.failed.retry") }

    /// 接单中的读屏文案。按钮没有文字变化时，读屏用户听不出正在提交。
    public static var acceptingA11y: String { L10n.text("a11y.task.accepting") }

    /// 本页所有可见文案。供测试断言「不含身份名词」「全部已解析」。
    public static var allStrings: [String] {
        [
            accept, acceptNote, acceptNoteUnavailable, acceptNoteNotOnRoute,
            fitsRoute, fitsRouteYes,
            pickup, deliver, window, sender,
            senderBid, bidNone, noExtraFees,
            cargoInfo, orderNote,
            takenTitle, takenMessage, takenBack, takenFootnote,
            goneTitle, goneMessage, goneBack,
            failedTitle, failedMessage, failedRetry,
            acceptingA11y,
        ]
    }

    /// 出现即违规的身份语义片段（大小写不敏感）。
    ///
    /// 与 `CarryRouteCopy.forbiddenIdentityPhrases` 同一份理由：
    /// 「同一个 User 账号的两种工作流，不是账号属性」（IA-FLOW §3.1）。
    /// `carry.task.sender` 的英文值是 "Sender"，那是**订单里的一个角色位置**
    /// （这一单的寄件人是谁），不是「你是寄件方身份」——审核时按这个区分，
    /// 所以 `sender` 不放进本清单，但「切换身份」这类整句仍禁。
    public static let forbiddenIdentityPhrases: [String] = [
        "切换身份", "切换模式", "当前身份", "当前模式",
        "你好承运方", "你好，承运方", "承运方",
    ]
}

// MARK: - 内容层（可离屏渲染）

/// C5 的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 拆两层的理由与全项目一致：`AppScreen` 的 body 是 `ScrollView`，
/// `ImageRenderer` 不布局 scroll content，整页渲染只剩背景 → 拍不到基线。
public struct TaskDetailContent: View {

    // MARK: 依赖

    private let task: TaskDetail
    private let state: AcceptState
    /// 主按钮是否可用。
    ///
    /// **不是** `canAccept` 的替代：`canAccept` 说的是「这一单客观上能不能接」
    /// （顺路、状态允许），这里说的是「本 App 现在能不能真的把接单发出去」。
    /// 承运侧还没有仓储，所以生产路径传 `false` —— 页面可达、内容可读，
    /// 但按钮明确禁用，而不是可点却什么都不发生（T183 记录过那个缺陷形态）。
    private let isActionAvailable: Bool
    private let onAccept: () -> Void
    private let onRetry: () -> Void
    private let onBackToJobs: () -> Void

    // MARK: 初始化

    /// - Parameters:
    ///   - task: 任务详情
    ///   - state: 接单状态机。按钮禁用、被抢界面、失败提示全由它决定
    ///   - onAccept: 点「接这一单」
    ///   - onRetry: 点「重试」（仅 `.failed` 时出现）
    ///   - onBackToJobs: 点「回到可接任务」（`.takenByOther` 与 `.gone` 共用）
    public init(
        task: TaskDetail,
        state: AcceptState = .idle,
        isActionAvailable: Bool = true,
        onAccept: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        onBackToJobs: @escaping () -> Void = {}
    ) {
        self.task = task
        self.state = state
        self.isActionAvailable = isActionAvailable
        self.onAccept = onAccept
        self.onRetry = onRetry
        self.onBackToJobs = onBackToJobs
    }

    // MARK: - Body

    public var body: some View {
        // 被抢 / 已不存在 / 失败 三种态会**替换**整个内容区，而不是在下面加一行提示。
        // 理由：这三种情况下主态的字段（价格、顺路、路线）已经没有意义 ——
        // 用户既不能接，也不需要再判断值不值得接。留着它们只会让人误以为还能操作。
        switch state {
        case .takenByOther:
            takenState
        case .gone:
            goneState
        case .failed:
            failedState
        case .idle, .submitting, .accepted:
            mainState
        }
    }

    // MARK: - 主态

    private var mainState: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            headerCard
            routeCard
            if task.cargoInfo != nil || task.orderNote != nil {
                notesCard
            }
            priceCard
            acceptButton
            acceptNote
        }
    }

    /// 1. 订单号 + 服务类型 / 货物名 + 规格
    private var headerCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.sm) {
                    Text(task.requestId)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textDisabled)
                        .monospacedDigit()
                    Spacer(minLength: AppSpacing.sm)
                    Text(task.serviceType)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                }

                Text(task.cargoName)
                    .font(AppFont.title)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text(task.specText)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 2. 路线 + 顺路判定
    private var routeCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                AppKeyValueRow(
                    label: TaskDetailCopy.pickup,
                    value: task.pickupLabel,
                    symbol: AppIcon.Field.pickup
                )
                AppKeyValueRow(
                    label: TaskDetailCopy.deliver,
                    value: task.dropoffLabel,
                    symbol: AppIcon.Field.dropoff
                )
                if let windowText = task.windowText {
                    AppKeyValueRow(
                        label: TaskDetailCopy.window,
                        value: windowText,
                        symbol: AppIcon.Field.clock
                    )
                }
                // 顺路判定：绿色 valueTint 是这一行唯一的颜色信号，
                // 且同时有文字「Fits your route / Yes, +1.2 km」——
                // 颜色不单独承载语义（DESIGN-SYSTEM §1.3）。
                //
                // 只在顺路时出现：不顺路就没有接单入口，这一行的存在意义是
                // 「为什么这单匹配到你」。不顺路时它没有意义，画一行 "No"
                // 只是噪音 —— 按钮为什么是灰的，说明在按钮下方那句 note 里。
                if task.fitsRoute {
                    AppKeyValueRow(
                        label: TaskDetailCopy.fitsRoute,
                        value: fitsRouteValue,
                        symbol: AppIcon.Field.distance,
                        valueTint: AppColor.success
                    )
                }
            }
        }
    }

    /// 顺路那一行的值：`Yes, +1.2 km` / `Yes`。
    ///
    /// `detourText` 为 nil 表示服务端算不出绕行距离 —— 那时取
    /// `carry.task.fitsRoute` 本身（值就是 `Fits your route`，不带参数），
    /// **不编一个 0 km**：0 会被读成「完全顺路」，而事实是「不知道多远」。
    ///
    /// 为什么不拼 "Yes"：`carry.task.fitsRoute.yes` 的格式串是 `Yes, %@`，
    /// 传空串会得到 `Yes, `（尾部一个逗号）。而单独一个 "Yes" 没有对应 key，
    /// 硬编码英文会被 G-13 前置拦下。所以无绕行距离时直接用无参数的那句。
    private var fitsRouteValue: String {
        guard let detour = task.detourText else { return TaskDetailCopy.fitsRoute }
        return L10n.text("carry.task.fitsRoute.yes", [detour])
    }

    /// 3. 货物信息 / 订单备注（为 nil 时**整行隐藏**）
    ///
    /// 隐藏而不是显示「—」或「无」：这两项是寄件方选填的补充说明，
    /// 没有就是没有，画一个占位会让页面看起来像有内容没加载出来。
    private var notesCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if let cargoInfo = task.cargoInfo {
                    keyValueBlock(label: TaskDetailCopy.cargoInfo, value: cargoInfo)
                }
                if let orderNote = task.orderNote {
                    keyValueBlock(label: TaskDetailCopy.orderNote, value: orderNote)
                }
            }
        }
    }

    /// 4. 价格
    private var priceCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(TaskDetailCopy.senderBid)
                        .font(AppFont.subheadline)
                        .foregroundStyle(AppColor.textSecondary)
                    Spacer(minLength: AppSpacing.sm)
                    Text(bidText)
                        .font(AppFont.title)
                        .foregroundStyle(AppColor.textPrimary)
                        .monospacedDigit()
                }

                // 寄件人。电话为 nil（接单前）时不画联系入口 ——
                // 也不画「接单后可见」的占位：那是把系统约束说成功能缺失。
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(TaskDetailCopy.sender)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                    Spacer(minLength: AppSpacing.sm)
                    Text(senderText)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textPrimary)
                }

                Text(TaskDetailCopy.noExtraFees)
                    .font(AppFont.captionSmall)
                    .foregroundStyle(AppColor.textDisabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, AppSpacing.xs)
            }
        }
    }

    /// 出价。`nil` = 议价（Open Bid），不是「0 元」。
    private var bidText: String {
        task.offeredPrice?.displayString ?? TaskDetailCopy.bidNone
    }

    /// 寄件人那一行显示什么。
    ///
    /// 接单前 `senderPhone` 必为 nil（M-09-03），此时**只显示名字**，
    /// 不显示任何"接单后可见"的占位 —— 那是把系统约束说成功能缺失。
    /// 有电话时（接单后）名字与电话一起显示，中间用中黑点分隔（与订单卡同一写法）。
    private var senderText: String {
        guard let phone = task.senderPhone, !phone.isEmpty else { return task.senderName }
        return "\(task.senderName) · \(phone)"
    }

    /// 5. 底部主按钮
    ///
    /// `canAccept == false`（不顺路）时**不给接单入口** —— 但按钮仍在，
    /// 只是禁用 + 文案不变：抽掉按钮会让这一屏失去唯一动作，
    /// 用户不知道发生了什么（设计稿的主态末行是说明文字，不是另一种按钮）。
    private var acceptButton: some View {
        AppButton(
            state == .submitting ? TaskDetailCopy.acceptingA11y : TaskDetailCopy.accept,
            isLoading: state == .submitting,
            isEnabled: task.canAccept && !state.isButtonDisabled && isActionAvailable
        ) {
            onAccept()
        }
        .accessibilityLabel(
            state == .submitting ? TaskDetailCopy.acceptingA11y : TaskDetailCopy.accept
        )
    }

    /// 当前按钮下方的说明文案（T665 三态）。
    ///
    /// 优先级：仓储未落地 > 不顺路 > 正常约束说明。
    /// 系统侧没接通时，用户更需要知道「现在接不了、等等」，
    /// 而不是「这单不顺路」——后者在系统通了之后再谈才有意义。
    private var acceptNoteText: String {
        if !isActionAvailable { return TaskDetailCopy.acceptNoteUnavailable }
        if !task.canAccept { return TaskDetailCopy.acceptNoteNotOnRoute }
        return TaskDetailCopy.acceptNote
    }

    /// 6. 按钮下方那句约束说明
    private var acceptNote: some View {
        Text(acceptNoteText)
            .font(AppFont.captionSmall)
            .foregroundStyle(AppColor.textDisabled)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    // MARK: - 被抢态（独立界面，不是错误提示）

    private var takenState: some View {
        VStack(spacing: AppSpacing.lg) {
            CardContainer {
                VStack(spacing: AppSpacing.md) {
                    personIcon

                    Text(TaskDetailCopy.takenTitle)
                        .font(AppFont.headline)
                        .foregroundStyle(AppColor.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(TaskDetailCopy.takenMessage)
                        .font(AppFont.callout)
                        .foregroundStyle(AppColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    // 唯一动作是「回到可接任务」。**没有 Retry** ——
                    // 这单已经有主，重试永远不会成功。给一个必然失败的按钮
                    // 比不给更糟：用户会以为下次可能成，于是反复点。
                    AppButton(TaskDetailCopy.takenBack, style: .primary) {
                        onBackToJobs()
                    }
                    .padding(.top, AppSpacing.xs)
                }
                .frame(maxWidth: .infinity)
            }

            Text(TaskDetailCopy.takenFootnote)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textDisabled)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
    }

    /// 被抢态的插图：人像图标（设计稿 `person.fill.checkmark`）。
    ///
    /// ─────────────────────────────────────────────────────────────────
    /// 为什么不用 `EmptyStateView`
    /// ─────────────────────────────────────────────────────────────────
    /// `EmptyStateView` 的图标**由变体决定，调用方不可覆盖**
    /// （见它的 `icon` 属性注释）。三个变体分别给 tray / magnifyingglass /
    /// exclamationmark.triangle，没有一个表达「被别人抢先」：
    ///   · 放大镜读作「搜过没找到」，会把「被抢」说成「你搜错地方了」
    ///   · 警示三角读作「出故障了」，会引导用户去重试
    /// 而本卡的核心要求正是「被抢不能长得像普通错误」。
    /// 所以这一态自绘，只取 `EmptyStateView` 的排版节奏（图标→标题→说明→动作），
    /// 不复用它锁死的图标。
    ///
    /// 图标用 `AppIcon.Field.personChecked`（`person.fill.checkmark`），
    /// 与设计稿一致。Lead 2026-12-12 补了这个常量，并写明它与 `.person` 的区别：
    /// **光是人像只表示「有个人」，对勾才表示「他已完成接单动作」**。
    ///
    /// 这一态的核心信息正是「动作已经发生、发生在别人身上」，所以对勾不是装饰 ——
    /// 少了它就是「这里有个寄件人」而不是「这单已经被人接走了」。
    private var personIcon: some View {
        ZStack {
            Circle()
                .fill(AppColor.primaryContainer)
                .frame(width: AppSpacing.xxl * 2, height: AppSpacing.xxl * 2)
            Image(systemName: AppIcon.Field.personChecked)
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.primary)
        }
        // 装饰性：语义已由下方标题「Someone got there first」承载
        .accessibilityHidden(true)
    }

    // MARK: - 任务已不存在（404）

    /// 与「被抢」**同一骨架、不同文案**。
    ///
    /// 骨架相同是对的：两种情况用户要做的事一样（回列表）。
    /// 但文案里的因果必须不同 —— 这里只说「这单没了」，不说「别人接了」。
    private var goneState: some View {
        CardContainer {
            EmptyStateView(
                variant: .noMatch,
                title: TaskDetailCopy.goneTitle,
                message: TaskDetailCopy.goneMessage,
                primaryAction: EmptyAction(title: TaskDetailCopy.goneBack) {
                    onBackToJobs()
                }
            )
        }
    }

    // MARK: - 其它失败（可重试）

    /// 只有这一态给 Retry。网络/500 重试有意义，被抢重试没意义。
    private var failedState: some View {
        CardContainer {
            EmptyStateView(
                variant: .routeFailure,
                title: TaskDetailCopy.failedTitle,
                message: TaskDetailCopy.failedMessage,
                primaryAction: EmptyAction(title: TaskDetailCopy.failedRetry) {
                    onRetry()
                }
            )
        }
    }

    // MARK: - 小组件

    /// 「标签 + 多行值」的竖排块。
    ///
    /// 不用 `AppKeyValueRow`：那个是「左标签 / 右值」的单行布局，
    /// 而 cargoInfo / orderNote 的值是用户写的自由文本，可能很长。
    /// 挤在右侧单行会被 `lineLimit(1)` 截断成半句话。
    private func keyValueBlock(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(label)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
            Text(value)
                .font(AppFont.body)
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 外壳

/// C5 外壳。只套 `AppScreen` 导航骨架，视觉细节全在内容层。
public struct TaskDetailView: View {

    private let task: TaskDetail
    private let state: AcceptState
    /// 主按钮是否可用。
    ///
    /// **不是** `canAccept` 的替代：`canAccept` 说的是「这一单客观上能不能接」
    /// （顺路、状态允许），这里说的是「本 App 现在能不能真的把接单发出去」。
    /// 承运侧还没有仓储，所以生产路径传 `false` —— 页面可达、内容可读，
    /// 但按钮明确禁用，而不是可点却什么都不发生（T183 记录过那个缺陷形态）。
    private let isActionAvailable: Bool
    private let onAccept: () -> Void
    private let onRetry: () -> Void
    private let onBackToJobs: () -> Void

    public init(
        task: TaskDetail,
        state: AcceptState = .idle,
        isActionAvailable: Bool = true,
        onAccept: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        onBackToJobs: @escaping () -> Void = {}
    ) {
        self.task = task
        self.state = state
        self.isActionAvailable = isActionAvailable
        self.onAccept = onAccept
        self.onRetry = onRetry
        self.onBackToJobs = onBackToJobs
    }

    public var body: some View {
        // 标题用请求号：设计稿 `DKPage(title: "GP-2614")`，让用户在与寄件人
        // 沟通时报得出单号。副标题留空（设计稿 `subtitle: nil`）。
        AppScreen(title: task.requestId) {
            TaskDetailContent(
                task: task,
                state: state,
                isActionAvailable: isActionAvailable,
                onAccept: onAccept,
                onRetry: onRetry,
                onBackToJobs: onBackToJobs
            )
        }
    }
}

// MARK: - Previews

#Preview("C5 · 可接") {
    TaskDetailContent(task: .preview)
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

#Preview("C5 · 被抢") {
    TaskDetailContent(task: .preview, state: .takenByOther)
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

// T540：样例不再包在 `#if DEBUG` 里。
//
// 原先 `.preview` 只在 DEBUG 下存在，而 `#Preview` 宏在 Release 下仍展开
// 并引用它，导致 Release 构建失败（`TaskDetail has no member 'preview'`，
// T523 R-1）。委托的 `TaskDetailSampleData` 本就是 public 生产样例，无
// DEBUG 依赖，故直接放开条件编译，Debug 行为不变。
extension TaskDetail {
    /// Preview 用的样例。
    ///
    /// T347 起**不再自己写一份数据**，而是委托给生产样例
    /// `TaskDetailSampleData`：同一份样例在两处各写一遍，改一处忘另一处时
    /// 预览与实际页面就会不一致，而那种不一致没人会去核对。
    static let preview = TaskDetailSampleData.task(for: "GP-2614")
}

// MARK: - 样例装配（T347）
//
// 为什么需要它：`TaskDetailContent` / `TaskDetailView` 写完了（580 行），
// 但外部引用是 0 —— 没有任何入口把它推出来。要推出来就需要一个 `TaskDetail`。
//
// `#if DEBUG` 里的 `TaskDetail.preview` 用不上（不进产品路径），
// 而承运侧还没有仓储（`CarryHomeSampleData` 的注释写着「接真接口时替换」）。
// 所以这里按同一约定给一份样例：**字段与设计图 `16-task-detail.png` 一致**，
// 单号沿用顺路带现有的 `GP-2614`，这样用户从首页承运段点进来看到的是同一单。
//
// 接真接口时把这个 enum 换成 ViewModel 的输出即可，调用方不用改。
public enum TaskDetailSampleData {

    /// 按请求号取任务详情。
    ///
    /// 参数现在没有实质用途（只有一份样例），但保留参数形态：
    /// 换成真实数据源时签名不变，`HomeView` 的路由不用跟着改。
    public static func task(for requestId: String) -> TaskDetail {
        TaskDetail(
            requestId: requestId,
            cargoName: "Small parcel",
            specText: "Birthday gift · 2 kg · Medium",
            serviceType: "EXPRESS",
            pickupLabel: "Pavilion KL",
            dropoffLabel: "Mid Valley Megamall",
            pickupDistanceText: "12.4 km away",
            windowText: "Today 14:00–18:00",
            fitsRoute: true,
            detourText: "+1.2 km",
            offeredPrice: Money(cents: 1_800),
            senderName: "Siti Aminah",
            // 电话号码留 nil：样例不该出现一个能拨通的假号码。
            // 内容是层对 nil 的处理是「不显示致电按钮」。
            senderPhone: nil,
            cargoInfo: "Two boxes of books",
            orderNote: "Call before arriving"
        )
    }
}
