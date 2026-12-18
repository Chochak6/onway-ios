// OnwayUI —— B1 包裹信息页（SendParcel）的三张选择 sheet（T763 · T753 README 帧2）
//
// 用途：
//   · `SendParcelSizeSheet`       Size 单选（S / M / L / XL）；选 XL 时同 sheet 内展开
//                                 自定义三维三格（Length / Width / Height + cm）；
//   · `SendParcelItemTypeSheet`   Item type 单选（documents / parcel / fragile / box / other）；
//                                 选 Other 时同 sheet 内展开品名输入（必填）；
//   · `SendParcelWeightSheet`     Weight 单选（5 个预设档 + Custom）；选 Custom 展开数值输入 + kg。
//
// 三张都是「**编辑副本 + Save 写回 / Cancel 丢弃**」语义（与 T745 的
// `SendParcelNoteSheet` 同一套）：打开时把当前值种进本地 @State，点 Save 才回调
// `onDone` 写回外壳状态并关闭；Cancel / 下拉关闭丢弃副本，不动外壳状态。
// 调用点（外壳的 `.appSheet` 装配与四张 sheet 的接线）在 `SendParcelView.swift`；
// 本文件只放三张 sheet 本体（T763 复审后按 Lead 批准从 SendParcelView.swift 拆出）。
//
// ───────────────────────────────────────────────────────────────────────────
// 为什么单选行 / 输入 / 按钮全是纯 SwiftUI，而不用系统的 List / Picker / Stepper / ProgressView
// ───────────────────────────────────────────────────────────────────────────
//
// 本仓像素基线用 `ImageRenderer` 离屏渲染（无窗口、无 AppKit 宿主）。实测
// （T758 / T760 / T763 探针）以下系统控件在该环境下会**退化成黄底 #FFCC00 +
// 禁止符的占位图**（整屏或控件那一块）：
//
//   · `List`（整屏占位；`.insetGrouped` 在 macOS 还不可用）
//   · `Picker(.segmented)` / `Picker(.inline)`
//   · 系统 `Stepper(value:in:)`（右侧步进块是黄底占位）
//   · `ProgressView(value:total:)`（整条变黄底占位条）
//   · `TextField` / `DatePicker` 的原生宿主部分（AppTextField 的 bareInput 是纯 SwiftUI 层）
//
// 给渲染不出来的控件挂基线 = 挂一张改了也不会红的假网（仓库铁律「不许给
// 渲染不出来的控件挂基线」）。所以这三张 sheet 的选择面用：
//   · `AppInsetGroupedSection` / `AppInsetGroupedRow` 分组行；
//   · 单选行右侧自绘 `Image(systemName: "checkmark")` 表示选中（不用 Picker）；
//   · `AppTextField` / `AppTextField.bareInput` 输入、`AppButton` 保存/取消。
// **不得**把 `List` / `Picker` / 系统 `Stepper` / `ProgressView` 加回来
// （`SendParcelStructureTests` 有反断言）。
//
// 可渲染的既有原语：`LabeledContent`、`AppInsetGroupedSection/Row`、`AppStepper`、
// `AppStepBar`、`AppButton`、`AppTextField`。

import SwiftUI
import OnwayUIKit
import Foundation

// MARK: - T763 · Size sheet

/// Size 选择 sheet：S / M / L / XL 单选行 + 选中 XL 时展开自定义三维三格。
///
/// 编辑副本 + Save 写回 / Cancel 丢弃（与 T745 备注 sheet 同语义）。
/// 不用系统 `List` / `Picker`（ImageRenderer 黄条）——单选行是
/// `AppInsetGroupedRow` + 自绘 checkmark。
struct SendParcelSizeSheet: View {

    private let onDone: (ParcelSizePreset, ParcelDimensions) -> Void
    private let onCancel: () -> Void

    @State private var presetDraft: ParcelSizePreset?
    @State private var lengthDraft: String
    @State private var widthDraft: String
    @State private var heightDraft: String
    /// 点过 Save 才显示「必填」这类空值错误（填了非法值则即时显示）。
    @State private var didAttemptSave = false

