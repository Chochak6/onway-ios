import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案

/// C8 页面全部可见文案。全部走 L10n 真源。
public enum OrderProgressCopy {

    /// 页面大标题：`Active job`。
    public static var title: String { L10n.text("carry.progress.title") }

    // MARK: 状态标题

    /// 各状态的标题。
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

    /// 三个推进按钮。**文案是「我做了什么」，不是状态名** —— 承运方点按钮时说的是自己刚做了什么事，写状态名（`PICKED_UP`）。
    ///
    /// T967（设计 29 对齐）：恢复设计稿的第一人称文案 ——
    ///   · accepted →「我已取到包裹」/ I have picked up the parcel
    ///   · pickedUp →「我正在路上」/ I am on the way（T441 改成了「前往取件」，与「已取件后送往送达点」矛盾）
    ///   · inTransit →「我已送达」/ I have delivered it
    public static var advancePickup: String { L10n.text("carry.progress.advance.pickup") }
    public static var advanceOnTheWay: String { L10n.text("carry.progress.advance.onTheWay") }
    public static var advanceDelivered: String { L10n.text("carry.progress.advance.delivered") }

    // MARK: 4 节点进度条（设计 29：已发布 / 已接单 / 已取件 / 已送达）

    /// 第 1 个节点「已发布」（设计 29；状态里没有对应标题，单列 key）。
    public static var milestonePublished: String { L10n.text("carry.progress.milestone.published") }

    /// 设计 29 的 4 个节点文案。与 `statusTitle` 分开：节点是里程碑（已发布→已接单→已取件→已送达），
    /// 状态标题仍是状态名（如 inTransit =「运送中」）。
    public static var milestones: [String] {
        [milestonePublished, statusTitle(.accepted), statusTitle(.pickedUp), statusTitle(.delivered)]
    }

    /// 推进失败提示（T591）：装配层在 catch 里回填，内容层只画横幅。
    public static var advanceFailed: String { L10n.text("carry.progress.advance.failed") }

    /// 推进禁用原因（T665，D7/§1.6）：`isActionAvailable == false` 时显示在按钮下方。
    public static var advanceUnavailable: String { L10n.text("carry.progress.advance.unavailable") }

    /// `Status can only move forward. You cannot undo this.`
    public static var forwardOnly: String { L10n.text("carry.progress.forwardOnly") }

    // MARK: 完成卡

    public static var jobComplete: String { L10n.text("carry.progress.complete.title") }
    /// `Collect %@ in cash from the sender.` —— 金额由调用方格式化后传入。
    public static var completeMessage: String { L10n.text("carry.progress.complete.message") }
}

// MARK: - 数据

/// 这一页需要的订单信息。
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
    public let collectCash: Money?
    /// 寄件人姓名。
    public let senderName: String
    /// 寄件人副标题，如 `Sender · Siti Aminah`（T1136 起不再显示星级/评分）。
    public let senderDetail: String
    /// 寄件人电话（T594）。只有已接单后由服务端下发（与 `CarrierBrief.phone` 同口径）；nil 时内容层不渲染「Call」行——画一个点了没反应的按钮比没有更糟。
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

private func nextStep(for status: OrderStatus) -> OrderStatus? {
    switch status {
    case .accepted:  return .pickedUp
    case .pickedUp:  return .inTransit
    case .inTransit: return .delivered
    case .pending, .delivered, .cancelled: return nil
    }
}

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

    /// T967：设计 29 的 4 节点 = 已发布 / 已接单 / 已取件 / 已送达（旧实现把「运送中」当节点、缺「已发布」）。
    private var progressMilestones: [String] {
        OrderProgressCopy.milestones
    }

    /// 点亮到第几个节点（1-based 计数，`index < progressCount` 点亮）。
    /// 已发布在接单后才出现（`pending` 还没人接 → 0），所以：
    /// accepted = 已发布 + 已接单（2）；pickedUp = +已取件（3）；inTransit 仍是已取件（3，节点里没有「运送中」）；delivered = 4。
    private var progressCount: Int {
        switch job.status {
        case .pending, .cancelled: return 0
        case .accepted: return 2
        case .pickedUp, .inTransit: return 3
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
        // T1011（用户指令）：不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，不自绘圆钮。
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .modifier(HidesTabBarOnPush())
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppGlassPageHeader(
                title: OrderProgressCopy.title,
                subtitle: job.orderNumber,
                backLabel: L10n.text("map.picker.back"),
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
public enum OrderProgressSampleData {

    /// 按单号取进行中的任务。
    public static func job(for orderNumber: String) -> OrderProgressJob {
        OrderProgressJob(
            orderNumber: orderNumber,
            status: .inTransit,
            pickup: "Pavilion KL",
            dropoff: "Mid Valley Megamall",
            parcel: "Birthday gift · 2 kg",
            collectCash: Money(cents: 1_800),
            senderName: "Siti Aminah",
            senderDetail: "Sender · Siti Aminah",
            senderPhone: "01112345678",
            arrivalText: "15:40"
        )
    }
}
