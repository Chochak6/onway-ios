import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// C5 全部可见文案。key 由 Lead 2026-12-12 预置进 catalog（25 条）。
public enum TaskDetailCopy {

    /// 页头大标题（设计 28）；任务号作为副标保留。
    public static var title: String { L10n.text("carry.task.title") }
    public static var accept: String { L10n.text("carry.task.accept") }
    public static var acceptNote: String { L10n.text("carry.task.accept.note") }

    /// 禁用理由（T665，D6/§1.6：禁用必须附文字理由，按原因分句）： 仓储未落地（`isActionAvailable == false`）与不顺路（`canAccept == false`）
    public static var acceptNoteUnavailable: String { L10n.text("carry.task.accept.note.unavailable") }
    public static var acceptNoteNotOnRoute: String { L10n.text("carry.task.accept.note.notOnRoute") }

    public static var fitsRoute: String { L10n.text("carry.task.fitsRoute") }
    public static var fitsRouteYes: String { L10n.text("carry.task.fitsRoute.yes") }

    public static var pickup: String { L10n.text("carry.task.pickup") }
    public static var deliver: String { L10n.text("carry.task.deliver") }
    public static var window: String { L10n.text("carry.task.window") }
    public static var sender: String { L10n.text("carry.task.sender") }

    public static var senderBid: String { L10n.text("carry.task.senderBid") }
    public static var bidNone: String { L10n.text("carry.task.bid.none") }
    public static var noExtraFees: String { L10n.text("carry.task.noExtraFees") }

    public static var cargoInfo: String { L10n.text("carry.task.cargoInfo") }
    public static var orderNote: String { L10n.text("carry.task.orderNote") }

    public static var takenTitle: String { L10n.text("carry.task.taken.title") }
    public static var takenMessage: String { L10n.text("carry.task.taken.message") }
    public static var takenBack: String { L10n.text("carry.task.taken.back") }
    public static var takenFootnote: String { L10n.text("carry.task.taken.footnote") }

    public static var goneTitle: String { L10n.text("carry.task.gone.title") }
    public static var goneMessage: String { L10n.text("carry.task.gone.message") }
    public static var goneBack: String { L10n.text("carry.task.gone.back") }

    public static var failedTitle: String { L10n.text("carry.task.failed.title") }
    public static var failedMessage: String { L10n.text("carry.task.failed.message") }
    public static var failedRetry: String { L10n.text("carry.task.failed.retry") }

    /// 接单中的读屏文案。按钮没有文字变化时，读屏用户听不出正在提交。
    public static var acceptingA11y: String { L10n.text("a11y.task.accepting") }

    /// T968：顺路距离展示（设计 28「是，0.8 公里」）：去掉「+」前缀，单位走 L10n
    /// （zh `公里` / en `km`）；数字与单位之间保留一个空格。
    static func distanceText(_ raw: String) -> String {
        var number = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if number.hasPrefix("+") { number.removeFirst() }
        number = number
            .replacingOccurrences(of: "km", with: "")
            .trimmingCharacters(in: .whitespaces)
        return "\(number) \(L10n.text("carry.unit.km"))"
    }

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
    public static let forbiddenIdentityPhrases: [String] = [
        "切换身份", "切换模式", "当前身份", "当前模式",
        "你好承运方", "你好，承运方", "承运方",
    ]
}

// MARK: - 内容层（可离屏渲染）

/// C5 的全部视觉内容。**不含任何导航或滚动容器。**
public struct TaskDetailContent: View {

    // MARK: 依赖

    private let task: TaskDetail
    private let state: AcceptState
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

    private var priceCard: some View {
        AppGlassCard(.glass) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(TaskDetailCopy.senderBid)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)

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

    private var bidText: String {
        task.offeredPrice?.displayString ?? TaskDetailCopy.bidNone
    }

    private var fitsRouteValue: String {
        guard let detour = task.detourText else { return TaskDetailCopy.fitsRoute }
        return L10n.text("carry.task.fitsRoute.yes", [TaskDetailCopy.distanceText(detour)])
    }

    private var senderText: String {
        guard let phone = task.senderPhone, !phone.isEmpty else { return task.senderName }
        return "\(task.senderName) · \(phone)"
    }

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
        // T1011（用户指令）：不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，不自绘圆钮。
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .modifier(HidesTabBarOnPush())
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppGlassPageHeader(
                title: TaskDetailCopy.title,
                subtitle: task.requestId,
                backLabel: L10n.text("map.picker.back"),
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

extension TaskDetail {
    /// Preview 用的样例。
    static let preview = TaskDetailSampleData.task(for: "GP-2614")
}

// MARK: - 样例装配（T347）
public enum TaskDetailSampleData {

    /// 按请求号取任务详情。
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
            detourText: "0.8 km",
            offeredPrice: Money(cents: 1_800),
            senderName: "Siti Aminah",
            senderPhone: nil,
            cargoInfo: "Two boxes of books",
            orderNote: "Call before arriving"
        )
    }
}
