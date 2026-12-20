import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案

/// B5 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
public enum MatchesCopy {
    /// 导航标题。
    public static var title: String { L10n.text("matches.title") }

    /// 副标题（无候选 / 失败 / 非法时用）：`Carriers along your route`。
    public static var subtitle: String { L10n.text("matches.subtitle") }

    /// 副标题（有候选时用）：`3 matches`。
    public static func count(_ value: Int) -> String {
        String(format: L10n.text("matches.count"), String(value))
    }


    // MARK: 无候选（正常业务结果，不给重试）

    public static var emptyTitle: String { L10n.text("matches.empty.title") }
    public static var emptyMessage: String { L10n.text("matches.empty.message") }

    /// 无候选出口提示（T661）：换时段 / 扩大范围再试，不编造催单类出口。
    public static var emptyHint: String { L10n.text("matches.empty.hint") }

    /// 有候选页底等待状态（T661）：等承运方接单、列表自动刷新。
    public static var waiting: String { L10n.text("matches.waiting") }

    /// T960：已选择某位承运人（本地选择态，回列表后该候选也跟着显示）。
    public static var selectedBadge: String { L10n.text("matches.selectedBadge") }

    /// T959：候选卡整卡读屏标签（设计 10 / T955 P2-7）：
    /// `Aina Rahman，匹配度 96%，RM 189`。此前 `CandidateCard` 的整卡 Button 无 label（空串）。
    public static func candidateAccessibilityLabel(_ candidate: CandidateSummary) -> String {
        L10n.text("matches.candidate.a11y", [
            candidate.displayName,
            String(candidate.matchPercent),
            candidate.priceText,
        ])
    }

    // MARK: 路线服务失败（故障，可重试）

    public static var failedTitle: String { L10n.text("matches.failed.title") }
    public static var failedMessage: String { L10n.text("matches.failed.message") }
    public static var retry: String { L10n.text("matches.retry") }

    /// 本页所有可见文案。供测试断言「不含身份语义 / 不出现 Confirm 类措辞」。
    public static var allStrings: [String] {
        [
            title,
            subtitle,
            count(2),
            emptyTitle, emptyMessage, emptyHint, waiting, selectedBadge,
            failedTitle, failedMessage, retry,
        ]
    }
}

// MARK: - Domain → 展示模型（UI 层的兜底，不是新模型）

extension MatchCandidate {

    /// 把 Domain 候选转成卡片要的 `CandidateSummary`。
    func cardSummary() -> CandidateSummary? {
        guard let price else { return nil }

        let name = displayName ?? "Carrier #\(carrierId)"

        return CandidateSummary(
            userId: carrierId,
            displayName: name,
            initials: Self.initials(of: name),
            vehicleModel: vehicleModel ?? "—",
            plateNumber: plateNumber ?? "—",
            matchPercent: matchPercent ?? Int((score.value * 100).rounded()),
            priceRM: price,
            etaMinutes: etaMinutes ?? 0
        )
    }

    private static func initials(of name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace })
        let letters = words
            .compactMap { $0.first }
            .filter { $0.isLetter }
            .prefix(2)
        guard !letters.isEmpty else { return "#" }
        return String(letters).uppercased()
    }
}

// MARK: - 内容层

/// B5 的内容层。**无状态**（状态全在传入的 `MatchResult` 里），可离屏渲染。
public struct MatchesContent: View {

    // MARK: 依赖

    @State private var selectionStore = CandidateSelectionStore.shared

    private let result: MatchResult

    private let pickupName: String?
    private let dropoffName: String?

    private let onRequest: (String) -> Void

    private let onRetry: () -> Void

    private let isLoading: Bool

    // MARK: 初始化

