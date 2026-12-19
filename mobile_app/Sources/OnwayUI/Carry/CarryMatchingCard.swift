// OnwayUI —— T832 Carrier 下单流程 · 发布后悬浮卡「正在匹配订单」
//
// ═══════════════════════════════════════════════════════════════════════════
// 规格（T829 修订 · interaction-spec §7.5 / 设计帧 04-result）
// ═══════════════════════════════════════════════════════════════════════════
//
//   · 发布成功 → dismiss 提交页回**原本的承运首页**（同一张脸），不是独立结果页；
//   · Tab bar 上方悬浮（白圆角卡 / 圆角 20 / padding 14×16 / 1pt border / 浮起阴影）；
//   · 横向：40×40 圆角 12 的 soft 图标托（brand 循环箭头 `arrow.triangle.2.circlepath`）
//           + 标题「正在匹配订单」（17/600 textPrimary）
//           + 两行路线摘要（15/400 textSecondary）：`起点 → 终点` / `今天 15:00 出发 · 四轮 · 20 kg`
//           + 右侧 chevron `>`（18 字号档 textDisabled）；
//   · 整卡可点 → 匹配列表（`.carryAvailable`，T843：用户真机反馈点它没反应）。
//     点击由外层 `AppPlainButton` 的原生 `Button` 承担，外观原样不动。
//
// 文案走 L10n：固定标题 `carry.order.matching.title`（T830 已入库）；两行摘要由字段拼装。

import Foundation
import SwiftUI
import OnwayUIKit

public struct CarryMatchingCard: View {

    private let draft: CarryOrderDraft
    /// 「今天」的判定基准。默认当前时刻；快照/测试注入固定日，避免跨日漂移。
    private let referenceDate: Date
    /// 点整卡回调（T843）。默认空闭包保既有调用/快照；HomeView 传 `path.append(.carryAvailable)`。
    private let onTap: () -> Void

    // MARK: - 设计稿度量（§7.5 原值，集中声明）

    private enum Metrics {
        static let radius: CGFloat = 20
        static let paddingV: CGFloat = 14
        static let paddingH: CGFloat = 16
        static let iconTile: CGFloat = 40
        static let iconTileRadius: CGFloat = 12
        static let titleGap: CGFloat = 2
        static let shadowRadius: CGFloat = 12
        static let shadowY: CGFloat = 4
        static let shadowOpacity: Double = 0.10
        static let chevronWidth: CGFloat = 18
    }

    /// 循环箭头（匹配中）。`OnwayUIKit/AppIcon` 登记表当前没有这个符号，且本轮不允许改
    /// UIKit 登记表 —— 因此作为本卡私有常量就地声明（AppIcon 注释的同一做法：集中一处，
    /// 不散落到页面）。语义 = SF Symbol `arrow.triangle.2.circlepath`。
    private static let matchingSymbol = "arrow.triangle.2.circlepath"

    /// - Parameters:
    ///   - draft: 刚发布成功的草稿（起终点名 / 出发时刻 / 车辆类型 / 可载容量）。
    ///   - referenceDate: 判定「今天」的基准时刻；默认 `Date()`。
    ///   - onTap: 点整卡的回调；默认空闭包（只展示时无动作，快照不变）。
    public init(
        draft: CarryOrderDraft,
        referenceDate: Date = Date(),
        onTap: @escaping () -> Void = {}
    ) {
        self.draft = draft
        self.referenceDate = referenceDate
        self.onTap = onTap
    }

    public var body: some View {
        AppPlainButton(action: onTap) {
            cardContent
        }
        // 读屏语：原生 Button 给「按钮」角色与双击激活；label 仍念出「标题 + 两行摘要」。
        .accessibilityLabel("\(CarryOrderCopy.matchingTitle), \(routeLine), \(detailLine)")
    }

    /// 纯视觉卡片内容（原样，不含点击判定——点击由外层 `AppPlainButton` 原生 Button 承担）。
    private var cardContent: some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            iconTile

            VStack(alignment: .leading, spacing: Metrics.titleGap) {
                Text(CarryOrderCopy.matchingTitle)
                    .font(AppFont.body.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(routeLine)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detailLine)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.body.weight(.medium))
                .foregroundStyle(AppColor.textDisabled)
                .frame(width: Metrics.chevronWidth)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Metrics.paddingV)
        .padding(.horizontal, Metrics.paddingH)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                .fill(AppColor.surface)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                .strokeBorder(AppColor.border, lineWidth: AppStroke.hairline)
        }
        .shadow(
            color: AppColor.textPrimary.opacity(Metrics.shadowOpacity),
            radius: Metrics.shadowRadius,
            x: 0,
            y: Metrics.shadowY
        )
        .contentShape(Rectangle())
    }

    // MARK: - 图标托

    private var iconTile: some View {
        Image(systemName: Self.matchingSymbol)
            .font(AppFont.title.weight(.semibold))
            .foregroundStyle(AppColor.primary)
            .frame(width: Metrics.iconTile, height: Metrics.iconTile)
            .background {
                RoundedRectangle(cornerRadius: Metrics.iconTileRadius, style: .continuous)
                    .fill(AppColor.primaryContainerSoft)
            }
            .accessibilityHidden(true)
    }

    // MARK: - 摘要两行

    /// 行 1：起点 → 终点（空值回退流程占位名，不编地名）。
    private var routeLine: String {
        CarryOrderDisplay.routeLine(origin: draft.origin, destination: draft.destination)
    }

    /// 行 2：`今天 15:00 出发 · 四轮 · 20 kg`。
    ///
    /// 出发时刻取 `CarryOrderDisplay.departureMoment`（`.exact` → exact，`.window` → 最早）。
    /// 与 `referenceDate` 同日 → 「今天 %@ 出发」；否则带上日期（`%@ 出发`）。
    private var detailLine: String {
        var parts: [String] = []

        if let moment = CarryOrderDisplay.departureMoment(draft) {
            if Calendar.current.isDate(moment, inSameDayAs: referenceDate) {
                parts.append(
                    String(format: L10n.text("carry.order.matching.departingToday"), CarryOrderDisplay.timeText(moment))
                )
            } else {
                parts.append(
                    String(
                        format: L10n.text("carry.order.matching.departingAt"),
                        CarryOrderDisplay.dateTimeText(moment)
                    )
                )
            }
        }
        if let type = draft.vehicleType {
            parts.append(type.title)
        }
        if let capacity = draft.capacity {
            parts.append(CarryOrderDisplay.capacityText(capacity))
        }
        return parts.joined(separator: " · ")
    }
}
