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
import OnwayLocalization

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

    public init(
        label: String,
        selection: Binding<Date>,
        mode: Mode = .dateTime,
        range: ClosedRange<Date>? = nil,
        errorMessage: String? = nil,
        isEnabled: Bool = true
    ) {
        self.label = label
        self._selection = selection
        self.mode = mode
        self.range = range
        self.errorMessage = errorMessage
        self.isEnabled = isEnabled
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

    public var body: some View {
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

    @ViewBuilder
    private var picker: some View {
        // 值文字与选择器叠在一起：点击文字区域即弹出系统选择器，
        // 这样既能控制显示格式（规格要求的 dd MMM yyyy, HH:mm），又不自绘日历。
        ZStack(alignment: .leading) {
            HStack(spacing: AppSpacing.xs) {
                Text(formattedValue)
                    .font(AppFont.body)
                    .foregroundStyle(isEnabled ? AppColor.textPrimary : AppColor.textDisabled)
                    // 数字等宽，避免秒级跳动
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .allowsHitTesting(false)

            datePickerControl
                .labelsHidden()
                .opacity(0.02)   // 不可见但仍可点；系统控件负责真正的选择交互
                .accessibilityLabel(label)
        }
        .disabled(!isEnabled)
    }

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