    init(
        initialPreset: ParcelSizePreset?,
        initialDimensions: ParcelDimensions,
        onDone: @escaping (ParcelSizePreset, ParcelDimensions) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onDone = onDone
        self.onCancel = onCancel
        _presetDraft = State(initialValue: initialPreset)
        _lengthDraft = State(initialValue: initialDimensions.length)
        _widthDraft = State(initialValue: initialDimensions.width)
        _heightDraft = State(initialValue: initialDimensions.height)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppInsetGroupedSection {
                ForEach(Array(ParcelSizePreset.allCases.enumerated()), id: \.element) { index, item in
                    AppInsetGroupedRow(isFirst: index == 0) {
                        presetRow(item)
                    }
                }
                if presetDraft == .extraLarge {
                    AppInsetGroupedRow {
                        customDimensionsFields
                    }
                }
            }

            AppButton(L10n.text("send.contact.save"), style: .primary, isEnabled: presetDraft != nil) {
                tapSave()
            }
            AppButton(L10n.text("send.parcel.note.cancel"), style: .secondary) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 单选行

    private func presetRow(_ item: ParcelSizePreset) -> some View {
        Button {
            presetDraft = item
            if let dims = item.dimensions {
                lengthDraft = dims.length
                widthDraft = dims.width
                heightDraft = dims.height
            }
        } label: {
            HStack(spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(item.shortLabel)
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.textPrimary)
                    Text(L10n.text(item.captionKey))
                        .font(AppFont.captionSmall)
                        .foregroundStyle(AppColor.textSecondary)
                }
                Spacer(minLength: AppSpacing.sm)
                if presetDraft == item {
                    Image(systemName: "checkmark")
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.primary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(presetDraft == item ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: XL 自定义三维三格

    private var customDimensionsFields: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.sm) {
                dimensionField(
                    text: $lengthDraft,
                    label: SendParcelCopy.lengthLabel,
                    errorMessage: dimensionFieldError(lengthDraft, label: SendParcelCopy.lengthLabel)
                )
                dimensionField(
                    text: $widthDraft,
                    label: SendParcelCopy.widthLabel,
                    errorMessage: dimensionFieldError(widthDraft, label: SendParcelCopy.widthLabel)
                )
                dimensionField(
                    text: $heightDraft,
                    label: SendParcelCopy.heightLabel,
                    errorMessage: dimensionFieldError(heightDraft, label: SendParcelCopy.heightLabel)
                )
            }

            let messages = [
                dimensionFieldError(lengthDraft, label: SendParcelCopy.lengthLabel),
                dimensionFieldError(widthDraft, label: SendParcelCopy.widthLabel),
                dimensionFieldError(heightDraft, label: SendParcelCopy.heightLabel),
            ].compactMap { $0 }
            if !messages.isEmpty {
                Text(messages.joined(separator: " · "))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dimensionField(
        text: Binding<String>,
        label: String,
        errorMessage: String?
    ) -> some View {
        HStack(spacing: AppSpacing.xs) {
            AppTextField.bareInput(
                kind: .decimal,
                text: text,
                placeholder: label,
                errorMessage: errorMessage,
                horizontalPadding: 8
            )
            .monospacedDigit()
            .accessibilityLabel(label)

            Text(L10n.text("send.parcel.unit.cm"))
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    /// 单格错误：填了非法 → 即时红；空着 → 点过 Save 之后才报必填。
    private func dimensionFieldError(_ raw: String, label: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            guard didAttemptSave else { return nil }
        }
        guard let error = ParcelValidation.dimensionError(raw, label: label) else { return nil }
        return FieldErrorText.text(for: error)
    }

    // MARK: Save

    private func tapSave() {
        guard let presetDraft else { return }
        if presetDraft == .extraLarge {
            // 三格必须各自合法（空串在 dimensionError 里也是 .required → 不放行）。
            let dimsOk = ParcelValidation.dimensionError(lengthDraft, label: SendParcelCopy.lengthLabel) == nil
                && ParcelValidation.dimensionError(widthDraft, label: SendParcelCopy.widthLabel) == nil
                && ParcelValidation.dimensionError(heightDraft, label: SendParcelCopy.heightLabel) == nil
            if !dimsOk { didAttemptSave = true; return }
            onDone(presetDraft, ParcelDimensions(length: lengthDraft, width: widthDraft, height: heightDraft))
            return
        }
        guard let dims = presetDraft.dimensions else { return }
        onDone(presetDraft, ParcelDimensions(length: dims.length, width: dims.width, height: dims.height))
    }
}

// MARK: - T763 · Item type sheet

/// Item type 选择 sheet：documents / parcel / fragile / box / other 单选行；
/// 选中 Other 时同一 sheet 内展开品名输入（必填，错误就地显示）。
struct SendParcelItemTypeSheet: View {

    private let onDone: (ParcelKind, String) -> Void
    private let onCancel: () -> Void

    @State private var kindDraft: ParcelKind
    @State private var nameDraft: String
    @State private var didAttemptSave = false

    /// 选项顺序沿用 T732 定稿（documents / parcel / fragile / box / other）——
    /// 原来是 `AppParcelOptions.kindOrder` 的 Sender 专用覆盖值；kindOrder 删了，顺序搬这里。
    static let optionOrder: [ParcelKind] = [.documents, .parcel, .fragile, .box, .other]

    init(
        initialKind: ParcelKind,
        initialName: String,
        onDone: @escaping (ParcelKind, String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onDone = onDone
        self.onCancel = onCancel
        _kindDraft = State(initialValue: initialKind)
        _nameDraft = State(initialValue: initialName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppInsetGroupedSection {
                ForEach(Array(Self.optionOrder.enumerated()), id: \.element) { index, item in
                    AppInsetGroupedRow(isFirst: index == 0) {
                        kindRow(item)
                    }
                }
                if kindDraft == .other {
                    AppInsetGroupedRow {
                        otherNameField
                    }
                }
            }

            AppButton(L10n.text("send.contact.save"), style: .primary) {
                tapSave()
            }
            AppButton(L10n.text("send.parcel.note.cancel"), style: .secondary) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func kindRow(_ item: ParcelKind) -> some View {
        Button {
            kindDraft = item
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Text(L10n.text(item.titleKey))
                    .foregroundStyle(AppColor.textPrimary)
                Spacer(minLength: AppSpacing.sm)
                if kindDraft == item {
                    Image(systemName: "checkmark")
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.primary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(kindDraft == item ? [.isButton, .isSelected] : .isButton)
    }

    private var otherNameField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            AppTextField(
                label: L10n.text("send.parcel.otherName.label"),
                text: $nameDraft,
                kind: .plain,
                placeholder: L10n.text("send.parcel.otherName.placeholder")
            )
            if didAttemptSave, otherNameInvalid {
                Text(SendParcelCopy.otherNameRequired)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var otherNameInvalid: Bool {
        ParcelValidation.otherNameError(nameDraft, kind: kindDraft) != nil
    }

    private func tapSave() {
        if otherNameInvalid {
            didAttemptSave = true
            return
        }
        onDone(kindDraft, nameDraft)
    }
}

// MARK: - T763 · Weight sheet

/// Weight 选择 sheet：5 个预设行 + Custom 行（选中展开数值输入 + kg）。
struct SendParcelWeightSheet: View {

    /// 选中项：预设档之一，或自定义（nil 预设）。`nil` = 还没选（weight 为空时）。
    enum Selection: Equatable {
        case preset(ParcelWeightPreset)
        case custom
    }

    private let onDone: (String, ParcelWeightPreset?) -> Void
    private let onCancel: () -> Void

    @State private var selection: Selection?
    @State private var textDraft: String
    @State private var didAttemptSave = false

    init(
        initialWeight: String,
        initialPreset: ParcelWeightPreset?,
        onDone: @escaping (String, ParcelWeightPreset?) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onDone = onDone
        self.onCancel = onCancel
        _textDraft = State(initialValue: initialWeight)
        if let initialPreset {
            _selection = State(initialValue: .preset(initialPreset))
        } else if !initialWeight.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            _selection = State(initialValue: .custom)
        } else {
            _selection = State(initialValue: nil)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppInsetGroupedSection {
                ForEach(Array(ParcelWeightPreset.allCases.enumerated()), id: \.element) { index, item in
                    AppInsetGroupedRow(isFirst: index == 0) {
                        optionRow(
                            title: L10n.text(item.titleKey),
                            isSelected: selection == .preset(item)
                        ) {
                            selection = .preset(item)
                            textDraft = item.kilogramsText
                        }
                    }
                }
                AppInsetGroupedRow {
                    optionRow(
                        title: L10n.text("send.parcel.weight.custom"),
                        isSelected: selection == .custom
                    ) {
                        selection = .custom
                    }
                }
                if selection == .custom {
                    AppInsetGroupedRow {
                        customWeightField
                    }
                }
            }

            AppButton(L10n.text("send.contact.save"), style: .primary, isEnabled: selection != nil) {
                tapSave()
            }
            AppButton(L10n.text("send.parcel.note.cancel"), style: .secondary) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func optionRow(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Text(title)
                    .foregroundStyle(AppColor.textPrimary)
                Spacer(minLength: AppSpacing.sm)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.primary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var customWeightField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.xs) {
                AppTextField.bareInput(
                    kind: .decimal,
                    text: $textDraft,
                    placeholder: L10n.text("send.parcel.weight.custom.placeholder"),
                    errorMessage: weightFieldError,
                    horizontalPadding: 8
                )
                .monospacedDigit()
                .accessibilityLabel(L10n.text("send.parcel.weight.label"))

                Text(L10n.text("send.parcel.unit.kg"))
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
            }

            if let weightFieldError {
                Text(weightFieldError)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(L10n.text("send.parcel.weight.custom.help"))
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 自定义重量错误：填了非法 → 即时红；空着 → 点过 Save 之后才报必填。
    private var weightFieldError: String? {
        let trimmed = textDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            guard didAttemptSave else { return nil }
        }
        guard let error = ParcelValidation.weightError(textDraft) else { return nil }
        return FieldErrorText.text(for: error)
    }

    private func tapSave() {
        switch selection {
        case .preset(let item):
            onDone(item.kilogramsText, item)
        case .custom:
            // 直接用校验函数判定（`weightFieldError` 被 didAttemptSave 门控，空值首点时是 nil）。
            if ParcelValidation.weightError(textDraft) != nil { didAttemptSave = true; return }
            onDone(textDraft.trimmingCharacters(in: .whitespacesAndNewlines), nil)
        case nil:
            didAttemptSave = true
        }
    }
}
