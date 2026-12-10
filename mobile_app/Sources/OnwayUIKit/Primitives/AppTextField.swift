// OnwayUIKit —— 基础原语：文本输入
//
// 规格来源：COMPONENTS.md §2.2（AppTextField）
//
// 全项目唯一的文本输入实现。页面不得直接写 TextField / SecureField，
// 否则标签可见性、错误提示位置、单位后缀会逐页漂移。
//
// 五态（规格 §2.2.4）：
// - default  描边 outline
// - loading  N/A —— 字段自身不加载；提交中的只读由上层 AppButton 的 loading 承担
// - disabled .disabled(true) + 字 textDisabled；**标签仍可见**（HIG：标签始终可见）
// - error    描边 danger + 下方行内错误；**已填内容必须保留**
// - empty    N/A —— 空值是 default 的一种内容状态，不是组件态
//
// AX3：单位后缀移到输入框下方独立一行，不挤在框内（否则输入区被压到不可用）。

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
    private let unit: String?
    private let errorMessage: String?
    private let isEnabled: Bool
    private let placeholder: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        label: String,
        text: Binding<String>,
        kind: Kind = .plain,
        unit: String? = nil,
        errorMessage: String? = nil,
        isEnabled: Bool = true,
        placeholder: String = ""
    ) {
        self.label = label
        self._text = text
        self.kind = kind
        self.unit = unit
        self.errorMessage = errorMessage
        self.isEnabled = isEnabled
        self.placeholder = placeholder
    }

    private var hasError: Bool { errorMessage != nil }

    /// 描边色：错误优先，其次默认。
    private var strokeColor: Color {
        hasError ? AppColor.danger : AppColor.outline
    }

    /// AX3 下单位后缀要挪到下方独立一行。
    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            // 标签始终可见——包括 disabled 与 error（HIG）
            Text(label)
                .font(AppFont.subheadline)
                .foregroundStyle(isEnabled ? AppColor.textSecondary : AppColor.textDisabled)

            inputRow

            // 单位在 AX3 下单独一行
            if let unit, isAccessibilitySize {
                Text(unit)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }

            if let errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: "exclamationmark.circle")
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        // 图标纯装饰，文字已表达同一信息，避免 VoiceOver 念两遍
                        .accessibilityHidden(true)
                    Text(errorMessage)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var inputRow: some View {
        HStack(spacing: AppSpacing.sm) {
            field
                .font(AppFont.body)
                .foregroundStyle(isEnabled ? AppColor.textPrimary : AppColor.textDisabled)
                .disabled(!isEnabled)

            if let unit, !isAccessibilitySize {
                Text(unit)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }
        }
        .padding(AppSpacing.sm)
        .background(isEnabled ? AppColor.surface : AppColor.background)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous)
                .stroke(strokeColor, lineWidth: 1)
        }
    }

    /// 只产出**输入控件本身**，不带标签、不带描边、不显示错误。
    ///
    /// 用在哪：`AppFormRow` 这类「卡内行式」的容器。那种形态里
    /// 行的外框是卡片、标签与错误由容器负责，输入框自己不该再套一层框 ——
    /// 否则就变成「卡片里套白框」，比设计图多一层边框。
    ///
    /// 为什么必须经由这里而不是让页面直接写 `TextField`：
    /// 门禁 G-13/G-14 禁止页面层出现裸 `TextField` / `SecureField`
    /// （各页自己写会导致键盘类型、焦点行为、Dynamic Type 支持逐页漂移）。
    /// 那条规则的用意是对的，不该为了一个新容器去绕过它 ——
    /// 正确做法是把「无装饰的输入」也做成组件库的一个出口，也就是这个方法。
    ///
    /// ⚠️ `keyboardType` / `textContentType` / `textInputAutocapitalization`
    /// 都是 iOS 专有。快照测试跑在 macOS 宿主上，不加条件编译整个库在那里编不过。
    @ViewBuilder
    public static func bareInput(
        kind: Kind,
        text: Binding<String>,
        placeholder: String = ""
    ) -> some View {
        switch kind {
        case .secure:
            #if os(iOS)
            SecureField(placeholder, text: text).textContentType(.password)
            #else
            SecureField(placeholder, text: text)
            #endif
        case .decimal:
            #if os(iOS)
            TextField(placeholder, text: text).keyboardType(.decimalPad)
            #else
            TextField(placeholder, text: text)
            #endif
        case .plain:
            #if os(iOS)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            #else
            TextField(placeholder, text: text)
            #endif
        }
    }

    @ViewBuilder
    private var field: some View {
        switch kind {
        case .secure:
            SecureField(placeholder, text: $text)
        case .decimal:
            // keyboardType 是 UIKit/iOS 专有；macOS 宿主（快照测试跑在这上面）没有，
            // 必须条件编译，否则整个组件库在测试宿主上编译不过。
            #if os(iOS)
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
            #else
            TextField(placeholder, text: $text)
            #endif
        case .plain:
            TextField(placeholder, text: $text)
        }
    }
}

// MARK: - Previews
//
// 规格 §2.2.8 基线清单 8 项全覆盖。

#Preview("Default") {
    StatefulPreview("邮箱") { AppTextField(label: "Email", text: $0, placeholder: "you@example.com") }
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

#Preview("Error") {
    StatefulPreview("bad") {
        AppTextField(
            label: "Email",
            text: $0,
            errorMessage: "请输入有效的邮箱地址"
        )
    }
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

#Preview("With Unit") {
    StatefulPreview("2.5") {
        AppTextField(label: "重量", text: $0, kind: .decimal, unit: "kg")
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

#Preview("AX3") {
    StatefulPreview("2.5") {
        AppTextField(label: "重量（单位在 AX3 下移到下方）", text: $0, kind: .decimal, unit: "kg")
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Error AX3") {
    StatefulPreview("bad") {
        AppTextField(label: "Email", text: $0, errorMessage: "请输入有效的邮箱地址")
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

// MARK: - Preview 辅助
//
// SwiftUI Preview 里 @State 不能直接写在 #Preview 闭包里传 Binding，
// 用一个持有 @State 的小容器，让 preview 能显示真实输入态。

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
