// OnwayUIKit —— 基础原语：卡片外壳
//
// 规格来源：COMPONENTS.md §2.6（CardContainer）
//
// 全项目**唯一**的卡片外壳。CandidateCard / OrderCard / VehicleSpecCard 都必须套它，
// 不允许各画一套 `.background + .clipShape`——否则圆角与内边距会逐页漂移，
// 这正是用户说的「不要每个模块重新组一套 UI」。
//
// 五态（规格 §2.6.4）：
// - default   底 surface + 圆角 Radius.card
// - loading   N/A —— 加载中由内部骨架屏承担，容器本身不变
// - disabled  N/A —— 容器无交互态，可点性由 isInteractive 表达
// - error     N/A —— 错误由内容区显示，容器不变
// - empty     N/A —— 空态用 EmptyStateView 替换整个容器
//
// 深色：底 surface(深)，**不加阴影**（iOS 深色不用阴影，靠内边距与文字层级区分）。

import SwiftUI

public struct CardContainer<Content: View>: View {

    /// 内边距档位。规格 §2.6.2 只给两档，不允许调用方传裸 CGFloat。
    public enum Padding {
        /// 16pt —— 标准卡片
        case standard
        /// 12pt —— 紧凑卡片（列表内嵌、信息密度高的场景）
        case compact

        var value: CGFloat {
            switch self {
            case .standard: return AppSpacing.cardPadding
            case .compact:  return AppSpacing.md
            }
        }
    }

    private let padding: Padding
    private let isInteractive: Bool
    private let showsOutline: Bool
    private let content: Content

    /// - Parameters:
    ///   - padding: 内边距档位，默认 `.standard`
    ///   - isInteractive: 卡片整体是否可点。true 时加按压反馈与按钮无障碍特征
    ///   - showsOutline: 是否加 1pt 描边。规格：仅当卡片底色与页面底色接近时用
    ///   - content: 卡片内容
    public init(
        padding: Padding = .standard,
        isInteractive: Bool = false,
        showsOutline: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.isInteractive = isInteractive
        self.showsOutline = showsOutline
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding.value)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Liquid Glass：iOS 26 的原生材质，不是半透明白底。
            //
            // 两条硬约束（都是踩过的坑）：
            // 1. 页面必须铺 AppBackdrop。玻璃是折射，纯白底上会退化成白圆角矩形。
            // 2. 玻璃只能作用在**背景层**。直接对整块内容用 glassEffect 会把
            //    卡内的高对比填充（黑色主按钮、深色胶囊）一起冲淡成灰，
            //    看起来像全部禁用。
            .background {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(.clear)
                    .modifier(GlassCardSurface())
            }
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
            .overlay {
                if showsOutline {
                    RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                        .stroke(AppColor.outline, lineWidth: 1)
                }
            }
            // 可点卡片合并为一个朗读单元，VoiceOver 不会逐个念内部碎片
            .accessibilityElement(children: isInteractive ? .combine : .contain)
    }
}

// MARK: - Previews
//
// 规格 §2.6.8 基线清单：standard / compact / standard_dark / standard_ax3

#Preview("Standard") {
    CardContainer {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("Small Cargo · Express").font(AppFont.subheadline)
            Text("卡片内容由内容撑开，禁止 frame(height:)").font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
        }
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Compact") {
    CardContainer(padding: .compact, showsOutline: true) {
        Text("紧凑内边距 12pt").font(AppFont.body)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Dark") {
    CardContainer {
        Text("深色不加阴影").font(AppFont.body)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3") {
    CardContainer {
        Text("AX3 下高度由内容撑开，内边距不变").font(AppFont.body)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

// MARK: - 玻璃底
//
// 三条分支，**不要顺手合并**。下面这段说明比代码本身重要。
//
// 一、`#if os(iOS)` 是**平台**判断，不是版本判断。它有两个作用，第二个从没被写下来过：
//
//   1. 真机上 iOS 26 用原生 Liquid Glass，更早的版本退回 material。
//   2. **把 macOS 快照宿主永久钉在 material 上。**
//      注意 `glassEffect` 在 macOS 26 SDK 里**同样存在**，所以技术上完全可以把
//      `#if os(iOS)` + `#available` 合并成 `#available(iOS 26.0, macOS 26.0, *)`。
//      **千万别这么改。** 合并之后快照测试（跑在 macOS 宿主上）会渲染真玻璃，
//      而 CI 宿主升级 macOS 的那天，81 张快照基线会**整批变红**——并且看起来
//      像「有人改了代码」，排查成本极高。现在这个 `#else` 把 macOS 钉死在 material，
//      快照基线就不随宿主 OS 漂移。
//
// 二、iOS 17–25 的回退分支**刻意与 macOS 分支不同**：它多了 1pt 发丝描边。
//     原因：`material` 是均匀半透明，**没有玻璃的边缘高光**，浅色下卡片与背景
//     几乎分不出来（实测内部亮度差只有 4.4/255，边界只比背景暗 4.8）。
//     加描边后边界比背景暗 25.4，内部对比保持不变——见 AppColor.glassHairline
//     注释里的实测数据。macOS 那支**不加**描边，是为了不动现有基线：
//     快照宿主只需要稳定，真实用户看到的是 iOS 那支。

private struct GlassCardSurface: ViewModifier {

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
    }

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: AppRadius.card))
        } else {
            // 描边用 strokeBorder 而不是 stroke：stroke 画在边界正中，
            // 外侧一半会被 CardContainer 外层的 clipShape 裁掉，看起来只剩 0.5pt。
            content
                .background(.regularMaterial)
                .overlay {
                    shape.strokeBorder(AppColor.glassHairline, lineWidth: 1)
                }
        }
        #else
        // macOS 快照宿主：保持原样。改动这里等于改 81 张基线的渲染基准。
        content
            .background(.regularMaterial)
            .clipShape(shape)
        #endif
    }
}
