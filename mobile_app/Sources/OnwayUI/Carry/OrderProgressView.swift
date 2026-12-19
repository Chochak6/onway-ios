// OnwayUI —— C8 任务进度（M-10-01 ~ M-10-07）
//
// 承运方主流程：接下任务之后，把订单一路推到 DELIVERED。
//
// ═══════════════════════════════════════════════════════════════════════════
// 设计稿里唯一一句硬约束（C8ProgressScreen.swift 开头的注释）
// ═══════════════════════════════════════════════════════════════════════════
//
//   「按钮不是并列的三个，是**当前状态下一步的那一个**。做成一排会点错。」
//
//   为什么是硬的：状态只能前进、不能撤销（设计稿原文
//   `Status can only move forward. You cannot undo this.`）。
//   三个并列按钮里点错了没有回退路径 —— 用户会把「已取件」当成「已送达」点下去。
//
//   所以这一页**永远只有一个推进按钮**，文案与目标状态都由当前 `status` 算出来：
//
//     ACCEPTED   → I have picked up the parcel → PICKED_UP
//     PICKED_UP  → I am on the way            → IN_TRANSIT
//     IN_TRANSIT → I have delivered it         → DELIVERED
//     DELIVERED  → 没有按钮，换成 Job complete 卡
//
// ─────────────────────────────────────────────────────────────────
// 为什么推进前要在本地调 OrderStateMachine.validate
// ─────────────────────────────────────────────────────────────────
//
//   服务端会再查一遍（06-order-status.md：非法流转返回 409），但本地预检
//   能拦住「明显非法」的点击，不必让用户等一个来回再被打回。
//   更实际的作用是：**把「什么算合法」这件事留在 Domain 一处**，
//   页面不自己写 `switch` 判断「这个能不能推到那个」——那会变成第二份状态机，
//   两份迟早不一致。
//
//   预检失败时不做任何状态变更，只回调 `onInvalidAdvance` 让上层去刷新。
//   **不猜**「应该推到哪」：按钮文案是从 status 算出来的，预检失败说明
//   两者已经不一致（并发推进、上层 bug），此时任何猜测都是错的目标。
//
// ─────────────────────────────────────────────────────────────────
// 拆两层
// ─────────────────────────────────────────────────────────────────
//
//   `OrderProgressContent` —— 无状态内容层，可离屏渲染（快照拍这一层）
//   `OrderProgressView`    —— 外壳，套 AppScreen（body 是 ScrollView，
//                             ImageRenderer 不布局 scroll content，快照拍它会得到空图）
//
// 文案全部走 L10n 真源，本文件不写字面量（G-13）。需要的 key 见 `OrderProgressCopy`。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案

/// C8 页面全部可见文案。全部走 L10n 真源。
///
/// 本卡**不改 L10n 文件**：L10n 是单一共享资源，多张卡同时改会互相占用。
/// key 由 Lead 统一加，加完这里自然生效（缺 key 时 `L10n.text` 返回 key 原文）。
public enum OrderProgressCopy {

    /// 页面大标题：`Active job`。
    public static var title: String { L10n.text("carry.progress.title") }

    // MARK: 状态标题

    /// 各状态的标题。
    ///
    /// 六态都给了 key，即使本页只会出现中间四态 —— 状态卡是这一页的
    /// 视觉主语，缺一个 key 就会在某个状态下显示成 `carry.progress.status.cancelled`
    /// 这种原文，比不显示更糟。
    public static func statusTitle(_ status: OrderStatus) -> String {
        switch status {
        case .pending:   return L10n.text("carry.progress.status.pending")
        case .accepted:  return L10n.text("carry.progress.status.accepted")
        case .pickedUp:  return L10n.text("carry.progress.status.pickedUp")
        case .inTransit: return L10n.text("carry.progress.status.inTransit")
        case .delivered: return L10n.text("carry.progress.status.delivered")
        case .cancelled: return L10n.text("carry.progress.status.cancelled")
        }
    }

    // MARK: 状态 hint（设计稿：hint 随状态变）

