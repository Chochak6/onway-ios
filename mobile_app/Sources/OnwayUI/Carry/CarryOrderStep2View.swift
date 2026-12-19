// OnwayUI —— T865 玻璃重设计 ⑨ · Carrier 4 步下单 · Step 2 of 4「时间」
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页画什么（设计页 `pages/22-carry-step2-time`）
// ═══════════════════════════════════════════════════════════════════════════
//
//   玻璃页头（`SendGlassScreen` → `AppGlassPageHeader`）：返回圆钮 + 「时间」t34 +
//   「第 2 步，共 4 步」+ `AppStepBar(glass: true)`（4 段，前两段已达）
//   ├─ `AppSegmentedControl(glass: true)`「出发预约时间 / 出发时间段」（`SendTimeMode`）
//   ├─ 一张 L1 玻璃卡（`CardContainer(glass: .glass)`）：
//   │    · `.exact` → 一个 `AppDatePicker(glass: true)`「日期」
//   │    · `.window` → 「最早」「最晚」两个玻璃 AppDatePicker
//   │                   （最晚 ≤ 最早 → 最晚一格行内红字「最晚时间不能早于最早时间」）
//   ├─ 提示句「选「出发时间段」可填最早 / 最晚时间。」（`carry.order.time.windowHint`）
//   └─ footer：玻璃主按钮「继续」+ 置灰说明句（`draft.timeBlocker`）
//
// 两模式字段互斥：`.exact` 不看 earliest/latest，`.window` 不看 exact（T830 校验同源）。
// 进页/切到某模式时若该模式尚无值，按 Sender 默认刻度补齐（15:00 / 9:00–12:00，同一固定
// 基线日 2026-12-12，保证快照与行为可复现）；用户仍然可以自由改，改到非法时被校验拦下。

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
        AppSegmentedControl(
            options: SendTimeMode.allCases.map {
                AppSegmentedControl<SendTimeMode>.Option(
                    id: $0,
                    label: $0 == .exact ? CarryOrderCopy.exactMode : CarryOrderCopy.windowMode
                )
            },
            selection: draft.timeMode,
            glass: true,
            onSelect: selectMode
        )
    }

    /// 切模式：清空是不允许的（页面上没法"未选"），给该模式补上默认刻度；已有值不覆盖。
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

    /// `.window` 顺序错误文案（最晚 ≤ 最早）。只在两个时刻都在时由 draft 报出。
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

    /// 进页补齐当前模式缺失的默认时刻（`.exact` 15:00 / `.window` 9:00–12:00）。
    /// T830 的 `CarryOrderDraft` 默认 `exact == nil`；页面用「默认选中」起步，与 Sender 时间页一致。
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

    /// 与按钮启用态同源：当前模式必填已选 + 窗口顺序合法（T830 `isTimeStepValid`）。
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
