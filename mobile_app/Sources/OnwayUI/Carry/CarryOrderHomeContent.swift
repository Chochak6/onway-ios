import SwiftUI
import OnwayDomain
import OnwayUIKit

public struct CarryOrderHomeContent: View {

    private let draft: CarryOrderDraft
    private let onSwap: () -> Void
    private let onTapOrigin: () -> Void
    private let onTapDestination: () -> Void
    private let onSelectDispatchMode: (CarryOrderDispatchMode) -> Void
    private let onNext: () -> Void
    private let onSwitchToSend: (() -> Void)?
    private let onSavedRoutes: (() -> Void)?
    private let onHistory: (() -> Void)?

    /// T967：首页承运段发布后底部出现「正在匹配订单」浮卡（`HomeView` 的 bottom `safeAreaInset`）时，
    /// 内容收紧纵向节奏，让快捷区三行仍完整落在浮卡上方（不被浮卡盖住、可点）。
    /// 默认 `false` = 现状（既有快照/预览不受影响）。
    private let compactForMatchingCard: Bool

    // MARK: - 设计稿度量（集中声明，不散落裸数）

    private enum Metrics {
        /// 玻璃地址 tile：设计 `.addr{padding:16px; min-height:92px; gap:12px}`。
        static let tilePaddingV: CGFloat = 16
        static let tilePaddingH: CGFloat = 16
        static let tileMinHeight: CGFloat = 92
        static let contentGap: CGFloat = 12
        /// 圆徽章 30pt（设计 `.badge{width:30px;height:30px}`；P 柔底青字 / D 实底）。
        static let badgeSize: CGFloat = 30
        /// 中间 thread 槽 44，竖线落在徽章圆心连线上：16 + 30/2 = 31（设计 `.connector{left:31px}`）。
        static let threadHeight: CGFloat = 44
        static let threadWidth: CGFloat = 2
        static let threadInset: CGFloat = 31
        /// 互换圆钮 44pt（设计 `.swap{width:44px;height:44px}`）。
        static let swapSize: CGFloat = 44
        static let swapIconSize: CGFloat = 20
        /// 地图钮 46×46 圆角 16（设计 `.mapbtn{width:46px;height:46px;border-radius:16px}`）。
        static let mapSize: CGFloat = 46
        static let mapRadius: CGFloat = 16
        static let mapIconSize: CGFloat = 24
        /// 快捷区每行最小高度 44（HIG 触控底线）；图标槽 24。
        static let shortcutRowHeight: CGFloat = 44
        static let shortcutGlyphSize: CGFloat = 20
        /// `.hintline{margin-top:10px}`
        static let hintTopGap: CGFloat = 10
    }

    public init(
        draft: CarryOrderDraft = CarryOrderDraft(),
        onSwap: @escaping () -> Void = {},
        onTapOrigin: @escaping () -> Void = {},
        onTapDestination: @escaping () -> Void = {},
        onSelectDispatchMode: @escaping (CarryOrderDispatchMode) -> Void = { _ in },
        onNext: @escaping () -> Void = {},
        onSwitchToSend: (() -> Void)? = nil,
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil,
        compactForMatchingCard: Bool = false
    ) {
        self.draft = draft
        self.onSwap = onSwap
        self.onTapOrigin = onTapOrigin
        self.onTapDestination = onTapDestination
        self.onSelectDispatchMode = onSelectDispatchMode
        self.onNext = onNext
        self.onSwitchToSend = onSwitchToSend
        self.onSavedRoutes = onSavedRoutes
        self.onHistory = onHistory
        self.compactForMatchingCard = compactForMatchingCard
    }

