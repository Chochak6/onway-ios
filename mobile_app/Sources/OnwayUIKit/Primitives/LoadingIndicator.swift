import SwiftUI

public struct LoadingIndicator: View {

    /// 形态。规格 §2.10.2 的三个 style。
    public enum Style {
        /// 按钮内的小转圈
        case inline
        /// 页面中央的转圈 + 可选说明
        case centered
        /// 列表骨架屏（5 条卡片轮廓），**不是居中转圈**（规格 §2.7.4 明确反对）
        case skeleton
    }

    private let style: Style
    private let label: String?

    private let skeletonRows: Int

    private let skeletonRowHeight: CGFloat?

    private let skeletonAnimates: Bool

    /// 系统「减弱动态效果」开关（T460）。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 呼吸动画的驱动位（T460）。`onAppear` 置 true 触发第一轮，
    @State private var isPulsing = false

    public init(
        style: Style,
        label: String? = nil,
        skeletonRows: Int = 5,
        skeletonRowHeight: CGFloat? = nil,
        skeletonAnimates: Bool = false
    ) {
        self.style = style
        self.label = label
        self.skeletonRows = skeletonRows
        self.skeletonRowHeight = skeletonRowHeight
        self.skeletonAnimates = skeletonAnimates
    }

    public var body: some View {
        switch style {
        case .inline:
            inlineBody
        case .centered:
            centeredBody
        case .skeleton:
            skeletonBody
        }
    }

    // MARK: - 形态

    private var inlineBody: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .controlSize(.small)
            .tint(AppColor.primary)
            .accessibilityLabel(label ?? L10n.text("common.loading"))
    }

    private var centeredBody: some View {
        VStack(spacing: AppSpacing.md) {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppColor.primary)
                .accessibilityHidden(true)

            if let label {
                Text(label)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(AppSpacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label ?? L10n.text("common.loading"))
    }

    private var skeletonBody: some View {
        VStack(spacing: AppSpacing.sm) {
            ForEach(0..<skeletonRows, id: \.self) { _ in
                skeletonRow
            }
        }
        .opacity(isAnimating ? Self.skeletonDimOpacity : 1.0)
        .animation(
            isAnimating
                ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true)
                : nil,
            value: isPulsing
        )
        .onAppear {
            guard isAnimating else { return }
            isPulsing = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("a11y.list.loading"))
    }

    private var isAnimating: Bool {
        skeletonAnimates && !reduceMotion && isPulsing
    }

    private static let skeletonDimOpacity: Double = 0.55

    private var skeletonRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                Circle()
                    .fill(AppColor.outline)
                    .frame(width: AppSpacing.xl, height: AppSpacing.xl)
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    bar(width: skeletonBarWidth, height: AppSpacing.sm)
                    bar(width: skeletonBarWidth * 0.6, height: AppSpacing.xs)
                }
                Spacer(minLength: 0)
                bar(width: AppSpacing.xxl, height: AppSpacing.sm)
            }
            bar(width: skeletonBarWidth * 1.2, height: AppSpacing.xs)
        }
        .padding(AppSpacing.cardPadding)
        .background(AppColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
        .frame(minHeight: skeletonRowHeight)
    }

    private var skeletonBarWidth: CGFloat { AppSpacing.xxl * 2.5 }

    private func bar(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: AppRadius.sm, style: .continuous)
            .fill(AppColor.outline)
            .frame(width: width, height: height)
    }
}

// MARK: - Previews

#Preview("Centered") {
    LoadingIndicator(style: .centered, label: "正在匹配顺路承运方…")
        .background(AppColor.background)
}

#Preview("Inline") {
    AppButton("提交", isLoading: true) {}
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

#Preview("Skeleton") {
    ScrollView {
        LoadingIndicator(style: .skeleton)
            .padding(AppSpacing.pageHorizontal)
    }
    .background(AppColor.background)
}

#Preview("Centered Dark") {
    LoadingIndicator(style: .centered, label: "正在匹配顺路承运方…")
        .background(AppColor.background)
        .preferredColorScheme(.dark)
}

#Preview("Skeleton Dark") {
    ScrollView {
        LoadingIndicator(style: .skeleton)
            .padding(AppSpacing.pageHorizontal)
    }
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}
