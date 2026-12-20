import SwiftUI

/// 备注弹层全部可见文案。
public struct AppNoteSheetCopy: Sendable {
    public var subtitle: String
    public var fieldLabel: String
    public var placeholder: String
    public var tooLongText: String
    public var saveTitle: String
    public var cancelTitle: String

    public init(
        subtitle: String,
        fieldLabel: String,
        placeholder: String,
        tooLongText: String,
        saveTitle: String,
        cancelTitle: String
    ) {
        self.subtitle = subtitle
        self.fieldLabel = fieldLabel
        self.placeholder = placeholder
        self.tooLongText = tooLongText
        self.saveTitle = saveTitle
        self.cancelTitle = cancelTitle
    }
}

/// 备注弹层内容（`AppSheet` 的内容体）。
public struct AppNoteSheet: View {

    /// 备注上限（与后端 `otherNote` 同口径）。
    public static let maxLength = 500

    private let copy: AppNoteSheetCopy
    @Binding private var note: String
    private let onSave: () -> Void
    private let onCancel: () -> Void
    private let glass: Bool

    public init(
        copy: AppNoteSheetCopy,
        note: Binding<String>,
        onSave: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        glass: Bool = false
    ) {
        self.copy = copy
        self._note = note
        self.onSave = onSave
        self.onCancel = onCancel
        self.glass = glass
    }

    private var trimmed: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isTooLong: Bool { trimmed.count > Self.maxLength }

    private var canSave: Bool { !isTooLong }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            Text(copy.subtitle)
                .font(glass ? AppGlassType.t15.font : AppFont.body)
                .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            // T1018（用户指令）：备注框改用与其它页面（23 联系信息、自定义容量、地址编辑…）
            // 完全一样的玻璃输入槽 —— `glass: true` 走 `glassBody`（t13 标签 + ObservableField +
            // `AppGlassFieldBackground`：聚焦时外框发亮），并去掉旧的 `.roundedBorder` 原生描边。
            // 超长错误由 `errorMessage` 统一渲染（AppTextField 的玻璃错误行带警告图标），
            // 不再另写一份 `Text(copy.tooLongText)`，避免双错误行。
            AppTextField(
                label: copy.fieldLabel,
                text: $note,
                kind: .plain,
                placeholder: copy.placeholder,
                glass: glass,
                errorMessage: isTooLong ? copy.tooLongText : nil
            )

            // 按钮与页内其它玻璃按钮同档：玻璃弹层里传 `glass: true`（非玻璃调用保持旧外观）。
            AppButton(copy.saveTitle, style: .primary, isEnabled: canSave, glass: glass) {
                onSave()
            }

            AppButton(copy.cancelTitle, style: .secondary, glass: glass) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
