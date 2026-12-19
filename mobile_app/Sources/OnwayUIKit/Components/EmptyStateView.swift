import SwiftUI

// MARK: - 空态变体

public enum EmptyStateVariant: Sendable, Equatable, CaseIterable {
    /// 业务上就是没有任何数据（p121：新账号还没有订单）。
    case noData
    /// 系统算过了，确实没有匹配结果。**重试无意义**。
    case noMatch
    /// 系统没算出来（路线服务失败等）。**可以重试**。
    case routeFailure

    var icon: String {
        EmptyStateVariant.icon(for: self)
    }

    var defaultTitle: String {
        EmptyStateVariant.defaultTitle(for: self)
    }

    var defaultPrimaryTitle: String? {
        EmptyStateVariant.defaultPrimaryTitle(for: self)
    }

    // MARK: - 可单测的纯逻辑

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

private enum EmptyStateGlassMetrics {
    static let illustrationSide: CGFloat = 62
    static let glyphSize: CGFloat = 28
    static let verticalPadding: CGFloat = 22
    static let titleTopGap: CGFloat = 10
    static let messageTopGap: CGFloat = 3
}

// MARK: - 操作

/// 空态里的一个操作项。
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

    @ScaledMetric(relativeTo: .title2) private var illustrationSize: CGFloat = 120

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

    private var glassIllustration: some View {
        ZStack {
            Circle().fill(AppGlassColor.soft)
            AppGlyphView(variant.glassGlyph, size: EmptyStateGlassMetrics.glyphSize, weight: .regular)
                .foregroundStyle(AppGlassColor.teal)
        }
        .frame(width: EmptyStateGlassMetrics.illustrationSide, height: EmptyStateGlassMetrics.illustrationSide)
        .accessibilityHidden(true)
    }

    // MARK: - 插图

    private var illustration: some View {
        ZStack {
            Circle()
                .fill(AppColor.primaryContainer)
            Image(systemName: variant.icon)
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.primary)
        }
        .frame(width: 60, height: 60)
        .accessibilityHidden(true)
    }

    private var resolvedIllustrationSize: CGFloat {
        if dynamicTypeSize >= .accessibility1 {
            return accessibilityIllustrationSize
        }
        return illustrationSize
    }

    // MARK: - 操作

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
    EmptyStateView(
        variant: .noMatch,
        message: "No carrier is heading that way in your time window. Try a wider time range or a nearby pickup point.",
        primaryAction: EmptyAction(title: "Widen conditions") {},
        secondaryAction: EmptyAction(title: "Later") {}
    )
    .background(AppColor.background)
}

#Preview("Route failure") {
    EmptyStateView(
        variant: .routeFailure,
        message: "We could not calculate a route just now. This is on our side — please try again.",
        primaryAction: EmptyAction(title: "Retry") {}
    )
    .background(AppColor.background)
}

#Preview("Primary disabled with reason") {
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
    EmptyStateView(
        variant: .noData,
        title: "No sender orders yet",
        message: "Publish your first delivery request and carriers nearby will see it.",
        primaryAction: EmptyAction(title: "Create first request") {}
    )
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}
