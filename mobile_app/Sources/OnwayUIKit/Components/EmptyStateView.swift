// OnwayUIKit —— 业务组件：空态
//
// 规格来源：COMPONENTS.md §3.7（EmptyStateView）+ §3.7.9（与 error 态的强制区分）
// 实拍依据：p121（`No sender orders yet`）
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么 `noMatch` 与 `routeFailure` 必须是两个 case
// ─────────────────────────────────────────────────────────────────────────
// 这是项目最基本的一条要求（NFR-12）：**业务结果为空**与**系统算不出来**
// 必须让用户能区分开。
//
// | | noMatch | routeFailure |
// |---|---|---|
// | 图标 | magnifyingglass | exclamationmark.triangle |
// | 标题 | No suitable trips yet | Route calculation failed |
// | 主操作 | Widen conditions | Retry |
// | 含义 | 系统算了，确实没人顺路 | 系统没算出来 |
// | 该不该重试 | **不该** | 该 |
//
// 合成一个 case 的后果是具体的、最坏的那一种：路线服务挂了，界面却告诉用户
// 「没人顺路」。用户于是去放宽条件、改时间段，折腾一圈也找不到人——而实际上
// 只是系统没算。所以这两个 case 的分开不是风格问题，是产品对错问题。
//
// 与之配套：**图标由 variant 决定，不做成调用方参数。** 规格 §3.7.2 的 API 表
// 里列了 `icon: String`，但一旦 icon 可自由传入，上表的视觉区分就退化成
// 「调用方自觉」，`routeFailure` 传个放大镜照样编得过。这里改成由枚举自带，
// `noMatch` 与 `routeFailure` 在类型层面就不可能有同一个图标——与 StatusChip
// 收枚举是同一个思路。需要自定义图标时加 case，不要在调用点覆盖。

// ── T870（玻璃重设计 ②c，additive）────────────────────────────────────────
// 新增 `EmptyStateViewStyle.glass`（14-feedback 板「Empty state」）：
//   `glass` 玻璃卡（28 圆角，内边距 22×16）+ 62pt `soft` 圆底 teal 图标（`AppGlyphView` 28pt）
//   + 标题 t17 ink（上距 10）+ 说明 t13 ink2（上距 3）；操作按钮仍走既有 `actionStack`。
//   默认 `.standard` 的视图树与旧值一字未动 → 旧页面与旧快照 0 漂移。

import SwiftUI

// MARK: - 空态变体

public enum EmptyStateVariant: Sendable, Equatable, CaseIterable {
    /// 业务上就是没有任何数据（p121：新账号还没有订单）。
    case noData
    /// 系统算过了，确实没有匹配结果。**重试无意义**。
    case noMatch
    /// 系统没算出来（路线服务失败等）。**可以重试**。
    case routeFailure

    /// 图标。由变体决定，调用方不可覆盖。
    var icon: String {
        EmptyStateVariant.icon(for: self)
    }

    /// 默认标题。调用方可按场景换文案，但换不掉图标与操作语义的对应关系。
    var defaultTitle: String {
        EmptyStateVariant.defaultTitle(for: self)
    }

    /// 主操作的默认文案。同样是变体属性——`Retry` 只能出现在 routeFailure 上。
    var defaultPrimaryTitle: String? {
        EmptyStateVariant.defaultPrimaryTitle(for: self)
    }

    // MARK: - 可单测的纯逻辑
    //
    // 抽成 static 纯函数的原因：这是**整个项目最容易被人合回去的一处**。
    // 「多一个 case 好麻烦，干脆都用一个图标 + Retry 吧」这个改动看起来无害，
    // 实际会让路线服务故障时显示「没人顺路」——把系统故障说成业务结果。
    // 抽出来之后，三条映射可以用 3 个断言钉死，不需要渲染也不依赖快照。

    /// 图标映射。`noMatch` 与 `routeFailure` 必须不同——这是 §3.7.9 的视觉区分基础。
    static func icon(for variant: EmptyStateVariant) -> String {
        switch variant {
        case .noData:       return "tray"
        case .noMatch:      return "magnifyingglass"
        case .routeFailure: return "exclamationmark.triangle"
        }
    }

    static func defaultTitle(for variant: EmptyStateVariant) -> String {
        switch variant {
        case .noData:       return "Nothing here yet"
        case .noMatch:      return "No suitable trips yet"
        case .routeFailure: return "Route calculation failed"
        }
    }

