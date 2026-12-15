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

/// C8 的内容层。无状态，可离屏渲染（快照拍这一层）。
public struct OrderProgressContent: View {

    private let job: OrderProgressJob
    /// 推进按钮是否可用。
    ///
    /// 与 `onAdvance` 分开：`onAdvance` 表达「点了要做什么」，这个表达
    /// 「现在能不能点」。状态推进要落库而状态机还没后端，生产路径传 `false` ——
    /// 页面可达、信息可读，但按钮明确禁用，不给「点了以为已送达」的空回调。
    private let isActionAvailable: Bool
    private let onAdvance: (OrderStatus) -> Void
    private let onInvalidAdvance: () -> Void
    private let onCall: (String) -> Void
    /// 推进失败提示（T591）：装配层回填，非 nil 时在按钮卡上方留页展示
    /// 错误横幅（照 `CarryRestrictionsView` 的 errorBanner 先例）。
    /// 内容层不持有「失败了」这件事本身——它只画出来，状态仍不变、
    /// 按钮仍可再点（留页可重试）。
    private let errorMessage: String?

    /// - Parameters:
    ///   - job: 订单信息与当前状态。
    ///   - onAdvance: 本地预检**通过**后回调，参数是目标状态。上层负责真正发请求。
    ///   - onInvalidAdvance: 预检失败时回调。默认什么都不做——
    ///     这一页不改状态，刷新是上层的事。
    ///   - onCall: 点「Call」，参数是寄件人电话号。无号时内容层不渲染该行。
    ///   - errorMessage: 推进失败文案（T591）。nil = 不显示横幅。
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
            infoCard
            senderCard

            errorBanner

