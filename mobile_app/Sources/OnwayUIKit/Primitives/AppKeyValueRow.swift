// OnwayUIKit —— 基础原语：键值对行（T758 收敛为 LabeledContent；T772 加行首图标 + chips）
//
// 详情页 / 复核页用：左标签、右值。不可点，只用于卡片内部的信息罗列。
//
// T772（设计稿 `~/.dsh/evidence/T769/review/review-final-light.png` + `t769_all.py` 的
// `row_item()` / `row_note()` / `row_simple()`）：设计稿的 Order details 行是
//   `<div class="drow"><div class="dic">CUBE</div><div class="dmain">
//      <div class="dhead"><span class="dk">Item</span><span class="dv">Parcel</span></div>
//      <div class="dchips"><span class="chp">M</span>…</div></div></div>`
// 即：**行首 20pt 图标 + label 左（13/400 secondary）+ 值右（17/600）+ 下方 chip 胶囊**。
// 所以本卡加回两个**带默认值**的参数：
//   · `symbol: String? = nil` —— T758 曾删（当时设计无图标）；T772 设计稿明确要求行图标 → 加回；
//   · `chips: [String] = []` —— Item 副行改 3 个胶囊（M / 3 kg / ×2）。
// 两者缺省时行为与 T770 完全一致（旧 16 处调用零改）。
//
// 无 symbol 的旧路径仍是 T758 的 `LabeledContent` 单值行（+ T770 的 subvalue 副行、
// `@Environment(\.font)` 调用处字号）；有 symbol 才走 T772 的设计稿布局。
//
// T869（玻璃重设计 02b）：加 **additive** 玻璃档 `glass: Bool = false`。
//   · 默认 `false` = 旧路径（含 `LabeledContent` / `@Environment(\.font)`），**一字未改**；
//   · `true` = 设计板 `components/08-rows.png` 的键值行：标签 `AppGlassType.t15` + `ink2`、
//     值 `t17` + `ink`（`valueTint` 显式传色时仍以传入色为准）、副行 `t13` + `ink2`；
//     无 `LabeledContent`（避免旧系统字号渗进玻璃字阶）。

import SwiftUI

public struct AppKeyValueRow: View {

    private let label: String
    private let value: String
    private let subvalue: String?
    /// T869：改为可选 —— `nil` 时按档取默认色（旧档 `AppColor.textPrimary` / 玻璃档 `AppGlassColor.ink`）。
    /// 显式传色的调用方（旧档仅 2 处）行为不变。
    private let valueTint: Color?
    private let symbol: String?
    private let chips: [String]
    /// T869：玻璃档开关（默认 `false` = 旧外观零漂移）。
    private let glass: Bool

    /// T770 追加：调用处 `.font(...)` 指定的字号（SwiftUI 环境字体），零新参数。
    @Environment(\.font) private var envFont

    /// - Parameters:
    ///   - label: 左侧标签
    ///   - value: 右侧值
    ///   - valueTint: 值的颜色（默认正文色）
    ///   - subvalue: T770：副行文字（无 chips 时用；nil 不渲染）
    ///   - symbol: T772：行首 SF Symbol（20pt）。nil = 走旧的 LabeledContent 单值路径
    ///   - chips: T772：值下方的胶囊数组（`M` / `3 kg` / `×2`）。空 = 不渲染
    public init(
        label: String,
        value: String,
        valueTint: Color? = nil,
        subvalue: String? = nil,
        symbol: String? = nil,
        chips: [String] = [],
        glass: Bool = false
    ) {
        self.label = label
        self.value = value
        self.valueTint = valueTint
        self.subvalue = subvalue
        self.symbol = symbol
        self.chips = chips
        self.glass = glass
    }

    /// 值的颜色：显式传入优先；否则旧档 `AppColor.textPrimary`、玻璃档 `AppGlassColor.ink`。
    private var resolvedValueTint: Color {
        valueTint ?? (glass ? AppGlassColor.ink : AppColor.textPrimary)
    }

