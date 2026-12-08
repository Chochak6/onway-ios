// OnwayUIKit —— 基础原语：加载指示
//
// 规格来源：COMPONENTS.md §2.10（LoadingIndicator）
//
// 三种形态：按钮内（inline）、页面中央（centered）、列表骨架（skeleton）。
//
// 五态（规格 §2.10.4）：
// - default  转圈或骨架屏
// - loading  N/A —— 本组件本身就是 loading 态
// - disabled N/A
// - error    N/A —— 超时后由上层切 error 视图
// - empty    N/A
//
// 规格原话：「本组件的五态中四个为 N/A，因为它的存在意义就是表达 loading。
// 这是 N/A 的正当理由，不是偷懒。」——照此实现，不额外造态。
//
// 骨架屏用 outline 色块 + 微光动画；深色下必须用 outline(深)，不能沿用浅色值。

import SwiftUI
import OnwayLocalization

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

    /// 骨架屏条数。规格 §2.7.4：5 条卡片轮廓。
    private let skeletonRows: Int

    public init(style: Style, label: String? = nil, skeletonRows: Int = 5) {
        self.style = style
        self.label = label
        self.skeletonRows = skeletonRows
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("a11y.list.loading"))
    }

    /// 一条骨架轮廓：模拟「左信息 + 右块」的卡片形状。
    private var skeletonRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                // 头像位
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
    }

    private var skeletonBarWidth: CGFloat { AppSpacing.xxl * 2.5 }

    private func bar(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: AppRadius.sm, style: .continuous)
            .fill(AppColor.outline)
            .frame(width: width, height: height)
    }
}

// MARK: - Previews
//
// 规格 §2.10.8 基线清单：centered / inline / skeleton / centered_dark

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
