// OnwayUIKit —— 基础原语：日期时间选择
//
// 规格来源：COMPONENTS.md §2.5（AppDatePicker）
//
// 出现页面：B3 期望时间窗、C1 出行时间。
//
// 五态（规格 §2.5.4）：
// - default  显示当前值，`12 Dec 2026, 14:30` 格式
// - loading  N/A —— 选择器无异步
// - disabled .disabled(true)
// - error    过去时间 / 超出范围 → 描边 danger + 行内「时间不能早于现在」
// - empty    N/A —— 必须有值才有意义；未选时显示占位「Select time」
//
// 深色：系统选择器自带深色，**不自绘日历**（规格 §2.5.6）。

import SwiftUI

public struct AppDatePicker: View {

    /// 选择模式。
    public enum Mode {
        case date
        case time
        case dateTime
    }

    private let label: String
    @Binding private var selection: Date
    private let mode: Mode
    private let range: ClosedRange<Date>?
    private let errorMessage: String?
    private let isEnabled: Bool
    /// T858：玻璃槽外观（外层 L1 卡片 + 内层 L2 48pt 输入槽 + 时钟图标）。默认 `false` 旧外观不变。
    private let glass: Bool

    /// T841/T858：系统选择器面板的开关。由整行原生 Button 打开（**不再**用 opacity(0.02) 的隐形
    /// DatePicker 做命中区 —— 那种叠法只有极小的可点区域、且会透出 2% 鬼影）。
    @State private var showPicker = false

    public init(
        label: String,
        selection: Binding<Date>,
        mode: Mode = .dateTime,
        range: ClosedRange<Date>? = nil,
        errorMessage: String? = nil,
        isEnabled: Bool = true,
        glass: Bool = false
    ) {
        self.label = label
        self._selection = selection
        self.mode = mode
        self.range = range
        self.errorMessage = errorMessage
        self.isEnabled = isEnabled
        self.glass = glass
    }

    /// 规格要求的展示格式：`12 Dec 2026, 14:30`
    ///
    /// 固定 en_MY 与显式格式，不用 `DateFormatter.dateStyle` 简写——
    /// 后者在 AX3 / 地区切换下会变成完全不同的串，导致快照天天漂移。
    static let displayFormat = "dd MMM yyyy, HH:mm"

