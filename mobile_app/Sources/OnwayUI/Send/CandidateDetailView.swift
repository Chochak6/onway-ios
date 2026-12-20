import SwiftUI
import Observation
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// B6 候选人详情（设计 11「承运人资料」）全部可见文案。
public enum CandidateDetailCopy {

    public static var profileSubtitle: String { L10n.text("matches.detail.profileSubtitle") }
    public static func verifiedRating(_ rating: String) -> String {
        L10n.text("matches.detail.verifiedRating", [rating])
    }
    public static func completedOrders(_ count: String) -> String {
        L10n.text("matches.detail.completedOrders", [count])
    }
    public static func onTimeRate(_ value: String) -> String {
        L10n.text("matches.detail.onTimeRate", [value])
    }

    public static var vehicleLabel: String { L10n.text("matches.detail.vehicle") }
    public static var capacityTitle: String { L10n.text("matches.detail.capacity") }
    public static var routeTitle: String { L10n.text("matches.detail.title") }
    public static func detourOnly(_ value: String) -> String {
        L10n.text("matches.detail.detourOnly", [value])
    }

    public static var capabilitiesTitle: String { L10n.text("matches.detail.capabilityTitle") }
    public static var cargoDocuments: String { L10n.text("matches.detail.cargo.documents") }
    public static var cargoParcel: String { L10n.text("matches.detail.cargo.parcel") }
    public static var cargoFragile: String { L10n.text("matches.detail.cargo.fragile") }
    public static var cargoSmallParcel: String { L10n.text("matches.detail.cargo.smallParcel") }
    public static var capabilityNote: String { L10n.text("matches.detail.capabilityNote") }

    public static var vehicleColorSilver: String { L10n.text("matches.detail.vehicleColorSilver") }
    public static var capacitySample: String { L10n.text("matches.detail.capacitySample") }

    public static func requestTitle(price: String) -> String {
        L10n.text("matches.detail.request", [price])
    }
    public static var requestPlain: String { L10n.text("matches.detail.requestPlain") }
    public static func selectedTitle(price: String) -> String {
        L10n.text("matches.detail.selectedTitle", [price])
    }
    public static var selectedPlain: String { L10n.text("matches.detail.selectedPlain") }
    public static func selectedNotice(name: String) -> String {
        L10n.text("matches.detail.selectedNotice", [name])
    }

    /// 全部文案，供测试断言「一条都没漏」。
    public static var allStrings: [String] {
        [
            profileSubtitle,
            verifiedRating("4.9"),
            completedOrders("128"),
            onTimeRate("98%"),
            vehicleLabel,
            capacityTitle,
            routeTitle,
            detourOnly("0.8 km"),
            capabilitiesTitle,
            cargoDocuments,
            cargoParcel,
            cargoFragile,
            cargoSmallParcel,
            capabilityNote,
            vehicleColorSilver,
            capacitySample,
            requestTitle(price: "RM 189.00"),
            requestPlain,
            selectedTitle(price: "RM 189.00"),
            selectedPlain,
            selectedNotice(name: "Aina Rahman"),
        ]
    }
}

// MARK: - 样例资料（Send 层 mock，不改 Domain）

/// 设计 11 需要的承运人资料字段；`MatchCandidate` 目前没有评分/单数/准时率/容量等，
/// 按 T960 口径在 Send 层放确定性样例，等后端字段到位后替换。真实字段（姓名、车型、
/// 报价、绕行）仍取自 `MatchCandidate`，不重复编造。
enum CandidateDetailSample {
    static let rating = "4.9"
    static let completedOrders = "128"
    static let onTimeRate = "98%"
}

// MARK: - 选择状态（本地，无后端申请接口；T960）

/// 寄件方的「选择承运人」本地状态：详情页按钮给出已选择态与确认提示，返回匹配列表
/// 该候选也显示已选择。当前没有申请/分配接口（不伪造后端），所以只在会话内保持。
@Observable
final class CandidateSelectionStore {
    static let shared = CandidateSelectionStore()

