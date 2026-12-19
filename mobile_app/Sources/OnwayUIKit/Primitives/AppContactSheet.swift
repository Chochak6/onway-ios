// OnwayUIKit —— 业务组件：联系人弹层内容（T802，原生化重塑 ③）
//
// ## 从哪来
//
// 原来它是 `HomeView.swift` 里的 `private struct HomeContactSheet` —— 页面自己造的联系人弹层。
// 下沉到 UIKit 后 HomeView 只需一行调用。
//
// ## 原生底座
//
// 壳由调用方的 `AppSheet`（原生 `.sheet` + `NavigationStack` + `.toolbar`）承担；
// 内容用 `AppTextField`（原生 TextField 基座）+ `AppButton`（原生 Button 基座）组装。
// 本原语只多三件原生没有的领域规则：
//   1. 两栏（Full name* / Phone number*）去空白后均非空才可点 Save；
//   2. 预填值由调用方传入（编辑既有联系人时直接带出来），内部用 @State 持有编辑副本；
//   3. Save 回传 trim 后的 (name, phone)，由调用方写回地址卡。
//
// 文案仍由调用方注入（`AppContactSheetCopy`）：组件不认页面文案命名空间。
//
// T869（玻璃重设计 02b）：加 **additive** `glass: Bool = false`。
//   · 默认 `false` = 旧外观（AppFont/AppColor），**一字未改** → 旧基线 0 漂移；
//   · `true` = 玻璃档：副标题 `t15/ink2`，结构/控件/校验不变。

import SwiftUI

/// 联系人弹层全部可见文案。
public struct AppContactSheetCopy: Sendable {
    public var subtitle: String
    public var nameLabel: String
    public var namePlaceholder: String
    public var phoneLabel: String
    public var phonePlaceholder: String
    public var saveTitle: String

    public init(
        subtitle: String,
        nameLabel: String,
        namePlaceholder: String,
        phoneLabel: String,
        phonePlaceholder: String,
        saveTitle: String
    ) {
        self.subtitle = subtitle
        self.nameLabel = nameLabel
        self.namePlaceholder = namePlaceholder
        self.phoneLabel = phoneLabel
        self.phonePlaceholder = phonePlaceholder
        self.saveTitle = saveTitle
    }
}

/// 联系人弹层内容（`AppSheet` 的内容体）。
///
/// 结构：副标题 → Full name* → Phone number* → Save（主）。
/// **不自造弹窗壳** —— 壳由调用方的 `AppSheet` 挂。
public struct AppContactSheet: View {

    private let copy: AppContactSheetCopy
    private let onSave: (String, String) -> Void
    /// T869：玻璃档（默认 `false` 零漂移）。
    private let glass: Bool

    @State private var name: String
    @State private var phone: String

    /// - Parameters:
    ///   - copy: 全部可见文案（调用方注入）。
    ///   - initialName: 预填姓名（编辑既有联系人时带出来）。
    ///   - initialPhone: 预填电话。
    ///   - onSave: 点 Save 回传 **trim 后** 的 (name, phone)；由调用方写回地址卡并关 sheet。
    public init(
        copy: AppContactSheetCopy,
        initialName: String = "",
        initialPhone: String = "",
        onSave: @escaping (String, String) -> Void,
        glass: Bool = false
    ) {
        self.copy = copy
        self.onSave = onSave
        self.glass = glass
        _name = State(initialValue: initialName)
        _phone = State(initialValue: initialPhone)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedPhone: String {
        phone.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !trimmedPhone.isEmpty
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            Text(copy.subtitle)
                .font(glass ? AppGlassType.t15.font : AppFont.body)
                .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            AppTextField(
                label: "\(copy.nameLabel) *",
                text: $name,
                kind: .plain,
                placeholder: copy.namePlaceholder
            )
            .textFieldStyle(.roundedBorder)

            AppTextField(
                label: "\(copy.phoneLabel) *",
                text: $phone,
                kind: .plain,
                placeholder: copy.phonePlaceholder
            )
            .textFieldStyle(.roundedBorder)

            AppButton(copy.saveTitle, style: .primary, isEnabled: canSave) {
                onSave(trimmedName, trimmedPhone)
            }
            .padding(.top, AppSpacing.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