    public init(
        result: MatchResult,
        pickupName: String? = nil,
        dropoffName: String? = nil,
        isLoading: Bool = false,
        onRequest: @escaping (String) -> Void = { _ in },
        onRetry: @escaping () -> Void = {}
    ) {
        self.result = result
        self.pickupName = pickupName
        self.dropoffName = dropoffName
        self.isLoading = isLoading
        self.onRequest = onRequest
        self.onRetry = onRetry
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if isLoading {
                skeletonLoading
            } else {
                switch result {
                case .candidates(let pool):
                    candidateList(pool)

                case .noEligibleCandidate:
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        EmptyStateView(
                            variant: .noMatch,
                            title: MatchesCopy.emptyTitle,
                            message: MatchesCopy.emptyMessage,
                            style: .glass
                        )
                        emptyHintLine
                    }

                case .routeServiceFailed:
                    EmptyStateView(
                        variant: .routeFailure,
                        title: MatchesCopy.failedTitle,
                        message: MatchesCopy.failedMessage,
                        primaryAction: EmptyAction(
                            title: MatchesCopy.retry,
                            handler: onRetry
                        ),
                        style: .glass
                    )

                case .invalidInput(let errors):
                    invalidInputView(errors)
                }
            }
        }
    }

    // MARK: - 加载中（T460）

    private var skeletonLoading: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            routeSummary
                .opacity(Self.skeletonTextOpacity)
                .accessibilityHidden(true)

            LoadingIndicator(
                style: .skeleton,
                skeletonRows: 3,
                skeletonRowHeight: 116,
                skeletonAnimates: true
            )
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
    }

    private static let skeletonTextOpacity: Double = 0.35

    /// 与 `CandidateCard` 的整卡点击守卫同一口径（requesting / disabled / error 时不当作可点）。
    private static func isCandidateTappable(_ candidate: CandidateSummary) -> Bool {
        !candidate.isRequesting && !candidate.isDisabled && candidate.requestErrorMessage == nil
    }

    // MARK: - 有候选

    /// 候选列表。
    @ViewBuilder
    private func candidateList(_ pool: [MatchCandidate]) -> some View {
        let entries = pool.compactMap { candidate in
            candidate.cardSummary().map { (candidate: candidate, summary: $0) }
        }

        if entries.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                EmptyStateView(
                    variant: .noMatch,
                    title: MatchesCopy.emptyTitle,
                    message: MatchesCopy.emptyMessage,
                    style: .glass
                )
                emptyHintLine
            }
        } else {
            routeSummary
            VStack(spacing: AppSpacing.md) {
                ForEach(entries, id: \.summary.userId) { entry in
                    VStack(spacing: AppSpacing.xs) {
                        CandidateCard(
                            candidate: entry.summary,
                            glass: true,
                            onRequest: { onRequest(entry.summary.userId) }
                        )
                        // T959：整卡是一个带名字的读屏元素（此前 Button label 为空串，信息只在子 StaticText）。
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(MatchesCopy.candidateAccessibilityLabel(entry.summary))
                        .accessibilityAddTraits(Self.isCandidateTappable(entry.summary) ? .isButton : [])
                        .accessibilityAction {
                            guard Self.isCandidateTappable(entry.summary) else { return }
                            onRequest(entry.summary.userId)
                        }
                        if selectionStore.isSelected(entry.candidate) {
                            HStack(spacing: AppSpacing.xs) {
                                AppGlyphView(.checkCircle, size: 13, weight: .semibold)
                                    .foregroundStyle(AppGlassColor.teal)
                                    .accessibilityHidden(true)
                                Text(MatchesCopy.selectedBadge)
                                    .appGlassType(.t13)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(AppGlassColor.teal)
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                }
            }
            Text(MatchesCopy.waiting)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var emptyHintLine: some View {
        Text(MatchesCopy.emptyHint)
            .appGlassType(.t13)
            .foregroundStyle(AppGlassColor.ink2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 顶部摘要行：`Pavilion KL › Mid Valley Megamall`。
    @ViewBuilder
    private var routeSummary: some View {
        if let pickupName, let dropoffName,
           !pickupName.isEmpty, !dropoffName.isEmpty {
            HStack(spacing: AppSpacing.xs) {
                AppGlyphView(.pickup, size: 12, weight: .regular)
                    .foregroundStyle(AppGlassColor.ink3)
                    .accessibilityHidden(true)
                Text(pickupName)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                AppGlyphView(.forward, size: 10, weight: .semibold)
                    .foregroundStyle(AppGlassColor.ink3)
                    .accessibilityHidden(true)
                Text(dropoffName)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppSpacing.xs)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - 入参非法

    private func invalidInputView(_ errors: [FieldError]) -> some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(errors.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                        AppGlyphView(.warning, size: 13, weight: .regular)
                            .foregroundStyle(AppGlassColor.danger)
                            .accessibilityHidden(true)
                        Text(FieldErrorText.text(for: errors[index]))
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// MARK: - 外壳

/// B5 的外壳：`AppScreen` + 导航标题 + 副标题。
public struct MatchesView: View {

    private let result: MatchResult
    private let content: MatchesContent

    private let onRefresh: (() async -> Bool)?

    @State private var showRefreshFailed = false

    @Environment(\.dismiss) private var dismiss

    /// 失败，此时保留下拉前的内容、只弹一次轻提示。传 `nil` 则不支持下拉刷新
    public init(
        result: MatchResult,
        pickupName: String? = nil,
        dropoffName: String? = nil,
        isLoading: Bool = false,
        onRefresh: (() async -> Bool)? = nil,
        onRequest: @escaping (String) -> Void = { _ in },
        onRetry: @escaping () -> Void = {}
    ) {
        self.result = result
        self.onRefresh = onRefresh
        self.content = MatchesContent(
            result: result,
            pickupName: pickupName,
            dropoffName: dropoffName,
            isLoading: isLoading,
            onRequest: onRequest,
            onRetry: onRetry
        )
    }

    public var body: some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: MatchesCopy.title,
                        subtitle: subtitle,
                        backLabel: L10n.text("map.picker.back"),
                    )
                    content
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .modifier(RefreshModifier(onRefresh: onRefresh, showFailure: $showRefreshFailed))
        }
        // T1011（用户指令）：不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，不自绘圆钮。
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .appToast(
            isPresented: $showRefreshFailed,
            message: L10n.text("common.loadFailed"),
            tone: .info
        )
    }

    private var subtitle: String {
        if case .candidates(let pool) = result {
            let renderable = pool.filter { $0.cardSummary() != nil }.count
            if renderable > 0 {
                return MatchesCopy.count(renderable)
            }
        }
        return MatchesCopy.subtitle
    }
}

// MARK: - 玻璃页面隐藏系统导航栏（T862）

/// 玻璃页面用自绘页头（`AppGlassPageHeader`，含返回圆钮）→ 隐藏系统导航栏， 避免系统大标题 / 返回键与自绘页头叠成两份。
struct GlassNavBarHiddenModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbar(.hidden, for: .navigationBar)
        #else
        content
        #endif
    }
}

// MARK: - 下拉刷新（T460）

private struct RefreshModifier: ViewModifier {

    let onRefresh: (() async -> Bool)?
    @Binding var showFailure: Bool

    func body(content: Content) -> some View {
        if let onRefresh {
            content.refreshable {
                let succeeded = await onRefresh()
                if !succeeded {
                    showFailure = true
                }
            }
        } else {
            content
        }
    }
}

// MARK: - Previews 与样例

#Preview("B5 · 有候选") {
    MatchesContent(
        result: MatchesSample.filled,
        pickupName: "Pavilion KL",
        dropoffName: "Mid Valley Megamall"
    )
    .padding(AppSpacing.pageHorizontal)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(AppGlassCanvas())
}

#Preview("B5 · 无候选") {
    MatchesContent(result: .noEligibleCandidate)
        .padding(AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppGlassCanvas())
}

#Preview("B5 · 路线服务失败") {
    MatchesContent(result: .routeServiceFailed(.timeout))
        .padding(AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppGlassCanvas())
}

/// 预览与快照用的样例数据。
enum MatchesSample {

    /// 三条候选，**已按 score 降序**（与「服务端已排好」的契约一致）。
    static var filled: MatchResult {
        .candidates(candidates)
    }

    /// 候选本体。
    static let candidates: [MatchCandidate] = {
        let rows: [(String, Double, Int, String, String, String, Int, Int, Int)] = [
            ("carrier-1", 0.96, 800, "Amir Rahman", "Cold Van", "WQK 8184", 96, 18900, 18),
            ("carrier-2", 0.88, 1200, "Siti Nurhaliza", "Perodua Bezza", "BKV 2290", 88, 21500, 25),
            ("carrier-3", 0.74, 2100, "Daniel Tan", "Toyota Hilux", "VCT 7701", 74, 24000, 34),
        ]
        return rows.compactMap { row in
            let (carrierId, total, detourMeters, name, model, plate, percent, cents, eta) = row
            guard let totalScore = Score(total),
                  let detour = Distance(meters: detourMeters),
                  let price = Money(cents: cents),
                  let routeSimilarity = Score(0.90),
                  let capacityMatch = Score(0.80),
                  let timeCompatibility = Score(0.85),
                  let detourPenalty = Score(0.95)
            else { return nil }

            return MatchCandidate(
                requestId: "req-1",
                carrierId: carrierId,
                score: totalScore,
                detour: detour,
                breakdown: MatchScoreBreakdown(
                    routeSimilarity: routeSimilarity,
                    capacityMatch: capacityMatch,
                    timeCompatibility: timeCompatibility,
                    detourPenalty: detourPenalty,
                    total: totalScore
                ),
                displayName: name,
                vehicleModel: model,
                plateNumber: plate,
                matchPercent: percent,
                price: price,
                etaMinutes: eta
            )
        }
    }()

    /// 字段全缺的候选：用来证明兜底口径（`Carrier #id` / `—` / 百分比由 score 换算）
    static func missingDisplayFields() -> MatchCandidate? {
        guard let score = Score(0.5), let detour = Distance(meters: 500),
              let s = Score(0.5), let m = Score(0.5), let t = Score(0.5), let d = Score(0.5),
              let price = Money(cents: 10000)
        else { return nil }
        return MatchCandidate(
            requestId: "req-1",
            carrierId: "carrier-x",
            score: score,
            detour: detour,
            breakdown: MatchScoreBreakdown(
                routeSimilarity: s, capacityMatch: m,
                timeCompatibility: t, detourPenalty: d, total: score
            ),
            price: price
        )
    }

    /// 没有报价的候选：必须被 `cardSummary()` 过滤掉。
    static func missingPrice() -> MatchCandidate? {
        guard let score = Score(0.5), let detour = Distance(meters: 500),
              let s = Score(0.5), let m = Score(0.5), let t = Score(0.5), let d = Score(0.5)
        else { return nil }
        return MatchCandidate(
            requestId: "req-1",
            carrierId: "carrier-y",
            score: score,
            detour: detour,
            breakdown: MatchScoreBreakdown(
                routeSimilarity: s, capacityMatch: m,
                timeCompatibility: t, detourPenalty: d, total: score
            ),
            displayName: "No Price"
        )
    }
}
