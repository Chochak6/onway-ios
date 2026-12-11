// OnwayUI —— B3 寄件：取件时间
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页做什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 寄件流程第三步：告诉平台「什么时候来取」。
//
// 两种模式（SCREENS B3 + M-04 §4.5）：
//   · `Exact time`  —— 一个精确时刻
//   · `Time window` —— 最早 / 最晚，承运方在这段内都能来
//
// ─────────────────────────────────────────────────────────────────
// 唯一容易写错的地方
// ─────────────────────────────────────────────────────────────────
// `window` 模式下**最晚早于最早必须拦**。这条拦截在 validate() 里，
// 是纯函数，可以单测 —— 不依赖界面。
//
// 视觉细节一律走 token；本文件不写裸数值与裸字符串。

import SwiftUI
import OnwayUIKit

// MARK: - 模式

/// B3 的两种时间表达。
///
/// `String` 原始值给 `AppSegmentedControl` 当 `ID` 用（它要求 `Hashable`）。
public enum SendTimeMode: String, CaseIterable, Hashable, Sendable {
    case exact
    case window

    var titleKey: String {
        switch self {
        case .exact:  return "send.time.mode.exact"
        case .window: return "send.time.mode.window"
        }
    }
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

    /// 默认时刻取「今天 + 某个整点」。不取 `Date()` 的原因：
    /// 快照与测试需要可复现的值，当前时间每次都不同。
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
    @State private var didAttemptSubmit = false
    private let onNext: (SendTimeDraft) -> Void

    public init(
        draft: Binding<SendTimeDraft>,
        onNext: @escaping (SendTimeDraft) -> Void = { _ in }
    ) {
        self._draft = draft
        self.onNext = onNext
    }

    public init(
        initial: SendTimeDraft = SendTimeDraft(),
        onNext: @escaping (SendTimeDraft) -> Void = { _ in }
    ) {
        self.init(draft: .constant(initial), onNext: onNext)
    }

    private var blocker: String? {
        didAttemptSubmit ? draft.validate() : nil
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppStepBar(current: 3, total: 4)

            // 模式切换。两段等宽，标签只用名词短语 —— 与首页分段同一种控件。
            AppSegmentedControl(
                options: SendTimeMode.allCases.map {
                    .init(id: $0, label: L10n.text($0.titleKey))
                },
                selection: draft.mode,
                onSelect: { draft.mode = $0 }
            )

            CardContainer {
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

            nextButton
            blockerHint
        }
    }

    // MARK: - 精确时刻

    private var exactRow: some View {
        AppFormRow(icon: AppIcon.Field.clock, label: SendTimeCopy.dateLabel) {
            DatePicker(
                "",
                selection: $draft.exact,
                displayedComponents: [.date, .hourAndMinute]
            )
            .labelsHidden()
            .accessibilityLabel(SendTimeCopy.dateLabel)
        }
    }

    // MARK: - 时间窗

    private var earliestRow: some View {
        AppFormRow(icon: AppIcon.Field.clock, label: SendTimeCopy.earliestLabel) {
            DatePicker(
                "",
                selection: $draft.earliest,
                displayedComponents: [.date, .hourAndMinute]
            )
            .labelsHidden()
            .accessibilityLabel(SendTimeCopy.earliestLabel)
        }
    }

    private var latestRow: some View {
        AppFormRow(
            icon: AppIcon.Field.clock,
            label: SendTimeCopy.latestLabel,
            errorMessage: blocker
        ) {
            DatePicker(
                "",
                selection: $draft.latest,
                displayedComponents: [.date, .hourAndMinute]
            )
            .labelsHidden()
            .accessibilityLabel(SendTimeCopy.latestLabel)
        }
    }

    // MARK: - 底部按钮

    private var nextButton: some View {
        AppButton(SendTimeCopy.next, style: .primary) {
            didAttemptSubmit = true
            guard draft.validate() == nil else { return }
            onNext(draft)
        }
    }

    @ViewBuilder
    private var blockerHint: some View {
        if let blocker {
            Text(blocker)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.danger)
                .accessibilityLabel(blocker)
        }
    }
}

// MARK: - 外壳

public struct SendTimeView: View {

    @State private var draft: SendTimeDraft
    private let onNext: (SendTimeDraft) -> Void

    public init(
        initial: SendTimeDraft = SendTimeDraft(),
        onNext: @escaping (SendTimeDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initial)
        self.onNext = onNext
    }

    public var body: some View {
        AppScreen(
            title: SendTimeCopy.title,
            subtitle: SendTimeCopy.subtitle
        ) {
            SendTimeContent(draft: $draft, onNext: onNext)
        }
    }
}

// MARK: - Previews

#Preview("B3 Time · 精确") {
    SendTimeView()
}

#Preview("B3 Time · 时间窗") {
    SendTimeView(initial: SendTimeDraft(mode: .window))
}
