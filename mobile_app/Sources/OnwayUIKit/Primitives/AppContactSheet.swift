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
public struct AppContactSheet: View {

    private let copy: AppContactSheetCopy
    private let onSave: (String, String) -> Void
    private let glass: Bool

    @State private var name: String
    @State private var phone: String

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
