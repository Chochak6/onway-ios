import SwiftUI

/// 一行「标签 + 当前值（或灰占位）+ chevron」，整行可点。
public struct AppValueRow: View {

    private let icon: String?
    private let label: String
    private let value: String?
    private let placeholder: String
    private let onTap: () -> Void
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
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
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
        .frame(minHeight: 56)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(hasValue ? value! : placeholder)")
        .accessibilityAddTraits(.isButton)
    }
}
