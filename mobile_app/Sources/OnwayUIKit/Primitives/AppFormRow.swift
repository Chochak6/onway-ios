import SwiftUI

// MARK: - 一行表单

/// 卡内的一行输入：图标 + 标签 + 控件值。
public struct AppFormRow<Field: View>: View {

    private let icon: String
    private let label: String
    private let field: Field
    private let errorMessage: String?
    private let rowHeight: RowHeight
    private let glass: Bool

    /// 行高档位。
    public enum RowHeight {
        /// 标准档：minHeight 56（既有表单行，HTML v3 锚）。
        case standard
        /// 紧凑档：minHeight 44（复核只读行，T628 一屏版）。
        case compact
    }

    public init(
        icon: String,
        label: String,
        errorMessage: String? = nil,
        rowHeight: RowHeight = .standard,
        glass: Bool = false,
        @ViewBuilder field: () -> Field
    ) {
        self.icon = icon
        self.label = label
        self.errorMessage = errorMessage
        self.rowHeight = rowHeight
        self.glass = glass
        self.field = field()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                Image(systemName: icon)
                    .font(AppFont.subheadline.weight(AppIcon.weightSmall))
                    .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                    .frame(width: 20, alignment: .leading)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(label)
                        .font(glass ? AppGlassType.t13.font : AppFont.caption)
                        .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)

                    field
                        .font(glass ? AppGlassType.t15.font : AppFont.body)
                        .foregroundStyle(glass ? AppGlassColor.ink : AppColor.textPrimary)
                }

                Spacer(minLength: 0)
            }
            .frame(minHeight: rowHeight == .compact ? 44 : 56)
            .padding(.vertical, rowHeight == .compact ? 6 : 10)

            if let errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.warning)
                        .font(AppFont.caption)
                        .foregroundStyle(glass ? AppGlassColor.danger : AppColor.danger)
                        .accessibilityHidden(true)
                    Text(errorMessage)
                        .font(glass ? AppGlassType.t13.font : AppFont.caption)
                        .foregroundStyle(glass ? AppGlassColor.danger : AppColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 20 + AppSpacing.sm)
            }
        }
    }
}

// MARK: - 行间分割线

/// 卡片内的行间分割线。
public struct AppFormDivider: View {

    private let glass: Bool

    public init(glass: Bool = false) {
        self.glass = glass
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            Rectangle()
                .fill(AppGlassColor.strip)
                .frame(height: 0.5)
                .padding(.leading, 30)
        } else {
            Rectangle()
                .fill(AppColor.hairline)
                .frame(height: 0.5)
                .padding(.leading, 30)
        }
    }
}

// MARK: - Previews

#Preview("Login form · 设计图形态") {
    CardContainer {
        VStack(spacing: 0) {
            AppFormRow(icon: AppIcon.Field.email, label: "Email") {
                Text("meng@example.com")
            }
            AppFormDivider()
            AppFormRow(icon: AppIcon.Field.lock, label: "Password") {
                Text("••••••••")
            }
        }
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("With error") {
    CardContainer {
        AppFormRow(
            icon: AppIcon.Field.email,
            label: "Email",
            errorMessage: "Enter a valid email address."
        ) {
            Text("not-an-email")
        }
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}
