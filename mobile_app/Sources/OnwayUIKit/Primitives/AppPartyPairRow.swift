import SwiftUI

/// 双方一侧的紧凑信息（值类型，页面组装后传入）。
public struct PartyBrief: Equatable, Sendable {
    /// 显示名。
    public let displayName: String
    /// 头像 SF Symbol（必须来自 AppIcon）。
    public let avatarSymbol: String
    /// 车型/补充行（如 `Cold Van`）；`nil` 时不渲染该部分。
    public let metaText: String?
    /// 旧评分文案。T1136 起**不再渲染**（UI 不显示评分/星级）；
    /// 仅为 `OnwayUIKitTests` 既有样例保持 API 兼容，后续卡随测试一起删。
    public let ratingText: String?

    public init(
        displayName: String,
        avatarSymbol: String,
        ratingText: String? = nil,
        metaText: String? = nil
    ) {
        self.displayName = displayName
        self.avatarSymbol = avatarSymbol
        self.ratingText = ratingText
        self.metaText = metaText
    }
}

/// 双方同行紧凑组件（复核区专用）。
public struct AppPartyPairRow: View {

    private let sender: PartyBrief
    private let carrier: PartyBrief?
    private let glass: Bool

    public init(sender: PartyBrief, carrier: PartyBrief? = nil, glass: Bool = false) {
        self.sender = sender
        self.carrier = carrier
        self.glass = glass
    }

    public var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.md) {
            partyCell(sender)

            if let carrier {
                Divider()
                partyCell(carrier)
            }
        }
    }

    @ViewBuilder
    private func partyCell(_ party: PartyBrief) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Image(systemName: party.avatarSymbol)
                .font(AppFont.title)
                .foregroundStyle(glass ? AppGlassColor.teal : AppColor.textSecondary)
                .frame(width: 32, height: 32)
                .background {
                    if glass {
                        Circle().fill(AppGlassColor.soft)
                    }
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Text(party.displayName)
                        .font(glass ? AppGlassType.t15.font.weight(.medium) : AppFont.subheadline.weight(.medium))
                        .foregroundStyle(glass ? AppGlassColor.ink : AppColor.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(glass ? 0.85 : 1)
                }

                if let metaText = party.metaText, !metaText.isEmpty {
                    Text(metaText)
                        .font(glass ? AppGlassType.t13.font : AppFont.caption)
                        .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
