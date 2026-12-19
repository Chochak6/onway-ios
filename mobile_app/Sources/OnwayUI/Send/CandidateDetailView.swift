import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// B6 全部可见文案。全部走 L10n 真源，本文件不写字面量。
public enum CandidateDetailCopy {

    // MARK: 卡片标题

    /// `Route`
    public static var routeTitle: String { L10n.text("matches.detail.title") }
    /// `Time window`
    public static var timeWindowTitle: String { L10n.text("matches.detail.timeWindow") }
    /// `Vehicle capacity`
    public static var capacityTitle: String { L10n.text("matches.detail.capacity") }

    // MARK: 行标签

    /// `From`
    public static var fromLabel: String { L10n.text("matches.detail.from") }
    /// `Trip distance`
    public static var tripDistanceLabel: String { L10n.text("matches.detail.tripDistance") }
    /// `Extra detour`
    public static var extraDetourLabel: String { L10n.text("matches.detail.extraDetour") }
    /// `Your window`
    public static var yourWindowLabel: String { L10n.text("matches.detail.yourWindow") }
    /// `Carrier's run`
    public static var carrierRunLabel: String { L10n.text("matches.detail.carrierRun") }
    /// `Vehicle`
    public static var vehicleLabel: String { L10n.text("matches.detail.vehicle") }

    // MARK: 头部徽章

    /// `96% match`。
    public static func matchBadge(percent: Int) -> String {
        L10n.text("matches.label.match", [String(percent)])
    }

    /// `18 min away`。同样是既有 key，不自己拼；参数同样是 `String`。
    public static func awayBadge(minutes: Int) -> String {
        L10n.text("matches.label.away", [String(minutes)])
    }

    // MARK: 底部

    /// `Request this carrier`
    public static var requestTitle: String { L10n.text("matches.detail.request") }

    /// 只读详情底部等待说明（T661，`showsRequestButton:false` 时显示）： 接单由承运方在任务详情中完成，寄件方等候通知。不显示假按钮。
    public static var waiting: String { L10n.text("matches.detail.waiting") }

    /// 全部文案，供测试断言「一条都没漏」。
    public static var allStrings: [String] {
        [
            routeTitle,
            timeWindowTitle,
            capacityTitle,
            fromLabel,
            tripDistanceLabel,
            extraDetourLabel,
            yourWindowLabel,
            carrierRunLabel,
            vehicleLabel,
            requestTitle,
            waiting,
            matchBadge(percent: 96),
            awayBadge(minutes: 18),
        ]
    }
}

// MARK: - 上下文（本页自己拿不到、由调用方带来的信息）

/// B6 需要的、但**不在 `MatchCandidate` 里**的上下文。
public struct CandidateDetailContext: Equatable, Sendable {

    /// 取件地名称，对应 `From` 行。
    public let pickupName: String?
    /// 本单全程距离文案，如 `9.4 km`，对应 `Trip distance` 行。
    public let tripDistance: String?
    /// 寄件方的时间窗文案，对应 `Your window` 行。
    public let yourWindow: String?
    /// 承运方这一趟的出发文案，对应 `Carrier's run` 行。
    public let carrierRun: String?

    public init(
        pickupName: String? = nil,
        tripDistance: String? = nil,
        yourWindow: String? = nil,
        carrierRun: String? = nil
    ) {
        self.pickupName = pickupName
        self.tripDistance = tripDistance
        self.yourWindow = yourWindow
        self.carrierRun = carrierRun
    }

    /// 空上下文。三个卡片里只剩「额外绕行」与「车辆」这类来自候选本身的字段。
    public static let empty = CandidateDetailContext()
}

// MARK: - 内容层

/// B6 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
public struct CandidateDetailContent: View {

    // MARK: 依赖

    private let candidate: MatchCandidate
    private let context: CandidateDetailContext
    private let onRequest: () -> Void

    private let showsRequestButton: Bool