    /// 去掉首尾空白后的副行；空串 → nil。
    private var trimmedSubvalue: String? {
        guard let subvalue else { return nil }
        let trimmed = subvalue.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            if let symbol {
                // T772：设计稿 Order details 行（图标 + label/value + chips）
                designRow(symbol: symbol)
            } else if let subvalue = trimmedSubvalue {
                subvalueBody(subvalue)
            } else {
                legacySingleValueBody
            }
        }
    }

    // MARK: - T869 玻璃档（additive）

    @ViewBuilder
    private var glassBody: some View {
        if let symbol {
            glassDesignRow(symbol: symbol)
        } else if let subvalue = trimmedSubvalue {
            glassSubvalueRow(subvalue)
        } else {
            glassSingleRow
        }
    }

    /// 单值行：标签 t15 ink2 / 值 t17 ink。
    private var glassSingleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(label)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
            Spacer(minLength: AppSpacing.sm)
            Text(value)
                .appGlassType(.t17)
                .foregroundStyle(resolvedValueTint)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(label: label, value: value, subvalue: nil))
    }

    /// 主值 + 副行：副行 t13 ink2，靠右。
    private func glassSubvalueRow(_ subvalue: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(label)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
                Spacer(minLength: AppSpacing.sm)
                Text(value)
                    .appGlassType(.t17)
                    .foregroundStyle(resolvedValueTint)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
            }
            Text(subvalue)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(label: label, value: value, subvalue: subvalue))
    }

    /// T772 设计稿行（带 symbol）的玻璃版：图标 ink2、label t13 ink2、value t17 ink、chips 软玻璃胶囊。
    private func glassDesignRow(symbol: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(AppFont.title)
                .foregroundStyle(AppGlassColor.ink2)
                .frame(width: 20, alignment: .center)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(label)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 10)
                    Text(value)
                        .appGlassType(.t17)
                        .foregroundStyle(resolvedValueTint)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                if !chips.isEmpty {
                    chipsRow
                } else if let subvalue = trimmedSubvalue {
                    Text(subvalue)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(label: label, value: value, subvalue: chips.isEmpty ? trimmedSubvalue : chips.joined(separator: ", ")))
    }

    // MARK: - T772 设计稿行（有 symbol）

    /// 设计稿 `.drow`：`gap:10px`，左图标 20pt，右内容 `dmain`。
    /// `.dhead{display:flex;justify-content:space-between;align-items:baseline;gap:10px}`
    /// `.dk{font-size:13px;color:var(--ink2)}` `.dv{font-size:17px;font-weight:600;text-align:right}`
    private func designRow(symbol: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(AppFont.title)          // 20pt
                .foregroundStyle(AppColor.textSecondary)
                .frame(width: 20, alignment: .center)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                // T778：`.dhead{display:flex;justify-content:space-between;align-items:baseline;gap:10px}`
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(label)
                        .font(AppFont.footnote)                 // 13/400
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 10)
                    Text(value)
                        .font(AppFont.headline)                 // 17/600
                        .foregroundStyle(resolvedValueTint)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                if !chips.isEmpty {
                    chipsRow
                } else if let subvalue = trimmedSubvalue {
                    Text(subvalue)
                        .font(AppFont.footnote)
                        .foregroundStyle(AppColor.textTertiary)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(label: label, value: value, subvalue: chips.isEmpty ? trimmedSubvalue : chips.joined(separator: ", ")))
    }

    /// 设计稿 `.dchips{display:flex;gap:6px;margin-top:4px;justify-content:flex-end}` +
    /// `.chp{height:24px;border-radius:999px;background:var(--track);color:var(--ink);
    /// font-size:13px;font-weight:500;padding:0 9px}`。
    private var chipsRow: some View {
        HStack(spacing: 6) {
            Spacer(minLength: 0)
            ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                chipView(chip)
            }
        }
        .padding(.top, 4)
    }

    /// 胶囊内容（字号/间距/高度两档共用）。
    private func chipBase(_ chip: String) -> some View {
        Text(chip)
            .font(AppFont.footnote.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 24)
    }

    /// T869：玻璃档 `soft` 柔底 + ink 字；旧档逐字保留 `segmentTrack` + textPrimary。
    @ViewBuilder
    private func chipView(_ chip: String) -> some View {
        if glass {
            chipBase(chip)
                .foregroundStyle(AppGlassColor.ink)
                .background {
                    Capsule(style: .continuous).fill(AppGlassColor.soft)
                }
        } else {
            chipBase(chip)
                .foregroundStyle(AppColor.textPrimary)
                .background {
                    Capsule(style: .continuous).fill(AppColor.segmentTrack)
                }
        }
    }

    // MARK: - T770 旧路径（无 symbol）

    /// T758 的单值路径：逐字保留 —— 无副行时行为/像素与旧实现一致。
    private var legacySingleValueBody: some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(resolvedValueTint)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } label: {
            Text(label)
        }
    }

    /// T770（方案 A）：主值 + 副行（只有 subvalue、没有 symbol 时走这条旧路径）。
    private func subvalueBody(_ subvalue: String) -> some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                    .font(envFont ?? AppFont.headline)
                    .foregroundStyle(resolvedValueTint)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                Text(subvalue)
                    .font(AppFont.footnote)
                    .foregroundStyle(AppColor.textTertiary)
                    .multilineTextAlignment(.trailing)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        } label: {
            Text(label)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(label: label, value: value, subvalue: subvalue))
    }

    /// 无障碍合成串 —— 有副行/胶囊时「label: 主值, 副值」；否则「label: 主值」。
    public static func accessibilityText(label: String, value: String, subvalue: String? = nil) -> String {
        guard let subvalue else { return "\(label): \(value)" }
        let trimmed = subvalue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "\(label): \(value)" }
        return "\(label): \(value), \(trimmed)"
    }
}
