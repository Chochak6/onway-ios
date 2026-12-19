import SwiftUI

// MARK: - 样式（顶层定义，见文件末尾的类型收敛说明）

/// 选择器的呈现形态。规格 §2.3.2 命名即 `AppPickerStyle`。
public enum AppPickerStyle {
    /// 菜单弹出，适合 ≤5 项
    case menu
    /// 进子页选择，适合 >5 项
    case navigationLink
}

public struct AppPicker<Value: Hashable>: View {

    /// 一个选项：显示文字 + 值。
    public struct Option: Identifiable {
        public let id: Value
        public let label: String

        public init(_ value: Value, label: String) {
            self.id = value
            self.label = label
        }
    }

    private let label: String
    @Binding private var selection: Value
    private let options: [Option]
    private let style: AppPickerStyle
    private let errorMessage: String?
    private let isLoading: Bool
    private let isEnabled: Bool
    private let glass: Bool

    public init(
        label: String,
        selection: Binding<Value>,
        options: [Option],
        style: AppPickerStyle = .menu,
        errorMessage: String? = nil,
        isLoading: Bool = false,
        isEnabled: Bool = true,
        glass: Bool = false
    ) {
        self.label = label
        self._selection = selection
        self.options = options
        self.style = style
        self.errorMessage = errorMessage
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.glass = glass
    }

    private var hasError: Bool { errorMessage != nil }

    private var effectivelyEnabled: Bool {
        isEnabled && !options.isEmpty && !isLoading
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
                .foregroundStyle(effectivelyEnabled ? AppColor.textSecondary : AppColor.textDisabled)

            HStack(spacing: AppSpacing.sm) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColor.primary)
                        .accessibilityHidden(true)
                }

                picker

                Spacer(minLength: AppSpacing.xs)

            }
            .padding(AppSpacing.sm)
            .background(effectivelyEnabled ? AppColor.surface : AppColor.background)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(hasError ? AppColor.danger : AppColor.outline, lineWidth: 1)
            }

            if let errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: "exclamationmark.circle")
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .accessibilityHidden(true)
                    Text(errorMessage)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - T858 玻璃选择槽（additive，仅 glass == true）

    private var glassBody: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(label)
                .appGlassType(.t13)
                .foregroundStyle(effectivelyEnabled ? AppGlassColor.ink2 : AppGlassColor.ink3)

            HStack(spacing: AppSpacing.sm) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppGlassColor.teal)
                        .accessibilityHidden(true)
                }

                glassPicker

                Spacer(minLength: AppSpacing.xs)
            }
            .padding(.horizontal, AppGlassControlMetrics.fieldHorizontalPadding)
            .padding(.vertical, 11)
            .frame(minHeight: AppGlassControlMetrics.controlHeight)
            .background(
                AppGlassFieldBackground(
                    isFocused: false,
                    hasError: hasError,
                    isEnabled: effectivelyEnabled
                )
            )

            if let errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    AppGlassGlyph(symbol: "exclamationmark.circle", size: 13, weight: .regular)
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

    @ViewBuilder
    private var glassPicker: some View {
        if isLoading || options.isEmpty {
            Text(placeholderText)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink3)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Picker(label, selection: $selection) {
                ForEach(options) { option in
                    Text(option.label).tag(option.id)
                }
            }
            .labelsHidden()
            .modifier(AppPickerStyleModifier(style: style))
            .font(AppGlassType.t15.font)
            .foregroundStyle(effectivelyEnabled ? AppGlassColor.ink : AppGlassColor.ink3)
            .disabled(!effectivelyEnabled)
        }
    }

    @ViewBuilder
    private var picker: some View {
        if isLoading || options.isEmpty {
            Text(placeholderText)
                .font(AppFont.body)
                .foregroundStyle(AppColor.textDisabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Picker(label, selection: $selection) {
                ForEach(options) { option in
                    Text(option.label).tag(option.id)
                }
            }
            .labelsHidden()
            .modifier(AppPickerStyleModifier(style: style))
            .font(AppFont.body)
            .foregroundStyle(effectivelyEnabled ? AppColor.textPrimary : AppColor.textDisabled)
            .disabled(!effectivelyEnabled)
        }
    }

    private var placeholderText: String {
        isLoading ? L10n.text("common.loading") : L10n.text("common.noOptions")
    }
}

// MARK: - 样式修饰器（类型收敛点）

private struct AppPickerStyleModifier: ViewModifier {
    let style: AppPickerStyle

    func body(content: Content) -> some View {
        switch style {
        case .menu:
            content.pickerStyle(.menu)
        case .navigationLink:
            #if os(iOS)
            content.pickerStyle(.navigationLink)
            #else
            content.pickerStyle(.menu)
            #endif
        }
    }
}

// MARK: - Previews

private let transportOptions: [AppPicker<String>.Option] = [
    .init("car", label: "Car"),
    .init("motorcycle", label: "Motorcycle"),
    .init("van", label: "Van"),
    .init("bicycle", label: "Bicycle"),
    .init("walking", label: "Walking"),
]

#Preview("Default") {
    StatefulPick(initial: "van") { binding in
        AppPicker(label: "运输方式", selection: binding, options: transportOptions)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Disabled") {
    StatefulPick(initial: "van") { binding in
        AppPicker(
            label: "运输方式",
            selection: binding,
            options: transportOptions,
            isEnabled: false
        )
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Error") {
    StatefulPick(initial: "van") { binding in
        AppPicker(
            label: "运输方式",
            selection: binding,
            options: transportOptions,
            errorMessage: "请选择运输方式"
        )
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Loading") {
    StatefulPick(initial: "van") { binding in
        AppPicker(label: "运输方式", selection: binding, options: [], isLoading: true)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Dark") {
    StatefulPick(initial: "van") { binding in
        AppPicker(label: "运输方式", selection: binding, options: transportOptions)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3") {
    StatefulPick(initial: "van") { binding in
        AppPicker(label: "运输方式（AX3 下值可换行）", selection: binding, options: transportOptions)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

struct StatefulPick<Value: Hashable, Content: View>: View {
    @State private var value: Value
    private let content: (Binding<Value>) -> Content

    init(initial: Value, @ViewBuilder content: @escaping (Binding<Value>) -> Content) {
        self._value = State(initialValue: initial)
        self.content = content
    }

    var body: some View {
        content($value)
    }
}
