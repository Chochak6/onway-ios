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
/// 所以快照拍这一层，不拍套了 `AppScreen` 的外壳）。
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
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            switch state {
            case .loading:
                loadingView
            case .failed:
                failedView
            case .loaded(let route, let jobs):
                routeCard(route)
                if jobs.isEmpty {
                    emptyView
                } else {
                    ForEach(jobs) { job in
                        jobCard(job)
                    }
                }
            }
        }
    }

    // MARK: 当前路线卡

    private func routeCard(_ route: CarryCurrentRoute) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: AppIcon.Field.route)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.primaryActionFill)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(route.summary)
                    .font(AppFont.subheadline.weight(.medium))
                    .foregroundStyle(AppColor.textPrimary)
                Text(route.detail)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: AppSpacing.xs)

            // 这里**不用** `AppButton(.text)`：它的字号与内边距由组件内定，
            // 会把设计稿里的行内小字撑成一个视觉上的主按钮。
            // 门禁 G-14 禁的是裸 `Button(` 构造，不是禁「可点的文字」——
            // 用 `contentShape` + `onTapGesture` 得到同样的语义，
            // 且字号与配色仍走 token。
            // T804：改用 `AppPlainButton`（原生 Button + `.plain`）包同一文字，语义由系统给。
            AppPlainButton(action: onChangeRoute) {
                Text(CarryAvailableCopy.changeRoute)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.primaryActionFill)
                    .frame(minHeight: AppTouchTarget.minimum)
                    .contentShape(Rectangle())
            }
        }
        .padding(AppSpacing.sm)
        .background {
            RoundedRectangle(cornerRadius: AppSpacing.sm, style: .continuous)
                .fill(AppColor.primaryContainer)
        }
    }

    // MARK: 任务卡

    private func jobCard(_ job: CarryAvailableJob) -> some View {
        AppPlainButton(action: { onSelectJob(job.id) }) {
            CardContainer(isInteractive: true) {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            Text(job.cargo)
                                .font(AppFont.body.weight(.medium))
                                .foregroundStyle(AppColor.textPrimary)
                            Text(job.spec)
                                .font(AppFont.caption)
                                .foregroundStyle(AppColor.textSecondary)
                        }
                        Spacer(minLength: AppSpacing.xs)
                        VStack(alignment: .trailing, spacing: AppSpacing.xs) {
                            Text(job.payout)
                                .font(AppFont.monoDigits)
                                .foregroundStyle(AppColor.textPrimary)
                            Text(job.timing)
                                .font(AppFont.caption)
                                .foregroundStyle(AppColor.textDisabled)
                        }
                    }

                    // 绕行距离。设计稿要求「必须显式给出，不能只说顺路」。
                    HStack(spacing: AppSpacing.xs) {
                        Image(systemName: AppIcon.Field.route)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.primaryActionFill)
                        Text(String(format: CarryAvailableCopy.detourFormat, job.detour))
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.primaryActionFill)
                    }

                    Divider().overlay(AppColor.glassHairline)

                    HStack(spacing: AppSpacing.xs) {
                        Image(systemName: AppIcon.Field.pickup)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textDisabled)
                        Text(job.pickup)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(1)
                        Image(systemName: AppIcon.Nav.forward)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textDisabled)
                        Text(job.dropoff)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .contentShape(Rectangle())
        }
    }

    // MARK: 三态

    /// 加载态。
    ///
    /// **不显示「0 matching jobs」** —— 那是把「还没拉到」说成「没有」。
    /// 用骨架条，让用户知道内容正在来。
    private var loadingView: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(AppColor.tileFill)
                    .frame(height: AppSpacing.xxl * 3)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(L10n.text("carry.available.loading")))
    }

    /// 失败态。**必须有重试**，且与空态区分开。
    private var failedView: some View {
        EmptyStateView(
            variant: .routeFailure,
            title: CarryAvailableCopy.errorTitle,
            message: L10n.text("carry.available.error.message"),
            primaryAction: EmptyAction(title: CarryAvailableCopy.retry, handler: onRetry)
        )
    }

    /// 空态。真的没有顺路的活，引导去发布运力。
    private var emptyView: some View {
        EmptyStateView(
            variant: .noData,
            title: CarryAvailableCopy.emptyTitle,
            message: CarryAvailableCopy.emptyMessage
        )
    }
}

// MARK: - 外壳

/// C4 页面外壳。套 `AppScreen` 提供大标题与导航栏。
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
        AppScreen(
            title: CarryAvailableCopy.title,
            subtitle: CarryAvailableCopy.subtitle
        ) {
            CarryAvailableContent(
                state: state,
                onRetry: onRetry,
                onChangeRoute: onChangeRoute,
                onSelectJob: onSelectJob
            )
        }
    }
}