    private(set) var selectedByRequest: [String: String] = [:]

    func select(_ candidate: MatchCandidate) {
        selectedByRequest[candidate.requestId] = candidate.carrierId
    }

    func selectedCarrierId(forRequestId requestId: String) -> String? {
        selectedByRequest[requestId]
    }

    func isSelected(_ candidate: MatchCandidate) -> Bool {
        selectedByRequest[candidate.requestId] == candidate.carrierId
    }

    func reset() {
        selectedByRequest.removeAll()
    }
}

// MARK: - 上下文（保留 API：旧详情用）

/// B6 旧版的外来上下文（设计 11 已不展示这些行；保留类型供调用方与旧测试编译）。
public struct CandidateDetailContext: Equatable, Sendable {
    public let pickupName: String?
    public let tripDistance: String?
    public let yourWindow: String?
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

    public static let empty = CandidateDetailContext()
}

// MARK: - 内容层

/// B6 的全部视觉内容（设计 11：承运人资料卡 + 车辆/容量/路线匹配卡 + 可承接类型卡 + 主按钮）。
public struct CandidateDetailContent: View {

    private let candidate: MatchCandidate
    private let context: CandidateDetailContext
    private let onRequest: () -> Void
    private let showsRequestButton: Bool
    private let isSelected: Bool
    private let onSelect: (() -> Void)?

    /// `showsRequestButton` 为新设计主按钮开关；`onSelect` 传入时点击走本地选择状态，
    /// 否则沿用 `onRequest`（旧调用契约兼容）。
    public init(
        candidate: MatchCandidate,
        context: CandidateDetailContext = .empty,
        onRequest: @escaping () -> Void = {},
        showsRequestButton: Bool = true,
        isSelected: Bool = false,
        onSelect: (() -> Void)? = nil
    ) {
        self.candidate = candidate
        self.context = context
        self.onRequest = onRequest
        self.showsRequestButton = showsRequestButton
        self.isSelected = isSelected
        self.onSelect = onSelect
    }

