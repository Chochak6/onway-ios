// OnwayUIKit —— 基础原语：布尔开关
//
// 规格来源：COMPONENTS.md §2.4（AppToggle）
//
// 出现页面：C3「不限制」互斥项、D1/D2 偏好项。
//
// 五态（规格 §2.4.4）：
// - default  系统开关
// - loading  N/A —— 开关无异步操作，写操作由上层按钮承担
// - disabled .disabled(true)
// - error    N/A —— 布尔值不存在校验失败
// - empty    N/A
//
// AX3：标签过长时改为上下排布（标签在上、开关在下），不让开关被挤出屏幕。

import SwiftUI

public struct AppToggle: View {

    private let label: String
    @Binding private var isOn: Bool
    private let isEnabled: Bool
    /// T858 玻璃外观：默认 `false` 保持系统 switch（旧外观/旧快照不变）。
    private let glass: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(label: String, isOn: Binding<Bool>, isEnabled: Bool = true, glass: Bool = false) {
        self.label = label
        self._isOn = isOn
        self.isEnabled = isEnabled
        self.glass = glass
    }

    /// AX3 下改为上下排布。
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

    /// 旧外观：原生系统 switch（与加 `glass` 参数前逐字一致）。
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

    /// 原生 `Toggle` + `AppGlassSwitchToggleStyle`：交互/读屏仍由系统 Toggle 提供，
    /// 轨道与滑块是纯 SwiftUI 图形（ImageRenderer 可拍、无系统 switch 黄条占位）。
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
            // 上下排布时仍用 Toggle 承载开关本体，只是把标签挪走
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
//
// 规格 §2.4.8 基线清单：on / off / disabled / on_dark / on_ax3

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
