import SwiftUI

public struct AppListRow: View {

    private let symbol: String
    private let title: String
    private let subtitle: String?
    private let value: String?
    private let valueSymbol: String?
    private let tint: Color
    private let showsChevron: Bool
    private let announcesAsButton: Bool?
    private let glass: Bool
    private let glyph: AppGlyph?

    public init(
        symbol: String,
        title: String,
        subtitle: String? = nil,
        value: String? = nil,
        valueSymbol: String? = nil,
        tint: Color = AppColor.textPrimary,
        showsChevron: Bool = false,
        announcesAsButton: Bool? = nil,
        glass: Bool = false
    ) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.valueSymbol = valueSymbol
        self.tint = tint
        self.showsChevron = showsChevron
        self.announcesAsButton = announcesAsButton
        self.glass = glass
        self.glyph = nil
    }

    /// T869 玻璃档 + 语义图标（`AppGlyphView`）构造。
    public init(
        glyph: AppGlyph,
        title: String,
        subtitle: String? = nil,
        value: String? = nil,
        valueSymbol: String? = nil,
        showsChevron: Bool = false,
        announcesAsButton: Bool? = nil,
        glass: Bool = true
    ) {
        self.symbol = glyph.symbolName
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.valueSymbol = valueSymbol
        self.tint = AppGlassColor.teal
        self.showsChevron = showsChevron
        self.announcesAsButton = announcesAsButton
        self.glass = glass
        self.glyph = glyph
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            legacyBody
        }
    }

    // MARK: - T869 玻璃行（additive）

    private var glassBody: some View {
        HStack(spacing: AppSpacing.md) {
            glassIconTile

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .appGlassType(.t17)
                    .foregroundStyle(AppGlassColor.ink)
                if let subtitle {
                    Text(subtitle)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                }
            }

            Spacer(minLength: AppSpacing.xs)

            if let value {
                HStack(spacing: AppSpacing.xs) {
                    if let valueSymbol {
                        Image(systemName: valueSymbol)
                            .font(.system(size: 12, weight: AppIcon.weightSmall))
                    }
                    Text(value)
                        .appGlassType(.t15)
                        .monospacedDigit()
                }
                .foregroundStyle(AppGlassColor.ink2)
            }

            if showsChevron {
                AppGlyphView(.chevronRight, size: 14, weight: .semibold)
                    .foregroundStyle(AppGlassColor.ink3)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(addsButtonTrait ? .isButton : [])
    }

    private var glassIconTile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AppGlassRadius.iconTile, style: .continuous)
                .fill(AppGlassColor.soft)
            Group {
                if let glyph {
                    AppGlyphView(glyph, size: 20)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: AppIcon.weightSmall))
                }
            }
            .foregroundStyle(tint)
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }

    // MARK: - 旧外观（默认路径，一字未改）

    private var legacyBody: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: AppIcon.weightSmall))
                .foregroundStyle(tint)
                .frame(width: AppTile.size, height: AppTile.size)
                .background(
                    AppColor.tileFill,
                    in: RoundedRectangle(cornerRadius: AppTile.radius, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                }
            }

            Spacer(minLength: AppSpacing.xs)

            if let value {
                HStack(spacing: AppSpacing.xs) {
                    if let valueSymbol {
                        Image(systemName: valueSymbol)
                            .font(.system(size: 12, weight: AppIcon.weightSmall))
                    }
                    Text(value)
                        .font(AppFont.subheadline)
                        .monospacedDigit()
                }
                .foregroundStyle(AppColor.textSecondary)
            }

            if showsChevron {
                Image(systemName: AppIcon.Nav.forward)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(addsButtonTrait ? .isButton : [])
    }

    // MARK: - 读屏语义判定

    static func addsButtonTrait(showsChevron: Bool, announcesAsButton: Bool?) -> Bool {
        announcesAsButton ?? showsChevron
    }

    private var addsButtonTrait: Bool {
        Self.addsButtonTrait(showsChevron: showsChevron, announcesAsButton: announcesAsButton)
    }

    private var accessibilityText: String {
        [title, subtitle, value].compactMap { $0 }.joined(separator: ", ")
    }
}
