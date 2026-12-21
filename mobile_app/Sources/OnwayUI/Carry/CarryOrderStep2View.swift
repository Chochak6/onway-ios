import SwiftUI
import OnwayUIKit

// MARK: - 内容层（可离屏快照）

public struct CarryOrderStep2Content: View {

    @Binding private var draft: CarryOrderDraft

    /// 设计帧 / Sender 默认值（与 `SendTimeDraft.defaultDate(hour:)` 同一固定基线日，可复现）。
    static let defaultExact = SendTimeDraft.defaultDate(hour: 15)
    static let defaultEarliest = SendTimeDraft.defaultDate(hour: 9)
    static let defaultLatest = SendTimeDraft.defaultDate(hour: 12)

    private enum Metrics {
        /// 段间距（与 Sender 时间页同一节奏）。
        static let sectionGap: CGFloat = 20
    }

    public init(draft: Binding<CarryOrderDraft>) {
        self._draft = draft
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            modeControl

            CardContainer(glass: .glass) {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    if draft.timeMode == .exact {
                        AppDatePicker(
                            label: CarryOrderCopy.dateLabel,
                            selection: exactBinding,
                            mode: .dateTime,
                            glass: true
                        )
                    } else {
                        AppDatePicker(
                            label: CarryOrderCopy.earliestLabel,
                            selection: earliestBinding,
                            mode: .dateTime,
                            glass: true
                        )
                        AppDatePicker(
                            label: CarryOrderCopy.latestLabel,
                            selection: latestBinding,
                            mode: .dateTime,
                            errorMessage: timeErrorMessage,
                            glass: true
                        )
                    }
                }
            }

            Text(CarryOrderCopy.timeWindowHint)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 模式分段（玻璃档）

    private var modeControl: some View {
        // T1028（Hybrid 预览 C）：模式分段改原生 `Picker(.segmented)`。
        Picker("", selection: Binding(get: { draft.timeMode }, set: { selectMode($0) })) {
            ForEach(SendTimeMode.allCases, id: \.self) { option in
                Text(option == .exact ? CarryOrderCopy.exactMode : CarryOrderCopy.windowMode).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private func selectMode(_ mode: SendTimeMode) {
        guard mode != draft.timeMode else { return }
        draft.timeMode = mode
        switch mode {
        case .exact:
            if draft.exact == nil { draft.exact = Self.defaultExact }
        case .window:
            if draft.earliest == nil { draft.earliest = Self.defaultEarliest }
            if draft.latest == nil { draft.latest = Self.defaultLatest }
        }
    }

    // MARK: - Date 绑定（Optional ↔ AppDatePicker 的非可选 Binding）

    private var exactBinding: Binding<Date> {
        Binding(
            get: { draft.exact ?? Self.defaultExact },
            set: { draft.exact = $0 }
        )
    }

    private var earliestBinding: Binding<Date> {
        Binding(
            get: { draft.earliest ?? Self.defaultEarliest },
            set: { draft.earliest = $0 }
        )
    }

    private var latestBinding: Binding<Date> {
        Binding(
            get: { draft.latest ?? Self.defaultLatest },
            set: { draft.latest = $0 }
        )
    }

    private var timeErrorMessage: String? {
        guard let error = draft.timeFieldError else { return nil }
        return L10n.text(error.messageKey)
    }
}

// MARK: - 页面外壳（SendGlassScreen 玻璃壳 / 底部「继续」/ 隐藏 TabBar）

public struct CarryOrderStep2View: View {

    private let onNext: (CarryOrderDraft) -> Void

    @State private var draft: CarryOrderDraft

    public init(
        initial: CarryOrderDraft = CarryOrderDraft(),
        onNext: @escaping (CarryOrderDraft) -> Void = { _ in }
    ) {
        self.onNext = onNext
        self._draft = State(initialValue: Self.seeded(initial))
    }

    private static func seeded(_ draft: CarryOrderDraft) -> CarryOrderDraft {
        var seeded = draft
        switch seeded.timeMode {
        case .exact:
            if seeded.exact == nil { seeded.exact = CarryOrderStep2Content.defaultExact }
        case .window:
            if seeded.earliest == nil { seeded.earliest = CarryOrderStep2Content.defaultEarliest }
            if seeded.latest == nil { seeded.latest = CarryOrderStep2Content.defaultLatest }
        }
        return seeded
    }

    private var isNextEnabled: Bool {
        draft.isTimeStepValid
    }

    public var body: some View {
        SendGlassScreen(
            title: CarryOrderCopy.step2Title,
            subtitle: CarryOrderCopy.step2Subtitle,
            step: AppGlassPageStep(current: 2, total: 4),
            backLabel: CarryOrderCopy.back,
            content: {
                CarryOrderStep2Content(draft: $draft)
            },
            footer: {
                VStack(alignment: .center, spacing: AppSpacing.sm) {
                    AppButton(
                        CarryOrderCopy.continue,
                        style: .primary,
                        isEnabled: isNextEnabled,
                        glass: true
                    ) {
                        guard isNextEnabled else { return }
                        onNext(draft)
                    }
                    if let blocker = draft.timeBlocker {
                        Text(L10n.text(blocker.messageKey))
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        )
        .modifier(HidesTabBarOnPush())
    }
}
