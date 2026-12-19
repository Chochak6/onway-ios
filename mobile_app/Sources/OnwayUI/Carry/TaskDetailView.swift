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
/// T866 玻璃重设计（对照设计 28）：内容全部改用 `AppGlassCard` / `AppGlassType` /
/// `AppGlyphView` / `AppButton(glass:)`；数据、状态机分支、全部文案与交互回调不变。
/// 拆内容层与玻璃外壳的理由与全项目一致：`ImageRenderer` 不布局 ScrollView，
/// 快照拍内容层（与 `TaskDetailGlassScreen(scrolling: false)`）。
public struct TaskDetailContent: View {

    // MARK: 依赖

    private let task: TaskDetail
    private let state: AcceptState
    /// 主按钮是否可用（接缝保留；按钮禁用判定仍读 `state.isButtonDisabled`）。
    private let isActionAvailable: Bool
    private let onAccept: () -> Void
    private let onRetry: () -> Void
    private let onBackToJobs: () -> Void

    // MARK: 初始化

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
        // 被抢 / 已不存在 / 失败三种态会**替换**整个内容区，而不是在下面加一行提示。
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

    // MARK: - 主态（设计 28：报价 → 路线 → 货描/寄件人/备注 → 接单）

    private var mainState: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            priceCard
            routeCard
            notesCard
            acceptButton
            acceptNote
        }
    }

    /// 1. 寄件方出价卡：出价 + 服务类型 + 顺路标识 + 说明。
    private var priceCard: some View {
        AppGlassCard(.glass) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(TaskDetailCopy.senderBid)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                    Spacer(minLength: AppSpacing.sm)
                    Text(task.serviceType)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink3)
                        .lineLimit(1)
                }

                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Text(bidText)
                        .appGlassType(.t22)
                        .foregroundStyle(AppGlassColor.ink)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Spacer(minLength: AppSpacing.xs)

                    if task.fitsRoute {
                        Text(TaskDetailCopy.fitsRoute)
                            .appGlassType(.t13)
                            .fontWeight(.semibold)
                            .foregroundStyle(AppGlassColor.teal)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, AppSpacing.md)
                            .frame(minHeight: AppSpacing.xxl)
                            .glassSurface(.soft, radius: AppRadius.capsule)
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(AppGlassColor.teal, lineWidth: AppStroke.hairline)
                            }
                    }
                }

                Text(TaskDetailCopy.noExtraFees)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 2. 路线卡：顺路判定 + 取件 / 送达 / 时间窗（全部保留原字段）。
    private var routeCard: some View {
        AppGlassCard(.glass) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if task.fitsRoute {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text(TaskDetailCopy.fitsRoute)
                            .appGlassType(.t15)
                            .foregroundStyle(AppGlassColor.ink2)
                        Spacer(minLength: AppSpacing.sm)
                        Text(fitsRouteValue)
                            .appGlassType(.t17)
                            .fontWeight(.medium)
                            .foregroundStyle(AppGlassColor.teal)
                            .multilineTextAlignment(.trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
                AppKeyValueRow(
                    label: TaskDetailCopy.pickup,
                    value: task.pickupLabel,
                    glass: true
                )
                AppKeyValueRow(
                    label: TaskDetailCopy.deliver,
                    value: task.dropoffLabel,
                    glass: true
                )
                if let windowText = task.windowText {
                    AppKeyValueRow(
                        label: TaskDetailCopy.window,
                        value: windowText,
                        glass: true
                    )
                }
            }
        }
    }

    /// 3. 货物 / 寄件人 / 订单备注卡（cargoInfo 与 orderNote 为 nil 时对应行隐藏）。
    private var notesCard: some View {
        AppGlassCard(.glass) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Text(TaskDetailCopy.cargoInfo)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text(task.cargoName)
                            .appGlassType(.t15)
                            .foregroundStyle(AppGlassColor.ink2)
                            .lineLimit(1)
                        Spacer(minLength: AppSpacing.sm)
                        Text(task.specText)
                            .appGlassType(.t15)
                            .foregroundStyle(AppGlassColor.ink)
                            .multilineTextAlignment(.trailing)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    if let cargoInfo = task.cargoInfo, !cargoInfo.isEmpty {
                        Text(cargoInfo)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .accessibilityElement(children: .combine)

                hairline

                AppKeyValueRow(
                    label: TaskDetailCopy.sender,
                    value: senderText,
                    glass: true
                )

                if let orderNote = task.orderNote, !orderNote.isEmpty {
                    hairline
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text(TaskDetailCopy.orderNote)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                        Text(orderNote)
                            .appGlassType(.t15)
                            .foregroundStyle(AppGlassColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppGlassColor.strip)
            .frame(height: AppStroke.hairline)
    }

    /// 出价。`nil` = 议价（Open Bid），不是「0 元」。
    private var bidText: String {
        task.offeredPrice?.displayString ?? TaskDetailCopy.bidNone
    }

    /// 顺路那一行的值：`Yes, +1.2 km` / `Yes`（无绕行距离时用无参数 copy，不编造 0 km）。
    private var fitsRouteValue: String {
        guard let detour = task.detourText else { return TaskDetailCopy.fitsRoute }
        return L10n.text("carry.task.fitsRoute.yes", [detour])
    }

    /// 寄件人：接单前 `senderPhone` 为 nil，只显示名字；不画「接单后可见」占位。
    private var senderText: String {
        guard let phone = task.senderPhone, !phone.isEmpty else { return task.senderName }
        return "\(task.senderName) · \(phone)"
    }

    /// 4. 底部主按钮 —— 玻璃主按钮；禁用仍读 `task.canAccept && !state.isButtonDisabled && isActionAvailable`。
    private var acceptButton: some View {
        AppButton(
            state == .submitting ? TaskDetailCopy.acceptingA11y : TaskDetailCopy.accept,
            style: .primary,
            isLoading: state == .submitting,
            isEnabled: task.canAccept && !state.isButtonDisabled && isActionAvailable,
            glass: true
        ) {
            onAccept()
        }
        .accessibilityLabel(
            state == .submitting ? TaskDetailCopy.acceptingA11y : TaskDetailCopy.accept
        )
    }

    /// 当前按钮下方说明（T665 三态优先级：仓储未落地 > 不顺路 > 正常约束）。
    private var acceptNoteText: String {
        if !isActionAvailable { return TaskDetailCopy.acceptNoteUnavailable }
        if !task.canAccept { return TaskDetailCopy.acceptNoteNotOnRoute }
        return TaskDetailCopy.acceptNote
    }

    private var acceptNote: some View {
        Text(acceptNoteText)
            .appGlassType(.t13)
            .foregroundStyle(AppGlassColor.ink3)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    // MARK: - 被抢态（独立界面，不是错误提示）

    private var takenState: some View {
        VStack(spacing: AppSpacing.lg) {
            AppGlassCard(.glass) {
                VStack(spacing: AppSpacing.md) {
                    personIcon

                    Text(TaskDetailCopy.takenTitle)
                        .appGlassType(.t22)
                        .foregroundStyle(AppGlassColor.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(TaskDetailCopy.takenMessage)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    // 唯一动作是「回到可接任务」。没有 Retry —— 这单已经有主。
                    AppButton(TaskDetailCopy.takenBack, style: .primary, glass: true) {
                        onBackToJobs()
                    }
                    .padding(.top, AppSpacing.xs)
                }
                .frame(maxWidth: .infinity)
            }

            Text(TaskDetailCopy.takenFootnote)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
    }

    /// 被抢态插图：`person.fill.checkmark`（语义 AppGlyph.userChecked）。
    private var personIcon: some View {
        ZStack {
            Circle()
                .fill(AppGlassColor.soft)
            AppGlyphView(.userChecked, size: 28, weight: .regular)
                .foregroundStyle(AppGlassColor.teal)
        }
        .frame(width: AppSpacing.xxl * 2, height: AppSpacing.xxl * 2)
        .accessibilityHidden(true)
    }

    // MARK: - 任务已不存在（404）/ 其它失败（可重试）

    private var goneState: some View {
        statePanel(
            glyph: .search,
            title: TaskDetailCopy.goneTitle,
            message: TaskDetailCopy.goneMessage,
            actionTitle: TaskDetailCopy.goneBack,
            action: onBackToJobs
        )
    }

    private var failedState: some View {
        statePanel(
            glyph: .warning,
            title: TaskDetailCopy.failedTitle,
            message: TaskDetailCopy.failedMessage,
            actionTitle: TaskDetailCopy.failedRetry,
            action: onRetry
        )
    }

    /// 玻璃空/异常状态面板：soft 圆托图标 + 标题/说明 + 玻璃主按钮（无旧 AppButton 非玻璃档）。
    private func statePanel(
        glyph: AppGlyph,
        title: String,
        message: String,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        AppGlassCard(.glass) {
            VStack(spacing: AppSpacing.sm) {
                ZStack {
                    Circle().fill(AppGlassColor.soft)
                    AppGlyphView(glyph, size: 28, weight: .regular)
                        .foregroundStyle(AppGlassColor.teal)
                }
                .frame(width: AppSpacing.xxl * 2, height: AppSpacing.xxl * 2)
                .accessibilityHidden(true)

                Text(title)
                    .appGlassType(.t17)
                    .foregroundStyle(AppGlassColor.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(message)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                AppButton(actionTitle, style: .primary, glass: true) {
                    action()
                }
                .padding(.top, AppSpacing.xs)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - 外壳（T866 玻璃页）

/// C5 外壳：`AppGlassCanvas` + `AppGlassPageHeader`（标题仍用请求号，与既有口径一致）
/// + 可滚动内容。推入页隐藏系统 TabBar/导航栏，返回走原生 dismiss。
public struct TaskDetailView: View {

    private let task: TaskDetail
    private let state: AcceptState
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
        TaskDetailGlassScreen(
            task: task,
            state: state,
            isActionAvailable: isActionAvailable,
            onAccept: onAccept,
            onRetry: onRetry,
            onBackToJobs: onBackToJobs,
            scrolling: true
        )
    }
}

/// 内部玻璃页面；`scrolling: false` 只供离屏快照（ImageRenderer 不布局 ScrollView）。
struct TaskDetailGlassScreen: View {

    let task: TaskDetail
    let state: AcceptState
    let isActionAvailable: Bool
    let onAccept: () -> Void
    let onRetry: () -> Void
    let onBackToJobs: () -> Void
    var scrolling: Bool = true

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topLeading) {
            AppGlassCanvas()
            if scrolling {
                ScrollView {
                    pageContent
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            } else {
                pageContent
            }
        }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        #endif
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppGlassPageHeader(
                title: task.requestId,
                backLabel: L10n.text("map.picker.back"),
                onBack: { dismiss() }
            )
            TaskDetailContent(
                task: task,
                state: state,
                isActionAvailable: isActionAvailable,
                onAccept: onAccept,
                onRetry: onRetry,
                onBackToJobs: onBackToJobs
            )
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.xs)
        .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Previews

#Preview("C5 · 可接") {
    TaskDetailContent(task: .preview)
        .padding(AppSpacing.pageHorizontal)
        .background(AppGlassCanvas())
}

#Preview("C5 · 被抢") {
    TaskDetailContent(task: .preview, state: .takenByOther)
        .padding(AppSpacing.pageHorizontal)
        .background(AppGlassCanvas())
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
