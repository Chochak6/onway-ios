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

    /// 单条骨架的最小高度（T460）。`nil` = 用组件自身的自然高度。
    ///
    /// 为什么需要这个参数：骨架要「与真实卡片同高」，否则加载完成的那一刻
    /// 列表整体拔高，用户看到的是内容往下跳 —— 那正是本卡要避免的。
    /// 但「真实卡片多高」是**调用方**才知道的事（这一页的候选卡 vs
    /// 首页的订单卡高度完全不同），组件自己猜不出来。
    /// 所以由调用方给出目标高度，组件负责把每条撑到那么高。
    ///
    /// 默认 `nil` 保持既有形态不变：`HomeContent_loading`、
    /// `VehicleSpecCard_loading`、`CandidateCard_loading` 三张既有基线
    /// 都用默认值，不因本参数而漂。
    private let skeletonRowHeight: CGFloat?

    /// 骨架是否做呼吸动画（T460）。**默认 `false`。**
    ///
    /// ⚠️ 为什么默认关、由调用方显式打开：
    /// 快照基线是在**托管视图**里渲染的（`NSHostingView`），
    /// `onAppear` 会真的触发，于是 `repeatForever` 的动画跑起来，
    /// 基线就拍到**中间某一帧** —— 实测 `LoadingIndicator_skeleton`
    /// 差异 0.6963（远超 0.005 容差），`LoadingIndicator_all_dark` 同因。
    ///
    /// 两条路：重录那两张基线（等于承认「骨架默认会动」），
    /// 或者让动画 opt-in（默认静态，谁要谁开）。选后者：
    ///   · 既有 3 张骨架基线**一个像素都不动**
    ///   · 需要动画的页面（本卡的匹配页）传 `true`，能力完整交付
    ///   · 「默认静态」对基线、对预览、对截图都更可预测
    private let skeletonAnimates: Bool

    /// 系统「减弱动态效果」开关（T460）。
    ///
    /// 开启时骨架完全静态：不做呼吸、不重复动画。
    /// 读环境而不是加参数 —— 这是系统级偏好，不该逐页传。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 呼吸动画的驱动位（T460）。`onAppear` 置 true 触发第一轮，
    /// 之后 `repeatForever` 自持。reduceMotion 开启时永不置位。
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
        // 微光/呼吸动画（T460）：只调 opacity，不动布局、不重绘形状。
        //
        // 为什么是 opacity 而不是自绘渐变扫光：扫光要 Canvas 或
        // mask + 位移，属「自绘组件」，用户明确否掉。opacity 呼吸是
        // SwiftUI 原生且对骨架这种无内容占位最合适：它表达「还在等」，
        // 不假装内容是逐条到达。
        //
        // 三个开关共同决定动不动（见各属性注释）：
        //   · `skeletonAnimates` —— 调用方要不要动画（默认 false）
        //   · `reduceMotion`      —— 系统是否要求减弱动效（优先级更高）
        // 两者都满足才动；任一为假就是完全静态的骨架。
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

    /// 到底动没动。`isPulsing` 是动画的相，这里额外把「要不要动」收成一处，
    /// 免得 `.opacity` / `.animation` / `.onAppear` 三处各判一遍、
    /// 判漏一处就变成「值在跳但没动画」这种半动状态。
    ///
    /// ⚠️ reduceMotion 在开关打开时**必须**压过调用方的意愿：
    /// 前庭功能敏感的用户在系统里关掉动效，是明确要求停止，
    /// 不能因为某个页面想要呼吸就绕过这个设置。
    private var isAnimating: Bool {
        skeletonAnimates && !reduceMotion && isPulsing
    }

    /// 呼吸的「暗」那一端。从 1.0 往复到 0.55：
    /// 再暗会让 outline 色块在浅底上几乎看不见，用户会以为骨架没渲染出来。
    private static let skeletonDimOpacity: Double = 0.55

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
        // 撑到调用方要求的高度（T460）。`minHeight` 而不是固定 `height`：
        // 大字号下骨架内容本身可能已经超过目标高度，硬设 height 会裁切。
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