    /// 传 false = 只读详情（T424 匹配下钻）。
    public init(
        candidate: MatchCandidate,
        context: CandidateDetailContext = .empty,
        onRequest: @escaping () -> Void = {},
        showsRequestButton: Bool = true
    ) {
        self.candidate = candidate
        self.context = context
        self.onRequest = onRequest
        self.showsRequestButton = showsRequestButton
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            headerCard

            if !routeRows.isEmpty {
                detailCard(
                    title: CandidateDetailCopy.routeTitle,
                    score: breakdownScore(\.routeSimilarity),
                    rows: routeRows
                )
            }

            if !timeRows.isEmpty {
                detailCard(
                    title: CandidateDetailCopy.timeWindowTitle,
                    score: breakdownScore(\.timeCompatibility),
                    rows: timeRows
                )
            }

            if !capacityRows.isEmpty {
                detailCard(
                    title: CandidateDetailCopy.capacityTitle,
                    score: breakdownScore(\.capacityMatch),
                    rows: capacityRows
                )
            }

            if showsRequestButton {
                requestButton
            } else {
                Text(CandidateDetailCopy.waiting)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - 头部

    private var headerCard: some View {
        CardContainer(glass: .glass) {
            HStack(alignment: .top, spacing: AppSpacing.md) {
                avatar

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(headerName)
                        .appGlassType(.t22)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: AppSpacing.xs) {
                        if let percent = candidate.matchPercent {
                            Text(CandidateDetailCopy.matchBadge(percent: percent))
                                .appGlassType(.t13)
                                .fontWeight(.semibold)
                                .foregroundStyle(AppGlassColor.ink2)
                        }
                        if let minutes = candidate.etaMinutes {
                            Text(CandidateDetailCopy.awayBadge(minutes: minutes))
                                .appGlassType(.t13)
                                .foregroundStyle(AppGlassColor.ink2)
                        }
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var headerName: String {
        candidate.displayName ?? candidate.vehicleModel ?? ""
    }

    private var avatar: some View {
        Text(initials)
            .appGlassType(.t17)
            .foregroundStyle(AppGlassColor.btnInk)
            .frame(
                width: AppTouchTarget.standard,
                height: AppTouchTarget.standard
            )
            .background(AppGlassColor.teal)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }

    private var initials: String {
        guard let name = candidate.displayName, let first = name.first else { return "" }
        return String(first).uppercased()
    }

    // MARK: - 明细卡

    private func detailCard(
        title: String,
        score: Int?,
        rows: [DetailRow]
    ) -> some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.sm) {
                    Text(title)
                        .appGlassType(.t15)
                        .fontWeight(.medium)
                        .foregroundStyle(AppGlassColor.ink2)
                    Spacer(minLength: AppSpacing.xs)
                    if let score {
                        Text("\(score)%")
                            .appGlassType(.t13)
                            .fontWeight(.semibold)
                            .foregroundStyle(AppGlassColor.teal)
                            .monospacedDigit()
                    }
                }

                ForEach(rows) { row in
                    AppKeyValueRow(
                        label: row.label,
                        value: row.value,
                        glass: true
                    )
                }
            }
        }
    }

    private struct DetailRow: Identifiable {
        let id: String
        let label: String
        let value: String
        let symbol: String
    }

    // MARK: - 各卡的行（拿不到就整行不出现）

    private var routeRows: [DetailRow] {
        var rows: [DetailRow] = []

        if let pickup = context.pickupName, !pickup.isEmpty {
            rows.append(DetailRow(
                id: "from",
                label: CandidateDetailCopy.fromLabel,
                value: pickup,
                symbol: AppIcon.Field.pickup
            ))
        }
        if let trip = context.tripDistance, !trip.isEmpty {
            rows.append(DetailRow(
                id: "tripDistance",
                label: CandidateDetailCopy.tripDistanceLabel,
                value: trip,
                symbol: AppIcon.Field.distance
            ))
        }
        rows.append(DetailRow(
            id: "extraDetour",
            label: CandidateDetailCopy.extraDetourLabel,
            value: detourText,
            symbol: AppIcon.Field.route
        ))

        return rows
    }

    private var timeRows: [DetailRow] {
        var rows: [DetailRow] = []

        if let window = context.yourWindow, !window.isEmpty {
            rows.append(DetailRow(
                id: "yourWindow",
                label: CandidateDetailCopy.yourWindowLabel,
                value: window,
                symbol: AppIcon.Field.clock
            ))
        }
        if let run = context.carrierRun, !run.isEmpty {
            rows.append(DetailRow(
                id: "carrierRun",
                label: CandidateDetailCopy.carrierRunLabel,
                value: run,
                symbol: AppIcon.Field.clock
            ))
        }

        return rows
    }

    private var capacityRows: [DetailRow] {
        var rows: [DetailRow] = []

        let vehicleParts = [candidate.vehicleModel, candidate.plateNumber].compactMap { $0 }
        let vehicle = vehicleParts.joined(separator: " · ")
        if !vehicle.isEmpty {
            rows.append(DetailRow(
                id: "vehicle",
                label: CandidateDetailCopy.vehicleLabel,
                value: vehicle,
                symbol: AppIcon.Field.truck
            ))
        }

        return rows
    }

    // MARK: - 匹配分（本页最需要判断对的地方）

    /// 这三个加权项当前**恒为 0**（服务端未返回，等 §7.6）。
    public static func isBreakdownMissing(_ breakdown: MatchScoreBreakdown) -> Bool {
        breakdown.routeSimilarity.value == 0
            && breakdown.capacityMatch.value == 0
            && breakdown.timeCompatibility.value == 0
    }

    private func breakdownScore(
        _ keyPath: KeyPath<MatchScoreBreakdown, Score>
    ) -> Int? {
        guard !Self.isBreakdownMissing(candidate.breakdown) else { return nil }
        return Self.percent(candidate.breakdown[keyPath: keyPath])
    }

    /// 0…1 的分数转成 0…100 的整数。只有数据可信时才会被调用。
    static func percent(_ score: Score) -> Int {
        Int((score.value * 100).rounded())
    }

    // MARK: - 绕行文案

    private var detourText: String {
        let meters = candidate.detour.meters.value
        if meters < Self.metersPerKilometre {
            return "+\(meters) m"
        }
        let kilometres = Double(meters) / Double(Self.metersPerKilometre)
        return String(format: "+%.1f km", kilometres)
    }

    private static let metersPerKilometre = 1000

    // MARK: - 底部

    private var requestButton: some View {
        AppButton(CandidateDetailCopy.requestTitle, style: .primary, glass: true, action: onRequest)
    }
}

// MARK: - 外壳

/// B6 页面外壳。T862 玻璃档：`AppGlassCanvas` 画布 + 自带 `ScrollView` + `AppGlassPageHeader` 玻璃页头，视觉内容全在 `CandidateDetailContent`。
public struct CandidateDetailView: View {

