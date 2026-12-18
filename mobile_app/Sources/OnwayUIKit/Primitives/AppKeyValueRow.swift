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
//
// T770（设计落地 1/N · Review 方案 A「主副两行」）新增**可选**副行：
//   · `subvalue: String? = nil`（默认 nil）—— 旧调用（16 处）一行不改、无副行时
//     与 T758 单值路径完全一致（同一段 `LabeledContent` 代码）；
//   · 有副行时：主值 17/600（`AppFont.headline`）在右、副行 13/400 secondary
//     （`Font.footnote` + `AppColor.textSecondary`，13pt 语义字号）在主值正下方右对齐，
//     两行间距 2pt（设计稿 `.kv2 .v .sub{margin-top:2px}`）；
//   · 不加图标列（那是方案 B，用户选的方案 A 没有）。

import SwiftUI

public struct AppKeyValueRow: View {

    private let label: String
    private let value: String
    private let subvalue: String?
    private let valueTint: Color

    /// T770 追加（用户：Order details 的字全部小一点、和姓名电话一样大小）：
    /// 调用处用 `.font(...)` 指定的字号（SwiftUI 环境字体）。**零新参数**。
    ///   · 无副行（legacy 路径）：`Text(value)` / label 没有显式 `.font`，自动跟随环境；
    ///   · 有副行（subvalue 路径）：主值之前写死 `.font(AppFont.headline)`（17/600），
    ///     环境字体盖不过它 —— 现在改为「环境有值就听调用处的，否则仍是 AppFont.headline」。
    ///     所以 `AppKeyValueRow(label:value:subvalue:)` 的默认外观（17/600）不变，
    ///     Review 传 `.font(Font.footnote)` 就能把主值降到 13。
    @Environment(\.font) private var envFont

    /// - Parameters:
    ///   - label: 左侧标签（系统按 label 语义排版，天然单行）
    ///   - value: 右侧值（`LabeledContent` 自动右对齐；需要限行时在调用处加 `.lineLimit`）
    ///   - valueTint: 值的颜色（默认正文色；金额/强调可传主色）
    ///   - subvalue: T770 新增的副行（默认 nil = 不渲染，行为与 T758 完全一致）。
    ///     有值时主值升为 17/600（`AppFont.headline`）、副行 13/400 secondary 贴右
    ///     排在主值下方。空串 / 纯空白等同 nil。
    public init(
        label: String,
        value: String,
        valueTint: Color = AppColor.textPrimary,
        subvalue: String? = nil
    ) {
        self.label = label
        self.value = value
        self.valueTint = valueTint
        self.subvalue = subvalue
    }

    /// 去掉首尾空白后的副行；空串 → nil（不渲染副行、走旧单值路径）。
    private var trimmedSubvalue: String? {
        guard let subvalue else { return nil }
        let trimmed = subvalue.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public var body: some View {
        if let subvalue = trimmedSubvalue {
            subvalueBody(subvalue)
        } else {
            legacySingleValueBody
        }
    }

    /// T758 的单值路径：逐字保留 —— 无副行时行为/像素与现在完全一致。
    ///
    /// `LabeledContent` 提供系统级的「左标签 / 右值」排版：
    ///   · label 单行、超长截断；value 右对齐、可换行、随 Dynamic Type 缩放；
    ///   · 无障碍自动合成「label: value」一条朗读（旧实现手写的
    ///     `.accessibilityElement(children: .ignore)` + label 拼串可以删了）。
    /// 只保留两处自定义：值的颜色（业务强调）与等宽数字（金额/数量防 ± 跳动）。
    private var legacySingleValueBody: some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(valueTint)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } label: {
            Text(label)
        }
    }

    /// T770（方案 A）：主值 + 副行 —— 主值 17/600 在右，副行 13/400 secondary 在
    /// 主值正下方右对齐（设计稿 `structure-A-main-sub-light.png`）。
    private func subvalueBody(_ subvalue: String) -> some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                    // T770 追加：调用处 `.font(...)` 优先；默认仍是 17/600（AppFont.headline）。
                    .font(envFont ?? AppFont.headline)
                    .foregroundStyle(valueTint)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                Text(subvalue)
                    // 13pt 语义字号（= 设计稿 13/400 secondary 的 `AppFont.footnote`）。
                    // 现 `AppTypography.swift` 还没有 footnote 一档、也不在本卡 allowed：
                    // 先用系统语义 `Font.footnote`（iOS 13pt / macOS 快照宿主 10pt —— 跨平台有差异）。
                    // TODO(T771): 在 AppTypography 补 `AppFont.footnote`（13pt 语义字号）后改回
                    // `AppFont.footnote`，消除 iOS/macOS 基线字号不一致的隐患。
                    .font(Font.footnote)
                    // T770 追加：主值降到 13 后主副同字号 → 副行降一档色（tertiary）保住主次。
                    .foregroundStyle(AppColor.textTertiary)
                    .multilineTextAlignment(.trailing)
            }
            // 撑满 `LabeledContent` 的右槽 → 主值 / 副行都贴行右缘。
            // `LabeledContent` 在非 Form/List 容器（本组件宿主都是 VStack 假分组）里
            // 默认把值紧贴在 label 右边，不会自己贴右；给值这一列 maxWidth:.infinity
            // + trailing 后才真正右对齐（T765 探针实测：不加时值停在 x=70/358）。
            .frame(maxWidth: .infinity, alignment: .trailing)
        } label: {
            Text(label)
        }
        // 有副行时合成一条朗读：「label: 主值, 副值」。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(label: label, value: value, subvalue: subvalue))
    }

    /// T770：无障碍合成串 —— 有副行时「label: 主值, 副值」；无副行「label: 主值」。
    ///
    /// 无副行路径本身仍是 `LabeledContent` 的自动合成（T758 现状，未改）；此函数
    /// 给出与规格一致的显式读屏串，并让单测能断言两条口径。
    public static func accessibilityText(label: String, value: String, subvalue: String? = nil) -> String {
        guard let subvalue else { return "\(label): \(value)" }
        let trimmed = subvalue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "\(label): \(value)" }
        return "\(label): \(value), \(trimmed)"
    }
}
