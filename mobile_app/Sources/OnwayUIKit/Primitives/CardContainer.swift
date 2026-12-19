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
//
// T869（玻璃重设计 ②b）：加 **additive** 的玻璃档 —— `glass: AppGlassLevel?`。
//   · `nil`（默认）= 上面这套 v2.0 实心外观，**一字未改** → 旧页面 / 旧快照零漂移；
//   · `.glass` / `.glassStrong` = T857 的毛玻璃卡（圆角 28 `AppGlassRadius.card`、
//     1pt `glassBorder` 白描边 + 顶边内高光 + 浅色轻投影），颜色/半径全部来自 AppGlass*。
//   对照设计组件板 `components/07-cards.png`（glass 卡 / strong 浮层面板）。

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
    /// T869：`nil` = 旧实心外观（默认）；非 nil = 玻璃层级（`.glass` 通用卡 / `.glassStrong` 强调卡）。
    private let glass: AppGlassLevel?
    private let content: Content

    /// - Parameters:
    ///   - padding: 内边距档位，默认 `.standard`
    ///   - isInteractive: 卡片整体是否可点。true 时加按压反馈与按钮无障碍特征
    ///   - showsOutline: 是否加 1pt 描边。规格：仅当卡片底色与页面底色接近时用
    ///   - glass: T869 玻璃层级。默认 `nil` = 旧外观不变；传 `.glass` / `.glassStrong` 走毛玻璃卡
    ///     （玻璃档自带 1pt `glassBorder` 描边与内高光，不再使用 `showsOutline`）
    ///   - content: 卡片内容
    public init(
        padding: Padding = .standard,
        isInteractive: Bool = false,
        showsOutline: Bool = false,
        glass: AppGlassLevel? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.isInteractive = isInteractive
        self.showsOutline = showsOutline
        self.glass = glass
        self.content = content()
    }

    public var body: some View {
        if let glass {
            glassBody(glass)
        } else {
            classicBody
        }
    }

    // MARK: - T869 玻璃卡（additive）

    /// 毛玻璃卡：内边距档位照旧，圆角 28（`AppGlassRadius.card`），表面完全由 T857 `glassSurface` 画
    /// （半透明渐变填充 + 1pt 白玻璃描边 + 顶边内高光 + 轻投影，深浅自动跟随）。
    private func glassBody(_ level: AppGlassLevel) -> some View {
        content
            .padding(padding.value)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(level, radius: AppGlassRadius.card, showsOutline: true)
            // 可点卡片合并为一个朗读单元，VoiceOver 不会逐个念内部碎片（与旧档同口径）
            .accessibilityElement(children: isInteractive ? .combine : .contain)
    }

    // MARK: - 旧外观（默认路径，一字未改）

    private var classicBody: some View {
        content
            .padding(padding.value)
            .frame(maxWidth: .infinity, alignment: .leading)
            // 卡片底：v2.0 起是**不透明 surface + 发丝描边**，不再是玻璃。
            //
            // 旧注释（已失效，留此备查）：这里原是 Liquid Glass 背景层，
            // 靠「页面必须铺 AppBackdrop」「玻璃只能作用在背景层」两条约束兜着。
            // 现在不需要那两条了 —— 实心底不采样背后，纯白底上也不会退化。
            .background(AppColor.surface)
            .overlay {
                // HTML v3：0.5pt 发丝描边（原 1pt glassHairline 已按规格收细）。
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(AppColor.glassHairline, lineWidth: 0.5)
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

// MARK: - 关于「玻璃」的一段历史（v2.0 起不再适用）
//
// 这里原有一个 `GlassCardSurface`：iOS 26+ 用 `glassEffect`，17–25 退回
// `material`，macOS 快照宿主单独钉在 `material`。
//
// **v2.0 全部删掉了。** 原因见 `CardContainer.body` 里那段 —— 用户报
// 「玻璃感太重，影响查看效率」，而玻璃是折射、不是半透明，对扫读列表是直接
// 的效率损失。现在是全平台统一的不透明底色 + 发丝描边，没有分支，
// 也就没有「三条分支不要顺手合并」这种警告存在的必要了。
//
// 那段警告当年确实重要（合并分支会让 CI 升 macOS 时 81 张基线整批变红），
// 现在的前提消失了：不再有平台/版本分支，快照宿主与真机走同一条路径。