    @ScaledMetric(relativeTo: .largeTitle) private var avatarSide: CGFloat = 80

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            profileCard
            vehicleCard
            capabilityCard
            if showsRequestButton {
                Spacer(minLength: AppSpacing.lg)
                CandidateDetailCTA(
                    candidate: candidate,
                    isSelected: isSelected,
                    onSelect: { requestAction() }
                )
            }
        }
    }

    private func requestAction() {
        if let onSelect { onSelect() } else { onRequest() }
    }

    private var headerName: String {
        candidate.displayName ?? candidate.vehicleModel ?? ""
    }

    private var initials: String {
        guard let first = headerName.first else { return "#" }
        return String(first).uppercased()
    }

    private var priceText: String? {
        candidate.price?.displayString
    }

    // MARK: 承运人资料卡

    private var profileCard: some View {
        CardContainer(glass: .glass) {
            HStack(alignment: .center, spacing: AppSpacing.lg) {
                Text(initials)
                    .appGlassType(.t22)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.btnInk)
                    .frame(width: avatarSide, height: avatarSide)
                    .background(Circle().fill(AppGlassColor.teal))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(headerName)
                        .appGlassType(.t22)
                        .fontWeight(.bold)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(CandidateDetailCopy.verifiedRating(CandidateDetailSample.rating))
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)

                    HStack(spacing: AppSpacing.sm) {
                        pill(CandidateDetailCopy.completedOrders(CandidateDetailSample.completedOrders), highlighted: true)
                        pill(CandidateDetailCopy.onTimeRate(CandidateDetailSample.onTimeRate), highlighted: false)
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func pill(_ text: String, highlighted: Bool) -> some View {
        Text(text)
            .appGlassType(.t13)
            .fontWeight(.semibold)
            .foregroundStyle(highlighted ? AppGlassColor.teal : AppGlassColor.ink2)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, AppSpacing.md)
            .frame(minHeight: AppSpacing.xxl)
            .glassSurface(.soft, radius: AppRadius.capsule)
            .overlay {
                if highlighted {
                    Capsule(style: .continuous)
                        .strokeBorder(AppGlassColor.teal, lineWidth: 1)
                }
            }
    }

    // MARK: 车辆 / 可载空间 / 路线匹配卡

    private var vehicleCard: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                valueBlock(
                    label: CandidateDetailCopy.vehicleLabel,
                    value: vehicleLine,
                    tint: AppGlassColor.ink
                )
                cardDivider
                valueBlock(
                    label: CandidateDetailCopy.capacityTitle,
                    value: CandidateDetailCopy.capacitySample,
                    tint: AppGlassColor.ink
                )
                cardDivider
                valueBlock(
                    label: CandidateDetailCopy.routeTitle,
                    value: CandidateDetailCopy.detourOnly(detourValue),
                    tint: AppGlassColor.teal
                )
            }
        }
    }

    private var vehicleLine: String {
        let model = candidate.vehicleModel ?? ""
        let color = CandidateDetailCopy.vehicleColorSilver
        if model.isEmpty { return color }
        return "\(model) · \(color)"
    }

    private func valueBlock(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(label)
                .appGlassType(.t13)
                .fontWeight(.medium)
                .foregroundStyle(AppGlassColor.ink2)
            Text(value)
                .appGlassType(.t17)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cardDivider: some View {
        AppFormDivider(glass: true)
    }

    // MARK: 可承接类型卡

    private var capabilityCard: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(CandidateDetailCopy.capabilitiesTitle)
                    .appGlassType(.t13)
                    .fontWeight(.medium)
                    .foregroundStyle(AppGlassColor.ink2)

                HStack(spacing: AppSpacing.xs) {
                    pill(CandidateDetailCopy.cargoDocuments, highlighted: true)
                    pill(CandidateDetailCopy.cargoParcel, highlighted: true)
                    pill(CandidateDetailCopy.cargoFragile, highlighted: false)
                    pill(CandidateDetailCopy.cargoSmallParcel, highlighted: false)
                }

                Text(CandidateDetailCopy.capabilityNote)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 绕行文案

    private var detourValue: String {
        let meters = candidate.detour.meters.value
        if meters < 1000 { return "\(meters) m" }
        let kilometres = Double(meters) / 1000
        return String(format: "%.1f km", kilometres)
    }

    // MARK: 旧版分项工具（保留 API 与纯逻辑测试）

    public static func isBreakdownMissing(_ breakdown: MatchScoreBreakdown) -> Bool {
        breakdown.routeSimilarity.value == 0
            && breakdown.capacityMatch.value == 0
            && breakdown.timeCompatibility.value == 0
    }

    static func percent(_ score: Score) -> Int {
        Int((score.value * 100).rounded())
    }
}

// MARK: - 底部主按钮 + 已选择态

/// 设计 11 底部主按钮：`选择这位承运人 · RM 189.00`；选中后按钮文案带 checkmark
/// 并出现「已选择 …，等待承运人确认」提示（本地状态，无伪造后端）。
struct CandidateDetailCTA: View {
    let candidate: MatchCandidate
    let isSelected: Bool
    let onSelect: () -> Void

    private var priceText: String? { candidate.price?.displayString }

    private var title: String {
        if let priceText {
            if isSelected {
                return CandidateDetailCopy.selectedTitle(price: priceText)
            }
            return CandidateDetailCopy.requestTitle(price: priceText)
        }
        return isSelected ? CandidateDetailCopy.selectedPlain : CandidateDetailCopy.requestPlain
    }

    private var name: String { candidate.displayName ?? candidate.vehicleModel ?? "" }