    /// `Head to %@ to collect` —— 目的地是取件点。
    public static var hintPickup: String { L10n.text("carry.progress.hint.pickup") }
    /// `Deliver to %@` —— 目的地是送达点。
    public static var hintDeliver: String { L10n.text("carry.progress.hint.deliver") }
    /// `Arriving today, %@` —— 预计到达时刻。
    public static var hintArriving: String { L10n.text("carry.progress.hint.arriving") }
    /// `Delivered` —— 已经完成。
    public static var hintDelivered: String { L10n.text("carry.progress.hint.delivered") }

    // MARK: 收送信息卡

    public static var pickupLabel: String { L10n.text("carry.progress.pickup") }
    public static var dropoffLabel: String { L10n.text("carry.progress.dropoff") }
    public static var parcelLabel: String { L10n.text("carry.progress.parcel") }
    public static var collectCashLabel: String { L10n.text("carry.progress.collectCash") }

    // MARK: 寄件人卡

    /// 寄件人身份副标题，如 `Sender`（星级是数据，不在这里拼）。
    public static var senderRole: String { L10n.text("carry.progress.senderRole") }
    /// `Call` —— 行尾的电话入口。
    public static var call: String { L10n.text("carry.progress.call") }

    // MARK: 下一步卡

    /// 按钮上方的小标签：`NEXT UPDATE`。
    public static var nextStep: String { L10n.text("carry.progress.nextStep") }

    /// 三个推进按钮。**文案是「我做了什么」，不是状态名** ——
    /// 承运方点按钮时说的是自己刚做了什么事，写状态名（`PICKED_UP`）
    /// 会让他先翻译一遍。
    public static var advancePickup: String { L10n.text("carry.progress.advance.pickup") }
    public static var advanceOnTheWay: String { L10n.text("carry.progress.advance.onTheWay") }
    public static var advanceDelivered: String { L10n.text("carry.progress.advance.delivered") }

    /// 推进失败提示（T591）：装配层在 catch 里回填，内容层只画横幅。
    public static var advanceFailed: String { L10n.text("carry.progress.advance.failed") }

    /// 推进禁用原因（T665，D7/§1.6）：`isActionAvailable == false` 时显示在按钮下方。
    /// 口径（待产品确认）：先按卡面「即将上线」类写法，**不编造开放时间**；
    /// 产品定稿后只换这一句文案的值，不改结构。
    public static var advanceUnavailable: String { L10n.text("carry.progress.advance.unavailable") }

    /// `Status can only move forward. You cannot undo this.`
    ///
    /// 这句话不是装饰：它是「为什么只有一个按钮」的解释，必须常驻在按钮下方。
    public static var forwardOnly: String { L10n.text("carry.progress.forwardOnly") }

    // MARK: 完成卡

    public static var jobComplete: String { L10n.text("carry.progress.complete.title") }
    /// `Collect %@ in cash from the sender.` —— 金额由调用方格式化后传入。
    public static var completeMessage: String { L10n.text("carry.progress.complete.message") }
}

// MARK: - 数据

/// 这一页需要的订单信息。
///
/// 为什么不直接用 `OrderSummary`：那个没有「取件点 / 送达点 / 寄件人」这些
/// 承运方在履约现场真正要看的东西。用专门的展示模型，
/// 让「这一页需要什么」在类型上就看得出来。
public struct OrderProgressJob: Equatable, Sendable {
    /// 订单号，如 `GP-2614`。放在页面副标题。
    public let orderNumber: String
    /// 当前状态。**页面上的一切都由它派生**：状态标题、hint、按钮文案、有无按钮。
    public let status: OrderStatus
    /// 取件点。
    public let pickup: String
    /// 送达点。
    public let dropoff: String
    /// 包裹摘要，如 `Birthday gift · 2 kg`。
    public let parcel: String
    /// 到付现金。`Money` 而不是 String —— 金额一律走整数分（项目铁律）。
    ///
    /// 可空：不是所有单都到付。为空时信息卡**不显示这一行**，
    /// 而不是显示 `RM 0.00` —— 「这单不用收钱」和「金额读不到」是两件事。
    public let collectCash: Money?
    /// 寄件人姓名。
    public let senderName: String
    /// 寄件人副标题（星级等），如 `Sender · 4.9 ★`。
    public let senderDetail: String
    /// 寄件人电话（T594）。只有已接单后由服务端下发（与 `CarrierBrief.phone`
    /// 同口径）；nil 时内容层不渲染「Call」行——画一个点了没反应的按钮比没有更糟。
    public let senderPhone: String?
    /// 预计到达时刻，如 `15:40`。只有 `IN_TRANSIT` 的 hint 用得上。
    public let arrivalText: String?

