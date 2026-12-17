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

    // MARK: T732 可选文本边界（默认值 = 旧行为，旧调用/既有基线零变化）
    //
    // 寄件 Review 的 Order details 行：左侧标签固定单行不压缩，右侧值右对齐自动换行
    // （≤3 行）、整卡随内容长高。Carry / Orders 等旧调用不传 → 渲染与改造前一致。

    /// 左标签固定单行不压缩（`fixedSize(horizontal: true, vertical: false)`）。默认 false。
    private let labelSingleLine: Bool
    /// 右值行数上限（nil = 不限，旧行为）。Review Order details 传 3。
    private let valueLineLimit: Int?
    /// 右值纵向随内容长高（`fixedSize(horizontal: false, vertical: true)`）。默认 false。
    private let valueWraps: Bool

    public init(
        label: String,
        value: String,
        symbol: String? = nil,
        valueTint: Color = AppColor.textPrimary,
        labelSingleLine: Bool = false,
        valueLineLimit: Int? = nil,
        valueWraps: Bool = false
    ) {
        self.label = label
        self.value = value
        self.symbol = symbol
        self.valueTint = valueTint
        self.labelSingleLine = labelSingleLine
        self.valueLineLimit = valueLineLimit
        self.valueWraps = valueWraps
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
                // T732：`labelSingleLine` 时固定单行不压缩（默认 false = 旧行为，仍可换行/压缩）。
                Text(label)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: labelSingleLine, vertical: false)
                    .layoutPriority(labelSingleLine ? 1 : 0)
            }

            Spacer(minLength: AppSpacing.sm)

            // HTML v3：value 17pt monospacedDigit（body）。
            // T732：`valueWraps` 时右对齐自动换行、整行随内容长高（≤ `valueLineLimit` 行）；
            // 默认 false / nil = 旧行为（不设行数上限、不加 fixedSize）。
            Text(value)
                .font(AppFont.body)
                .foregroundStyle(valueTint)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .lineLimit(valueLineLimit)
                .fixedSize(horizontal: false, vertical: valueWraps)
                .layoutPriority(valueWraps ? 1 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }
}