    private var formattedValue: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_MY")
        formatter.dateFormat = Self.displayFormat
        formatter.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        return formatter.string(from: selection)
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            classicBody
        }
    }

    // MARK: - 旧外观（交互修好，视觉保持）

    private var classicBody: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(label)
                .font(AppFont.subheadline)
                .foregroundStyle(isEnabled ? AppColor.textSecondary : AppColor.textDisabled)

            HStack(spacing: AppSpacing.sm) {
                picker

                Spacer(minLength: AppSpacing.xs)

                if !isEnabled {
                    // 禁用态给非颜色提示（规格 §1.6：禁用除颜色外必须有提示）
                    Text(L10n.text("common.notEditable"))
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textDisabled)
                }
            }
            .padding(AppSpacing.sm)
            .background(isEnabled ? AppColor.surface : AppColor.background)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous)
                    .stroke(errorMessage != nil ? AppColor.danger : AppColor.outline, lineWidth: 1)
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

    /// 旧外观的值槽：视觉仍是「格式化值文字 + 布局占位」，但**命中区不再是隐形 DatePicker**。
    ///
    /// T841/T858 修复：旧实现靠 `DatePicker.opacity(0.02)` 自己吃点击 —— 它只有很小的
    /// 原生按钮命中区（点行的大部分没反应），还会透出 2% 的「3:00 PM」鬼影。
    /// 现在：
    ///   · 布局占位 `datePickerControl.labelsHidden().hidden()`：不画任何像素（无鬼影）、
    ///     不参与命中（`.allowsHitTesting(false)`），只保留旧基线的槽几何；
    ///   · 整块槽叠一层透明的原生 `AppPlainButton`（Button + plain）覆盖全部宽度/高度，
    ///     点整行 → `presentPicker()` → 原生系统 `DatePicker` 面板（popover）。
    private var picker: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: AppSpacing.xs) {
                Text(formattedValue)
                    .font(AppFont.body)
                    .foregroundStyle(isEnabled ? AppColor.textPrimary : AppColor.textDisabled)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .allowsHitTesting(false)

            datePickerControl
                .labelsHidden()
                .hidden()                     // 只作布局占位：不可见、无鬼影、不参与命中
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay {
            AppPlainButton(action: presentPicker) {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
        }
        .accessibilityLabel(label)
        .accessibilityValue(formattedValue)
        .accessibilityAddTraits(.isButton)
        .disabled(!isEnabled)
        .popover(isPresented: $showPicker) {
            nativePickerPopover
        }
    }

    // MARK: - T858 玻璃日期槽（additive，仅 glass == true）

    /// 玻璃日期槽：外层 L1 玻璃卡（label 在上）+ 内层 L2 48pt 输入槽（时钟/日历 + 日期值）。
    /// 点击任何一处（整块卡）弹系统选择器；错误 danger 边 + 行内提示；禁用变弱字。
    private var glassBody: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            glassPickerButton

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

    private var glassPickerButton: some View {
        AppPlainButton(action: presentPicker) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(label)
                    .appGlassType(.t13)
                    .foregroundStyle(isEnabled ? AppGlassColor.ink2 : AppGlassColor.ink3)
                    .lineLimit(1)

                HStack(spacing: AppSpacing.sm) {
                    AppGlyphView(glyphIcon, size: 20, weight: .medium)
                        .foregroundStyle(isEnabled ? AppGlassColor.teal : AppGlassColor.ink3)
                        .accessibilityHidden(true)
                    Text(formattedValue)
                        .appGlassType(.t15)
                        .foregroundStyle(isEnabled ? AppGlassColor.ink : AppGlassColor.ink3)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, AppGlassControlMetrics.fieldHorizontalPadding)
                .frame(minHeight: AppGlassControlMetrics.controlHeight)
                .glassSurface(isEnabled ? .glassStrong : .solid, radius: AppGlassRadius.field)
                .overlay {
                    if errorMessage != nil {
                        RoundedRectangle(cornerRadius: AppGlassRadius.field, style: .continuous)
                            .strokeBorder(AppGlassColor.danger,
                                          lineWidth: AppGlassControlMetrics.errorBorderWidth)
                    }
                }
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(.glass, radius: AppGlassRadius.card)
            .overlay {
                if errorMessage != nil {
                    RoundedRectangle(cornerRadius: AppGlassRadius.card, style: .continuous)
                        .strokeBorder(AppGlassColor.danger,
                                      lineWidth: AppGlassControlMetrics.errorBorderWidth)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityValue(formattedValue)
        .disabled(!isEnabled)
        .popover(isPresented: $showPicker) {
            nativePickerPopover
        }
    }

    private var glyphIcon: AppGlyph {
        switch mode {
        case .date: return .calendar
        case .time, .dateTime: return .clock
        }
    }

    // MARK: - 原生系统选择器面板（T841 修复）

    private func presentPicker() {
        guard isEnabled else { return }
        showPicker = true
    }

    /// 系统 `DatePicker` 本体：仅由原生 popover 承载。日期/日期时间用 `.graphical` 日历+时间，
    /// 纯时间用系统 `.wheel`。不自绘任何日历/滚轮。
    @ViewBuilder
    private var nativePickerPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(label)
                .appGlassType(.t17)
                .foregroundStyle(AppGlassColor.ink)
                .lineLimit(2)
            nativePickerControl
        }
        .padding(AppSpacing.lg)
        .background(AppGlassColor.canvas)
        // iPhone 上 compact popover 会按 anchor（值槽内文字）宽度压缩内容 → 系统日历左右被裁。
        // 给定总宽 356（iPhone 393/402 均留 ≥18pt 边距）：graphical 日历/时间轮都完整显示。
        .frame(width: 356)
    }

    private var nativePickerPopover: some View {
        nativePickerPanel
            .presentationCompactAdaptation(.popover)
    }

    @ViewBuilder
    private var nativePickerControl: some View {
        if let range {
            styledNativePicker(
                DatePicker(
                    label,
                    selection: $selection,
                    in: range,
                    displayedComponents: displayedComponents
                )
            )
        } else {
            styledNativePicker(
                DatePicker(
                    label,
                    selection: $selection,
                    displayedComponents: displayedComponents
                )
            )
        }
    }

    @ViewBuilder
    private func styledNativePicker<Content: View>(_ content: Content) -> some View {
        #if os(iOS)
        if mode == .time {
            content.datePickerStyle(.wheel)
        } else {
            content.datePickerStyle(.graphical)
        }
        #else
        // macOS 测试宿主没有 .wheel（iOS 专有）；macOS 本就不承载这个交互路径，用图形日历即可。
        content.datePickerStyle(.graphical)
        #endif
    }

    /// 系统 compact `DatePicker` 本体：**仅作旧基线的布局占位**（hidden + allowsHitTesting false）。
    /// 实际弹出的选择器是 `nativePickerControl`（graphical/wheel 的系统 DatePicker）。
    @ViewBuilder
    private var datePickerControl: some View {
        if let range {
            DatePicker(
                label,
                selection: $selection,
                in: range,
                displayedComponents: displayedComponents
            )
            .datePickerStyle(.compact)
        } else {
            DatePicker(
                label,
                selection: $selection,
                displayedComponents: displayedComponents
            )
            .datePickerStyle(.compact)
        }
    }

    private var displayedComponents: DatePickerComponents {
        switch mode {
        case .date:     return [.date]
        case .time:     return [.hourAndMinute]
        case .dateTime: return [.date, .hourAndMinute]
        }
    }
}

// MARK: - Previews
//
// 规格 §2.5.8 基线清单：dateTime / error / disabled / dateTime_dark / dateTime_ax3

/// 固定基准时间，避免快照随时间漂移（规格要求 mock 时间固定）。
private func sampleDate() -> Date {
    var components = DateComponents()
    components.year = 2026
    components.month = 12
    components.day = 12
    components.hour = 14
    components.minute = 30
    components.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
    return Calendar(identifier: .gregorian).date(from: components) ?? Date()
}

#Preview("DateTime") {
    StatefulDate(initial: sampleDate()) { binding in
        AppDatePicker(label: "期望取件时间", selection: binding)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Error") {
    StatefulDate(initial: sampleDate()) { binding in
        AppDatePicker(
            label: "期望取件时间",
            selection: binding,
            errorMessage: "时间不能早于现在"
        )
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Disabled") {
    StatefulDate(initial: sampleDate()) { binding in
        AppDatePicker(label: "期望取件时间", selection: binding, isEnabled: false)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Dark") {
    StatefulDate(initial: sampleDate()) { binding in
        AppDatePicker(label: "期望取件时间", selection: binding)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3") {
    StatefulDate(initial: sampleDate()) { binding in
        AppDatePicker(label: "期望取件时间", selection: binding)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

struct StatefulDate<Content: View>: View {
    @State private var value: Date
    private let content: (Binding<Date>) -> Content

    init(initial: Date, @ViewBuilder content: @escaping (Binding<Date>) -> Content) {
        self._value = State(initialValue: initial)
        self.content = content
    }

    var body: some View {
        content($value)
    }
}
