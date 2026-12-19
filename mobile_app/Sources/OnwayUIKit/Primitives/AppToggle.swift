// OnwayUIKit · AppToggle：开关（label + isOn + isEnabled；底层原生 Toggle）。
import SwiftUI

public struct AppToggle: View {

    private let label: String
    @Binding private var isOn: Bool
    private let isEnabled: Bool
    private let glass: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(label: String, isOn: Binding<Bool>, isEnabled: Bool = true, glass: Bool = false) {
        self.label = label
        self._isOn = isOn
        self.isEnabled = isEnabled
        self.glass = glass
    }

    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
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
        Group {
            if isAccessibilitySize {
                verticalLayout
            } else {
                horizontalLayout
            }
        }
        .disabled(!isEnabled)
    }

    // MARK: - T858 玻璃开关（additive，仅 glass == true）

    private var glassBody: some View {
        Group {
            if isAccessibilitySize {
                glassVerticalLayout
            } else {
                glassHorizontalLayout
            }
        }
        .disabled(!isEnabled)
    }

    private var glassHorizontalLayout: some View {
        Toggle(isOn: $isOn) {
            glassLabel
        }
        .toggleStyle(AppGlassSwitchToggleStyle())
    }

    private var glassVerticalLayout: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            glassLabel
            Toggle(isOn: $isOn) {
                EmptyView()
            }
            .labelsHidden()
            .toggleStyle(AppGlassSwitchToggleStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var glassLabel: some View {
        Text(label)
            .appGlassType(.t15)
            .foregroundStyle(isEnabled ? AppGlassColor.ink : AppGlassColor.ink3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var horizontalLayout: some View {
        Toggle(isOn: $isOn) {
            labelText
        }
        .toggleStyle(.switch)
        .tint(AppColor.primary)
    }

    private var verticalLayout: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            labelText
            Toggle(isOn: $isOn) {
                EmptyView()
            }
            .labelsHidden()
            .toggleStyle(.switch)
            .tint(AppColor.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var labelText: some View {
        Text(label)
            .font(AppFont.body)
            .foregroundStyle(isEnabled ? AppColor.textPrimary : AppColor.textDisabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Previews

#Preview("On") {
    StatefulToggle(initial: true) { binding in
        AppToggle(label: "允许冷藏货物", isOn: binding)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Off") {
    StatefulToggle(initial: false) { binding in
        AppToggle(label: "允许冷藏货物", isOn: binding)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Disabled") {
    StatefulToggle(initial: true, isEnabled: false) { binding in
        AppToggle(label: "允许冷藏货物（已提交后不可改）", isOn: binding, isEnabled: false)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Dark") {
    StatefulToggle(initial: true) { binding in
        AppToggle(label: "允许冷藏货物", isOn: binding)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3") {
    StatefulToggle(initial: true) { binding in
        AppToggle(label: "允许冷藏货物，且允许在运输途中变更温度档位", isOn: binding)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

struct StatefulToggle<Content: View>: View {
    @State private var value: Bool
    private let isEnabled: Bool
    private let content: (Binding<Bool>) -> Content

    init(
        initial: Bool,
        isEnabled: Bool = true,
        @ViewBuilder content: @escaping (Binding<Bool>) -> Content
    ) {
        self._value = State(initialValue: initial)
        self.isEnabled = isEnabled
        self.content = content
    }

    var body: some View {
        content($value)
    }
}
