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
        /// 玻璃地址 tile：与寄件 `HomeContent` 同款（padding 13×12、内容 gap 11）。
        /// **不设 minHeight** —— 寄件 `addressTile` 也没有，高度由内容撑开（T1005：用户实机反馈承运卡比寄件大 26pt）。
        static let tilePaddingV: CGFloat = 12
        static let tilePaddingH: CGFloat = 13
        static let contentGap: CGFloat = 11
        /// 圆徽章 28pt（与寄件 P/D 同款；P 柔底青字 / D 实底）。
        static let badgeSize: CGFloat = 28
        static let badgeTopInset: CGFloat = 1
        /// 中间 thread 槽 30，竖线落在徽章圆心连线上（13 + 28/2 = 27）。
        static let threadHeight: CGFloat = 30
        static let threadWidth: CGFloat = 2
        static let threadInset: CGFloat = 27
        /// 互换圆钮 36（与寄件同款）。
        static let swapSize: CGFloat = 36
        static let swapIconSize: CGFloat = 18
        /// 地图钮 40×40、圆角 13、图标 22（与寄件同款）。
        static let mapSize: CGFloat = 40
        static let mapRadius: CGFloat = 13
        static let mapIconSize: CGFloat = 22
        /// `.hintline{margin-top:10px}`（发车方式行下方）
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
        // T1000（用户指令）：与寄件主页同一套版式 —— 主题块 → 地址卡（含发车方式）。
        // 「下一步 + 提示」不再在内容流里，已移到页面底部固定 footer（`HomeCarryFooter`）。
        // 底部快捷区（改为发件 / 已保存路线 / 历史）整块删除。
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            titleBlock
            addressSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 主题块（与寄件 titleBlock 同款：t40 大标题 + t15 副标）

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CarryOrderCopy.pageTitle)
                .appGlassType(.t40)
                .foregroundStyle(AppGlassColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text(CarryOrderCopy.pageSubtitle)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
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
                hint: L10n.text("carry.order.home.originHint"),
                isOrigin: true,
                onTap: onTapOrigin
            )
            swapThread
            addressTile(
                badge: CarryOrderCopy.destinationMark,
                name: draft.destination,
                placeholder: L10n.text("carry.order.home.destinationPlaceholder"),
                hint: L10n.text("carry.order.home.destinationHint"),
                isOrigin: false,
                onTap: onTapDestination
            )
        }
    }

    /// 与寄件 `HomeContent.addressTile` 同款：徽章 + 两行文案（t17 标题 / t15 提示）+ 地图钮，
    /// 外层玻璃卡 + 统一 padding / 最小高度。
    ///
    /// 承运没有收件人，所以**不画寄件的联系人/收件人行**：空态是「标题 + 提示」，已填态是
    /// 「地点名（t17 semibold）+ 区域小字（有则）」。
    private func addressTile(
        badge: String,
        name: String,
        placeholder: String,
        hint: String,
        isOrigin: Bool,
        onTap: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: Metrics.contentGap) {
            AppPlainButton(action: onTap) {
                HStack(alignment: .top, spacing: Metrics.contentGap) {
                    addressBadge(badge, isOrigin: isOrigin)
                        .fixedSize()
                        .layoutPriority(0)

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        if isEmpty(name) {
                            Text(placeholder)
                                .appGlassType(.t17)
                                .fontWeight(.medium)
                                .foregroundStyle(AppGlassColor.ink3)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)

                            Text(hint)
                                .appGlassType(.t15)
                                .foregroundStyle(AppGlassColor.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        } else {
                            Text(trimmed(name) ?? name)
                                .appGlassType(.t17)
                                .fontWeight(.semibold)
                                .foregroundStyle(AppGlassColor.ink)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                }
                .contentShape(Rectangle())
            }

            mapButton(action: onTap)
        }
        .padding(.vertical, Metrics.tilePaddingV)
        .padding(.horizontal, Metrics.tilePaddingH)
        // 与寄件 `HomeContent.addressTile` 逐字同款：只撑满宽度，不给最小高度。
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    private func addressBadge(_ letter: String, isOrigin: Bool) -> some View {
        Text(letter)
            .font(AppGlassType.t13.font.weight(.bold))
            .foregroundStyle(isOrigin ? AppGlassColor.teal : AppGlassColor.btnInk)
            .frame(width: Metrics.badgeSize, height: Metrics.badgeSize)
            .background {
                Circle().fill(isOrigin ? AppGlassColor.soft : AppGlassColor.teal)
            }
            .padding(.top, Metrics.badgeTopInset)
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
        let isBlank = isEmpty(draft.origin) || isEmpty(draft.destination)
        return Path { path in
            path.move(to: CGPoint(x: Metrics.threadWidth / 2, y: 0))
            path.addLine(to: CGPoint(x: Metrics.threadWidth / 2, y: Metrics.threadHeight))
        }
        .stroke(
            isBlank ? AppGlassColor.ink3.opacity(0.45) : AppGlassColor.teal,
            style: StrokeStyle(
                lineWidth: Metrics.threadWidth,
                lineCap: .round,
                dash: isBlank ? [4, 4] : [0.01, 4]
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
                .glassSurface(.glassStrong, radius: AppRadius.capsule)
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

            // T1073：与寄件 `HomeContent.sendAsRow` 完全同款的原生分段（不再自绘 AppSegmentedControl）。
            Picker("", selection: Binding(
                get: { draft.dispatchMode },
                set: { onSelectDispatchMode($0) }
            )) {
                ForEach(CarryOrderDispatchMode.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)
        }
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.xs)
    }

    private func isEmpty(_ raw: String) -> Bool {
        trimmed(raw) == nil
    }

    private func trimmed(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

// MARK: - 承运段底部固定条（T1000 · 与寄件 `HomeSendFooter` 同款位置/外观）

/// 首页 Carry 段的底部悬浮条：主按钮「下一步」+ 路线未填时的提示。
/// 由 `HomeView.homeFooter` 放进 `AppFooterBar`（原生 TabBar 上方），不再跟在内容流里。
///
/// · `disabled` 与内容层同源：`!draft.isHomeValid`；
/// · 提示文案读 `draft.homeBlocker`（与 Step1 起点的守卫同一份），不另写文案。
public struct HomeCarryFooter: View {

    private let draft: CarryOrderDraft
    private let onNext: () -> Void

    public init(draft: CarryOrderDraft, onNext: @escaping () -> Void) {
        self.draft = draft
        self.onNext = onNext
    }

    public var body: some View {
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
                    // T1008：与寄件 `HomeSendFooter` 共用同一个度量（原来写 xs + 2 = 6，比寄件少 4pt）。
                    .padding(.top, HomeFooterMetrics.hintTopGap)
            }
        }
    }
}