    var body: some View {
        VStack(spacing: AppSpacing.sm) {
            if isSelected {
                HStack(spacing: AppSpacing.xs) {
                    AppGlyphView(.checkCircle, size: 13, weight: .semibold)
                        .foregroundStyle(AppGlassColor.ok)
                        .accessibilityHidden(true)
                    Text(CandidateDetailCopy.selectedNotice(name: name))
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }

            AppButton(
                title,
                style: .primary,
                symbol: isSelected ? AppIcon.Field.confirm : nil,
                glass: true,
                action: onSelect
            )
        }
    }
}

// MARK: - 外壳

/// B6 页面外壳：玻璃画布 + 自绘玻璃页头（返回圆钮）+ 滚动内容 + 置底主按钮。
public struct CandidateDetailView: View {

    private let candidate: MatchCandidate
    private let context: CandidateDetailContext
    private let onRequest: () -> Void
    private let showsRequestButton: Bool

    @State private var selectionStore = CandidateSelectionStore.shared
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

    private var isSelected: Bool { selectionStore.isSelected(candidate) }

    private var titleName: String { candidate.displayName ?? candidate.vehicleModel ?? "" }

    public var body: some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: titleName,
                        subtitle: CandidateDetailCopy.profileSubtitle,
                        backLabel: L10n.text("map.picker.back"),
                        onBack: { dismiss() }
                    )
                    CandidateDetailContent(
                        candidate: candidate,
                        context: context,
                        onRequest: onRequest,
                        showsRequestButton: false,
                        isSelected: isSelected,
                        onSelect: { select() }
                    )
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CandidateDetailCTA(
                    candidate: candidate,
                    isSelected: isSelected,
                    onSelect: { select() }
                )
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.md)
                // T979（T970 复测 P1）：本页不隐藏悬浮玻璃 TabBar，而内层 safeAreaInset 拿不到
                // 外层 MainTabView 的浮条占位 → 主按钮/已选择提示行与浮条重叠。按 T940 先例
                // 自让出浮条占用（height 68 + bottomInset 18 + 间距 8 = 94）。
                .padding(.bottom, Self.glassTabBarClearance)
            }
        }
        .modifier(GlassNavBarHiddenModifier())
    }

    /// T979：与 `HomeView.glassTabBarClearance` 同口径的底部让位（复用浮条语义常量，无魔法数）。
    static var glassTabBarClearance: CGFloat {
        AppGlassTabBar<Int>.height + AppGlassTabBar<Int>.bottomInset + AppSpacing.sm
    }

    private func select() {
        withAnimation(.easeOut(duration: 0.15)) {
            selectionStore.select(candidate)
        }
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

    /// T960：换一个候选（不同姓名/车型/报价/绕行）用于验证「真实字段驱动渲染」。
    public static let alternate: MatchCandidate = makeAlternate()

    private static func makeAlternate() -> MatchCandidate {
        MatchCandidate(
            requestId: "REQ-2615",
            carrierId: "CAR-0002",
            score: score(0.88),
            detour: Distance.mockMeters(1_200),
            breakdown: MatchScoreBreakdown(
                routeSimilarity: score(0.9),
                capacityMatch: score(0.8),
                timeCompatibility: score(0.85),
                detourPenalty: score(0.95),
                total: score(0.88)
            ),
            displayName: "Daniel Tan",
            vehicleModel: "Van 2.8t",
            plateNumber: "BMA 2210",
            matchPercent: 88,
            price: Money(cents: 17_500),
            etaMinutes: 26
        )
    }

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
            detour: Distance.mockMeters(800),
            breakdown: MatchScoreBreakdown(
                routeSimilarity: score(routeSimilarity),
                capacityMatch: score(capacityMatch),
                timeCompatibility: score(timeCompatibility),
                detourPenalty: score(detourPenalty),
                total: score(total)
            ),
            displayName: "Aiman R.",
            vehicleModel: "Perodua Bezza",
            plateNumber: "WQK 8184",
            matchPercent: 96,
            price: Money(cents: 1_800),
            etaMinutes: 18
        )
    }
}
