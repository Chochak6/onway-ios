import SwiftUI

public struct SectionHeader: View {

    private let title: String
    private let trailingText: String?
    private let trailingAction: (() -> Void)?
    private let glass: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ title: String,
        trailingText: String? = nil,
        trailingAction: (() -> Void)? = nil,
        glass: Bool = false
    ) {
        self.title = title
        self.trailingText = trailingText
        self.trailingAction = trailingAction
        self.glass = glass
    }

    public var body: some View {
        Group {
            if shouldStackTrailing {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    titleText
                    trailingView
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    titleText
                    Spacer(minLength: AppSpacing.sm)
                    trailingView
                }
            }
        }
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 组成部分

    private var titleText: some View {
        Text(title)
            .font(glass ? AppGlassType.t22.font : AppFont.title)
            .foregroundStyle(glass ? AppGlassColor.ink : AppColor.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var trailingView: some View {
        if let trailingText {
            if let trailingAction {
                Button(action: trailingAction) {
                    trailingLabel(trailingText)
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle().inset(by: -14))
                .accessibilityAddTraits(.isButton)
            } else {
                trailingLabel(trailingText)
            }
        }
    }

    private func trailingLabel(_ text: String) -> some View {
        Text(text)
            .font(glass ? AppGlassType.t15.font : AppFont.subheadline)
            .foregroundStyle(
                glass
                    ? (trailingAction != nil ? AppGlassColor.teal : AppGlassColor.ink2)
                    : (trailingAction != nil ? AppColor.primary : AppColor.textSecondary)
            )
            .lineLimit(shouldStackTrailing ? nil : 1)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var shouldStackTrailing: Bool {
        trailingText != nil && dynamicTypeSize >= .accessibility1
    }
}

// MARK: - Previews

#Preview("Title only") {
    SectionHeader("Order information")
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

#Preview("With trailing") {
    SectionHeader("Order information", trailingText: "MY-2026-0627-1842")
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

#Preview("With trailing · dark") {
    SectionHeader("Order information", trailingText: "MY-2026-0627-1842")
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .background(AppColor.background)
        .preferredColorScheme(.dark)
}

#Preview("With trailing · AX3 stacked") {
    SectionHeader("Order information", trailingText: "MY-2026-0627-1842")
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .background(AppColor.background)
        .environment(\.dynamicTypeSize, .accessibility3)
}
