// OnwayUI —— T832/T865 Carrier 下单流程 · 发布后悬浮卡「正在匹配订单」
//
// ═══════════════════════════════════════════════════════════════════════════
// 规格（T829 修订 · interaction-spec §7.5 / T865 玻璃重设计 ⑨ · 设计页 `26-carry-home-matching`）
// ═══════════════════════════════════════════════════════════════════════════
//
//   · 发布成功 → dismiss 提交页回**原本的承运首页**（同一张脸），不是独立结果页；
//   · Tab bar 上方悬浮，L3 **glass-strong 毛玻璃浮卡**（`glassSurface(.glassStrong, radius: 28)`：
//     1pt 玻璃描边 + 内高光 + 浮起轻投影 / 深色同步）；padding 14×16 / 圆角 28；
//   · 横向：40×40 圆角 12 的 `soft` 图标托（teal 循环箭头 `AppGlyphView(.retry)`）
//           + 标题「正在匹配订单」（t17/600 ink）
//           + 两行路线摘要（t13/ink2）：`起点 → 终点` / `今天 15:00 出发 · 四轮 · 20 kg`
//           + 右侧 chevron `>`（`AppGlyphView(.chevronRight)` 14 / ink3）；
//   · 整卡可点 → 匹配列表（`.carryAvailable`，T843：用户真机反馈点它没反应）。
//     点击由外层 `AppPlainButton` 的原生 `Button` 承担（保留 T843/T832 结构断言）。
//
// 说明：T865 allowed 不含 OnwayUIKit 的 `AppGlyph` 登记表（也不新增 UIKit 类型），
// `AppGlyph` 里当前没有 `arrow.triangle.2.circlepath` 语义 key → 暂用最近的 `.retry`
// （`arrow.clockwise` 循环箭头）；以后接新图标只改本文件这一处 `AppGlyphView(...)`。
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

    // MARK: - 设计稿度量（集中声明）

    private enum Metrics {
        static let paddingV: CGFloat = 14
        static let paddingH: CGFloat = 16
        static let iconTile: CGFloat = 40
        static let iconTileRadius: CGFloat = 12
        static let iconSize: CGFloat = 20
        static let titleGap: CGFloat = 2
        static let chevronSize: CGFloat = 14
        static let chevronWidth: CGFloat = 18
    }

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

    /// 纯视觉卡片内容（不含点击判定——点击由外层 `AppPlainButton` 原生 Button 承担）。
    private var cardContent: some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            iconTile

            VStack(alignment: .leading, spacing: Metrics.titleGap) {
                Text(CarryOrderCopy.matchingTitle)
                    .appGlassType(.t17)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(routeLine)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detailLine)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            AppGlyphView(.chevronRight, size: Metrics.chevronSize, weight: .semibold)
                .foregroundStyle(AppGlassColor.ink3)
                .frame(width: Metrics.chevronWidth)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Metrics.paddingV)
        .padding(.horizontal, Metrics.paddingH)
        .frame(maxWidth: .infinity, alignment: .leading)
        // T865：L3 glass-strong 浮卡（圆角 28 = `AppGlassRadius.card`）；描边/内高光/投影/深色
        // 档全部由 T857 `glassSurface` 给，不另写色值或阴影。
        .glassSurface(.glassStrong, radius: AppGlassRadius.card)
        .contentShape(Rectangle())
    }

    // MARK: - 图标托（40×40 / 圆角 12 / soft 底 + teal 循环箭头）

    private var iconTile: some View {
        AppGlyphView(.retry, size: Metrics.iconSize, weight: .semibold)
            .foregroundStyle(AppGlassColor.teal)
            .frame(width: Metrics.iconTile, height: Metrics.iconTile)
            .background {
                RoundedRectangle(cornerRadius: Metrics.iconTileRadius, style: .continuous)
                    .fill(AppGlassColor.soft)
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
