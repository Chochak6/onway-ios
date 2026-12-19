// OnwayUIKit —— 业务组件：可点值行（只读展示 + 点击进抽屉）
//
// 为什么在 AppFormRow 之外再加这个组件（T390）：
// AppFormRow 的契约是「图标 + 标签 + 一个真正的输入控件」（真 TextField），
// 它的 field 默认被染成 `AppFont.body` + `AppColor.textPrimary`，
// 表达不了「还没选 → 灰占位字 + 整行可点 + 右侧 chevron」这三种状态。
// 出发/到达时间正是这种形态：未选时显示「Select departure time」灰字，
// 选完显示格式化时间，两种态都要点开抽屉改。
//
// 所以 AppValueRow 只补 AppFormRow 缺的三项，排布与它完全同源：
//   · 20pt 图标槽（与 AppFormRow 同宽，标签左边缘对齐）
//   · 标签 caption + secondary、值 body（已选 textPrimary / 未选 textDisabled）
//   · 行内上下留白 10pt、行间靠 AppFormDivider 分隔（与 AppFormRow 同规）
// 点击用 onTapGesture（与 AddressInputRow 同一做法）：包成系统 Button 会把
// 按下反馈风格套上来，且 ImageRenderer 画不出系统 Button —— 基线会失效。
//
// T869（玻璃重设计 02b）：加 **additive** 玻璃档 `glass: Bool = false`。
//   · 默认 `false` = 旧外观（`onTapGesture` 路径），**一字未改**；
//   · `true` = 玻璃档：标签 `t13/ink2`、值 `t15/ink`（未选 `ink3`）、`AppGlyphView` chevron，
//     点击改用**原生 `Button` + `.buttonStyle(.plain)`**（T800 已实测原生 Button 可离屏渲染；
//     同时补上系统按钮语义，读屏不再只靠手加 trait）。

import SwiftUI

/// 一行「标签 + 当前值（或灰占位）+ chevron」，整行可点。
public struct AppValueRow: View {

    private let icon: String?
    private let label: String
    /// 已选值；`nil` 或空串都表示未选（显示 placeholder）。
    private let value: String?
    private let placeholder: String
    private let onTap: () -> Void
    /// T869：玻璃档开关（默认 `false` 零漂移）。
    private let glass: Bool

    public init(
        icon: String?,
        label: String,
        value: String?,
        placeholder: String,
        onTap: @escaping () -> Void,
        glass: Bool = false
    ) {
        self.icon = icon
        self.label = label
        self.value = value
        self.placeholder = placeholder
        self.onTap = onTap
        self.glass = glass
    }

    private var hasValue: Bool {
        guard let value else { return false }
        return !value.isEmpty
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            legacyBody
        }
    }

    // MARK: - T869 玻璃档（additive）

    private var glassBody: some View {
        Button(action: onTap) {
            glassRow
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(hasValue ? value! : placeholder)")
    }

    private var glassRow: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: AppIcon.weightSmall))
                    .foregroundStyle(AppGlassColor.ink2)
                    .frame(width: 20, alignment: .leading)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(label)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)

                Text(hasValue ? value! : placeholder)
                    .appGlassType(.t15)
                    .foregroundStyle(hasValue ? AppGlassColor.ink : AppGlassColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            AppGlyphView(.chevronRight, size: 14, weight: .semibold)
                .foregroundStyle(AppGlassColor.ink3)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    // MARK: - 旧外观（默认路径，一字未改）

    private var legacyBody: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            if let icon {
                Image(systemName: icon)
                    .font(AppFont.subheadline.weight(AppIcon.weightSmall))
                    .foregroundStyle(AppColor.textSecondary)
                    .frame(width: 20, alignment: .leading)
                    // 图标纯装饰：标签已经把这一行说清楚了（同 AppFormRow）。
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                // HTML v3：与 AppFormRow 同源，标签 13pt。
                Text(label)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)

                Text(hasValue ? value! : placeholder)
                    .font(AppFont.body)
                    .foregroundStyle(hasValue ? AppColor.textPrimary : AppColor.textDisabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityHidden(true)
        }
        // HTML v3：行高 ≥56pt。与 AppFormRow 同规（上下各 10pt 留白撑起），此处显式 minHeight 钉住。
        .frame(minHeight: 56)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(hasValue ? value! : placeholder)")
        .accessibilityAddTraits(.isButton)
    }
}