    public var body: some View {
        // T967：浮卡在场（compactForMatchingCard）时，段间 / 地址区内的纵向间距收紧到 sm（8）——
        // 省出 40pt，让快捷区第三行「历史」的底边落到浮卡上沿之上（实测浮卡顶 y≈653，三行底 y≈637）。
        VStack(alignment: .leading, spacing: compactForMatchingCard ? AppSpacing.sm : AppSpacing.xl) {
            addressSection
            nextSection
            shortcutsSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 地址卡 + 互换 + 发车方式

    private var addressSection: some View {
        VStack(alignment: .leading, spacing: compactForMatchingCard ? AppSpacing.sm : AppSpacing.lg) {
            addressTileGroup
            dispatchRow
        }
    }

    private var addressTileGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            addressTile(
                badge: CarryOrderCopy.originMark,
                name: draft.origin,
                placeholder: L10n.text("carry.order.home.originPlaceholder"),
                isOrigin: true,
                onTap: onTapOrigin
            )
            swapThread
            addressTile(
                badge: CarryOrderCopy.destinationMark,
                name: draft.destination,
                placeholder: L10n.text("carry.order.home.destinationPlaceholder"),
                isOrigin: false,
                onTap: onTapDestination
            )
        }
    }

    private func addressTile(
        badge: String,
        name: String,
        placeholder: String,
        isOrigin: Bool,
        onTap: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: Metrics.contentGap) {
            AppPlainButton(action: onTap) {
                HStack(alignment: .center, spacing: Metrics.contentGap) {
                    addressBadge(badge, isOrigin: isOrigin)
                        .fixedSize()
                        .layoutPriority(0)

                    Text(trimmed(name) ?? placeholder)
                        .appGlassType(.t22)
                        .fontWeight(isEmpty(name) ? .medium : .semibold)
                        .foregroundStyle(isEmpty(name) ? AppGlassColor.ink3 : AppGlassColor.ink)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel(isEmpty(name) ? placeholder : name)

            mapButton(action: onTap)
        }
        .padding(.vertical, Metrics.tilePaddingV)
        .padding(.horizontal, Metrics.tilePaddingH)
        .frame(maxWidth: .infinity, minHeight: Metrics.tileMinHeight, alignment: .leading)
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    private func addressBadge(_ text: String, isOrigin: Bool) -> some View {
        Text(text)
            .appGlassType(.t13)
            .fontWeight(.bold)
            .foregroundStyle(isOrigin ? AppGlassColor.teal : AppGlassColor.btnInk)
            .frame(width: Metrics.badgeSize, height: Metrics.badgeSize)
            .background {
                Circle().fill(isOrigin ? AppGlassColor.soft2 : AppGlassColor.teal)
            }
            .accessibilityHidden(true)
    }

    private var swapThread: some View {
        ZStack {
            HStack(spacing: 0) {
                verticalThread
                    .padding(.leading, Metrics.threadInset - Metrics.threadWidth / 2)
                Spacer(minLength: 0)
            }
        }
        .frame(height: Metrics.threadHeight)
        .frame(maxWidth: .infinity)
        .overlay(swapButton)
        .zIndex(1)
    }

    private var verticalThread: some View {
        let isReady = draft.isHomeValid
        return Path { path in
            path.move(to: CGPoint(x: Metrics.threadWidth / 2, y: 0))
            path.addLine(to: CGPoint(x: Metrics.threadWidth / 2, y: Metrics.threadHeight))
        }
        .stroke(
            isReady ? AppGlassColor.teal : AppGlassColor.teal.opacity(0.35),
            style: StrokeStyle(
                lineWidth: Metrics.threadWidth,
                lineCap: .round,
                dash: isReady ? [0.01, 4] : [4, 4]
            )
        )
        .frame(width: Metrics.threadWidth, height: Metrics.threadHeight)
        .accessibilityHidden(true)
    }

    private var swapButton: some View {
        AppPlainButton(action: onSwap) {
            AppGlyphView(.swap, size: Metrics.swapIconSize, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: Metrics.swapSize, height: Metrics.swapSize)
                .glassSurface(.glassStrong, radius: Metrics.swapSize / 2)
                .contentShape(Circle())
        }
        .accessibilityLabel(L10n.text("carry.order.home.swap"))
    }

    private func mapButton(action: @escaping () -> Void) -> some View {
        AppPlainButton(action: action) {
            AppGlyphView(.map, size: Metrics.mapIconSize, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: Metrics.mapSize, height: Metrics.mapSize)
                .glassSurface(.glassStrong, radius: Metrics.mapRadius)
                .contentShape(Rectangle().inset(by: -(AppTouchTarget.minimum - Metrics.mapSize) / 2))
        }
        .fixedSize()
        .layoutPriority(0)
        .accessibilityLabel(L10n.text("carry.order.home.pickOnMap"))
    }

    // MARK: - 发车方式

    private var dispatchRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(CarryOrderCopy.dispatchLabel)
                .appGlassType(.t17)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink)
                .fixedSize(horizontal: true, vertical: false)

            AppSegmentedControl(
                options: CarryOrderDispatchMode.allCases.map {
                    AppSegmentedControl<CarryOrderDispatchMode>.Option(id: $0, label: $0.title)
                },
                selection: draft.dispatchMode,
                glass: true,
                onSelect: onSelectDispatchMode
            )
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 下一步（内容流内）

    private var nextSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            AppButton(CarryOrderCopy.next, style: .primary, glass: true) {
                onNext()
            }
            .disabled(!draft.isHomeValid)

            if let blocker = draft.homeBlocker {
                Text(L10n.text(blocker.messageKey))
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, Metrics.hintTopGap)
            }
        }
    }

    // MARK: - T864 玻璃快捷区（optional 回调；默认 nil → 整块不渲染）

    private var hasAnyShortcut: Bool {
        onSwitchToSend != nil || onSavedRoutes != nil || onHistory != nil
    }

    @ViewBuilder
    private var shortcutsSection: some View {
        if hasAnyShortcut {
            AppInsetGroupedSection(glass: true) {
                VStack(spacing: 0) {
                    if let onSwitchToSend {
                        shortcutRow(
                            glyph: .box,
                            title: CarryOrderCopy.shortcutSwitchToSend,
                            value: CarryOrderCopy.shortcutNoHistory,
                            glyphTint: AppGlassColor.teal,
                            action: onSwitchToSend
                        )
                    }
                    if let onSavedRoutes {
                        if onSwitchToSend != nil { AppFormDivider(glass: true) }
                        shortcutRow(
                            glyph: .route,
                            title: CarryOrderCopy.shortcutSavedRoutes,
                            action: onSavedRoutes
                        )
                    }
                    if let onHistory {
                        if onSwitchToSend != nil || onSavedRoutes != nil {
                            AppFormDivider(glass: true)
                        }
                        shortcutRow(
                            glyph: .clock,
                            title: CarryOrderCopy.shortcutHistory,
                            action: onHistory
                        )
                    }
                }
            }
        }
    }

    private func shortcutRow(
        glyph: AppGlyph,
        title: String,
        value: String? = nil,
        glyphTint: Color = AppGlassColor.ink,
        action: @escaping () -> Void
    ) -> some View {
        AppPlainButton(action: action) {
            HStack(spacing: AppSpacing.sm) {
                AppGlyphView(glyph, size: Metrics.shortcutGlyphSize, weight: .medium)
                    .foregroundStyle(glyphTint)
                    .frame(width: 24, alignment: .center)
                    .accessibilityHidden(true)

                Text(title)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink)

                Spacer(minLength: AppSpacing.xs)

                if let value {
                    Text(value)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink3)
                        .lineLimit(1)
                } else {
                    AppGlyphView(.chevronRight, size: 14, weight: .semibold)
                        .foregroundStyle(AppGlassColor.ink3)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: Metrics.shortcutRowHeight)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(value.map { "\(title), \($0)" } ?? title)
    }

    // MARK: - 小工具

    private func trimmed(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private func isEmpty(_ raw: String) -> Bool {
        trimmed(raw) == nil
    }
}