    static func defaultPrimaryTitle(for variant: EmptyStateVariant) -> String? {
        switch variant {
        case .noData:       return nil
        case .noMatch:      return "Widen conditions"
        case .routeFailure: return "Retry"
        }
    }

    /// 玻璃变体的语义图标（`AppGlyphView`，换图标只改 AppGlyph 一处）。
    /// `noData` 用货车（14-feedback 的空态示例）；`noMatch` 放大镜；`routeFailure` 警告三角
    /// —— 与旧 `icon` 的三条语义一一对应（只是把 tray 换成更贴合配送语境的货车）。
    var glassGlyph: AppGlyph {
        switch self {
        case .noData:       return .truck
        case .noMatch:      return .search
        case .routeFailure: return .warning
        }
    }
}

/// 空态皮肤（T870 additive）。
public enum EmptyStateViewStyle: Sendable {
    /// 旧默认：旧插图圆底 + AppFont/AppColor（既有像素不变）。
    case standard
    /// 玻璃：`glass` 玻璃卡 + 62pt soft 圆底 + t17/t13 新字阶（14-feedback 板）。
    case glass
}

/// 14-feedback 空态示例的尺寸：`.glass card padding:22px 16px`；圆底 62、图标 28；
/// 标题上距 10、说明上距 3。
private enum EmptyStateGlassMetrics {
    static let illustrationSide: CGFloat = 62
    static let glyphSize: CGFloat = 28
    static let verticalPadding: CGFloat = 22
    static let titleTopGap: CGFloat = 10
    static let messageTopGap: CGFloat = 3
}

// MARK: - 操作

/// 空态里的一个操作项。
///
/// 规格原样保留（§3.7.2）：`title` + `handler`。
/// handler 非逃逸不可用，因为要存进 View 里等用户点击。
public struct EmptyAction {
    public let title: String
    public let handler: () -> Void

    public init(title: String, handler: @escaping () -> Void) {
        self.title = title
        self.handler = handler
    }
}

// MARK: - 组件

public struct EmptyStateView: View {

    private let variant: EmptyStateVariant
    private let title: String
    private let message: String
    private let primaryAction: EmptyAction?
    private let secondaryAction: EmptyAction?
    private let isPrimaryDisabled: Bool
    private let style: EmptyStateViewStyle

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 插图基准 120pt。AX3 下缩到 80——不给插图抢空间（§3.7.7）。
    @ScaledMetric(relativeTo: .title2) private var illustrationSize: CGFloat = 120

    /// AX3 下插图的目标尺寸。规格给的绝对值 80，不随字号再放大。
    private let accessibilityIllustrationSize: CGFloat = 80

    public init(
        variant: EmptyStateVariant,
        title: String? = nil,
        message: String,
        primaryAction: EmptyAction? = nil,
        secondaryAction: EmptyAction? = nil,
        isPrimaryDisabled: Bool = false,
        style: EmptyStateViewStyle = .standard
    ) {
        self.variant = variant
        self.title = title ?? variant.defaultTitle
        self.message = message
        self.primaryAction = primaryAction
        self.secondaryAction = secondaryAction
        self.isPrimaryDisabled = isPrimaryDisabled
        self.style = style
    }

    public var body: some View {
        switch style {
        case .standard:
            standardBody
        case .glass:
            glassBody
        }
    }

    // MARK: 旧默认（T870 未改一个修饰器：旧快照逐像素不变）

    private var standardBody: some View {
        VStack(spacing: AppSpacing.md) {
            illustration

            Text(title)
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(message)
                .font(AppFont.callout)
                .foregroundStyle(AppColor.textSecondary)
                .multilineTextAlignment(.center)
                // 说明最多 3 行后省略（§3.7.7）
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            actionStack
        }
        .padding(AppSpacing.lg)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }

    // MARK: 玻璃（T870 新增；14-feedback「Empty state」）

    private var glassBody: some View {
        VStack(spacing: 0) {
            glassIllustration

            Text(title)
                .appGlassType(.t17)
                .foregroundStyle(AppGlassColor.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, EmptyStateGlassMetrics.titleTopGap)

            Text(message)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.center)
                // 说明最多 3 行后省略（§3.7.7 同一口径）
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, EmptyStateGlassMetrics.messageTopGap)

