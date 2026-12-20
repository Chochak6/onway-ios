import Foundation
import SwiftUI
import OnwayUIKit

public struct CarryMatchingCard: View {

    private let draft: CarryOrderDraft
    private let referenceDate: Date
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

    private var routeLine: String {
        CarryOrderDisplay.routeLine(origin: draft.origin, destination: draft.destination)
    }

    private var detailLine: String {
        var parts: [String] = []

        if draft.timeMode == .window {
            // T958：时间段模式显示「最早 – 最晚」窗口（不只显示最早时刻）。
            let range = CarryOrderDisplay.departureText(draft)
            if range != CarryOrderDisplay.dash {
                parts.append(
                    String(format: L10n.text("carry.order.matching.departingAt"), range)
                )
            }
        } else if let moment = CarryOrderDisplay.departureMoment(draft) {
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
