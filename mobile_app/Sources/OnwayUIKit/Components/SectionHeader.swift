// OnwayUIKit —— 业务组件：分组标题
//
// 规格来源：COMPONENTS.md §3.8（SectionHeader）
//
// 出现在：O1 订单列表分组（Pending / Active / Completed）、B9 详情分块
// （`Order information` + 右侧单号 `MY-2026-0627-1842`，截图 p125）、D1 菜单分组。
//
// ⚠️ 注意 `Completed` 在这里是**分组名**，不是状态。它和 StatusChip 的
// `Delivered` 是两回事：分组名只是列表的分段标签，不进状态枚举（W4 裁定，
// COMPONENTS §4.1）。本组件只接收 title 字符串，不参与状态判断。
//
// 五态：只有 default 适用。loading / disabled / error 一律 N/A（标题无异步、
// 无交互、不是错误）；empty 也是 N/A —— 没有标题就不渲染这个组件，
// 由调用方 `if let` 决定，组件内部不做「空标题占位」。

import SwiftUI

public struct SectionHeader: View {

    private let title: String
    private let trailingText: String?
    /// 右侧文字被点击时执行。`nil` 表示纯文字（旧行为，其它页面在用）。
    ///
    /// 为什么把「有没有动作」做成独立参数，而不是给 `trailingText` 换类型：
    /// 换类型会让**所有**调用方被迫改成成对传参，即使它们只想要一段说明文字。
    /// 加一个独立的可选闭包，旧调用方一个字不用动 —— 这也是「视觉零变化」
    /// 能成立的前提（`trailingText == nil` 与「有文字无动作」两条路径都不进
    /// `Button` 分支）。
    ///
    /// 实测调用面：`trailingText` 目前只有 1 处（`HomeContent:603` 的 See all），
    /// 其余 `SectionHeader` 调用只传 title。**本条原写「4 处」，是错的** ——
    /// 评审核出来后更正（T382）。
    private let trailingAction: (() -> Void)?
    /// T869：玻璃档（默认 `false` = 旧外观零漂移）。`true` 时标题 `t22/ink`、
    /// 右侧文字 `t15`（有动作 `teal` / 纯文字 `ink2`）——设计板 07-cards 的区块标题。
    private let glass: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameters:
    ///   - title: 分组标题
    ///   - trailingText: 右侧辅助文字（如单号）。nil 时只显示标题。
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
                // AX3：左右排改为上下排（§3.8.7）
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
            // 标题绝不截断（§1.2）——多行时纵向撑开
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var trailingView: some View {
        if let trailingText {
            if let trailingAction {
                // 有动作 → 可点。**外观与纯文字完全一致**（同一个 font / 颜色 /
                // lineLimit），只多了点击能力 —— 这是「让 See all 能点」而不是
                // 「把 See all 改成按钮」：视觉上不该出现一条新的着色链接，
                // 那会与设计图不一致。
                Button(action: trailingAction) {
                    trailingLabel(trailingText)
                }
                .buttonStyle(.plain)
                // 44pt 是 HIG 的触摸底线，文字本身只有 ~16pt 高。
                //
                // ⚠️ **不能用 `.frame(minHeight: 44)`**：那会把这一行真的撑高，
                // 标题区变高、整页下移 —— 实测 `HomeContentRedesignSnapshotTests`
                // 四张基线全红，低区还测出 1.27% 的位移。
                // 「让 See all 能点」不该改页面布局。
                //
                // `contentShape` 的 `inset(by:)` 只扩大**命中区**，不参与布局：
                // 16pt 文字上下各外扩 14pt ≈ 44pt 触摸区，视觉与排版都不动。
                .contentShape(Rectangle().inset(by: -14))
                .accessibilityAddTraits(.isButton)
            } else {
                trailingLabel(trailingText)
            }
        }
    }

    /// 右侧文字的**唯一**绘制处 —— 可点与纯文字共用，保证两条路径像素一致。
    /// HTML v3：action `.subheadline` primary（15pt）——有动作走 primary；
    /// 纯文字（单号等信息）保持 secondary，两条路径靠「有没有动作」区分而非靠字号。
    private func trailingLabel(_ text: String) -> some View {
        Text(text)
            .font(glass ? AppGlassType.t15.font : AppFont.subheadline)
            .foregroundStyle(
                glass
                    ? (trailingAction != nil ? AppGlassColor.teal : AppGlassColor.ink2)
                    : (trailingAction != nil ? AppColor.primary : AppColor.textSecondary)
            )
            // 右侧辅助文字属于「允许 lineLimit(1)」的类别（§1.2），
            // 但 AX3 下换行到标题下方后要能完整显示，故只在横排时限制单行。
            .lineLimit(shouldStackTrailing ? nil : 1)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 有右侧文字、且到了 AX3，才需要改成上下排。
    /// 没有 trailingText 时永远只有一行标题，不引入多余的 VStack。
    private var shouldStackTrailing: Bool {
        trailingText != nil && dynamicTypeSize >= .accessibility1
    }
}

// MARK: - Previews
//
// 基线清单（§3.8.8）：titleOnly / withTrailing / withTrailing_dark / withTrailing_ax3。
// Preview 只肉眼验，自动 snapshot 基线待 Tests/OnwayUIKitTests 有归属后补。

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
    // AX3 下右侧辅助文字换行到标题下方
    SectionHeader("Order information", trailingText: "MY-2026-0627-1842")
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .background(AppColor.background)
        .environment(\.dynamicTypeSize, .accessibility3)
}
