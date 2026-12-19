// OnwayUIKit · AppButton：按钮原语（primary / secondary / text / tinted / danger / destructive；glass 档为玻璃外观）。
import SwiftUI

public struct AppButton: View {

    public enum Style {
        /// 主操作。填充 primary 色
        case primary
        /// 次操作。描边，透明底
        case secondary
        /// 文字操作（「再想想」「跳过」）
        case text
        /// 淡底强调（设计图的「I have delivered it」这类次要主操作）。
        case tinted
        /// 实心红底的破坏性主操作（取消订单等）。
        case danger
        /// 无底红字的危险动作（退出登录等）。
        case destructive
    }

    private let title: String
    private let style: Style
    private let isLoading: Bool
    private let isEnabled: Bool
    private let symbol: String?
    private let height: CGFloat
    private let strokeWidth: CGFloat
    private let glass: Bool
    private let action: () -> Void

    @Environment(\.isEnabled) private var envEnabled

    public init(
        _ title: String,
        style: Style = .primary,
        isLoading: Bool = false,
        isEnabled: Bool = true,
        symbol: String? = nil,
        height: CGFloat = 50,
        strokeWidth: CGFloat = 1,
        glass: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.style = style
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.symbol = symbol
        self.height = height
        self.strokeWidth = strokeWidth
        self.glass = glass
        self.action = action
    }

    private var effectivelyEnabled: Bool {
        isEnabled && !isLoading && envEnabled
    }

    public var body: some View {
        Button(action: action) {
            if glass {
                glassLabel
            } else {
                label
            }
        }
        .buttonStyle(AppButtonStyle(
            isPressedScale: 0.97,
            isPressedOpacity: 0.85,
            animation: .easeOut(duration: 0.12)
        ))
        .disabled(!effectivelyEnabled)
        .accessibilityLabel(isLoading ? L10n.text("a11y.button.loading", [title]) : title)
        .accessibilityHint(isLoading ? L10n.text("a11y.button.loadingHint") : "")
    }

    private var label: some View {
        content
            .frame(maxWidth: .infinity)
            .frame(minHeight: height)
            .background(backgroundShape)
            .overlay(overlayShape)
            .clipShape(Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
    }

    // MARK: - T858 玻璃外观（additive，仅 glass == true）

    private var glassBase: some View {
        glassContent
            .frame(maxWidth: .infinity)
            .frame(minHeight: height)
    }

    @ViewBuilder
    private var glassLabel: some View {
        if style == .secondary, effectivelyEnabled {
            glassBase.glassSurface(.glassStrong, radius: AppRadius.capsule)
        } else {
            glassBase
                .background(glassBackgroundShape)
                .clipShape(Capsule(style: .continuous))
                .contentShape(Capsule(style: .continuous))
        }
    }

    @ViewBuilder
    private var glassContent: some View {
        HStack(spacing: AppSpacing.sm) {
            if isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(glassForegroundColor)
            }
            if !isLoading, let symbol {
                AppGlassGlyph(symbol: symbol, size: 16, weight: .semibold)
                    .foregroundStyle(glassForegroundColor)
                    .accessibilityHidden(true)
            }
            if !isLoading {
                Text(title)
                    .appGlassType(.t17)
                    .foregroundStyle(glassForegroundColor)
            }
        }
        .padding(.horizontal, AppSpacing.lg)
    }

    @ViewBuilder
    private var glassBackgroundShape: some View {
        if isTextOnlyStyle {
            Color.clear
        } else if !effectivelyEnabled {
            Capsule(style: .continuous).fill(AppGlassColor.disabled)
        } else {
            switch style {
            case .primary:
                Capsule(style: .continuous).fill(AppGlassColor.btnBg)
            case .danger:
                Capsule(style: .continuous).fill(AppGlassColor.danger)
            case .tinted:
                Capsule(style: .continuous).fill(AppGlassColor.soft)
            case .secondary, .text, .destructive:
                Color.clear
            }
        }
    }

    private var glassForegroundColor: Color {
        guard effectivelyEnabled else { return AppGlassColor.disabledInk }
        switch style {
        case .primary, .danger:
            return AppGlassColor.btnInk
        case .secondary, .text, .tinted:
            return AppGlassColor.teal
        case .destructive:
            return AppGlassColor.danger
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        HStack(spacing: AppSpacing.sm) {
            if isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(foregroundColor)
            }
            if !isLoading, let symbol {
                Image(systemName: symbol)
                    .font(AppFont.headline)
                    .foregroundStyle(foregroundColor)
                    .accessibilityHidden(true)
            }
            if !isLoading {
                Text(title)
                    .font(AppFont.headline)
                    .foregroundStyle(foregroundColor)
            }
        }
        .padding(.horizontal, AppSpacing.lg)
    }

    // MARK: - 背景

    private var backgroundColor: Color {
        guard effectivelyEnabled else {
            return isTextOnlyStyle ? .clear : AppColor.tileFill
        }
        switch style {
        case .primary:
            return AppColor.primaryActionFill
        case .danger:
            return AppColor.danger
        case .tinted:
            return AppColor.primaryContainer
        case .secondary, .text, .destructive:
            return .clear
        }
    }

    private var isTextOnlyStyle: Bool {
        switch style {
        case .text, .destructive:
            return true
        case .primary, .secondary, .tinted, .danger:
            return false
        }
    }

    @ViewBuilder
    private var backgroundShape: some View {
        if isTextOnlyStyle {
            Color.clear
        } else {
            Capsule(style: .continuous)
                .fill(backgroundColor)
        }
    }

    @ViewBuilder
    private var overlayShape: some View {
        if style == .secondary {
            Capsule(style: .continuous)
                .strokeBorder(
                    effectivelyEnabled ? AppColor.primary : AppColor.hairline,
                    lineWidth: strokeWidth
                )
        }
    }

    private var foregroundColor: Color {
        guard effectivelyEnabled else { return AppColor.textDisabled }
        switch style {
        case .primary:
            return AppColor.primaryActionLabel
        case .secondary, .text, .tinted:
            return AppColor.primary
        case .destructive:
            return AppColor.danger
        case .danger:
            return AppColor.onPrimary
        }
    }
}

// MARK: - Previews

#Preview("Primary") {
    AppButton("确认下单") {}
        .padding()
}

#Preview("Secondary") {
    AppButton("再想想", style: .secondary) {}
        .padding()
}

#Preview("Text") {
    AppButton("跳过", style: .text) {}
        .padding()
}

#Preview("Danger") {
    AppButton("取消订单", style: .danger) {}
        .padding()
}

#Preview("Destructive") {
    AppButton("退出登录", style: .destructive) {}
        .padding()
}

#Preview("Loading") {
    AppButton("提交中", isLoading: true) {}
        .padding()
}

#Preview("Disabled") {
    AppButton("已禁用", isEnabled: false) {}
        .padding()
}

#Preview("深色模式") {
    VStack(spacing: AppSpacing.md) {
        AppButton("确认下单") {}
        AppButton("再想想", style: .secondary) {}
        AppButton("取消订单", style: .danger) {}
    }
    .padding()
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3 大字号") {
    AppButton("确认下单") {}
        .padding()
        .dynamicTypeSize(.accessibility3)
}

// MARK: - T800：按下反馈改用原生 ButtonStyle（configuration.isPressed）

private struct AppButtonStyle: ButtonStyle {
    let isPressedScale: CGFloat
    let isPressedOpacity: Double
    let animation: Animation

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? isPressedScale : 1.0)
            .opacity(configuration.isPressed ? isPressedOpacity : 1.0)
            .animation(animation, value: configuration.isPressed)
    }
}
