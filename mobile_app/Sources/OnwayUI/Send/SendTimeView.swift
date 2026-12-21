import SwiftUI
import OnwayUIKit

// MARK: - 模式

/// B3 的两种时间表达。
public enum SendTimeMode: String, CaseIterable, Hashable, Sendable {
    case exact
    case window

    var titleKey: String { titleKey(for: .send) }

    /// 按角色取模式文案键（T478）：同一组件、同一布局，文案按角色区分。
    func titleKey(for role: TimePickerRole) -> String {
        switch (role, self) {
        case (.send, .exact):  return "send.time.mode.exact"
        case (.send, .window): return "send.time.mode.window"
        case (.carry, .exact):  return "carry.time.mode.exact"
        case (.carry, .window): return "carry.time.mode.window"
        }
    }
}

/// 时间步骤的角色（T478）：寄件用取货、承运用出发，文案按此区分， 布局与交互由一套组件实现，不许两边各写一套。
public enum TimePickerRole: Hashable, Sendable {
    case send
    case carry
}

// MARK: - 草稿

/// B3 的输入状态。
public struct SendTimeDraft: Equatable, Sendable {

    public var mode: SendTimeMode
    /// `exact` 模式用的时刻。
    public var exact: Date
    /// `window` 模式用的最早时刻。
    public var earliest: Date
    /// `window` 模式用的最晚时刻。
    public var latest: Date

    public init(
        mode: SendTimeMode = .exact,
        exact: Date = SendTimeDraft.defaultDate(hour: 15),
        earliest: Date = SendTimeDraft.defaultDate(hour: 9),
        latest: Date = SendTimeDraft.defaultDate(hour: 12)
    ) {
        self.mode = mode
        self.exact = exact
        self.earliest = earliest
        self.latest = latest
    }

    /// 默认时刻取「今天 + 某个整点」。不取 `Date()` 的原因： 快照与测试需要可复现的值，当前时间每次都不同。
    public static func defaultDate(hour: Int) -> Date {
        var c = DateComponents()
        c.year = 2026
        c.month = 12
        c.day = 12
        c.hour = hour
        c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c) ?? Date()
    }

    /// 提交前的拦截项。返回 nil = 可以往下走。
    public func validate() -> String? {
        if mode == .window, latest <= earliest {
            return SendTimeCopy.errorLatestBeforeEarliest
        }
        return nil
    }
}

// MARK: - 文案（唯一来源）

public enum SendTimeCopy {

    public static var title: String { L10n.text("send.time.title") }
    public static var subtitle: String { L10n.text("send.time.subtitle") }

    public static var exactMode: String { L10n.text("send.time.mode.exact") }
    public static var windowMode: String { L10n.text("send.time.mode.window") }

    public static var dateLabel: String { L10n.text("send.time.date") }
    public static var earliestLabel: String { L10n.text("send.time.earliest") }
    public static var latestLabel: String { L10n.text("send.time.latest") }

    public static var next: String { L10n.text("send.time.next") }

    public static var errorLatestBeforeEarliest: String {
        L10n.text("send.time.error.latestBeforeEarliest")
    }
}

// MARK: - 内容层

/// B3 的全部视觉内容。**不含导航与滚动容器**（同一拆法，理由见其他页面）。
public struct SendTimeContent: View {

    @Binding private var draft: SendTimeDraft
    @Binding private var didAttemptSubmit: Bool
    private let showsNextButton: Bool
    private let onNext: (SendTimeDraft) -> Void

    public init(
        draft: Binding<SendTimeDraft>,
        didAttemptSubmit: Binding<Bool> = .constant(false),
        showsNextButton: Bool = true,
        onNext: @escaping (SendTimeDraft) -> Void = { _ in }
    ) {
        self._draft = draft
        self._didAttemptSubmit = didAttemptSubmit
        self.showsNextButton = showsNextButton
        self.onNext = onNext
    }

    public init(
        initial: SendTimeDraft = SendTimeDraft(),
        onNext: @escaping (SendTimeDraft) -> Void = { _ in }
    ) {
        self.init(draft: .constant(initial), onNext: onNext)
    }

    public var body: some View {
        TimeModeContent(
            role: .send,
            draft: $draft,
            didAttemptSubmit: $didAttemptSubmit,
            showsNextButton: showsNextButton,
            onNext: onNext
        )
    }
}

// MARK: - 共享时间步骤内容（T478）

/// 寄件 / 承运共用的时间步骤内容层：**布局与交互只有这一份实现**， 角色 `role` 只决定四个文案 key（见 `SendTimeMode.titleKey(for:)`）。
public struct TimeModeContent: View {

