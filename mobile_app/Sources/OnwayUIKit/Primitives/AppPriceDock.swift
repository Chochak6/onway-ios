import SwiftUI

/// 价格 dock 组件（复核区专用）。
public enum AppPriceDockStyle: Sendable {
    /// 旧默认：无外壳的两行文本（既有像素不变）。
    case standard
    /// 玻璃价格条：`glassStrong` 玻璃卡 + t13 ink2 标签 + t34 ink 等宽金额。
    case glass
}

public struct AppPriceDock: View {

    private let label: String
    private let amountText: String
    private let style: AppPriceDockStyle

    public init(label: String, amountText: String, style: AppPriceDockStyle = .standard) {
        self.label = label
        self.amountText = amountText
        self.style = style
    }

    public var body: some View {
        switch style {
        case .standard:
            standardBody
        case .glass:
            glassBody
        }
    }

    private var standardBody: some View {
        VStack(alignment: .center, spacing: AppSpacing.xs) {
            Text(label)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)

            Text(amountText)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppColor.textPrimary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var glassBody: some View {
        VStack(alignment: .center, spacing: AppPriceDockGlassMetrics.labelAmountGap) {
            Text(label)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.center)

            Text(amountText)
                .appGlassType(.t34)
                .foregroundStyle(AppGlassColor.ink)
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, AppPriceDockGlassMetrics.verticalPadding)
        .frame(maxWidth: .infinity, alignment: .center)
        .glassSurface(.glassStrong, radius: AppGlassRadius.card)
    }
}

private enum AppPriceDockGlassMetrics {
    static let verticalPadding: CGFloat = 14
    static let labelAmountGap: CGFloat = 2
}
