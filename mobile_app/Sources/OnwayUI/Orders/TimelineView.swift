
import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案

/// B11 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
public enum TimelineCopy {
    /// 导航标题。
    public static var title: String { L10n.text("orders.timeline.title") }

    /// 空态。说「还没有记录」，不说「出错」。
    public static var emptyTitle: String { L10n.text("orders.timeline.empty") }
    public static var emptyMessage: String { L10n.text("orders.timeline.empty.message") }

    /// 备注署名：`Note from %@`。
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
    public static var estimatedTitle: String { L10n.text("orders.timeline.estimated.title") }
    public static var estimatedNote: String { L10n.text("orders.timeline.estimated.note") }

    public static func defaultNote(for status: OrderStatus) -> String {
        switch status {
        case .pending:   return L10n.text("orders.timeline.note.published")
        case .accepted:  return L10n.text("orders.timeline.note.acceptedFallback")
        case .pickedUp:  return L10n.text("orders.timeline.note.pickedUpFallback")
        case .inTransit: return L10n.text("orders.timeline.note.inTransitFallback")
        case .delivered: return L10n.text("orders.timeline.note.delivered")
        case .cancelled: return L10n.text("orders.timeline.note.cancelledFallback")
        }
    }

    public static var allStrings: [String] {
        var strings = [title, emptyTitle, emptyMessage, noteFrom("Sample"), estimatedTitle, estimatedNote]
        strings += OrderStatus.allCases.map { eventTitle(for: $0) }
        strings += OrderStatus.allCases.map(defaultNote(for:))
        return strings
    }
}

// MARK: - 内容层

/// B11 的内容层。**无状态**（数据全在传入的 `events` 里），可离屏渲染。
public struct TimelineContent: View {

    // MARK: 依赖

    private let events: [StatusHistoryEvent]

    private let actorName: (String) -> String?

    private let estimatedArrival: String?

    // MARK: 初始化

    public init(
        events: [StatusHistoryEvent],
        actorName: @escaping (String) -> String? = { _ in nil },
        estimatedArrival: String? = nil
    ) {
        self.events = events
        self.actorName = actorName
        self.estimatedArrival = estimatedArrival
    }

    // MARK: - 派生

    private var orderedEvents: [StatusHistoryEvent] {
        events.sorted { lhs, rhs in
            if lhs.at != rhs.at { return lhs.at < rhs.at }
            return lhs.toStatus.rawValue < rhs.toStatus.rawValue
        }
    }

    private var showsEstimated: Bool {
        guard let estimatedArrival, !estimatedArrival.isEmpty else { return false }
        return orderedEvents.last?.toStatus == .inTransit
    }

    // MARK: - Body

    public var body: some View {
        if orderedEvents.isEmpty {
            EmptyStateView(
                variant: .noData,
                title: TimelineCopy.emptyTitle,
                message: TimelineCopy.emptyMessage
            )
        } else {
            timelineCard
        }
    }

    private var timelineCard: some View {
        CardContainer(glass: .glass) {
            VStack(spacing: 0) {
                let items = orderedEvents
                ForEach(items.indices, id: \.self) { index in
                    row(
                        items[index],
                        index: index,
                        isLast: index == items.count - 1 && !showsEstimated
                    )
                }
                if showsEstimated, let estimatedArrival {
                    estimatedRow(time: estimatedArrival)
                }
            }
        }
    }

    // MARK: - 单行

    private func row(_ event: StatusHistoryEvent, index: Int, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            rail(isLast: isLast)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(TimelineCopy.eventTitle(for: event.toStatus))
                        .appGlassType(.t15)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: AppSpacing.sm)

                    Text(Self.timeText(event.at))
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .monospacedDigit()
                        .lineLimit(1)
                }

                Text(subtitleText(for: event))
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, isLast ? 0 : AppSpacing.lg)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func subtitleText(for event: StatusHistoryEvent) -> String {
        if let note = event.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            return note
        }
        return TimelineCopy.defaultNote(for: event.toStatus)
    }

    private func rail(isLast: Bool) -> some View {
        VStack(spacing: 0) {
            Circle()
                .fill(AppGlassColor.teal)
                .frame(width: 8, height: 8)
                .frame(width: Self.dotSize, height: Self.dotSize)
                .accessibilityHidden(true)

            if !isLast {
                Rectangle()
                    .fill(AppGlassColor.teal)
                    .frame(width: AppStroke.hairline)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: Self.dotSize)
    }

    private func estimatedRow(time: String) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Circle()
                .fill(AppGlassColor.strip)
                .frame(width: 8, height: 8)
                .frame(width: Self.dotSize, height: Self.dotSize)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(TimelineCopy.estimatedTitle)
                        .appGlassType(.t15)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.ink2)
                    Spacer(minLength: AppSpacing.sm)
                    Text(time)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink3)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Text(TimelineCopy.estimatedNote)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 时间格式

    /// T863：时间线节点按状态取 AppGlyph（与 T866 状态大卡同一套六态语义）。
    private static func glyph(for status: OrderStatus) -> AppGlyph {
        switch status {
        case .pending:   return .clock
        case .accepted:  return .check
        case .pickedUp:  return .parcel
        case .inTransit: return .truck
        case .delivered: return .checkCircle
        case .cancelled: return .close
        }
    }

    private static let dotSize: CGFloat = 26

    /// 时刻文案：`14:32`。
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
public struct TimelineView: View {

