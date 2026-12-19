// OnwayUI —— C4 可接任务列表（M-07）
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页解决什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 承运方发布了路线之后，需要看到「有哪些货顺路可以带」。
// 没有这一页，C1–C3 发布完就断了 —— 用户不知道下一步能干什么。
//
// ─────────────────────────────────────────────────────────────────
// 设计稿的核心约束：绕行距离必须显式给出
// ─────────────────────────────────────────────────────────────────
//
//   `DesignPreview/Screens/C4AvailableJobsScreen.swift` 第一句注释：
//   「关键：绕行距离必须显式给出，不能只说『顺路』」
//
//   所以每张任务卡都有一个 `Only 0.8 km off your route` 这样的行。
//   只说「顺路」等于让用户自己猜要绕多远 —— 而绕多远正是他决定接不接的依据。
//
// ─────────────────────────────────────────────────────────────────
// 四态必须齐全（M-07-10 / 11 / 12）
// ─────────────────────────────────────────────────────────────────
//
//   加载中 —— 不显示「0 matching jobs」，那是把「还没拉到」说成「没有」
//   空     —— 「Nothing along your route」+ 引导去发布运力
//   失败   —— 错误 + 重试，**与空态分开**
//   正常   —— 路线卡 + 任务列表
//
//   空态与失败混在一起是最常见的错误：用户看到「没有顺路的活」，
//   实际上是网络断了。他关掉页面就不会再来了。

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
    ///
    /// 用 `%@` 占位符而不是字符串拼接 —— 单位（km / m）由格式化决定，
    /// 拼接会让不同语言下的语序出错。
    public static var detourFormat: String { L10n.text("carry.available.detour") }

    /// 报价：`RM 189`。
    public static func payout(_ amount: String) -> String {
        String(format: L10n.text("carry.available.payout"), amount)
    }
}

// MARK: - 数据

/// 一张可接任务卡需要的最小信息。
///
/// 为什么不直接用 `OrderSummary`：那个没有「绕行距离」和「报价展示形态」，
/// 而这两样是这一页的**核心决策依据**。用一个专门的展示模型，
/// 让「这一页需要什么」在类型上就看得出来。
public struct CarryAvailableJob: Identifiable, Equatable, Sendable {
    public let id: String
    /// 货物与服务类型，如 `Small parcel · Express`。
    public let cargo: String
    /// 重量与尺寸摘要，如 `2 kg · 30×20×10 cm`。
    public let spec: String
    /// 报价（已格式化），如 `RM 18.00`。
    public let payout: String
    /// 绕行距离（已格式化），如 `0.8 km`。
    ///
    /// **不允许为空**。设计稿明确要求显式给出。如果服务端算不出来，
    /// 这条任务就不该出现在列表里 —— 让用户点进去才发现不知道要绕多远，
    /// 比直接不显示更糟。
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
    public let summary: String   // `Pavilion KL → Mid Valley`
    public let detail: String    // `Departing 14:30 · Perodua Bezza`

    public init(summary: String, detail: String) {
        self.summary = summary
        self.detail = detail
    }
}

/// 页面状态。
///
/// **四态做成枚举而不是用 `isLoading` / `error` 两个 Bool 组合**：
/// 两个 Bool 有四种组合，其中一种是「既在加载又有错误」——
/// 那是表达不了的态，用 Bool 就会有人写出那个分支。
public enum CarryAvailableState: Equatable, Sendable {
    case loading
    case loaded(route: CarryCurrentRoute, jobs: [CarryAvailableJob])
    case failed
}

// MARK: - 内容层

/// C4 的内容层。无状态，可离屏渲染（`ImageRenderer` 渲染不了 ScrollView，
/// 所以快照可拍内容层或 `CarryAvailableGlassScreen(scrolling: false)`）。
///
/// T866 玻璃重设计：页头/画布由外壳提供；本层全部走 OnwayUIKit glass 原语
/// （`AppGlassCard` / `glassSurface` / `AppButton(glass:)` / `AppPlainButton` / `AppGlyphView`），
/// 颜色/圆角/字阶只用 `AppGlass*`。交互、数据模型与全部文案原样保留。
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
                    // 设计 30-carry-empty：空态只留居中引导，不再先摆一张空路线卡。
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

            // 行内文字动作：原生 AppPlainButton（Button + .plain），不用 AppButton(.text)
            // 以免被撑成主按钮；触控仍 ≥ AppTouchTarget.minimum。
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
        .glassSurface(.glassStrong, radius: AppGlassRadius.card)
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

                    // 绕行距离。设计稿要求「必须显式给出，不能只说顺路」。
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

    /// 加载态：骨架玻璃条，不显示「0 jobs」。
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

    /// 失败态：玻璃面板 + 玻璃主按钮重试，与空态分开。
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

    /// 空态（设计 30-carry-empty）：96pt 玻璃圆托卡车图标 + 标题/说明 + 更换路线胶囊。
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
/// 旧 AppScreen 改为玻璃壳；导航动作仍是原生 dismiss，交互/数据/文案不变。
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
/// `scrolling: false` 只给离屏快照用（ImageRenderer 不布局 ScrollView 内容），
/// 真实页面恒为 `true`；两种模式的页头/内容排布完全相同。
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
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppGlassPageHeader(
                title: CarryAvailableCopy.title,
                subtitle: CarryAvailableCopy.subtitle,
                backLabel: L10n.text("map.picker.back"),
                onBack: { dismiss() }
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

    /// 设计 30：空态在标题下方留出呼吸区，让引导块落在页面中段。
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
