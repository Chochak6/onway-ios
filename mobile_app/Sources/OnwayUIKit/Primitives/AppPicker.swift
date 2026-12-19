// OnwayUIKit —— 基础原语：选择器
//
// 规格来源：COMPONENTS.md §2.3（AppPicker）
//
// 覆盖枚举选择（运输方式、货物限制）。日期时间选择走 AppDatePicker，不并入本组件。
//
// 五态（规格 §2.3.4）：
// - default  显示当前选中值
// - loading  选项异步加载中 → ProgressView + 占位文字
// - disabled .disabled(true) + 字 textDisabled
// - error    描边 danger + 行内提示
// - empty    N/A —— 选项为空是数据问题，按 loading 结束后的 disabled + 说明处理
//            （规格明确要求：空选项不引入第六种视觉，避免与 noMatch/routeFailure 混淆）
//
// style 选择规则（规格 §2.3.2）：≤5 项用 .menu，>5 项用 .navigationLink。

import SwiftUI

// MARK: - 样式（顶层定义，见文件末尾的类型收敛说明）

/// 选择器的呈现形态。规格 §2.3.2 命名即 `AppPickerStyle`。
///
/// 为什么放在顶层而不是嵌在 `AppPicker<Value>` 里：嵌进去的话，
/// `AppPicker<String>.Style` 与 `AppPicker<Int>.Style` 会是两个不同类型，
/// 外部写 `PickerStyleModifier` 时无法引用，样式修饰器就没法泛型复用。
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
    /// T858：`true` 时走玻璃选择槽（L2 玻璃 + 16 圆角 + 48 高 + danger 错误边）；默认 `false` 旧外观不变。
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

    /// 选项为空时降级为 disabled——规格 §2.3.4 的 empty 处理方式。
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

    /// 旧外观（与加 `glass` 参数前逐字一致）。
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

                // 不再自绘箭头（T623）：`.menu` 样式下系统 Picker 已在
                // 选中值右侧渲染 chevron.up.chevron.down 自带菜单箭头，
                // 自绘一组会在同一框里叠出两组弹窗符号（Standard Van 实证）。
                // `.navigationLink` 样式全仓零调用（只有规格注释提及）：
                // 将来若按规格 §2.3.2 用上 >5 项场景时，记得在这里按
                // `style == .navigationLink` 条件补回自绘箭头——该样式
                // 不自带箭头，补回前不要直接传 navigationLink。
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
        // 加载中或选项为空时用纯文字占位，避免 Picker 在无选项时渲染异常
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
//
// 为什么需要它：`.menu` 与 `.navigationLink` 的具体类型不同
// （`MenuPickerStyle` / `NavigationLinkPickerStyle`）。写
// `.pickerStyle(style == .menu ? .menu : .navigationLink)` 会报
// 「requires the types ... be equivalent」——三元要求两支同一类型。
// 用一个 ViewModifier 按 case 分支，每支各自 apply，具体类型就收敛了。
// 与 AppButton 的 `ButtonStyleModifier` 是同一思路。

private struct AppPickerStyleModifier: ViewModifier {
    let style: AppPickerStyle

    func body(content: Content) -> some View {
        switch style {
        case .menu:
            content.pickerStyle(.menu)
        case .navigationLink:
            // `.navigationLink` 是 iOS 专有的 PickerStyle，macOS 上没有这个符号。
            // 快照测试跑在 macOS 宿主上，不条件编译就连测试都起不来。
            #if os(iOS)
            content.pickerStyle(.navigationLink)
            #else
            // macOS 侧降级为菜单：形态不同但语义等价（都是「从选项中选一个」），
            // 且这个分支只在测试宿主出现，不影响真机。
            content.pickerStyle(.menu)
            #endif
        }
    }
}

// MARK: - Previews
//
// 规格 §2.3.8 基线清单：default / disabled / error / dark / ax3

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

/// Picker 预览需要一个可变的选中值持有者。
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
