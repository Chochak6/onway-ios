// OnwayUI —— C2 承运：运输方式与可用容量
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页做什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 承运流程第二步：告诉平台「我用什么运、能装多少」。
//
// ─────────────────────────────────────────────────────────────────
// 两套规格并存（PRD 与设计稿的分歧，取并集）
// ─────────────────────────────────────────────────────────────────
//   · 运输方式 —— `AppSegmentedControl`（Car / Bicycle / Walk），照 SCREENS C2
//   · 车型芯片 —— 横向滚动 10 个，照 PRODUCT.md M-06-03
//   · 容量     —— 数字 + 单位，照 SCREENS C2
//
// 为什么不做图标：`AppSegmentedControl.Option` 只有 id 和 label，不接受图标。
// 为三个 icon 改原语会波及所有调用方（首页分段也在用），不值得。
//
// ─────────────────────────────────────────────────────────────────
// 校验
// ─────────────────────────────────────────────────────────────────
//   · 容量 ≤ 0        → 行内拦截
//   · 容量非数字      → 行内拦截
// 容量在 C2 是**正式入口**（与 C1 的「顺带一收」不同），所以这里必须填。
//
// 视觉细节一律走 token；本文件不写裸数值与裸字符串。

import SwiftUI
import OnwayUIKit

// MARK: - 运输方式

public enum CarryVehicleMode: String, CaseIterable, Hashable, Sendable {
    case car
    case bicycle
    case walk

    var titleKey: String {
        switch self {
        case .car:     return "carry.capacity.mode.car"
        case .bicycle: return "carry.capacity.mode.bicycle"
        case .walk:    return "carry.capacity.mode.walk"
        }
    }
}

// MARK: - 车型

/// 十个车型芯片（PRODUCT.md M-06-03）。
public enum CarryVehicleClass: String, CaseIterable, Hashable, Sendable {
    case motorcycle
    case car
    case small
    case fourWheel
    case miniVan
    case van
    case medium
    case large
    case iveco
    case microCargo

    var titleKey: String {
        switch self {
        case .motorcycle: return "carry.capacity.vehicle.motorcycle"
        case .car:        return "carry.capacity.vehicle.car"
        case .small:      return "carry.capacity.vehicle.small"
        case .fourWheel:  return "carry.capacity.vehicle.fourWheel"
        case .miniVan:    return "carry.capacity.vehicle.miniVan"
        case .van:        return "carry.capacity.vehicle.van"
        case .medium:     return "carry.capacity.vehicle.medium"
        case .large:      return "carry.capacity.vehicle.large"
        case .iveco:      return "carry.capacity.vehicle.iveco"
        case .microCargo: return "carry.capacity.vehicle.microCargo"
        }
    }
}

// MARK: - 草稿

public struct CarryCapacityDraft: Equatable, Sendable {

    public var mode: CarryVehicleMode
    public var vehicle: CarryVehicleClass
    /// 容量输入原文（字符串）。解析失败与空串要区分开，所以不存 Double。
    public var capacityText: String

    public init(
        mode: CarryVehicleMode = .car,
        vehicle: CarryVehicleClass = .van,
        capacityText: String = ""
    ) {
        self.mode = mode
        self.vehicle = vehicle
        self.capacityText = capacityText
    }

    /// 解析后的容量。空串返回 nil（**未填不是错**，但提交时要拦）。
    public var capacity: Double? {
        let t = capacityText.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        return Double(t)
    }

    /// 提交前的拦截项。返回 nil = 可以往下走。
    public func validate() -> String? {
        let t = capacityText.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return CarryCapacityCopy.errorMustBePositive }
        guard let v = Double(t), v > 0 else {
            return CarryCapacityCopy.errorMustBePositive
        }
        return nil
    }
}

// MARK: - 文案（唯一来源）

public enum CarryCapacityCopy {

    public static var title: String { L10n.text("carry.capacity.title") }

    public static var vehicleLabel: String { L10n.text("carry.capacity.vehicleLabel") }
    public static var valueLabel: String { L10n.text("carry.capacity.valueLabel") }
    public static var unit: String { L10n.text("carry.capacity.unit.kg") }

    public static var next: String { L10n.text("carry.capacity.next") }

    public static var errorMustBePositive: String {
        L10n.text("carry.capacity.error.mustBePositive")
    }
}

// MARK: - 内容层

/// C2 的全部视觉内容。**不含导航与滚动容器**（同一拆法）。
public struct CarryCapacityContent: View {

    @Binding private var draft: CarryCapacityDraft
    @State private var didAttemptSubmit = false
    private let onNext: (CarryCapacityDraft) -> Void

    public init(
        draft: Binding<CarryCapacityDraft>,
        onNext: @escaping (CarryCapacityDraft) -> Void = { _ in }
    ) {
        self._draft = draft
        self.onNext = onNext
    }

    public init(
        initial: CarryCapacityDraft = CarryCapacityDraft(),
        onNext: @escaping (CarryCapacityDraft) -> Void = { _ in }
    ) {
        self.init(draft: .constant(initial), onNext: onNext)
    }

    private var blocker: String? {
        didAttemptSubmit ? draft.validate() : nil
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // 运输方式：三段等宽
            AppSegmentedControl(
                options: CarryVehicleMode.allCases.map {
                    .init(id: $0, label: L10n.text($0.titleKey))
                },
                selection: draft.mode,
                onSelect: { draft.mode = $0 }
            )

            vehicleChips

            CardContainer {
                AppFormRow(
                    icon: AppIcon.Field.capacity,
                    label: CarryCapacityCopy.valueLabel,
                    errorMessage: blocker
                ) {
                    HStack(spacing: AppSpacing.xs) {
                        AppTextField.bareInput(
                            kind: .decimal,
                            text: $draft.capacityText,
                            placeholder: "0"
                        )
                        .monospacedDigit()
                        .accessibilityLabel(CarryCapacityCopy.valueLabel)

                        Text(CarryCapacityCopy.unit)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                    }
                }
            }

            nextButton
            blockerHint
        }
    }

    // MARK: - 车型芯片

    /// 十个芯片横向滚动。选中的那枚高亮。
    private var vehicleChips: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(CarryCapacityCopy.vehicleLabel)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.sm) {
                    ForEach(CarryVehicleClass.allCases, id: \.self) { item in
                        chip(item)
                    }
                }
            }
        }
    }

    private func chip(_ item: CarryVehicleClass) -> some View {
        let selected = draft.vehicle == item
        return Button {
            draft.vehicle = item
        } label: {
            Text(L10n.text(item.titleKey))
                .font(AppFont.caption)
                .foregroundStyle(selected ? AppColor.onPrimary : AppColor.textPrimary)
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, AppSpacing.sm)
                .background {
                    Capsule(style: .continuous)
                        .fill(selected ? AppColor.primary : AppColor.tileFill)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - 底部按钮

    private var nextButton: some View {
        AppButton(CarryCapacityCopy.next, style: .primary) {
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

public struct CarryCapacityView: View {

    @State private var draft: CarryCapacityDraft
    private let onNext: (CarryCapacityDraft) -> Void

    public init(
        initial: CarryCapacityDraft = CarryCapacityDraft(),
        onNext: @escaping (CarryCapacityDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initial)
        self.onNext = onNext
    }

    public var body: some View {
        AppScreen(title: CarryCapacityCopy.title) {
            CarryCapacityContent(draft: $draft, onNext: onNext)
        }
    }
}

// MARK: - Previews

#Preview("C2 Capacity") {
    CarryCapacityView()
}
