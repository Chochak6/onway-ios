import SwiftUI
import OnwayDomain

// MARK: - 组件

public struct ServiceTypeBadge: View {

    private let serviceType: ServiceType
    private let glass: Bool

    /// 按规格 §3.2.2 的参数名构造（`serviceType:`）。
    public init(serviceType: ServiceType, glass: Bool = false) {
        self.serviceType = serviceType
        self.glass = glass
    }

    /// 便捷构造：`ServiceTypeBadge(.express)`。
    public init(_ serviceType: ServiceType, glass: Bool = false) {
        self.serviceType = serviceType
        self.glass = glass
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            classicBody
        }
    }

    private var classicBody: some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: AppIcon.weightSmall))
                .accessibilityHidden(true)
            Text(label)
                .font(AppFont.caption)
        }
        .foregroundStyle(AppColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Service type: \(label)")
    }

    private var glassBody: some View {
        HStack(spacing: AppSpacing.xs) {
            AppGlassGlyph(symbol: symbol, size: 12, weight: AppIcon.weightSmall)
                .accessibilityHidden(true)
            Text(label)
                .appGlassType(.t13)
        }
        .foregroundStyle(AppGlassColor.ink2)
        .padding(.horizontal, 10)
        .padding(.vertical, AppSpacing.xs)
        .frame(minHeight: 28)
        .glassSurface(.soft, radius: AppRadius.capsule)
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(AppGlassColor.glassBorder,
                              lineWidth: AppGlassControlMetrics.hairline)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel("Service type: \(label)")
    }

    // MARK: - 五值文字

    private var label: String {
        ServiceTypeBadge.label(for: serviceType)
    }

    private var symbol: String {
        ServiceTypeBadge.symbol(for: serviceType)
    }

    static func symbol(for serviceType: ServiceType) -> String {
        AppIcon.symbol(for: serviceType)
    }

    // MARK: - 五值文字（可单测）

    static func label(for serviceType: ServiceType) -> String {
        switch serviceType {
        case .express:   return "Express"
        case .sameDay:   return "Same Day"
        case .scheduled: return "Scheduled"
        case .openBid:   return "Open Bid"
        case .priority:  return "Priority"
        }
    }
}

// MARK: - Previews

#Preview("Express") {
    ServiceTypeBadge(.express)
        .padding()
        .background(AppColor.background)
}

#Preview("Same Day") {
    ServiceTypeBadge(.sameDay)
        .padding()
        .background(AppColor.background)
}

#Preview("Scheduled") {
    ServiceTypeBadge(.scheduled)
        .padding()
        .background(AppColor.background)
}

#Preview("Open Bid") {
    ServiceTypeBadge(.openBid)
        .padding()
        .background(AppColor.background)
}

#Preview("Priority") {
    ServiceTypeBadge(.priority)
        .padding()
        .background(AppColor.background)
}

#Preview("All five · dark") {
    VStack(alignment: .leading, spacing: AppSpacing.xs) {
        ServiceTypeBadge(.express)
        ServiceTypeBadge(.sameDay)
        ServiceTypeBadge(.scheduled)
        ServiceTypeBadge(.openBid)
        ServiceTypeBadge(.priority)
    }
    .padding()
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("Express · AX3 stacked with cargo type") {
    VStack(alignment: .leading, spacing: AppSpacing.xs) {
        Text("Small Cargo")
            .font(AppFont.caption)
            .foregroundStyle(AppColor.textSecondary)
        ServiceTypeBadge(.express)
    }
    .padding()
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}
