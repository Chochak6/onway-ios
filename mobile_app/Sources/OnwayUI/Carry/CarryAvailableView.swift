import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案

/// C4 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
public enum CarryAvailableCopy {
    public static var title: String { L10n.text("carry.available.title") }
    public static var subtitle: String { L10n.text("carry.available.subtitle") }

    /// 当前路线卡上的「换一条」。
    public static var changeRoute: String { L10n.text("carry.available.change") }

    /// 空态。注意文案里没有「0 jobs」——不说数字，只说没有。
    public static var emptyTitle: String { L10n.text("carry.available.empty.title") }
    public static var emptyMessage: String { L10n.text("carry.available.empty.message") }

    /// 失败态。
    public static var errorTitle: String { L10n.text("carry.available.error.title") }
    public static var retry: String { L10n.text("carry.available.retry") }

    /// 「仅绕行 X km」。
    public static var detourFormat: String { L10n.text("carry.available.detour") }

    /// 报价：`RM 189`。
    public static func payout(_ amount: String) -> String {
        String(format: L10n.text("carry.available.payout"), amount)
    }
}

// MARK: - 数据

/// 一张可接任务卡需要的最小信息。
public struct CarryAvailableJob: Identifiable, Equatable, Sendable {
    public let id: String
    /// 货物与服务类型，如 `Small parcel · Express`。
    public let cargo: String
    /// 重量与尺寸摘要，如 `2 kg · 30×20×10 cm`。
    public let spec: String
    /// 报价（已格式化），如 `RM 18.00`。
    public let payout: String
    /// 绕行距离（已格式化），如 `0.8 km`。
    public let detour: String
    /// 起终点摘要。
    public let pickup: String
    public let dropoff: String
    /// 时间描述，如 `Pickup in 35 min`。
    public let timing: String

    public init(
        id: String,
        cargo: String,
        spec: String,
        payout: String,
        detour: String,
        pickup: String,
        dropoff: String,
        timing: String
    ) {
        self.id = id
        self.cargo = cargo
        self.spec = spec
        self.payout = payout
        self.detour = detour
        self.pickup = pickup
        self.dropoff = dropoff
        self.timing = timing
    }
}

/// 当前路线摘要（列表顶部的卡）。
public struct CarryCurrentRoute: Equatable, Sendable {
    public let summary: String
    public let detail: String

    public init(summary: String, detail: String) {
        self.summary = summary
        self.detail = detail
    }
}

/// 页面状态。
public enum CarryAvailableState: Equatable, Sendable {
    case loading
    case loaded(route: CarryCurrentRoute, jobs: [CarryAvailableJob])
    case failed
}

// MARK: - 内容层

/// C4 的内容层。无状态，可离屏渲染（`ImageRenderer` 渲染不了 ScrollView， 所以快照可拍内容层或 `CarryAvailableGlassScreen(scrolling: false)`）。
public struct CarryAvailableContent: View {

    private let state: CarryAvailableState
    private let onRetry: () -> Void
    private let onChangeRoute: () -> Void
    private let onSelectJob: (String) -> Void