            if let next = nextStep(for: job.status), let title = advanceTitle(for: job.status) {
                nextStepCard(target: next, title: title)
            } else if job.status == .delivered {
                completeCard
            }
            // 其余情况（PENDING / CANCELLED）不画第 4 张卡：
            // 这一页是「履约推进」，还没接单或被取消的单没有可推进的动作。
            // 加一个灰按钮比不显示更糟——用户会一直点它。
        }
    }

    // MARK: 推进失败横幅（T591）

    /// 失败横幅。照 `CarryRestrictionsView.errorBanner` 同款：
    /// dangerBg 底 + danger 三角图标 + 正文色文字，非 nil 才渲染，
    /// nil 时整块不存在（不是画一条空横幅）。
    @ViewBuilder
    private var errorBanner: some View {
        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(AppColor.danger)
                Text(errorMessage)
                    .font(AppFont.callout)
                    .foregroundStyle(AppColor.textPrimary)
                Spacer()
            }
            .padding(AppSpacing.md)
            .background(AppColor.dangerBg, in: RoundedRectangle(cornerRadius: AppRadius.card))
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: 当前状态

    private var statusCard: some View {
        CardContainer {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: AppIcon.symbol(for: job.status))
                    .font(AppFont.title)
                    .foregroundStyle(AppColor.primary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(OrderProgressCopy.statusTitle(job.status))
                        .font(AppFont.title)
                        .foregroundStyle(AppColor.textPrimary)

                    // hint 与状态标题相同时**不画第二行**。
                    //
                    // 只有 DELIVERED 会撞上：标题是 `Delivered`，设计稿的 hint
                    // 也写 `Delivered`（C8ProgressScreen.swift 的 `hint` 分支）。
                    // 那是 mockup 的疏漏 —— 同一张卡上两行一模一样的字，
                    // 读起来像渲染了两次，而不是信息。
                    //
                    // 用「相等就不画」而不是给 DELIVERED 单独 return ""：
                    // 后者是把一个渲染规则写进内容函数，将来某个状态的文案
                    // 又撞上时还得再改一次。
                    if !hintText.isEmpty, hintText != OrderProgressCopy.statusTitle(job.status) {
                        Text(hintText)
                            .font(AppFont.subheadline)
                            .foregroundStyle(AppColor.textSecondary)
                    }
                }

                Spacer(minLength: AppSpacing.xs)
            }
        }
    }

    /// hint 随状态变。文案里的地址/时刻用 `String(format:)` 填，
    /// 不拼字符串 —— 不同语言的语序不同。
    private var hintText: String {
        switch job.status {
        case .accepted:
            return String(format: OrderProgressCopy.hintPickup, job.pickup)
        case .pickedUp:
            return String(format: OrderProgressCopy.hintDeliver, job.dropoff)
        case .inTransit:
            // 没有 ETA 时退回「送达至 X」：宁可少一个时间，
            // 也不能显示 `Arriving today, ` 这种尾巴上挂个逗号的句子。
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

    // MARK: 收送信息

    private var infoCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                AppKeyValueRow(
                    label: OrderProgressCopy.pickupLabel,
                    value: job.pickup,
                    symbol: AppIcon.Field.pickup
                )
                AppKeyValueRow(
                    label: OrderProgressCopy.dropoffLabel,
                    value: job.dropoff,
                    symbol: AppIcon.Field.dropoff
                )
                AppKeyValueRow(
                    label: OrderProgressCopy.parcelLabel,
                    value: job.parcel,
                    symbol: AppIcon.Field.parcel
                )

                if let cash = job.collectCash {
                    hairline
                    AppKeyValueRow(
                        label: OrderProgressCopy.collectCashLabel,
                        value: cash.displayString,
                        symbol: AppIcon.Field.money,
                        valueTint: AppColor.primary
                    )
                }
            }
        }
    }

    /// 1pt 分隔线。
    ///
    /// 用 `AppStroke.hairline` 而不是 `Divider()`：`Divider` 的粗细由系统定，
    /// 深浅色下不一致；项目此前没有描边 token，这里是第一个用它的地方。
    private var hairline: some View {
        Rectangle()
            .fill(AppColor.outline)
            .frame(height: AppStroke.hairline)
    }

    // MARK: 寄件人

    private var senderCard: some View {
        CardContainer(isInteractive: true) {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: AppIcon.Field.person)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(job.senderName)
                        .font(AppFont.body.weight(.medium))
                        .foregroundStyle(AppColor.textPrimary)
                    Text(job.senderDetail)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                }

                Spacer(minLength: AppSpacing.xs)

                // 电话只在已接单后由服务端下发（`CarrierBrief.phone` 同口径）。
                // 没有号码时**不画按钮** —— 画一个点了没反应的「Call」比没有更糟（死按钮）。
                if let phone = job.senderPhone, !phone.isEmpty {
                    // 与 C4 的「Change」同一取舍：不用 `AppButton(.text)`，
                    // 那会把行内小字撑成一个视觉上的主按钮。
                    // G-14 禁的是裸 `Button(` 构造，不是禁「可点的文字」。
                    Text(OrderProgressCopy.call)
                        .font(AppFont.caption.weight(.medium))
                        .foregroundStyle(AppColor.primary)
                        .frame(minHeight: AppTouchTarget.minimum)
                        .contentShape(Rectangle())
                        .onTapGesture { onCall(phone) }
                        .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    // MARK: 唯一的下一步

    /// 下一步卡。**这一页只有这一个推进按钮**，见文件头的设计约束。
    private func nextStepCard(target: OrderStatus, title: String) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(OrderProgressCopy.nextStep)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)

                AppButton(title, style: .primary, isEnabled: isActionAvailable) {
                    advance(to: target)
                }

                // 禁用必须附理由（§1.6）：不可用时在按钮下方补一句原因，
                // 不只靠灰掉的按钮让用户猜。可用时整行不渲染，基线不变。
                if !isActionAvailable {
                    Text(OrderProgressCopy.advanceUnavailable)
                        .font(AppFont.captionSmall)
                        .foregroundStyle(AppColor.textDisabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.info)
                        .font(AppFont.captionSmall)
                        .foregroundStyle(AppColor.textDisabled)
                        .accessibilityHidden(true)
                    Text(OrderProgressCopy.forwardOnly)
                        .font(AppFont.captionSmall)
                        .foregroundStyle(AppColor.textDisabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// 本地预检后再回调。
    ///
    /// 不吞错：预检失败走 `onInvalidAdvance`，让上层刷新。
    /// 这里**不弹任何提示** —— 这一层没有错误展示的位置，也不该自己造一个。
    private func advance(to target: OrderStatus) {
        do {
            try OrderStateMachine.validate(from: job.status, to: target)
            onAdvance(target)
        } catch {
            onInvalidAdvance()
        }
    }

    // MARK: 完成

    private var completeCard: some View {
        CardContainer {
            VStack(spacing: AppSpacing.sm) {
                Image(systemName: AppIcon.symbol(for: .delivered))
                    .font(AppFont.titleLarge)
                    .foregroundStyle(AppColor.success)
                    .accessibilityHidden(true)

                Text(OrderProgressCopy.jobComplete)
                    .font(AppFont.headline)
                    .foregroundStyle(AppColor.textPrimary)

                Text(completeMessage)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// 完成卡的一句话。到付金额由数据决定，句子由 L10n 决定。
    private var completeMessage: String {
        guard let cash = job.collectCash else {
            // 没有到付金额：不拼「收 RM 0.00」。
            return OrderProgressCopy.jobComplete
        }
        return String(format: OrderProgressCopy.completeMessage, cash.displayString)
    }
}

// MARK: - 外壳

/// C8 页面外壳。套 `AppScreen` 提供大标题与返回。
///
/// 副标题是订单号 —— 承运方同一时间可能只跑一单，但订单号是他对账时
/// 唯一能报出来的标识，不放副标题就得进详情页才看得到。
public struct OrderProgressView: View {

    private let job: OrderProgressJob
    /// 透传给内容层，见 `OrderProgressContent.isActionAvailable`。
    private let isActionAvailable: Bool
    private let onAdvance: (OrderStatus) -> Void
    private let onInvalidAdvance: () -> Void
    private let onCall: (String) -> Void
    /// 透传给内容层，见 `OrderProgressContent.errorMessage`。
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
        AppScreen(
            title: OrderProgressCopy.title,
            subtitle: job.orderNumber
        ) {
            OrderProgressContent(
                job: job,
                isActionAvailable: isActionAvailable,
                onAdvance: onAdvance,
                onInvalidAdvance: onInvalidAdvance,
                onCall: onCall,
                errorMessage: errorMessage
            )
        }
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
