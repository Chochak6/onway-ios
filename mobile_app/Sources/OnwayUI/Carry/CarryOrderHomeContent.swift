// OnwayUI —— T864 玻璃重设计 ⑧ · 承运主页内容层（Carrier 4 步下单入口）
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一层画什么（设计页 `pages/20-carry-home-filled`，T864 改版）
// ═══════════════════════════════════════════════════════════════════════════
//
//   ├─ 两块玻璃地址 tile（`glassSurface(.glass)` 圆角 28）：圆徽章 P（`soft` 柔底青字）/
//   │    D（`teal` 实底 `btnInk` 字）+ 地址名（t17/ink）+ 右侧玻璃地图钮（40×40 r14，
//   │    `AppGlyphView(.map)`）
//   ├─ 中间 30pt thread：2pt 竖向点线（已落点 teal / 未齐 teal 低透）+ 36pt 玻璃圆互换钮
//   ├─ 「发车方式」行：t17/ink 标签 + `AppSegmentedControl(glass: true)`（拼车 / 专车）
//   ├─ 内容流里的主按钮「下一步」：`AppButton(glass: true)`，起终点未落点 → 置灰 + 说明句
//   │    （`draft.homeBlocker`）
//   └─ 玻璃快捷区（T864，optional 回调驱动）：`改为发件 / 暂无历史订单`、`已保存路线 >`、
//        `历史 >`。三个回调默认 nil → 整块不渲染（T864 先有展示、T865 在 HomeView 接线）；
//        只要任一回调传入就渲染对应行。
//
// 所有状态由 `HomeView` 持有（`CarryOrderDraft`），本层只读 + 回调，便于离屏快照。
// 文案一律 `CarryOrderCopy` / L10n；颜色/字号/间距用 OnwayUIKit 的 `AppGlass*` token 与
// `AppGlassType`（不写裸色值/裸字号）；图标走 `AppGlyphView`（方便以后统一换图标）。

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
    /// T864：快捷区「改为发件」→ T865 由 HomeView 接「切到寄件段」；nil 时不渲染该行。
    private let onSwitchToSend: (() -> Void)?
    /// T864：快捷区「已保存路线」→ T865 由 HomeView 接 `push(.savedRoutes)`；nil 时不渲染该行。
    private let onSavedRoutes: (() -> Void)?
    /// T864：快捷区「历史」→ T865 由 HomeView 接 `push(.history)`；nil 时不渲染该行。
    private let onHistory: (() -> Void)?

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

    /// - Parameters:
    ///   - draft: 承运主页草稿（只读渲染；状态由 `HomeView` 持有）。
    ///   - onSwap / onTapOrigin / onTapDestination / onSelectDispatchMode / onNext: 既有回调，签名不变。
    ///   - onSwitchToSend: T864 新增·快捷区「改为发件」。默认 `nil` → 不渲染该行。
    ///   - onSavedRoutes: T864 新增·快捷区「已保存路线」。默认 `nil` → 不渲染该行。
    ///   - onHistory: T864 新增·快捷区「历史」。默认 `nil` → 不渲染该行。
    public init(
        draft: CarryOrderDraft = CarryOrderDraft(),
        onSwap: @escaping () -> Void = {},
        onTapOrigin: @escaping () -> Void = {},
        onTapDestination: @escaping () -> Void = {},
        onSelectDispatchMode: @escaping (CarryOrderDispatchMode) -> Void = { _ in },
        onNext: @escaping () -> Void = {},
        onSwitchToSend: (() -> Void)? = nil,
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil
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
    }

    public var body: some View {
        // 与 `HomeContent` 的寄件段同一套纵向语汇：内容流、不贴底。
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            addressSection
            nextSection
            shortcutsSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 地址卡 + 互换 + 发车方式

    private var addressSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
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

    /// 一块独立玻璃 tile：行内容整块可点（打开地图选点）+ 右侧玻璃地图钮（同一动作）。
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
        // T864 玻璃地址 tile：L1 glass、圆角 28（`AppGlassRadius.card`）、1pt 玻璃描边 + 内高光。
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    /// 圆徽章：P = `soft2` 柔底 + `teal` 字；D = `teal` 实底 + `btnInk` 字（设计 `.badge.p/.badge.d`）。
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

    /// 30pt 槽：左侧 2pt 竖向线（两点都落点 → 实点线；否则虚线）+ 36pt 玻璃圆互换钮浮层。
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

    /// 两点都落点 → 点线 teal（同寄件页已填态）；否则虚线 teal 低透（未完成）。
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

    /// 互换起点/终点（含坐标）。原生 Button 语义由 `AppPlainButton` 给；玻璃圆钮 L2。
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

    /// 右侧玻璃地图钮：视觉 46×46 / 圆角 16（设计 `.mapbtn`）/ 图标 24（AppGlyphView）；整块可点。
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

    /// 一行快捷入口：`AppGlyphView` 图标 + t15/ink 标题 +（可选右侧说明 或 chevron）。
    /// 整行是原生 `Button`（`AppPlainButton`）→ 读屏念按钮、双击触发。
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
