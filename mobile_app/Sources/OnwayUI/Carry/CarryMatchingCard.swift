import Foundation
import SwiftUI
import OnwayUIKit

public struct CarryMatchingCard: View {

    private let draft: CarryOrderDraft
    private let referenceDate: Date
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

    private static let matchingSymbol = "arrow.triangle.2.circlepath"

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

    private var routeLine: String {
        CarryOrderDisplay.routeLine(origin: draft.origin, destination: draft.destination)
    }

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
