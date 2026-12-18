// OnwayUIKit —— 基础原语：键值对行（T758 收敛为系统 `LabeledContent`）
//
// 详情页 / 复核页用：左标签、右值。与 AppListRow 的区别是这个**没有图标底托**、
// 不可点，只用于卡片内部的信息罗列。
//
// T753 README §3 #11/#12/#13/#14 的四条结论：
//   · `labelSingleLine` —— LabeledContent 的 label 天然单行、超长按系统规则截断；
//   · `valueLineLimit` / `valueWraps` —— 行数由调用处 `.lineLimit(_:)` 表达，
//     不该在原语里开两个控制布局的开关；
//   · `symbol` —— 本套设计不再画行内图标；需要图标时用 `Label` 包一层即可。
// 四个参数删除后，本组件只剩「标签 + 值 + 颜色」三件必需信息。

import SwiftUI

public struct AppKeyValueRow: View {

    private let label: String
    private let value: String
    private let valueTint: Color

    /// - Parameters:
    ///   - label: 左侧标签（系统按 label 语义排版，天然单行）
    ///   - value: 右侧值（`LabeledContent` 自动右对齐；需要限行时在调用处加 `.lineLimit`）
    ///   - valueTint: 值的颜色（默认正文色；金额/强调可传主色）
    public init(
        label: String,
        value: String,
        valueTint: Color = AppColor.textPrimary
    ) {
        self.label = label
        self.value = value
        self.valueTint = valueTint
    }

    public var body: some View {
        // `LabeledContent` 提供系统级的「左标签 / 右值」排版：
        //   · label 单行、超长截断；value 右对齐、可换行、随 Dynamic Type 缩放；
        //   · 无障碍自动合成「label: value」一条朗读（旧实现手写的
        //     `.accessibilityElement(children: .ignore)` + label 拼串可以删了）。
        // 只保留两处自定义：值的颜色（业务强调）与等宽数字（金额/数量防 ± 跳动）。
        LabeledContent {
            Text(value)
                .foregroundStyle(valueTint)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } label: {
            Text(label)
        }
    }
}