            if primaryAction != nil || secondaryAction != nil {
                actionStack
            }
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, EmptyStateGlassMetrics.verticalPadding)
        .frame(maxWidth: .infinity)
        .glassSurface(.glass, radius: AppGlassRadius.card)
        .accessibilityElement(children: .contain)
    }

    /// 62pt `soft` 圆底 + 28pt teal 语义图标（`AppGlyphView`）。
    private var glassIllustration: some View {
        ZStack {
            Circle().fill(AppGlassColor.soft)
            AppGlyphView(variant.glassGlyph, size: EmptyStateGlassMetrics.glyphSize, weight: .regular)
                .foregroundStyle(AppGlassColor.teal)
        }
        .frame(width: EmptyStateGlassMetrics.illustrationSide, height: EmptyStateGlassMetrics.illustrationSide)
        // 图标与标题同义，对 VoiceOver 是噪音，直接隐藏
        .accessibilityHidden(true)
    }

    // MARK: - 插图

    private var illustration: some View {
        // HTML v3：图标圆底 60pt（现 120 插图圆过大，收至规格值；AX3 80 的旧档随之弃）。
        ZStack {
            Circle()
                .fill(AppColor.primaryContainer)
            Image(systemName: variant.icon)
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.primary)
        }
        .frame(width: 60, height: 60)
        // 图标与标题同义，对 VoiceOver 是噪音，直接隐藏
        .accessibilityHidden(true)
    }

    /// 默认 120（随 Dynamic Type 微调），AX3 及以上固定 80。
    private var resolvedIllustrationSize: CGFloat {
        if dynamicTypeSize >= .accessibility1 {
            return accessibilityIllustrationSize
        }
        return illustrationSize
    }

    // MARK: - 操作
    //
    // 纵向堆叠，不并排（§3.7.3）。AX3 下本来就纵向，无需另做处理。

    @ViewBuilder
    private var actionStack: some View {
        VStack(spacing: AppSpacing.sm) {
            if let primaryAction {
                AppButton(
                    primaryAction.title,
                    style: .primary,
                    isEnabled: !isPrimaryDisabled,
                    action: primaryAction.handler
                )
                // 禁用时必须说明原因，不能静默灰掉（§3.7.4）
                if isPrimaryDisabled {
                    Text(L10n.text("common.actionUnavailable"))
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let secondaryAction {
                AppButton(
                    secondaryAction.title,
                    style: .text,
                    action: secondaryAction.handler
                )
            }
        }
        .padding(.top, AppSpacing.sm)
    }
}

// MARK: - Previews
//
// 基线清单（§3.7.8）：noData / noMatch / routeFailure / noData_dark / noData_ax3。
// Preview 只肉眼验，自动 snapshot 基线待 Tests/OnwayUIKitTests 有归属后补。

#Preview("No data (p121)") {
    EmptyStateView(
        variant: .noData,
        title: "No sender orders yet",
        message: "Publish your first delivery request and carriers nearby will see it.",
        primaryAction: EmptyAction(title: "Create first request") {}
    )
    .background(AppColor.background)
}

#Preview("No match") {
    // 业务结果为空：让用户放宽条件，而不是重试
    EmptyStateView(
        variant: .noMatch,
        message: "No carrier is heading that way in your time window. Try a wider time range or a nearby pickup point.",
        primaryAction: EmptyAction(title: "Widen conditions") {},
        secondaryAction: EmptyAction(title: "Later") {}
    )
    .background(AppColor.background)
}

#Preview("Route failure") {
    // 系统没算出来：可以重试
    EmptyStateView(
        variant: .routeFailure,
        message: "We could not calculate a route just now. This is on our side — please try again.",
        primaryAction: EmptyAction(title: "Retry") {}
    )
    .background(AppColor.background)
}

#Preview("Primary disabled with reason") {
    // 禁用态必须带文字说明，不能静默灰掉
    EmptyStateView(
        variant: .routeFailure,
        message: "We could not calculate a route just now.",
        primaryAction: EmptyAction(title: "Retry") {},
        isPrimaryDisabled: true
    )
    .background(AppColor.background)
}

#Preview("No data · dark") {
    EmptyStateView(
        variant: .noData,
        title: "No sender orders yet",
        message: "Publish your first delivery request and carriers nearby will see it.",
        primaryAction: EmptyAction(title: "Create first request") {}
    )
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("No data · AX3") {
    // 插图从 120 缩到 80，标题与说明换行，说明最多 3 行
    EmptyStateView(
        variant: .noData,
        title: "No sender orders yet",
        message: "Publish your first delivery request and carriers nearby will see it.",
        primaryAction: EmptyAction(title: "Create first request") {}
    )
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}