    private let role: TimePickerRole
    @Binding private var draft: SendTimeDraft
    @Binding private var didAttemptSubmit: Bool
    private let showsNextButton: Bool
    private let onNext: (SendTimeDraft) -> Void

    public init(
        role: TimePickerRole,
        draft: Binding<SendTimeDraft>,
        didAttemptSubmit: Binding<Bool> = .constant(false),
        showsNextButton: Bool = true,
        onNext: @escaping (SendTimeDraft) -> Void = { _ in }
    ) {
        self.role = role
        self._draft = draft
        self._didAttemptSubmit = didAttemptSubmit
        self.showsNextButton = showsNextButton
        self.onNext = onNext
    }

    private var blocker: String? {
        didAttemptSubmit ? draft.validate() : nil
    }

    /// T1038：时间段模式下「最晚 ≤ 最早」是**即时**行内错误（不等点继续），
    /// 与承运 22（`CarryOrderStep2Content` 的 `timeErrorMessage`）对齐：同一条校验、同一位置。
    /// 注：`AppDatePicker` 会把非空 `errorMessage` 画成字段下方的红色玻璃错误行。
    private var latestBeforeEarliest: String? {
        guard draft.mode == .window, draft.latest <= draft.earliest else { return nil }
        return SendTimeCopy.errorLatestBeforeEarliest
    }

    private var stepBar: (current: Int, total: Int) {
        switch role {
        case .send: return (2, 3)
        case .carry: return (4, 5)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T1028（Hybrid 预览 C）：模式分段改原生 `Picker(.segmented)`。
            Picker("", selection: $draft.mode) {
                ForEach(SendTimeMode.allCases, id: \.self) { option in
                    Text(L10n.text(option.titleKey(for: role))).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            CardContainer(glass: .glass) {
                VStack(alignment: .leading, spacing: 0) {
                    if draft.mode == .exact {
                        exactRow
                    } else {
                        earliestRow
                        AppFormDivider()
                        latestRow
                    }
                }
            }

            if showsNextButton {
                nextButton
            }
            blockerHint
        }
    }

    private var exactRow: some View {
        AppDatePicker(
            label: SendTimeCopy.dateLabel,
            selection: $draft.exact,
            mode: .dateTime,
            glass: true
        )
    }

    private var earliestRow: some View {
        AppDatePicker(
            label: SendTimeCopy.earliestLabel,
            selection: $draft.earliest,
            mode: .dateTime,
            glass: true
        )
    }

    private var latestRow: some View {
        AppDatePicker(
            label: SendTimeCopy.latestLabel,
            selection: $draft.latest,
            mode: .dateTime,
            // T1038：即时行内错误（与承运 22 同文案同位置）；点「继续」后再叠加提交校验的面板提示。
            errorMessage: latestBeforeEarliest ?? blocker,
            glass: true
        )
    }

    private var nextButton: some View {
        AppButton(SendTimeCopy.next, style: .primary, glass: true) {
            didAttemptSubmit = true
            guard draft.validate() == nil else { return }
            onNext(draft)
        }
    }

    @ViewBuilder
    private var blockerHint: some View {
        if let blocker {
            Text(blocker)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.danger)
                .accessibilityLabel(blocker)
        }
    }
}
// MARK: - 外壳

public struct SendTimeView: View {

    @State private var draft: SendTimeDraft
    @State private var didAttemptSubmit = false
    private let onNext: (SendTimeDraft) -> Void

    public init(
        initial: SendTimeDraft = SendTimeDraft(),
        onNext: @escaping (SendTimeDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initial)
        self.onNext = onNext
    }

    private var isNextEnabled: Bool {
        draft.validate() == nil
    }

    public var body: some View {
        SendGlassScreen(
            title: SendTimeCopy.title,
            subtitle: SendTimeCopy.subtitle,
            step: AppGlassPageStep(current: 2, total: 3),
            backLabel: L10n.text("map.picker.back"),
            content: {
                SendTimeContent(
                    draft: $draft,
                    didAttemptSubmit: $didAttemptSubmit,
                    showsNextButton: false,
                    onNext: onNext
                )
            },
            footer: {
                AppButton(SendTimeCopy.next, style: .primary, isEnabled: isNextEnabled, glass: true) {
                    didAttemptSubmit = true
                    guard isNextEnabled else { return }
                    onNext(draft)
                }
            }
        )
    }
}

// MARK: - Previews

#Preview("B3 Time · 精确") {
    SendTimeView()
}

#Preview("B3 Time · 时间窗") {
    SendTimeView(initial: SendTimeDraft(mode: .window))
}