    private let orderId: String
    private let cargoSummary: String?
    private let events: [StatusHistoryEvent]
    private let actorName: (String) -> String?
    private let estimatedArrival: String?

    public init(
        orderId: String,
        cargoSummary: String? = nil,
        events: [StatusHistoryEvent],
        actorName: @escaping (String) -> String? = { _ in nil },
        estimatedArrival: String? = nil
    ) {
        self.orderId = orderId
        self.cargoSummary = cargoSummary
        self.events = events
        self.actorName = actorName
        self.estimatedArrival = estimatedArrival
    }

    public var body: some View {
        OrdersGlassScreen(
            title: TimelineCopy.title,
            subtitle: subtitle,
            showsBack: true,
            content: {
                TimelineContent(events: events, actorName: actorName, estimatedArrival: estimatedArrival)
            }
        )
    }

    private var subtitle: String {
        guard let cargoSummary, !cargoSummary.isEmpty else { return orderId }
        return "\(orderId) · \(cargoSummary)"
    }
}

// MARK: - Previews 与样例

#Preview("B11 · 三事件") {
    TimelineContent(events: TimelineSample.events)
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppGlassColor.canvas)
}

#Preview("B11 · 空态") {
    TimelineContent(events: [])
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppGlassColor.canvas)
}

/// 预览与快照用的样例事件。
enum TimelineSample {

    /// 固定基准：2026-06-27 14:32（+08:00）。
    static let reference: Date = {
        var components = DateComponents()
        components.year = 2026
        components.month = 6
        components.day = 27
        components.hour = 14
        components.minute = 32
        components.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        return Calendar(identifier: .gregorian).date(from: components) ?? Date(timeIntervalSince1970: 0)
    }()

    /// 三条事件：已取件 → 已接单 → 已发布，时间递减。
    static let events: [StatusHistoryEvent] = {
        let specs: [(Int, OrderStatus, OrderStatus, String, String?)] = [
            (120, .pending, .accepted, "carrier-1", "On my way to the pickup point."),
            (60, .accepted, .pickedUp, "carrier-1", nil),
            (0, .pickedUp, .inTransit, "carrier-1", "Heavy traffic on the Federal Highway."),
        ]
        return specs.compactMap { minutesAgo, from, to, actorId, note in
            let at = reference.addingTimeInterval(TimeInterval(-minutesAgo * 60))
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
    static func actorName(_ actorId: String) -> String? {
        actorId == "carrier-1" ? "Amir Rahman" : nil
    }
}

// MARK: - 按订单状态生成的状态历史（样例数据）

/// 按订单**当前状态**反推一条合理的状态历史，给「View timeline」页用。
public enum TimelineDemoHistory {

    private typealias Spec = (minutesAgo: Int, from: OrderStatus, to: OrderStatus, noteKey: String?)

    public static func events(
        for status: OrderStatus,
        orderId: String,
        cancelledFrom: OrderStatus = .pending,
        cancelReason: CancelOrderReason = .planChanged,
        pickup: String? = nil,
        dropoff: String? = nil
    ) -> [StatusHistoryEvent] {
        let reference = TimelineSample.reference
        return specs(for: status, cancelledFrom: cancelledFrom, cancelReason: cancelReason).map { spec in
            StatusHistoryEvent(
                orderId: orderId,
                fromStatus: spec.from,
                toStatus: spec.to,
                actorId: actorId(for: spec.to),
                at: reference.addingTimeInterval(TimeInterval(-spec.minutesAgo * 60)),
                note: noteText(for: spec, pickup: pickup, dropoff: dropoff)
            )
        }
    }

    private static func noteText(for spec: Spec, pickup: String?, dropoff: String?) -> String {
        if let key = spec.noteKey { return L10n.text(key) }
        switch spec.to {
        case .pending:
            return L10n.text("orders.timeline.note.published")
        case .accepted:
            let actor = TimelineSample.actorName("carrier-1") ?? "Amir Rahman"
            return String(format: L10n.text("orders.timeline.note.accepted"), actor)
        case .pickedUp:
            if let pickup, !pickup.isEmpty {
                return String(format: L10n.text("orders.timeline.note.pickedUp"), pickup)
            }
            return L10n.text("orders.timeline.note.pickedUpFallback")
        case .inTransit:
            if let dropoff, !dropoff.isEmpty {
                return String(format: L10n.text("orders.timeline.note.inTransit"), dropoff)
            }
            return L10n.text("orders.timeline.note.inTransitFallback")
        case .delivered:
            return L10n.text("orders.timeline.note.delivered")
        case .cancelled:
            return L10n.text("orders.timeline.note.cancelledFallback")
        }
    }

    private static func specs(
        for status: OrderStatus,
        cancelledFrom: OrderStatus,
        cancelReason: CancelOrderReason
    ) -> [Spec] {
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
            let noteKey = cancelReason.titleKey
            switch cancelledFrom {
            case .accepted:
                let cancelled: Spec = (60, .accepted, .cancelled, noteKey)
                return [published, accepted, cancelled]
            default:
                let cancelled: Spec = (90, .pending, .cancelled, noteKey)
                return [published, cancelled]
            }
        }
    }

    private static func actorId(for status: OrderStatus) -> String {
        switch status {
        case .pending, .cancelled:
            return "sender-1"
        case .accepted, .pickedUp, .inTransit, .delivered:
            return "carrier-1"
        }
    }
}
