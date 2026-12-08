// OnwayUIKit —— 基础原语：图标 + 标题 + 副标题 + 右侧值
//
// 列表页、设置页、详情页里的「一行」全用它。不允许各页自己拼 HStack——
// 拼出来的行会在这里差 2pt、那里少一个 chevron，25 页下来就是 25 种行。
//
// 图标统一套一个 28×28 的圆角底托（AppSpacing 的 tile 档），
// 这样行与行之间的视觉重量一致；没有底托的裸图标看起来会「飘」。

import SwiftUI

public struct AppListRow: View {

    private let symbol: String
    private let title: String
    private let subtitle: String?
    private let value: String?
    private let valueSymbol: String?
    private let tint: Color
    private let showsChevron: Bool

    public init(
        symbol: String,
        title: String,
        subtitle: String? = nil,
        value: String? = nil,
        valueSymbol: String? = nil,
        tint: Color = AppColor.textPrimary,
        showsChevron: Bool = false
    ) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.valueSymbol = valueSymbol
        self.tint = tint
        self.showsChevron = showsChevron
    }

    public var body: some View {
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
        .contentShape(Rectangle())
        // 整行合成一个朗读单元：读屏只念「标题，副标题，值」，不逐个元素念
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(showsChevron ? .isButton : [])
    }

    private var accessibilityText: String {
        [title, subtitle, value].compactMap { $0 }.joined(separator: ", ")
    }
}
