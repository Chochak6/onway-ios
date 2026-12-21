import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 统一「四步四态」悬浮卡的可见文案。
///
/// T1045：寄件与承运共用同一组件（设计定稿见 `~/.dsh/evidence/T1044/DESIGN-v2.md`）。
/// 节点文案优先复用 29 的既有 key（`carry.progress.status.*`），只补设计里没有的那几条。
public enum HomeProgressCardCopy {

    // MARK: 四步节点（设计 29：已发布 / 已接单 / 已取件 / 已送达）

    public static var stepPublished: String { L10n.text("progress.step.published") }

    /// 四个节点文案（与 29 进度页同一套）。
    public static var steps: [String] {
        [
            stepPublished,
            L10n.text("carry.progress.status.accepted"),
            L10n.text("carry.progress.status.pickedUp"),
            L10n.text("carry.progress.status.delivered"),
        ]
    }

    // MARK: 标题

    /// 状态 1（匹配中）标题：两角色同一句。
    public static var matchingTitle: String { L10n.text("carry.order.matching.title") }
    public static var senderAcceptedTitle: String { L10n.text("progress.card.sender.accepted.title") }
    public static var pickedUpTitle: String { L10n.text("progress.card.pickedUp.title") }
    public static var deliveredTitle: String { L10n.text("progress.card.delivered.title") }

    // MARK: 摘要

    /// 寄件状态 1 的候选人数：`已有 N 位候选人`。
    public static func candidates(_ count: Int) -> String {
        L10n.text("progress.card.candidates", [count])
    }

    public static var senderDeliveredNote: String { L10n.text("progress.card.sender.delivered.note") }

    // MARK: 无障碍

    /// 整卡 label：`<当前状态>，第 X 步，共 4 步`。
    public static func stepLabel(_ title: String, step: Int) -> String {
        L10n.text("progress.card.a11y", [title, step])
    }

    /// 本组件依赖的全部 key（测试用：一条都不能解析成生 key）。
    public static let allKeys: [String] = [
        "progress.step.published",
        "carry.progress.status.accepted", "carry.progress.status.pickedUp", "carry.progress.status.delivered",
        "carry.order.matching.title",
        "progress.card.sender.accepted.title",
        "progress.card.pickedUp.title",
        "progress.card.delivered.title",
        "progress.card.candidates",
        "progress.card.sender.delivered.note",
        "progress.card.a11y",
    ]
}

// MARK: - 数据

/// 卡面角色（只影响文案/图标/摘要，不影响任何视觉规格）。
public enum HomeProgressRole: Equatable, Sendable {
    case sender
    case carrier
}

/// 一张统一悬浮卡的全部内容。8 个状态 = 2 角色 × 4 步，由 `step` 决定进度条点亮。
public struct HomeProgressCardModel: Equatable, Sendable {

    public let role: HomeProgressRole
    /// 1 已发布 / 2 已接单 / 3 已取件 / 4 已送达。
    public let step: Int
    public let title: String
    /// 摘要第一行（路线或对象）。
    public let line1: String
    /// 摘要第二行（时间 / 金额 / 包裹等）。
    public let line2: String
    /// 可选第三行（如寄件候选人数）。
    public let badge: String?
    public let glyph: AppGlyph

    public init(
        role: HomeProgressRole,
        step: Int,
        title: String,
        line1: String,
        line2: String,
        badge: String? = nil,
        glyph: AppGlyph
    ) {
        self.role = role
        self.step = min(max(step, 1), 4)
        self.title = title
        self.line1 = line1
        self.line2 = line2
        self.badge = badge
        self.glyph = glyph
    }

    // MARK: 状态 → 步骤（DESIGN-v2 §②）

    /// `OrderStatus` → 第几步。`pending→1`、`accepted→2`、`pickedUp/inTransit→3`、`delivered→4`。
    public static func step(for status: OrderStatus) -> Int {
        switch status {
        case .pending:   return 1
        case .accepted:  return 2
        case .pickedUp, .inTransit: return 3
        case .delivered: return 4
        case .cancelled: return 1
        }
    }
}

// MARK: - 组件

/// 寄件 / 承运共用的「四步四态」悬浮卡（T1045）。
///
/// 视觉规格（T1043 已由用户确认）：
///   · glassStrong 玻璃卡、圆角 28、内边距 14；
///   · 40×40 圆角 12 的 soft teal 图标托 + 状态 glyph；
///   · 标题 t17 semibold、两行摘要 t13/ink2、右侧 chevron；
///   · 四步进度条：已过 teal 实心+白对勾+teal 线 / 当前 teal 18% 底+圆环+semibold / 未到 ink3 空心+灰线。
///
/// 交互：整卡单一可点区域（`AppPlainButton`），不拖拽、不折叠、无呼吸动效；
/// 按压走原生高亮；无障碍 combine + label「<当前状态>，第 X 步，共 4 步」+ `.isButton`。
public struct HomeProgressCard: View {

    private let model: HomeProgressCardModel
    private let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Metrics {
        static let padding: CGFloat = 14
        static let iconTile: CGFloat = 40
        static let iconRadius: CGFloat = 12
        static let contentGap: CGFloat = 12
        static let chevronSize: CGFloat = 14
        /// 节点：当前 22 光环 / 已过 12 实心 / 未到 10 空心。
        static let nodeCurrent: CGFloat = 22
        static let nodeDone: CGFloat = 12
        static let nodeUpcoming: CGFloat = 10
        static let threadHeight: CGFloat = 2
    }