    public init(
        orderNumber: String,
        status: OrderStatus,
        pickup: String,
        dropoff: String,
        parcel: String,
        collectCash: Money?,
        senderName: String,
        senderDetail: String,
        senderPhone: String? = nil,
        arrivalText: String? = nil
    ) {
        self.orderNumber = orderNumber
        self.status = status
        self.pickup = pickup
        self.dropoff = dropoff
        self.parcel = parcel
        self.collectCash = collectCash
        self.senderName = senderName
        self.senderDetail = senderDetail
        self.senderPhone = senderPhone
        self.arrivalText = arrivalText
    }
}

// MARK: - 状态 → 下一步
//
// 这一段**只做映射，不做判断**。合不合法由 `OrderStateMachine` 说了算
// （见 `advance(to:)`），这里回答的是「承运方接下来该干的那件事是什么」。
// 两者分开：映射错了是产品问题，判断错了是状态机问题，混在一起查不出来。

/// 承运方主流程的下一步。终态、以及「还没接单」都返回 nil。
private func nextStep(for status: OrderStatus) -> OrderStatus? {
    switch status {
    case .accepted:  return .pickedUp
    case .pickedUp:  return .inTransit
    case .inTransit: return .delivered
    case .pending, .delivered, .cancelled: return nil
    }
}

/// 下一步按钮的文案。与 `nextStep(for:)` 一一对应。
private func advanceTitle(for status: OrderStatus) -> String? {
    switch status {
    case .accepted:  return OrderProgressCopy.advancePickup
    case .pickedUp:  return OrderProgressCopy.advanceOnTheWay
    case .inTransit: return OrderProgressCopy.advanceDelivered
    case .pending, .delivered, .cancelled: return nil
    }
}

// MARK: - 内容层

/// C8 的内容层。无状态，可离屏渲染（快照拍内容层或 `OrderProgressGlassScreen(scrolling: false)`）。
///
/// T866 玻璃重设计（对照设计 29）：状态卡（大状态 + 4 个玻璃进度节点）、下一步卡、
/// 详情/致电/收现金卡、底部 forwardOnly 说明 + 唯一玻璃推进按钮。
/// 状态机预检、按钮禁用条件、全部数据字段与 L10n 文案不变。
public struct OrderProgressContent: View {

    private let job: OrderProgressJob
    private let isActionAvailable: Bool
    private let onAdvance: (OrderStatus) -> Void
    private let onInvalidAdvance: () -> Void
    private let onCall: (String) -> Void
    private let errorMessage: String?

