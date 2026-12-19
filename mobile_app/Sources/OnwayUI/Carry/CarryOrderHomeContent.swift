// OnwayUI —— T832 Carrier 下单三步流程 · 承运主页内容层
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一层画什么（设计帧 00-home / T825 README §2、§3）
// ═══════════════════════════════════════════════════════════════════════════
//
// 承运 Tab 里「承运段」的那一块（寄件/承运分段由外层 `HomeContent` 提供）：
//
//   ① 两块浅灰地址 tile（radius 20）：圆徽章「起」（soft 底 + brand 字）/「终」（brand 实底 +
//      白字）+ 地址名 + 右侧白色圆角地图钮（40×40 / 13 圆角）
//   ② 中间 30pt thread：2pt 竖向点线 + 36pt 白圆互换钮（浮在 thread 上，不占布局高度）
//   ③ 「发车方式」行：标签 + 胶囊分段（拼车 / 专车，`CarryOrderDispatchMode`）
//   ④ 内容流里的主按钮「下一步」：紧跟在发车方式下方（不贴底、不沉底），
//      起终点未全部落点 → 置灰 + 说明句（`draft.homeBlocker`）
//
// 所有状态由 `HomeView` 持有（`CarryOrderDraft`），本层只读 + 回调，便于离屏快照。
// 文案一律 `CarryOrderCopy` / L10n；颜色/字号/间距用 OnwayUIKit token。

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

    // MARK: - 设计稿度量（集中声明，不散落裸数）

    private enum Metrics {
        /// `.tile{border-radius:20px;padding:12px 13px;gap:11px}`
        static let tileRadius: CGFloat = 20
        static let tilePaddingV: CGFloat = 12
        static let tilePaddingH: CGFloat = 13
        static let contentGap: CGFloat = 11
        /// `.mark{width:28px;height:28px}`，顶部 1pt 对齐微调。
        static let badgeSize: CGFloat = 28
        static let badgeTopInset: CGFloat = 1
        /// `.threadwrap{height:30px}` / `.dash{left:27px;border-left:2px dotted}`
        static let threadHeight: CGFloat = 30
        static let threadWidth: CGFloat = 2
        static let threadInset: CGFloat = 27
        /// `.swap{width:36px;height:36px}` + `0 3px 8px rgba(15,23,42,.09)`
        static let swapSize: CGFloat = 36
        static let swapShadowRadius: CGFloat = 8
        static let swapShadowY: CGFloat = 3
        /// `.mapbtn{width:40px;height:40px;border-radius:13px;svg 22×22}`
        static let mapSize: CGFloat = 40
        static let mapRadius: CGFloat = 13
        static let mapIconSize: CGFloat = 22
        /// `.hintline{margin-top:10px}`
        static let hintTopGap: CGFloat = 10
    }

    public init(
        draft: CarryOrderDraft = CarryOrderDraft(),
        onSwap: @escaping () -> Void = {},
        onTapOrigin: @escaping () -> Void = {},
        onTapDestination: @escaping () -> Void = {},
        onSelectDispatchMode: @escaping (CarryOrderDispatchMode) -> Void = { _ in },
        onNext: @escaping () -> Void = {}
    ) {
        self.draft = draft
        self.onSwap = onSwap
        self.onTapOrigin = onTapOrigin
        self.onTapDestination = onTapDestination
        self.onSelectDispatchMode = onSelectDispatchMode
        self.onNext = onNext
    }

    public var body: some View {
        // 与 `HomeContent` 的寄件段同一套纵向语汇：内容流、不贴底。
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            addressSection
            nextSection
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
                badge: L10n.text("carry.order.home.originBadge"),
                name: draft.origin,
                placeholder: L10n.text("carry.order.home.originPlaceholder"),
                isOrigin: true,
                onTap: onTapOrigin
            )
            swapThread
            addressTile(
                badge: L10n.text("carry.order.home.destinationBadge"),
                name: draft.destination,
                placeholder: L10n.text("carry.order.home.destinationPlaceholder"),
                isOrigin: false,
                onTap: onTapDestination
            )
        }
    }

    /// 一块独立浅灰 tile：行内容整块可点（打开地图选点）+ 右侧地图钮（同一动作）。
    private func addressTile(
        badge: String,
        name: String,
        placeholder: String,
        isOrigin: Bool,
        onTap: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: Metrics.contentGap) {
            AppPlainButton(action: onTap) {
                HStack(alignment: .top, spacing: Metrics.contentGap) {
                    addressBadge(badge, isOrigin: isOrigin)
                        .fixedSize()
                        .layoutPriority(0)

                    Text(trimmed(name) ?? placeholder)
                        .font(AppFont.title.weight(isEmpty(name) ? .medium : .semibold))
                        .foregroundStyle(isEmpty(name) ? AppColor.textTertiary : AppColor.textPrimary)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
                .fill(AppColor.addressTileFill)
        }
    }

    /// 圆徽章：「起」soft 底 + brand 字；「终」brand 实底 + onPrimary 字。
    private func addressBadge(_ text: String, isOrigin: Bool) -> some View {
        Text(text)
            .font(AppFont.footnote.weight(.bold))
            .foregroundStyle(isOrigin ? AppColor.primary : AppColor.onPrimary)
            .frame(width: Metrics.badgeSize, height: Metrics.badgeSize)
            .background {
                Circle().fill(isOrigin ? AppColor.primaryContainerSoft : AppColor.primary)
            }
            .padding(.top, Metrics.badgeTopInset)
            .accessibilityHidden(true)
    }

    /// 30pt 槽：左侧 2pt 竖向线（两点都落点 → 实点线；否则虚线）+ 36pt 白圆互换钮浮层。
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

    /// 两点都落点 → 点线 brand（同寄件页已填态）；否则虚线 `primaryBorderSoft`（未完成）。
    private var verticalThread: some View {
        let isReady = draft.isHomeValid
        return Path { path in
            path.move(to: CGPoint(x: Metrics.threadWidth / 2, y: 0))
            path.addLine(to: CGPoint(x: Metrics.threadWidth / 2, y: Metrics.threadHeight))
        }
        .stroke(
            isReady ? AppColor.primary : AppColor.primaryBorderSoft,
            style: StrokeStyle(
                lineWidth: Metrics.threadWidth,
                lineCap: .round,
                dash: isReady ? [0.01, 4] : [4, 4]
            )
        )
        .frame(width: Metrics.threadWidth, height: Metrics.threadHeight)
        .accessibilityHidden(true)
    }

    /// 互换起点/终点（含坐标）。原生 Button 语义由 `AppPlainButton` 给。
    private var swapButton: some View {
        AppPlainButton(action: onSwap) {
            Image(systemName: AppIcon.Field.swap)
                .font(AppFont.body.weight(.semibold))
                .foregroundStyle(AppColor.primary)
                .frame(width: Metrics.swapSize, height: Metrics.swapSize)
                .background {
                    Circle()
                        .fill(AppColor.surface)
                        .shadow(
                            color: AppColor.textPrimary.opacity(0.09),
                            radius: Metrics.swapShadowRadius,
                            x: 0,
                            y: Metrics.swapShadowY
                        )
                }
                .overlay {
                    Circle().strokeBorder(AppColor.hairline, lineWidth: AppStroke.hairline)
                }
                .contentShape(Circle())
        }
        .accessibilityLabel(L10n.text("carry.order.home.swap"))
    }

    /// 右侧白色圆角地图钮：视觉 40×40 / 圆角 13 / 图标 22；热区扩到 44pt（不撑大视觉）。
    private func mapButton(action: @escaping () -> Void) -> some View {
        AppPlainButton(action: action) {
            Image(systemName: "map")
                .font(AppFont.body.weight(.semibold))
                .foregroundStyle(AppColor.primary)
                .frame(width: Metrics.mapIconSize, height: Metrics.mapIconSize)
                .frame(width: Metrics.mapSize, height: Metrics.mapSize)
                .background {
                    RoundedRectangle(cornerRadius: Metrics.mapRadius, style: .continuous)
                        .fill(AppColor.surface)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: Metrics.mapRadius, style: .continuous)
                        .strokeBorder(AppColor.outline, lineWidth: AppStroke.hairline)
                }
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
                .font(AppFont.body.weight(.semibold))
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: true, vertical: false)

            AppSegmentedControl(
                options: CarryOrderDispatchMode.allCases.map {
                    AppSegmentedControl<CarryOrderDispatchMode>.Option(id: $0, label: $0.title)
                },
                selection: draft.dispatchMode,
                onSelect: onSelectDispatchMode
            )
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 下一步（内容流内）

    private var nextSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            AppButton(CarryOrderCopy.next, style: .primary) {
                onNext()
            }
            .disabled(!draft.isHomeValid)

            if let blocker = draft.homeBlocker {
                Text(L10n.text(blocker.messageKey))
                    .font(AppFont.footnote)
                    .foregroundStyle(AppColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, Metrics.hintTopGap)
            }
        }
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