    public init(model: HomeProgressCardModel, onTap: @escaping () -> Void = {}) {
        self.model = model
        self.onTap = onTap
    }

    public var body: some View {
        AppPlainButton(action: onTap) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                header
                HomeProgressStepBar(current: model.step)
            }
            .padding(Metrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(.glassStrong, radius: AppGlassRadius.card)
            .contentShape(RoundedRectangle(cornerRadius: AppGlassRadius.card, style: .continuous))
        }
        // T1048：整卡已是 `AppPlainButton`（原生 Button）→ isButton 角色由系统按钮自动提供，
        // 不再手写 trait（与 T800 口径一致：项目统一不手写 .isButton）。
        .accessibilityElement(children: .combine)
        .accessibilityLabel(HomeProgressCardCopy.stepLabel(model.title, step: model.step))
    }

    // MARK: 头部：图标托 + 标题/摘要 + chevron

    private var header: some View {
        HStack(alignment: .center, spacing: Metrics.contentGap) {
            AppGlyphView(model.glyph, size: 18, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: Metrics.iconTile, height: Metrics.iconTile)
                .background {
                    RoundedRectangle(cornerRadius: Metrics.iconRadius, style: .continuous)
                        .fill(AppGlassColor.soft)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(model.title)
                    .appGlassType(.t17)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.ink)
                    .lineLimit(1)

                Text(model.line1)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)

                Text(model.line2)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)

                if let badge = model.badge {
                    Text(badge)
                        .appGlassType(.t11)
                        .fontWeight(.medium)
                        .foregroundStyle(AppGlassColor.teal)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            AppGlyphView(.chevronRight, size: Metrics.chevronSize, weight: .semibold)
                .foregroundStyle(model.step >= 4 ? AppGlassColor.ink3.opacity(0.5) : AppGlassColor.ink3)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - 四步进度条

/// 已发布 → 已接单 → 已取件 → 已送达（与 29 同一套节点）。
///
/// 已过：teal 实心 + 白对勾 + teal 连线；当前：teal 18% 光晕 + 2pt 圆环 + semibold 标签；
/// 未到：ink3 空心 + 灰线 + ink3 标签。四步等宽，标签不换行（缩字兜底）。
public struct HomeProgressStepBar: View {

    private let current: Int

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Metrics {
        static let nodeBox: CGFloat = 22
        static let ring: CGFloat = 14
        static let ringWidth: CGFloat = 2
        static let done: CGFloat = 12
        static let upcoming: CGFloat = 10
        static let line: CGFloat = 2
        static let labelGap: CGFloat = 4
    }

    public init(current: Int) {
        self.current = min(max(current, 1), 4)
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(HomeProgressCardCopy.steps.enumerated()), id: \.offset) { index, label in
                let step = index + 1
                HStack(spacing: 0) {
                    VStack(spacing: Metrics.labelGap) {
                        node(step: step)
                        labelText(step: step, label: label)
                    }
                    .frame(maxWidth: .infinity)

                    if step < 4 {
                        Rectangle()
                            .fill(step < current ? AppGlassColor.teal : AppGlassColor.ink3.opacity(0.3))
                            .frame(height: Metrics.line)
                            .frame(maxWidth: .infinity)
                            .offset(y: -(Metrics.nodeBox / 2))
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        // T1048：动画只作用于本步条内部的节点点亮（value: current），
        // 不会连带动画 footer 插入 / TabBar 安全区变化。
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeProgressCardCopy.stepLabel(HomeProgressCardCopy.steps[current - 1], step: current))
    }

    @ViewBuilder
    private func node(step: Int) -> some View {
        let done = step < current
        let isCurrent = step == current
        ZStack {
            if done {
                Circle().fill(AppGlassColor.teal).frame(width: Metrics.done, height: Metrics.done)
                AppGlyphView(.check, size: 7, weight: .bold)
                    .foregroundStyle(AppGlassColor.btnInk)
            } else if isCurrent {
                Circle().fill(AppGlassColor.teal.opacity(0.18)).frame(width: Metrics.nodeBox, height: Metrics.nodeBox)
                Circle().strokeBorder(AppGlassColor.teal, lineWidth: Metrics.ringWidth).frame(width: Metrics.ring, height: Metrics.ring)
            } else {
                Circle().strokeBorder(AppGlassColor.ink3.opacity(0.6), lineWidth: 1.5).frame(width: Metrics.upcoming, height: Metrics.upcoming)
            }
        }
        .frame(width: Metrics.nodeBox, height: Metrics.nodeBox)
        .accessibilityHidden(true)
    }

    /// 节点标签色：当前 ink / 已过 ink2 / 未到 ink3（全部来自 glass token）。
    @ViewBuilder
    private func labelText(step: Int, label: String) -> some View {
        Text(label)
            .appGlassType(.t11)
            .fontWeight(step == current ? .semibold : .regular)
            .foregroundStyle(step == current ? AppGlassColor.ink : (step < current ? AppGlassColor.ink2 : AppGlassColor.ink3))
            // T1045：四步等宽，中英文标签都不许被截断（英文 "Published"/"Picked up" 一行放不下时缩字兜底）。
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .multilineTextAlignment(.center)
    }
}
