// OnwayUIKit · AppDatePicker：日期时间槽（原生 DatePicker 交互 + 自绘可见值，ImageRenderer 可渲染）。
import SwiftUI

/// 设计口径的日期时间文案（T959/T982：08 Time / 09 Review / Carry 同源，避免格式漂移）。
/// 模板从 `Sources/OnwayUIKit/Resources/DateTimeFormats.json` 按**请求语言**确定性读取
/// （zh-Hans → `2026 年 12 月 12 日，15:00`；en → `12 Dec 2026, 15:00`），时区固定 Asia/Kuala_Lumpur。
/// 不看宿主进程语言：T982 复盘 CI 英文宿主机 `Bundle.module.path(forResource:"zh-Hans", ofType:"lproj")`
/// 取不到 → 旧实现回退到随宿主语言的 `L10n.text` → 英文模板 + 中文月名「12 12月 2026」。
public enum AppDateTimeText {
    /// 按语言取模板。资源缺失时：中文用资源里任一中文模板兜底（绝不给中文语言配英文模板），
    /// 其它语言回退到英文默认模板 —— 都不看宿主进程语言。
    public static func pattern(for language: String) -> String {
        let templates = resourceTemplates() ?? [:]
        if let pattern = templates[language] { return pattern }
        if language.hasPrefix("zh") {
            return templates["zh-Hans"] ?? templates.values.first(where: { $0.contains("%") == false }) ?? ""
        }
        return templates["en"] ?? "d MMM yyyy, HH:mm"
    }

    private static func resourceTemplates() -> [String: String]? {
        guard let url = Bundle.module.url(forResource: "DateTimeFormats", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }

    public static func string(from date: Date, locale: Locale = .current) -> String {
        let isChinese = locale.identifier.lowercased().hasPrefix("zh")
        let formatter = DateFormatter()
        formatter.locale = isChinese ? Locale(identifier: "zh_Hans") : Locale(identifier: "en_MY")
        formatter.dateFormat = pattern(for: isChinese ? "zh-Hans" : "en")
        formatter.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        return formatter.string(from: date)
    }
}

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
    private let glass: Bool

    /// T841/T858：系统选择器面板的开关。由整行原生 Button 打开（**不再**用 opacity(0.02) 的隐形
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

    private var formattedValue: String {
        // T959：按当前 locale 输出设计格式（zh 年/月/日，en dd→“12 Dec 2026, 15:00”）。
        AppDateTimeText.string(from: selection)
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
                .hidden()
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
        .sheet(isPresented: $showPicker) {
            nativePickerSheet
        }
    }

    // MARK: - T858 玻璃日期槽（additive，仅 glass == true）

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

                // T1028（Hybrid 预览 C）：字段外观 = 真实原生 `DatePicker(.compact)` 渲染出的
                // 系统日期/时间胶囊（不再用 Text(formattedValue) 手绘假胶囊）。
                // 原生控件本身可见但不可交互；整块由外层 AppPlainButton 打开 T1012 的原生 sheet。
                HStack(spacing: AppSpacing.sm) {
                    AppGlyphView(glyphIcon, size: 20, weight: .medium)
                        .foregroundStyle(isEnabled ? AppGlassColor.teal : AppGlassColor.ink3)
                        .accessibilityHidden(true)
                    compactNativePicker
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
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
        .sheet(isPresented: $showPicker) {
            nativePickerSheet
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

    /// T1012：弹层改系统模态 `.sheet`（不透明画布 + 原生 toolbar 标题/关闭 + 系统 DatePicker），
    /// 底层页面的「最早/最晚」标签与按钮不再从上沿/两侧透出（原 `.popover` 是气泡，周围会露出底层内容）。
    private var nativePickerSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                nativePickerControl
                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .navigationTitle(label)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("common.done")) { showPicker = false }
                }
            }
            .background(AppGlassColor.canvas)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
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
        content.datePickerStyle(.graphical)
        #endif
    }

    /// T1028：可见但只作外观的原生 compact DatePicker（跟 `selection`/`range`/`mode` 同步）。
    @ViewBuilder
    private var compactNativePicker: some View {
        if let range {
            DatePicker("", selection: $selection, in: range, displayedComponents: displayedComponents)
                .datePickerStyle(.compact)
                .labelsHidden()
        } else {
            DatePicker("", selection: $selection, displayedComponents: displayedComponents)
                .datePickerStyle(.compact)
                .labelsHidden()
        }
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