    public init(
        job: OrderProgressJob,
        isActionAvailable: Bool = true,
        onAdvance: @escaping (OrderStatus) -> Void = { _ in },
        onInvalidAdvance: @escaping () -> Void = {},
        onCall: @escaping (String) -> Void = { _ in },
        errorMessage: String? = nil
    ) {
        self.job = job
        self.isActionAvailable = isActionAvailable
        self.onAdvance = onAdvance
        self.onInvalidAdvance = onInvalidAdvance
        self.onCall = onCall
        self.errorMessage = errorMessage
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            statusCard

            errorBanner

            if let next = nextStep(for: job.status), let title = advanceTitle(for: job.status) {
                nextStepCard
                detailsCard
                advanceBlock(target: next, title: title)
            } else if job.status == .delivered {
                detailsCard
                completeCard
            } else {
                // PENDING / CANCELLED：还没接单或被取消，没有可推进的动作 ——
                // 不画推进按钮（旧口径保留）；详情字段仍完整展示。
                detailsCard
            }
        }
    }

    // MARK: 推进失败横幅（T591）

    @ViewBuilder
    private var errorBanner: some View {
        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: AppSpacing.xs) {
                AppGlyphView(.warning, size: 15, weight: .regular)
                    .foregroundStyle(AppGlassColor.danger)
                    .accessibilityHidden(true)
                Text(errorMessage)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink)
                Spacer(minLength: 0)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(.glass, radius: AppGlassRadius.field)
            .overlay {
                RoundedRectangle(cornerRadius: AppGlassRadius.field, style: .continuous)
                    .strokeBorder(AppGlassColor.danger, lineWidth: AppGlassControlMetrics.errorBorderWidth)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: 当前状态（设计 29 · 状态 + 4 节点进度）

    private var statusCard: some View {
        AppGlassCard(.glass) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    AppGlyphView(statusGlyph(for: job.status), size: 20, weight: .semibold)
                        .foregroundStyle(AppGlassColor.teal)
                        .accessibilityHidden(true)
                    Text(OrderProgressCopy.statusTitle(job.status))
                        .appGlassType(.t22)
                        .foregroundStyle(AppGlassColor.teal)
                    Spacer(minLength: AppSpacing.xs)
                }

                // 仅 PENDING / CANCELLED：没有「下一步」卡时，hint 留在状态卡里，
                // 不让既有提示信息丢失（有下一步卡时 hint 是那张卡的大标题，不重复画）。
                if !hintText.isEmpty,
                   hintText != OrderProgressCopy.statusTitle(job.status),
                   nextStep(for: job.status) == nil,
                   job.status != .delivered {
                    Text(hintText)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                hairline

                progressNodes
            }
        }
    }

    /// 4 个进度节点（设计 29 的四列圆点 + 标签）。文案只复用现有状态标题，不新增 L10n key。
    private var progressNodes: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(progressMilestones.enumerated()), id: \.offset) { index, label in
                VStack(spacing: AppSpacing.xs) {
                    Circle()
                        .fill(index < progressCount ? AppGlassColor.teal : AppGlassColor.strip)
                        .frame(width: AppSpacing.sm + 2, height: AppSpacing.sm + 2)
                        .accessibilityHidden(true)
                    Text(label)
                        .appGlassType(.t11)
                        .foregroundStyle(index < progressCount ? AppGlassColor.ink2 : AppGlassColor.ink3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var progressMilestones: [String] {
        [
            OrderProgressCopy.statusTitle(.accepted),
            OrderProgressCopy.statusTitle(.pickedUp),
            OrderProgressCopy.statusTitle(.inTransit),
            OrderProgressCopy.statusTitle(.delivered),
        ]
    }

    /// 已点亮节点数：ACCEPTED=1 / PICKED_UP=2 / IN_TRANSIT=3 / DELIVERED=4；
    /// PENDING、CANCELLED 均未达里程碑 = 0。
    private var progressCount: Int {
        switch job.status {
        case .pending, .cancelled: return 0
        case .accepted: return 1
        case .pickedUp: return 2
        case .inTransit: return 3
        case .delivered: return 4
        }
    }

    private func statusGlyph(for status: OrderStatus) -> AppGlyph {
        switch status {
        case .pending: return .clock
        case .accepted: return .check
        case .pickedUp: return .parcel
        case .inTransit: return .truck
        case .delivered: return .checkCircle
        case .cancelled: return .close
        }
    }

    /// hint 随状态变；文案里的地址/时刻用 `String(format:)` 填，不拼字符串。
    private var hintText: String {
        switch job.status {
        case .accepted:
            return String(format: OrderProgressCopy.hintPickup, job.pickup)
        case .pickedUp:
            return String(format: OrderProgressCopy.hintDeliver, job.dropoff)
        case .inTransit:
            guard let arrival = job.arrivalText else {
                return String(format: OrderProgressCopy.hintDeliver, job.dropoff)
            }
            return String(format: OrderProgressCopy.hintArriving, arrival)
        case .delivered:
            return OrderProgressCopy.hintDelivered
        case .pending, .cancelled:
            return String(format: OrderProgressCopy.hintDeliver, job.dropoff)
        }
    }

    // MARK: 下一步卡（设计 29 · 下一步 + hint + 寄件人）

    private var nextStepCard: some View {
        AppGlassCard(.glass) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(OrderProgressCopy.nextStep)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)

                Text(hintText)
                    .appGlassType(.t22)
                    .foregroundStyle(AppGlassColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                hairline
                    .padding(.vertical, AppSpacing.xs)

                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(OrderProgressCopy.senderRole)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink2)
                    Spacer(minLength: AppSpacing.sm)
                    VStack(alignment: .trailing, spacing: AppSpacing.xs) {
                        Text(job.senderName)
                            .appGlassType(.t17)
                            .foregroundStyle(AppGlassColor.ink)
                            .multilineTextAlignment(.trailing)
                        Text(job.senderDetail)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// 详情卡：取件 / 送达 / 包裹 / 致电（有号才渲染） / 收现金（有到付才渲染）。
    private var detailsCard: some View {
        AppGlassCard(.glass) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                AppKeyValueRow(
                    label: OrderProgressCopy.pickupLabel,
                    value: job.pickup,
                    glass: true
                )
                AppKeyValueRow(
                    label: OrderProgressCopy.dropoffLabel,
                    value: job.dropoff,
                    glass: true
                )
                AppKeyValueRow(
                    label: OrderProgressCopy.parcelLabel,
                    value: job.parcel,
                    glass: true
                )

                // 电话只在已接单后由服务端下发；没有号码时不画按钮（死按钮禁令保留）。
                if let phone = job.senderPhone, !phone.isEmpty {
                    AppPlainButton(action: { onCall(phone) }) {
                        HStack(spacing: AppSpacing.xs) {
                            AppGlyphView(.phone, size: 15, weight: .medium)
                                .foregroundStyle(AppGlassColor.teal)
                                .accessibilityHidden(true)
                            Text(OrderProgressCopy.call)
                                .appGlassType(.t15)
                                .fontWeight(.medium)
                                .foregroundStyle(AppGlassColor.teal)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: AppTouchTarget.minimum)
                        .glassSurface(.soft, radius: AppRadius.capsule)
                        .contentShape(Capsule())
                    }
                }

                if let cash = job.collectCash {
                    hairline
                    AppKeyValueRow(
                        label: OrderProgressCopy.collectCashLabel,
                        value: cash.displayString,
                        valueTint: AppGlassColor.teal,
                        glass: true
                    )
                }
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppGlassColor.strip)
            .frame(height: AppStroke.hairline)
    }

    // MARK: 唯一的下一步（设计 29 · 底部说明 + 主按钮）

    private func advanceBlock(target: OrderStatus, title: String) -> some View {
        VStack(spacing: AppSpacing.sm) {
            Text(OrderProgressCopy.forwardOnly)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)

            AppButton(title, style: .primary, isEnabled: isActionAvailable, glass: true) {
                advance(to: target)
            }

            // 禁用必须附理由：不可用时在按钮下方补原因，不只靠灰按钮。
            if !isActionAvailable {
                Text(OrderProgressCopy.advanceUnavailable)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, AppSpacing.xs)
    }

    /// 本地预检后再回调；不吞错（预检失败走 onInvalidAdvance，让上层刷新）。
    private func advance(to target: OrderStatus) {
        do {
            try OrderStateMachine.validate(from: job.status, to: target)
            onAdvance(target)
        } catch {
            onInvalidAdvance()
        }
    }

    // MARK: 完成（玻璃完成卡；到付金额由数据决定）

    private var completeCard: some View {
        AppGlassCard(.glass) {
            VStack(spacing: AppSpacing.sm) {
                ZStack {
                    Circle().fill(AppGlassColor.soft)
                    AppGlyphView(.checkCircle, size: 28, weight: .regular)
                        .foregroundStyle(AppGlassColor.ok)
                }
                .frame(width: AppSpacing.xxl * 2, height: AppSpacing.xxl * 2)
                .accessibilityHidden(true)

                Text(OrderProgressCopy.jobComplete)
                    .appGlassType(.t22)
                    .foregroundStyle(AppGlassColor.ink)

                Text(completeMessage)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var completeMessage: String {
        guard let cash = job.collectCash else {
            return OrderProgressCopy.jobComplete
        }
        return String(format: OrderProgressCopy.completeMessage, cash.displayString)
    }
}

// MARK: - 外壳（T866 玻璃页）

/// C8 页面外壳：`AppGlassCanvas` + `AppGlassPageHeader`（标题/副标题仍为 title/orderNumber）。
/// 推入页隐藏系统导航栏与 TabBar；返回走原生 dismiss。
public struct OrderProgressView: View {

    private let job: OrderProgressJob
    private let isActionAvailable: Bool
    private let onAdvance: (OrderStatus) -> Void
    private let onInvalidAdvance: () -> Void
    private let onCall: (String) -> Void
    private let errorMessage: String?

    public init(
        job: OrderProgressJob,
        isActionAvailable: Bool = true,
        onAdvance: @escaping (OrderStatus) -> Void = { _ in },
        onInvalidAdvance: @escaping () -> Void = {},
        onCall: @escaping (String) -> Void = { _ in },
        errorMessage: String? = nil
    ) {
        self.job = job
        self.isActionAvailable = isActionAvailable
        self.onAdvance = onAdvance
        self.onInvalidAdvance = onInvalidAdvance
        self.onCall = onCall
        self.errorMessage = errorMessage
    }

    public var body: some View {
        OrderProgressGlassScreen(
            job: job,
            isActionAvailable: isActionAvailable,
            onAdvance: onAdvance,
            onInvalidAdvance: onInvalidAdvance,
            onCall: onCall,
            errorMessage: errorMessage,
            scrolling: true
        )
    }
}

/// 内部玻璃页面；`scrolling: false` 只供离屏快照（ImageRenderer 不布局 ScrollView）。
struct OrderProgressGlassScreen: View {

    let job: OrderProgressJob
    let isActionAvailable: Bool
    let onAdvance: (OrderStatus) -> Void
    let onInvalidAdvance: () -> Void
    let onCall: (String) -> Void
    let errorMessage: String?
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
                title: OrderProgressCopy.title,
                subtitle: job.orderNumber,
                backLabel: L10n.text("map.picker.back"),
                onBack: { dismiss() }
            )
            OrderProgressContent(
                job: job,
                isActionAvailable: isActionAvailable,
                onAdvance: onAdvance,
                onInvalidAdvance: onInvalidAdvance,
                onCall: onCall,
                errorMessage: errorMessage
            )
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.xs)
        .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 样例装配（T347）
//
// `OrderProgressJob` 外部引用为 0 的原因与 `TaskDetailContent` 相同：
// 内容层与页面壳都写好了，缺一个入口把它推出来。
//
// 数据与 `CarryHomeSampleData.activeJob` 对齐（同一单 GP-2614、同一状态
// `inTransit`、同一对起终点）—— 用户在首页看到的「Active job」和点进去的
// 这一页必须是同一件事，否则点进去会像换了一单。
public enum OrderProgressSampleData {

    /// 按单号取进行中的任务。
    ///
    /// 保留参数形态：换真实数据源时签名不变，`HomeView` 的路由不用改。
    public static func job(for orderNumber: String) -> OrderProgressJob {
        OrderProgressJob(
            orderNumber: orderNumber,
            status: .inTransit,
            pickup: "Pavilion KL",
            dropoff: "Mid Valley Megamall",
            parcel: "Birthday gift · 2 kg",
            collectCash: Money(cents: 1_800),
            senderName: "Siti Aminah",
            senderDetail: "Sender · 4.9 ★",
            // 演示号：与详情页 `CarrierBrief.phone` 样例同口径（`01112345678`），
            // 非真实号码。真实链路由后端下发，未接单时为 nil（见 `senderPhone` 注释）。
            senderPhone: "01112345678",
            arrivalText: "15:40"
        )
    }
}
