// OnwayUIKit —— 业务组件：备注弹层内容（T802，原生化重塑 ③）
//
// ## 从哪来
//
// 原来它是 `SendParcelView.swift` 里的 `private struct SendParcelNoteSheet` —— 页面自己造的弹层。
// 下沉到 UIKit 后 SendParcelView 只需一行调用；将来别处要「备注/自由文本弹层」也能复用。
//
// ## 原生底座
//
// 这不是新造弹窗壳：壳仍由调用方的 `AppSheet`（= 原生 `.sheet` + `NavigationStack` + `.toolbar`）
// 承担，内容用 `AppTextField`（原生 TextField 基座）+ `AppButton`（原生 Button 基座）组装。
// 本原语只多三件「原生没有的领域规则」：
//   1. 上限 500 字（与后端 `otherNote ≤500` 同口径），超限给可读提示、禁 Save；
//   2. Save 前 trim、空串=清空（由调用方在回调里做）；
//   3. Cancel 是次按钮。
//
// 文案仍由调用方注入（`AppNoteSheetCopy`）：组件不认页面文案命名空间，也不改 catalog。
//
// T869（玻璃重设计 02b）：加 **additive** `glass: Bool = false`。
//   · 默认 `false` = 旧外观（AppFont/AppColor），**一字未改** → 旧基线 0 漂移；
//   · `true` = 玻璃档：副标题 `t15/ink2`、超限提示 `t13/danger`，结构/控件不变。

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
///
/// 结构：副标题 → 输入框（`AppTextField`）→（超限时）红字提示 → Save（主）→ Cancel（次）。
/// **不自造弹窗壳** —— 壳由调用方的 `AppSheet` 挂。
public struct AppNoteSheet: View {

    /// 备注上限（与后端 `otherNote` 同口径）。
    public static let maxLength = 500

    private let copy: AppNoteSheetCopy
    @Binding private var note: String
    private let onSave: () -> Void
    private let onCancel: () -> Void
    /// T869：玻璃档（默认 `false` 零漂移）。
    private let glass: Bool

    /// - Parameters:
    ///   - note: 编辑中的文本（草稿，由调用方持有）。
    ///   - onSave: 点 Save；调用方负责 trim/写回/关 sheet。
    ///   - onCancel: 点 Cancel。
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

    /// 超限（trim 后 > 500）。
    private var isTooLong: Bool { trimmed.count > Self.maxLength }

    /// 允许保存。
    private var canSave: Bool { !isTooLong }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            Text(copy.subtitle)
                .font(glass ? AppGlassType.t15.font : AppFont.body)
                .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            AppTextField(
                label: copy.fieldLabel,
                text: $note,
                kind: .plain,
                placeholder: copy.placeholder
            )
            .textFieldStyle(.roundedBorder)

            if isTooLong {
                Text(copy.tooLongText)
                    .font(glass ? AppGlassType.t13.font : AppFont.caption)
                    .foregroundStyle(glass ? AppGlassColor.danger : AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            AppButton(copy.saveTitle, style: .primary, isEnabled: canSave) {
                onSave()
            }

            AppButton(copy.cancelTitle, style: .secondary) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
