import SwiftUI

/// 双方一侧的紧凑信息（值类型，页面组装后传入）。
public struct PartyBrief: Equatable, Sendable {
    /// 显示名。
    public let displayName: String
    /// 头像 SF Symbol（必须来自 AppIcon）。
    public let avatarSymbol: String
    /// 评分文案（如 `4.8`）；`nil` 时不渲染星级行。
    public let ratingText: String?
    /// 车型/补充行（如 `Cold Van`）；与评分合一行渲染，`nil` 时不渲染该部分。
    public let metaText: String?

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

                    if let ratingText = party.ratingText, !ratingText.isEmpty {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                                .font(AppFont.captionSmall)
                                .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                                .accessibilityHidden(true)
                            Text(ratingText)
                                .font(glass ? AppGlassType.t13.font : AppFont.caption)
                                .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                        }
                    }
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
