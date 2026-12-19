// OnwayUIKit · AppTextField：全项目唯一的文本输入实现（glass 档走玻璃槽）。
import SwiftUI

public struct AppTextField: View {

    /// 输入种类。决定用 TextField 还是 SecureField，以及键盘类型。
    public enum Kind {
        case plain
        case secure
        case decimal
    }

    private let label: String
    @Binding private var text: String
    private let kind: Kind
    private let isEnabled: Bool
    private let placeholder: String
    private let glass: Bool
    private let errorMessage: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 是否正在编辑。
    @FocusState private var isFocused: Bool

    public init(
        label: String,
        text: Binding<String>,
        kind: Kind = .plain,
        isEnabled: Bool = true,
        placeholder: String = "",
        glass: Bool = false,
        errorMessage: String? = nil
    ) {
        self.label = label
        self._text = text
        self.kind = kind
        self.isEnabled = isEnabled
        self.placeholder = placeholder
        self.glass = glass
        self.errorMessage = errorMessage
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            classicBody
        }
    }

    private var classicBody: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(label)
                .font(AppFont.subheadline)
                .foregroundStyle(isEnabled ? AppColor.textSecondary : AppColor.textDisabled)

            inputRow
        }
    }

    // MARK: - T858 玻璃槽（additive，仅 glass == true）

    private var glassBody: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(label)
                .appGlassType(.t13)
                .foregroundStyle(isEnabled ? AppGlassColor.ink2 : AppGlassColor.ink3)

            ObservableField(
                kind: kind,
                text: $text,
                placeholder: placeholder,
                isFocused: $isFocused,
                isEnabled: isEnabled,
                font: AppGlassType.t15.font,
                textColor: isEnabled ? AppGlassColor.ink : AppGlassColor.ink3,
                placeholderColor: AppGlassColor.ink3
            )
            .disabled(!isEnabled)
            .padding(.horizontal, AppGlassControlMetrics.fieldHorizontalPadding)
            .padding(.vertical, 11)
            .frame(minHeight: AppGlassControlMetrics.controlHeight)
            .background(
                AppGlassFieldBackground(
                    isFocused: isFocused,
                    hasError: errorMessage != nil,
                    isEnabled: isEnabled
                )
            )

            if let errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    AppGlassGlyph(symbol: AppIcon.Field.warning, size: 13, weight: .regular)
                        .foregroundStyle(AppGlassColor.danger)
                        .accessibilityHidden(true)
                    Text(errorMessage)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var inputRow: some View {
        HStack(spacing: AppSpacing.sm) {
            ObservableField(
                kind: kind,
                text: $text,
                placeholder: placeholder,
                isFocused: $isFocused,
                isEnabled: isEnabled,
                font: AppFont.body,
                textColor: isEnabled ? AppColor.textPrimary : AppColor.textDisabled,
                placeholderColor: AppColor.textDisabled
            )
            .disabled(!isEnabled)
        }
        .padding(.horizontal, AppSpacing.md + 2)
        .padding(.vertical, 11)
        .frame(minHeight: 48)
        .background(
            isEnabled ? AppColor.segmentTrack : AppColor.background
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            if isFocused {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AppColor.primary, lineWidth: 3)
                    .opacity(0.25)
                    .padding(-1.5)
            }
        }
    }

    /// 统一输入基座的圆角形态（T489）。
    public enum InputShape: Sendable, Equatable {
        case rounded
        case capsule

        var radius: CGFloat {
            switch self {
            case .rounded: return AppRadius.input
            case .capsule: return AppRadius.capsule
            }
        }
    }

    /// 只产出**输入控件本身**，不带标签、不带描边、不显示错误。
    @ViewBuilder
    public static func bareInput(
        kind: Kind,
        text: Binding<String>,
        placeholder: String = "",
        isFocused: Binding<Bool>? = nil,
        leadingIcon: String? = nil,
        shape: InputShape = .rounded,
        showsClearButton: Bool = false,
        clearLabel: String = "Clear",
        isEnabled: Bool = true,
        errorMessage: String? = nil,
        horizontalPadding: CGFloat = 14,
        onClear: @escaping () -> Void = {}
    ) -> some View {
        BareInputField(
            kind: kind,
            text: text,
            placeholder: placeholder,
            externalFocus: isFocused,
            leadingIcon: leadingIcon,
            shape: shape,
            showsClearButton: showsClearButton,
            clearLabel: clearLabel,
            isEnabled: isEnabled,
            hasError: errorMessage != nil,
            horizontalPadding: horizontalPadding,
            onClear: onClear
        )
    }
}

struct BareInputField: View {

    let kind: AppTextField.Kind
    @Binding var text: String
    let placeholder: String
    var externalFocus: Binding<Bool>? = nil

    var leadingIcon: String? = nil
    var shape: AppTextField.InputShape = .rounded
    var showsClearButton: Bool = false
    var clearLabel: String = "Clear"
    var isEnabled: Bool = true
    var hasError: Bool = false
    var horizontalPadding: CGFloat = 14
    var onClear: () -> Void = {}