    public init(
        state: CarryAvailableState,
        onRetry: @escaping () -> Void = {},
        onChangeRoute: @escaping () -> Void = {},
        onSelectJob: @escaping (String) -> Void = { _ in }
    ) {
        self.state = state
        self.onRetry = onRetry
        self.onChangeRoute = onChangeRoute
        self.onSelectJob = onSelectJob
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            switch state {
            case .loading:
                loadingView
            case .failed:
                failedView
            case .loaded(let route, let jobs):
                if jobs.isEmpty {
                    emptyView
                } else {
                    routeCard(route)
                    ForEach(jobs) { job in
                        jobCard(job)
                    }
                }
            }
        }
    }

    // MARK: 当前路线卡（设计 27 · 顶部 L2 玻璃）

    private func routeCard(_ route: CarryCurrentRoute) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            AppGlyphView(.route, size: 22, weight: .medium)
                .foregroundStyle(AppGlassColor.teal)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(route.summary)
                    .appGlassType(.t17)
                    .foregroundStyle(AppGlassColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
                Text(route.detail)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.70)
            }

            Spacer(minLength: AppSpacing.xs)

            AppPlainButton(action: onChangeRoute) {
                Text(CarryAvailableCopy.changeRoute)
                    .appGlassType(.t15)
                    .fontWeight(.medium)
                    .foregroundStyle(AppGlassColor.teal)
                    .frame(minHeight: AppTouchTarget.minimum)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { routeCardSurface }
    }

    /// T968：路线条按设计 27 走浅 teal 玻璃（深色为深 teal），与白色任务卡区分层级。
    /// 底仍是既有 L2 `glassStrong`，只叠一层品牌青柔光；描边/内高光/阴影沿用玻璃口径。
    private var routeCardSurface: some View {
        let shape = RoundedRectangle(cornerRadius: AppGlassRadius.card, style: .continuous)
        let level = AppGlassLevel.glassStrong
        return shape
            .fill(level.fill)
            .overlay {
                shape.fill(
                    LinearGradient(
                        colors: [AppGlassColor.teal2.opacity(0.30), AppGlassColor.soft2],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [level.innerHighlightColor, level.innerHighlightColor.opacity(0)],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.55)
                    ),
                    lineWidth: AppStroke.hairline
                )
            }
            .overlay {
                shape.strokeBorder(AppGlassColor.glassBorder, lineWidth: AppStroke.hairline)
            }
            .shadow(
                color: level.shadowColor,
                radius: level.shadowRadius,
                x: 0,
                y: level.shadowOffsetY
            )
    }

    // MARK: 任务卡（设计 27 · L1 玻璃卡 + 绕行距离必须显式给出）

    private func jobCard(_ job: CarryAvailableJob) -> some View {
        AppPlainButton(action: { onSelectJob(job.id) }) {
            AppGlassCard(.glass) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            Text(job.cargo)
                                .appGlassType(.t17)
                                .foregroundStyle(AppGlassColor.ink)
                            Text(job.spec)
                                .appGlassType(.t13)
                                .foregroundStyle(AppGlassColor.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: AppSpacing.xs)
                        VStack(alignment: .trailing, spacing: AppSpacing.xs) {
                            Text(job.payout)
                                .appGlassType(.t22)
                                .foregroundStyle(AppGlassColor.ink)
                                .monospacedDigit()
                            Text(job.timing)
                                .appGlassType(.t13)
                                .foregroundStyle(AppGlassColor.ink3)
                        }
                        .layoutPriority(1)
                    }

                    HStack(spacing: AppSpacing.xs) {
                        AppGlyphView(.route, size: 13, weight: .regular)
                            .foregroundStyle(AppGlassColor.teal)
                            .accessibilityHidden(true)
                        Text(String(format: CarryAvailableCopy.detourFormat, job.detour))
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                    }

                    Rectangle()
                        .fill(AppGlassColor.strip)
                        .frame(height: AppStroke.hairline)

                    HStack(spacing: AppSpacing.xs) {
                        AppGlyphView(.pickup, size: 13, weight: .regular)
                            .foregroundStyle(AppGlassColor.ink3)
                            .accessibilityHidden(true)
                        Text(job.pickup)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                            .lineLimit(1)
                        AppGlyphView(.forward, size: 11, weight: .medium)
                            .foregroundStyle(AppGlassColor.ink3)
                            .accessibilityHidden(true)
                        Text(job.dropoff)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                            .lineLimit(1)
                    }
                }
            }
            .contentShape(Rectangle())
        }
    }

    // MARK: 三态（玻璃）

    private var loadingView: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: AppGlassRadius.card, style: .continuous)
                    .fill(AppGlassLevel.glass.fill)
                    .frame(height: AppSpacing.xxl * 3)
                    .overlay {
                        RoundedRectangle(cornerRadius: AppGlassRadius.card, style: .continuous)
                            .strokeBorder(AppGlassColor.glassBorder, lineWidth: AppStroke.hairline)
                    }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(L10n.text("carry.available.loading")))
    }

    private var failedView: some View {
        VStack(spacing: AppSpacing.sm) {
            ZStack {
                Circle().fill(AppGlassColor.soft)
                AppGlyphView(.warning, size: 28, weight: .regular)
                    .foregroundStyle(AppGlassColor.teal)
            }
            .frame(width: AppSpacing.xxl * 2, height: AppSpacing.xxl * 2)
            .accessibilityHidden(true)

            Text(CarryAvailableCopy.errorTitle)
                .appGlassType(.t17)
                .foregroundStyle(AppGlassColor.ink)
                .multilineTextAlignment(.center)

            Text(L10n.text("carry.available.error.message"))
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            AppButton(CarryAvailableCopy.retry, style: .primary, glass: true) {
                onRetry()
            }
            .padding(.top, AppSpacing.xs)
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, AppSpacing.xl)
        .frame(maxWidth: .infinity)
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    private var emptyView: some View {
        let bubbleSide = AppSpacing.xxl * 3
        return VStack(spacing: 0) {
            AppGlyphView(.truck, size: 36, weight: .regular)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: bubbleSide, height: bubbleSide)
                .glassSurface(.glassStrong, radius: bubbleSide / 2)

            Text(CarryAvailableCopy.emptyTitle)
                .appGlassType(.t22)
                .foregroundStyle(AppGlassColor.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, AppSpacing.md)

            Text(CarryAvailableCopy.emptyMessage)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, AppSpacing.xs)

            AppPlainButton(action: onChangeRoute) {
                Text(CarryAvailableCopy.changeRoute)
                    .appGlassType(.t17)
                    .foregroundStyle(AppGlassColor.teal)
                    .padding(.horizontal, AppSpacing.lg)
                    .frame(minHeight: AppTouchTarget.minimum)
                    .glassSurface(.glassStrong, radius: AppRadius.capsule)
                    .contentShape(Capsule())
            }
            .padding(.top, AppSpacing.lg)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - 外壳（T866 玻璃页）

/// C4 页面外壳：`AppGlassCanvas` 画布 + `AppGlassPageHeader`（毛玻璃返回圆钮）+ 可滚动内容。
public struct CarryAvailableView: View {

    private let state: CarryAvailableState
    private let onRetry: () -> Void
    private let onChangeRoute: () -> Void
    private let onSelectJob: (String) -> Void

    public init(
        state: CarryAvailableState,
        onRetry: @escaping () -> Void = {},
        onChangeRoute: @escaping () -> Void = {},
        onSelectJob: @escaping (String) -> Void = { _ in }
    ) {
        self.state = state
        self.onRetry = onRetry
        self.onChangeRoute = onChangeRoute
        self.onSelectJob = onSelectJob
    }

    public var body: some View {
        CarryAvailableGlassScreen(
            state: state,
            onRetry: onRetry,
            onChangeRoute: onChangeRoute,
            onSelectJob: onSelectJob,
            scrolling: true
        )
    }
}

/// 内部玻璃页面（非 public，不单独计入 G-16）。
struct CarryAvailableGlassScreen: View {

    let state: CarryAvailableState
    let onRetry: () -> Void
    let onChangeRoute: () -> Void
    let onSelectJob: (String) -> Void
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
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppGlassPageHeader(
                title: CarryAvailableCopy.title,
                subtitle: CarryAvailableCopy.subtitle,
                backLabel: L10n.text("map.picker.back"),
            )
            CarryAvailableContent(
                state: state,
                onRetry: onRetry,
                onChangeRoute: onChangeRoute,
                onSelectJob: onSelectJob
            )
            .padding(.top, emptyTopGap)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.xs)
        .padding(.bottom, AppSpacing.xxl * 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyTopGap: CGFloat {
        if case .loaded(_, let jobs) = state, jobs.isEmpty {
            return AppSpacing.xxl * 6
        }
        return 0
    }
}

// MARK: - Previews

#Preview("C4 · 可接任务（玻璃）") {
    CarryAvailableView(
        state: .loaded(
            route: CarryCurrentRoute(
                summary: "Pavilion KL → Mid Valley",
                detail: "Departing 14:30 · Perodua Bezza"
            ),
            jobs: [
                CarryAvailableJob(
                    id: "J-1",
                    cargo: "Small parcel · Express",
                    spec: "2 kg · 30×20×10 cm",
                    payout: "RM 18.00",
                    detour: "0.8 km",
                    pickup: "Pavilion KL",
                    dropoff: "Mid Valley",
                    timing: "Pickup in 35 min"
                )
            ]
        )
    )
}

#Preview("C4 · 空（玻璃）") {
    CarryAvailableView(
        state: .loaded(
            route: CarryCurrentRoute(summary: "Pavilion KL → Mid Valley", detail: "Departing 14:30 · Perodua Bezza"),
            jobs: []
        )
    )
}