    private let candidate: MatchCandidate
    private let context: CandidateDetailContext
    private let onRequest: () -> Void
    private let showsRequestButton: Bool

    @Environment(\.dismiss) private var dismiss

    public init(
        candidate: MatchCandidate,
        context: CandidateDetailContext = .empty,
        onRequest: @escaping () -> Void = {},
        showsRequestButton: Bool = true
    ) {
        self.candidate = candidate
        self.context = context
        self.onRequest = onRequest
        self.showsRequestButton = showsRequestButton
    }

    public var body: some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: candidate.displayName ?? candidate.vehicleModel ?? "",
                        backLabel: L10n.text("map.picker.back"),
                        onBack: { dismiss() }
                    )
                    CandidateDetailContent(
                        candidate: candidate,
                        context: context,
                        onRequest: onRequest,
                        showsRequestButton: showsRequestButton
                    )
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .modifier(GlassNavBarHiddenModifier())
    }
}

// MARK: - Previews

private struct CandidateDetailPreviewStage<Content: View>: View {
    let content: Content
    var colorScheme: ColorScheme = .light

    init(colorScheme: ColorScheme = .light, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.colorScheme = colorScheme
    }

    var body: some View {
        content
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppGlassCanvas())
            .preferredColorScheme(colorScheme)
    }
}

#Preview("B6 · 分项可用") {
    CandidateDetailPreviewStage {
        CandidateDetailContent(
            candidate: CandidateDetailPreviewData.withBreakdown,
            context: CandidateDetailPreviewData.context
        )
    }
}

#Preview("B6 · 分项缺失（全 0，只显示总分）") {
    CandidateDetailPreviewStage {
        CandidateDetailContent(
            candidate: CandidateDetailPreviewData.breakdownMissing,
            context: CandidateDetailPreviewData.context
        )
    }
}

#Preview("B6 · 深色") {
    CandidateDetailPreviewStage(colorScheme: .dark) {
        CandidateDetailContent(
            candidate: CandidateDetailPreviewData.withBreakdown,
            context: CandidateDetailPreviewData.context
        )
    }
}

/// 预览与快照共用的样例数据。**只在 `#Preview` 与测试里用**，不进产品路径。
public enum CandidateDetailPreviewData {

    public static let context = CandidateDetailContext(
        pickupName: "Pavilion KL",
        tripDistance: "9.4 km",
        yourWindow: "Today 14:00–18:00",
        carrierRun: "14:30 departure"
    )

    /// 分项可用（服务端已按 §7.6 返回）。
    public static let withBreakdown: MatchCandidate = make(
        routeSimilarity: 0.92,
        capacityMatch: 0.88,
        timeCompatibility: 0.96,
        detourPenalty: 0.90,
        total: 0.92
    )

    /// 分项缺失（三个加权项全 0，即当前后端真实状态）。
    public static let breakdownMissing: MatchCandidate = make(
        routeSimilarity: 0,
        capacityMatch: 0,
        timeCompatibility: 0,
        detourPenalty: 0,
        total: 0.96
    )

    private static func score(_ value: Double) -> Score {
        Score(value)!
    }

    private static func make(
        routeSimilarity: Double,
        capacityMatch: Double,
        timeCompatibility: Double,
        detourPenalty: Double,
        total: Double
    ) -> MatchCandidate {
        MatchCandidate(
            requestId: "REQ-2614",
            carrierId: "CAR-0001",
            score: score(total),
            detour: Distance.mockMeters(1_200),
            breakdown: MatchScoreBreakdown(
                routeSimilarity: score(routeSimilarity),
                capacityMatch: score(capacityMatch),
                timeCompatibility: score(timeCompatibility),
                detourPenalty: score(detourPenalty),
                total: score(total)
            ),
            displayName: "Aiman R.",
            vehicleModel: "Perodua Bezza 1.3",
            plateNumber: "WQK 8184",
            matchPercent: 96,
            price: Money(cents: 1_890),
            etaMinutes: 18
        )
    }
}
