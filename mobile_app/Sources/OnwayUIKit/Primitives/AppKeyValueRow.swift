import SwiftUI

public struct AppKeyValueRow: View {

    private let label: String
    private let value: String
    private let subvalue: String?
    private let valueTint: Color?
    private let symbol: String?
    private let chips: [String]
    private let glass: Bool

    /// T770 追加：调用处 `.font(...)` 指定的字号（SwiftUI 环境字体），零新参数。
    @Environment(\.font) private var envFont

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

    private var resolvedValueTint: Color {
        valueTint ?? (glass ? AppGlassColor.ink : AppColor.textPrimary)
    }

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

    private func designRow(symbol: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(AppFont.title)
                .foregroundStyle(AppColor.textSecondary)
                .frame(width: 20, alignment: .center)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(label)
                        .font(AppFont.footnote)
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 10)
                    Text(value)
                        .font(AppFont.headline)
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

    private var chipsRow: some View {
        HStack(spacing: 6) {
            Spacer(minLength: 0)
            ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                chipView(chip)
            }
        }
        .padding(.top, 4)
    }

    private func chipBase(_ chip: String) -> some View {
        Text(chip)
            .font(AppFont.footnote.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 24)
    }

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
