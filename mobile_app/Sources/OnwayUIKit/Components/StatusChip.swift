import SwiftUI
import OnwayDomain

public struct StatusChip: View {

    // MARK: - 输入

    private let status: OrderStatus

    private let hasCandidates: Bool
    private let glass: Bool

    // MARK: - 尺寸（跟随 Dynamic Type）

    /// 候选圆点基准 12pt。必须 `@ScaledMetric`——写死会让大字号下圆点与
    @ScaledMetric(relativeTo: .caption) private var dotSize: CGFloat = 12

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - 初始化

    public init(status: OrderStatus, hasCandidates: Bool = false, glass: Bool = false) {
        self.status = status
        self.hasCandidates = hasCandidates
        self.glass = glass
    }

    // MARK: - 视图

    public var body: some View {
        Group {
            if isAccessibilitySize {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    pill
                    candidateMarkIfNeeded
                }
            } else {
                HStack(spacing: AppSpacing.xs) {
                    pill
                    candidateMarkIfNeeded
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: - 胶囊本体

    @ViewBuilder
    private var pill: some View {
        if glass {
            glassPill
        } else {
            classicPill
        }
    }

    private var classicPill: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: AppIcon.weightSmall))
                .accessibilityHidden(true)
            Text(label)
                .font(AppFont.caption.weight(.semibold))
        }
        .foregroundStyle(palette.foreground)
        .padding(.vertical, AppSpacing.xs)
        .padding(.horizontal, 10)
        .background(Capsule(style: .continuous).fill(palette.background))
    }

    private var glassPill: some View {
        HStack(spacing: 5) {
            AppGlassGlyph(symbol: icon, size: 11, weight: AppIcon.weightSmall)
                .accessibilityHidden(true)
            Text(label)
                .appGlassType(.t13)
                .fontWeight(.semibold)
        }
        .foregroundStyle(glassForeground)
        .padding(.vertical, AppSpacing.xs)
        .padding(.horizontal, 10)
        .glassSurface(.soft, radius: AppRadius.capsule)
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(AppGlassColor.glassBorder,
                              lineWidth: AppGlassControlMetrics.hairline)
        }
    }

    private var glassForeground: Color {
        switch status {
        case .delivered:
            return AppGlassColor.ok
        case .cancelled:
            return AppGlassColor.ink3
        case .pending, .accepted, .pickedUp, .inTransit:
            return AppGlassColor.ink2
        }
    }

    // MARK: - 候选标记

    @ViewBuilder
    private var candidateMarkIfNeeded: some View {
        if showsCandidateMark {
            HStack(spacing: AppSpacing.xs) {
                Circle()
                    .fill(AppColor.info)
                    .frame(width: dotSize, height: dotSize)
                    .accessibilityHidden(true)
                Text(L10n.text("common.newMatches"))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.info)
            }
        }
    }

    private var showsCandidateMark: Bool {
        StatusChip.showsCandidateMark(status: status, hasCandidates: hasCandidates)
    }

    // MARK: - 六值文字

    private var label: String {
        StatusChip.label(for: status)
    }

    private var accessibilityLabel: String {
        StatusChip.accessibilityLabel(status: status, hasCandidates: hasCandidates)
    }

    // MARK: - 可单测的纯逻辑

    static func label(for status: OrderStatus) -> String {
        switch status {
        case .pending:   return "Pending"
        case .accepted:  return "Accepted"
        case .pickedUp:  return "Picked up"
        case .inTransit: return "In transit"
        case .delivered: return "Delivered"
        case .cancelled: return "Cancelled"
        }
    }

    static func showsCandidateMark(status: OrderStatus, hasCandidates: Bool) -> Bool {
        hasCandidates && status == .pending
    }

    static func accessibilityLabel(status: OrderStatus, hasCandidates: Bool) -> String {
        var text = "Status: \(label(for: status))"
        if showsCandidateMark(status: status, hasCandidates: hasCandidates) {
            text += ", New matches available"
        }
        return text
    }

    // MARK: - 取色

    private var palette: Palette {
        switch status {
        case .delivered:
            return Palette(foreground: AppColor.success, background: AppColor.tileFill)
        case .cancelled:
            return Palette(foreground: AppColor.textDisabled, background: AppColor.tileFill)
        case .pending, .accepted, .pickedUp, .inTransit:
            return Palette(foreground: AppColor.textSecondary, background: AppColor.tileFill)
        }
    }

    private struct Palette {
        let foreground: Color
        let background: Color
    }

    private var icon: String {
        StatusChip.icon(for: status)
    }

    static func icon(for status: OrderStatus) -> String {
        AppIcon.symbol(for: status)
    }

    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }
}

// MARK: - Previews

#Preview("Pending") {
    StatusChip(status: .pending)
        .padding()
        .background(AppColor.background)
}

#Preview("Accepted") {
    StatusChip(status: .accepted)
        .padding()
        .background(AppColor.background)
}

#Preview("Picked up") {
    StatusChip(status: .pickedUp)
        .padding()
        .background(AppColor.background)
}

#Preview("In transit") {
    StatusChip(status: .inTransit)
        .padding()
        .background(AppColor.background)
}

#Preview("Delivered") {
    StatusChip(status: .delivered)
        .padding()
        .background(AppColor.background)
}

#Preview("Cancelled") {
    StatusChip(status: .cancelled)
        .padding()
        .background(AppColor.background)
}

#Preview("Pending + hasCandidates") {
    StatusChip(status: .pending, hasCandidates: true)
        .padding()
        .background(AppColor.background)
}

#Preview("All six · dark") {
    VStack(alignment: .leading, spacing: AppSpacing.sm) {
        StatusChip(status: .pending)
        StatusChip(status: .accepted)
        StatusChip(status: .pickedUp)
        StatusChip(status: .inTransit)
        StatusChip(status: .delivered)
        StatusChip(status: .cancelled)
    }
    .padding()
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3 + hasCandidates") {
    StatusChip(status: .pending, hasCandidates: true)
        .padding()
        .background(AppColor.background)
        .environment(\.dynamicTypeSize, .accessibility3)
}
