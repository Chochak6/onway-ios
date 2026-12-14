// OnwayUIKit —— 基础原语：键值对行
//
// 详情页用。左标签右值，值可带小图标。
// 与 AppListRow 的区别：这个**没有图标底托**，信息密度更高，只用于卡片内部
// 的纯信息罗列；AppListRow 用于可点的行。

import SwiftUI

public struct AppKeyValueRow: View {

    private let label: String
    private let value: String
    private let symbol: String?
    private let valueTint: Color

    public init(
        label: String,
        value: String,
        symbol: String? = nil,
        valueTint: Color = AppColor.textPrimary
    ) {
        self.label = label
        self.value = value
        self.symbol = symbol
        self.valueTint = valueTint
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: AppIcon.weightSmall))
                        .foregroundStyle(AppColor.textDisabled)
                        .accessibilityHidden(true)
                }
                // HTML v3：key 15pt textSecondary（subheadline）。
                Text(label)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
            }

            Spacer(minLength: AppSpacing.sm)

            // HTML v3：value 17pt monospacedDigit（body）。
            Text(value)
                .font(AppFont.body)
                .foregroundStyle(valueTint)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }
}
