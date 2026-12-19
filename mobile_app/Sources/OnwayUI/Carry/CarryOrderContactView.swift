import SwiftUI
import OnwayUIKit

// MARK: - 内容层（可离屏快照）

public struct CarryOrderContactContent: View {

    @Binding private var draft: CarryOrderDraft
    @Binding private var hasAttemptedNext: Bool

    private enum Metrics {
        /// 车辆类别小胶囊：高 30、左右 12（设计 `.chip.sm`）。
        static let kindChipHeight: CGFloat = 30
        static let kindChipPadH: CGFloat = 12
        /// 步行提示卡：图标托 34×34 / 圆角 12（`AppGlassRadius.iconTile`）。
        static let noticeTile: CGFloat = 34
        static let noticePadV: CGFloat = 12
        static let noticePadH: CGFloat = 14
    }

    public init(
        draft: Binding<CarryOrderDraft>,
        hasAttemptedNext: Binding<Bool> = .constant(false)
    ) {
        self._draft = draft
        self._hasAttemptedNext = hasAttemptedNext
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            kindRow

            VStack(alignment: .leading, spacing: AppSpacing.md) {
                nameField
                phoneField
                if !isWalking {
                    plateField
                    plateHint
                } else {
                    walkNotice
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 车辆类别 + 提示

    private var isWalking: Bool { draft.vehicleType == .walking }

    private var kindTitle: String {
        switch draft.vehicleType {
        case .walking: return CarryOrderVehicleType.walking.title
        case .cycling: return CarryOrderVehicleType.cycling.title
        default:      return CarryOrderCopy.contactKindCar
        }
    }

    private var hintText: String {
        isWalking ? CarryOrderCopy.contactWalkHint : CarryOrderCopy.contactHint
    }

    private var kindRow: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(kindTitle)
                .appGlassType(.t13)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.teal)
                .lineLimit(1)
                .padding(.horizontal, Metrics.kindChipPadH)
                .frame(minHeight: Metrics.kindChipHeight)
                .background { Capsule().fill(AppGlassColor.soft) }
                .overlay {
                    Capsule().strokeBorder(AppGlassColor.teal, lineWidth: AppGlassControlMetrics.hairline)
                }
                .accessibilityLabel(kindTitle)

            Text(hintText)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    // MARK: - 三个玻璃输入

    private var nameField: some View {
        AppTextField(
            label: requiredLabel(CarryOrderCopy.contactNameLabel),
            text: $draft.contactName,
            placeholder: CarryOrderCopy.contactNamePlaceholder,
            glass: true,
            errorMessage: message(for: nameError)
        )
    }

    private var phoneField: some View {
        AppTextField(
            label: requiredLabel(CarryOrderCopy.contactPhoneLabel),
            text: $draft.contactPhone,
            placeholder: CarryOrderCopy.contactPhonePlaceholder,
            glass: true,
            errorMessage: message(for: phoneError)
        )
    }

    private var plateField: some View {
        AppTextField(
            label: requiredLabel(CarryOrderCopy.plateNumberLabel),
            text: $draft.plateNumber,
            placeholder: CarryOrderCopy.plateNumberPlaceholder,
            glass: true,
            errorMessage: message(for: plateError)
        )
    }

    private var plateHint: some View {
        Text(CarryOrderCopy.contactPlateHint)
            .appGlassType(.t13)
            .foregroundStyle(AppGlassColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var walkNotice: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            AppGlyphView(.pin, size: 16, weight: .medium)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: Metrics.noticeTile, height: Metrics.noticeTile)
                .background {
                    RoundedRectangle(cornerRadius: AppGlassRadius.iconTile, style: .continuous)
                        .fill(AppGlassColor.soft)
                }
                .accessibilityHidden(true)

            Text(CarryOrderCopy.contactWalkNotice)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.vertical, Metrics.noticePadV)
        .padding(.horizontal, Metrics.noticePadH)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    // MARK: - 行内错误（口径：必填类首点后才显形；手机号「有值但格式错」立即显形）

    private var nameError: CarryOrderFieldError? {
        guard let error = draft.contactNameError, hasAttemptedNext else { return nil }
        return error
    }

    private var phoneError: CarryOrderFieldError? {
        guard let error = draft.contactPhoneError else { return nil }
        if error == .contactPhoneInvalid { return error }
        return hasAttemptedNext ? error : nil
    }

    private var plateError: CarryOrderFieldError? {
        guard let error = draft.plateNumberError, hasAttemptedNext else { return nil }
        return error
    }

    private func message(for error: CarryOrderFieldError?) -> String? {
        error.map { L10n.text($0.messageKey) }
    }

    private func requiredLabel(_ title: String) -> String {
        "\(title) *"
    }
}

// MARK: - 页面外壳（SendGlassScreen 玻璃壳 + 底部「下一步」）

public struct CarryOrderContactView: View {

    private let onNext: (CarryOrderDraft) -> Void

    @State private var draft: CarryOrderDraft
    @State private var hasAttemptedNext = false

    public init(
        initial: CarryOrderDraft = CarryOrderDraft(),
        onNext: @escaping (CarryOrderDraft) -> Void = { _ in }
    ) {
        self.onNext = onNext
        self._draft = State(initialValue: initial)
    }

    private var isNextEnabled: Bool {
        draft.isContactStepValid
    }

    public var body: some View {
        SendGlassScreen(
            title: CarryOrderCopy.contactTitle,
            subtitle: CarryOrderCopy.contactSubtitle,
            step: AppGlassPageStep(current: 3, total: 4),
            backLabel: CarryOrderCopy.back,
            content: {
                CarryOrderContactContent(
                    draft: $draft,
                    hasAttemptedNext: $hasAttemptedNext
                )
            },
            footer: {
                VStack(alignment: .center, spacing: AppSpacing.sm) {
                    AppButton(
                        CarryOrderCopy.next,
                        style: .primary,
                        isEnabled: isNextEnabled,
                        glass: true
                    ) {
                        hasAttemptedNext = true
                        guard isNextEnabled else { return }
                        onNext(draft)
                    }
                    if let blocker = draft.contactBlocker {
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
