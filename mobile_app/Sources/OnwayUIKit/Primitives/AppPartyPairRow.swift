// OnwayUIKit —— 复核区专用：双方紧凑同行（Sender / Carrier）
//
// 职责（T631）：复核页（一屏版 T628 v2）上「寄件人 + 承运方」同行紧凑展示。
// 与 B9 订单详情的承运人块（OrderDetailView.carrierBlock）分工：
//   · B9 是详情页单人块（带致电按钮），不动；
//   · 本组件是复核页双方同行（头像 32、姓名+星级、车型+评分合一行），
//     无承运方时整块不渲染（nil 隐藏口径同 B9：不显示「待分配」占位）。
//
// 规格锚 T628 v2：头像 32、车型+评分合一行（`Cold Van · ★4.8`）、
// 姓名行带星级；总高约 76pt（双格同高）。卡片外壳由页面给，本组件只画内容。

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
///
/// - 双人态：Sender 与 Carrier 并排，各占一半。
/// - 单人态（`carrier == nil`）：Carrier 整块不渲染，Sender 单格占同行；
///   **不留空位、不画占位**（口径同 B9 未接单隐藏）。
public struct AppPartyPairRow: View {

    private let sender: PartyBrief
    private let carrier: PartyBrief?
    /// T869：玻璃档（默认 `false` = 旧外观零漂移）。`true` 时头像加 `AppGlassColor.soft` 圆托、
    /// 姓名 `t17/ink`、评分与车型 `t13/ink2`（设计板 07-cards 的复核同行）。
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

    /// 单侧格：头像 32 + 姓名行（名 + 星）+ meta 行（车型 · 评分）。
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
                // 姓名行：名 + 星级并排（星级紧跟名后，次级色小字）。
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Text(party.displayName)
                        .font(glass ? AppGlassType.t15.font.weight(.medium) : AppFont.subheadline.weight(.medium))
                        .foregroundStyle(glass ? AppGlassColor.ink : AppColor.textPrimary)
                        .lineLimit(1)
                        // 玻璃档两格并排（头像 32 + 姓名 + 星级）：窄屏允许略缩，不把姓名直接截断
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

                // meta 行：车型与评分已并入姓名行星级，这里只放车型补充；
                // 若只有评分没有车型，meta 行整行不渲染（不留空行）。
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
