// OnwayUIKit —— 基础原语：inset-grouped 分组容器（T760）
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么不用系统 `List(.insetGrouped)`
// ═══════════════════════════════════════════════════════════════════════════
//
// T753 的原生感设计稿（帧 1/2/3）把页面改成「分组列表」语汇。最直接的实现是
// `List { Section { … } }.listStyle(.insetGrouped)`，但本项目**做不到**：
//
//   · `ImageRenderer` 离屏渲染 `List` 的结果是**整屏系统占位图**
//     （亮黄底 #FFCC00 + 红色禁止符）。T760 实测：黄像素占比 > 50%，
//     内容一个字都拍不出来 —— 不是崩溃，是静默退化成一张占位图。
//   · 这与 `Picker(.segmented)`、`TextField`、`DatePicker` 的退化同源：
//     退化的是整个 AppKit/UIKit 控件层，只有纯 SwiftUI 绘制能过。
//   · 后果不是「图难看」，是**基线变成假网**：`List` 页面从此没有视觉回归保护，
//     改坏任何布局 `swift test` 都是绿的（黄条是稳定像素）。仓库铁律明确禁止
//     给渲染不出来的控件挂基线。
//   · 附带一条：`.insetGrouped` 在 macOS 上**不可用**，快照测试跑在 macOS 宿主，
//     每个用 List 的页面都得写 `#if os(iOS)` 分支 —— 这层分支本身就是噪声。
//
// 所以这里用 `VStack` 自己拼出 inset-grouped 的**视觉**（用户看到的那一层），
// 而不用 `List` 这个**类型**。设计稿要的是「原生感观感」，不是「必须用 List」。
//
// ═══════════════════════════════════════════════════════════════════════════
// 适用边界（不要拿它替代真正需要 List 的场景）
// ═══════════════════════════════════════════════════════════════════════════
//
//   · 适合：**静态、行数固定、整页已在 ScrollView 里**的表单/详情分组
//     （SendParcel 的 Size/Item/Weight、SendReview 的 Address/Order details、
//     首页 Send 段的地址/Send as/Next）。
//   · 不适合：几百行、需要行复用与懒加载的大列表 —— 那种场景要真的 `List`
//     （如订单列表用 `AppList`，它建在 `NSTableView` 上、有自己的渲染豁免）。
//
// ═══════════════════════════════════════════════════════════════════════════
// 视觉规格（对齐系统 insetGrouped）
// ═══════════════════════════════════════════════════════════════════════════
//
//   · 分组底：`AppColor.surface`，圆角 `AppRadius.card`（24pt，T795 起对齐 Apple Maps 连续圆角）
//   · 分组内边距：`AppSpacing.lg`（16pt）—— 系统 insetGrouped 的左右内缩
//   · 行间分隔线：`AppStroke.hairline`（1pt，既有 token）、`AppColor.hairline`、
//     **左侧内缩 16pt**（系统在文字左缘起画，不在分组边缘起画）
//   · 分组之间：`AppSpacing.xl`（24pt）
//   · 全部走既有 token，无裸数值、无新配色。
//
// T869（玻璃重设计 02b）：加 **additive** 玻璃档 `glass: Bool = false`。
//   · 默认 `false` = 旧实心 surface 卡（`AppRadius.card` 24），**一字未改**；
//   · `true` = T857 `glassSurface(.glass)`（圆角 28 `AppGlassRadius.card`、白玻璃描边、内高光、轻投影），
//     行间分隔线改用 `AppGlassColor.strip`。对照设计板 `components/08-rows.png` 的玻璃分组。

import SwiftUI

/// 一个 inset-grouped 分组（圆角底 + 内边距 + 行间分隔线）。
///
/// 用法：
///
/// ```swift
/// AppInsetGroupedSection {
///     AppInsetGroupedRow { LabeledContent("Pick up", value: "Pavilion KL") }
///     AppInsetGroupedRow { LabeledContent("Deliver", value: "Mid Valley") }
/// }
/// ```
///
/// 行内容可以是任意 View（`LabeledContent` / `Button` / `HStack`…）。
/// 容器本身**不拦截点击**：行内的控件自己处理点击，无障碍语义按行内容自然传递。
public struct AppInsetGroupedSection<Content: View>: View {

    private let content: Content
    private let glass: Bool

    /// - Parameter glass: T869 玻璃档（默认 `false` = 旧实心分组，零漂移）。
    public init(glass: Bool = false, @ViewBuilder content: () -> Content) {
        self.glass = glass
        self.content = content()
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppSpacing.lg)
            .glassSurface(.glass, radius: AppGlassRadius.card)
        } else {
            classicBody
        }
    }

    private var classicBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.lg)
        .background {
            RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                .fill(AppColor.surface)
        }
    }
}

/// 分组里的一行：可选上分隔线（首行不画）。
///
/// 为什么要显式区分首行：系统 insetGrouped 的分组顶部没有分隔线，
/// 只有行与行之间有。用 `isFirst` 让调用方声明，而不是靠索引猜 ——
/// 行内容里可能还有条件分支，索引会算错。
public struct AppInsetGroupedRow<Content: View>: View {

    private let isFirst: Bool
    private let glass: Bool
    private let content: Content

    /// - Parameters:
    ///   - isFirst: 是否是分组第一行。true 时不画上分隔线。
    ///   - glass: T869 玻璃档：分隔线改用 `AppGlassColor.strip`（默认 `false` 保持旧 hairline）。
    ///   - content: 行内容（`LabeledContent` / `Button` / 任意 View）。
    public init(isFirst: Bool = false, glass: Bool = false, @ViewBuilder content: () -> Content) {
        self.isFirst = isFirst
        self.glass = glass
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isFirst {
                Rectangle()
                    .fill(glass ? AppGlassColor.strip : AppColor.hairline)
                    .frame(height: AppStroke.hairline)
                    // 系统分隔线从文字左缘起画，不在分组边缘起画。
                    .padding(.leading, AppSpacing.lg)
            }
            content
                // 行内上下留白：系统 list 行的呼吸距（内容高度之外的固定部分）。
                .padding(.vertical, AppSpacing.sm)
        }
    }
}