    @FocusState private var isFocused: Bool

    private var focusBinding: FocusState<Bool>.Binding {
        $isFocused
    }

    private var effectiveFocused: Bool {
        externalFocus?.wrappedValue ?? isFocused
    }

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            if let leadingIcon {
                Image(systemName: leadingIcon)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
            }

            ObservableField(
                kind: kind,
                text: $text,
                placeholder: placeholder,
                isFocused: focusBinding,
                isEnabled: isEnabled,
                font: AppFont.body,
                textColor: isEnabled ? AppColor.textPrimary : AppColor.textDisabled,
                placeholderColor: AppColor.textDisabled
            )
            .disabled(!isEnabled)

            if showsClearButton, !text.isEmpty {
                Button {
                    text = ""
                    onClear()
                } label: {
                    Image(systemName: AppIcon.Nav.close)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .padding(AppSpacing.xs)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearLabel)
            }
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, 11)
        .frame(minHeight: 48)
        .background {
            RoundedRectangle(cornerRadius: shape.radius, style: .continuous)
                .fill(AppColor.segmentTrack.opacity(isEnabled ? 1 : 0.4))
            RoundedRectangle(cornerRadius: shape.radius, style: .continuous)
                .fill(AppColor.primary.opacity(effectiveFocused ? 0.14 : 0))
        }
        .overlay {
            if hasError {
                RoundedRectangle(cornerRadius: shape.radius, style: .continuous)
                    .stroke(AppColor.danger, lineWidth: 1.5)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isFocused)
        .onChange(of: externalFocus?.wrappedValue) { _, newValue in
            if let newValue, newValue != isFocused { isFocused = newValue }
        }
        .onChange(of: isFocused) { _, newValue in
            if let externalFocus, externalFocus.wrappedValue != newValue {
                externalFocus.wrappedValue = newValue
            }
        }
    }
}

// MARK: - 可离屏渲染的输入层

struct ObservableField: View {

    let kind: AppTextField.Kind
    @Binding var text: String
    let placeholder: String
    var isFocused: FocusState<Bool>.Binding?
    let isEnabled: Bool
    let font: Font
    let textColor: Color
    let placeholderColor: Color

    var body: some View {
        ZStack(alignment: .leading) {
            if hideNative {
                visibleText
            }

            nativeField
                .opacity(hideNative ? 0 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard isEnabled, let isFocused else { return }
            isFocused.wrappedValue = true
        }
        .allowsHitTesting(isEnabled)
    }

    private var hideNative: Bool {
        guard let isFocused else { return true }
        return !isFocused.wrappedValue
    }

    private var visibleText: some View {
        Text(displayText)
            .font(font)
            .foregroundStyle(displayColor)
            .lineLimit(1)
            .truncationMode(.tail)
            .allowsHitTesting(false)
    }

    private var displayText: String {
        if text.isEmpty { return placeholder }
        if kind == .secure { return String(repeating: "\u{2022}", count: text.count) }
        return text
    }

    private var displayColor: Color {
        text.isEmpty ? placeholderColor : textColor
    }

    @ViewBuilder
    private var nativeField: some View {
        switch kind {
        case .secure:
            #if os(iOS)
            focused(SecureField("", text: $text).textContentType(.password))
            #else
            focused(SecureField("", text: $text))
            #endif
        case .decimal:
            #if os(iOS)
            focused(TextField("", text: $text).keyboardType(.decimalPad))
            #else
            focused(TextField("", text: $text))
            #endif
        case .plain:
            #if os(iOS)
            focused(
                TextField("", text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            )
            #else
            focused(TextField("", text: $text))
            #endif
        }
    }

    @ViewBuilder
    private func focused<V: View>(_ view: V) -> some View {
        if let isFocused {
            view.focused(isFocused)
        } else {
            view
        }
    }
}

// MARK: - Previews

#Preview("Default") {
    StatefulPreview("邮箱") { AppTextField(label: "Email", text: $0, placeholder: "you@example.com") }
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

#Preview("Disabled") {
    StatefulPreview("locked@example.com", isEnabled: false) {
        AppTextField(label: "Email", text: $0, isEnabled: false)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Secure") {
    StatefulPreview("secret") {
        AppTextField(label: "密码", text: $0, kind: .secure)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Dark") {
    StatefulPreview("you@example.com", scheme: .dark) {
        AppTextField(label: "Email", text: $0)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

// MARK: - Preview 辅助

struct StatefulPreview<Content: View>: View {
    @State private var text: String
    private let isEnabled: Bool
    private let content: (Binding<String>) -> Content

    init(
        _ initial: String,
        isEnabled: Bool = true,
        scheme: ColorScheme? = nil,
        @ViewBuilder content: @escaping (Binding<String>) -> Content
    ) {
        self._text = State(initialValue: initial)
        self.isEnabled = isEnabled
        self.content = content
    }

    var body: some View {
        content($text)
    }
}
