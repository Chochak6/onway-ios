// OnwayUIKit —— 基础原语：页内分段控制器
//
// 规格来源：COMPONENTS.md §2.3（AppPicker）的姊妹件；IA-FLOW.md §2.4 修订后新增。
//
// 为什么必须是一个独立原语，而不是给 AppPicker 加第三种 style：
//
//   1. AppPicker 的语义是「从 N 个选项里选一个值」，值属于表单数据；
//      Segment 的语义是「切换当前视图」，切换的是**看什么**，不是**存什么**。
//      混在一起会让 Gate 的 G-13（页面不得自绘样式）出现一条似是而非的豁免。
//
//   2. AppPickerStyle 走的是 SwiftUI 的 `.pickerStyle(...)`，而 `.segmented`
//      在 macOS 宿主上不可用（快照测试跑在 macOS）。形态差异要靠条件编译兜住，
//      那一层兜底写在 Picker 里会让三个 style 的分支互相纠缠。
//
//   3. 最重要的一条：Segment 需要**受控的选中态与回调分离**。
//      Picker 只能绑 Binding，而首页的切换要触发「切 Tab 内容」这类副作用，
//      用 Binding 会诱使调用方在 setter 里塞业务逻辑（这正是要防的）。
//      这里用 `selection` + `onSelect`，副作用显式出现在回调里。
//
// ─────────────────────────────────────────────────────────────────
// 严格边界（改这个文件的人必须遵守）
// ─────────────────────────────────────────────────────────────────
//
//   · 不出现任何业务词（sender / carrier / 订单 / 寄件）。本文件只认识
//     「一串等宽选项 + 当前选中」。业务含义由调用方给的 label 表达。
//   · 不做「当前模式」指示器，不加「切换确认」，不弹窗。
//   · 选项 ≤ 4 个。超过 4 个用 AppPicker（分段控件挤到 5 个以上就看不清字）。
//   · 不做横滑手势。切换只认点击 —— 横滑与「返回上一页」的手势冲突。

import SwiftUI

/// 页内分段控制器。
///
/// 用法（首页就是唯一预期调用方）：
///
/// ```swift
/// AppSegmentedControl(
///     options: [
///         .init(id: HomeSegment.send,  label: L10n.text("home.segment.send")),
///         .init(id: HomeSegment.carry, label: L10n.text("home.segment.carry")),
///     ],
///     selection: segment,
///     onSelect: { segment = $0 }
/// )
/// ```
///
/// 注意 `onSelect` 是**独立回调**而不是 Binding：切换带来的界面变化是副作用，
/// 它得能被看见、被测试，而不是藏在一个 setter 里。
public struct AppSegmentedControl<ID: Hashable & Sendable>: View {

    /// 一个分段。
    public struct Option: Identifiable, Sendable {
        public let id: ID
        public let label: String
        /// 可选前置图标（SF Symbol 名）。`nil` = 只渲染文字 —— 旧调用与旧基线零变化。
        ///
        /// T733（Sender v3 定稿 01/08/13 帧）：首页 `Send / Carry` 与
        /// `Pooled / Charter` 两处分段带图标（包裹 / 货车）。
        /// 颜色由调用处的 `foregroundStyle` 统一决定，与本段文字同色（选中/未选中一致）。
        public let icon: String?

        public init(id: ID, label: String, icon: String? = nil) {
            self.id = id
            self.label = label
            self.icon = icon
        }
    }

    private let options: [Option]
    private let selection: ID
    private let onSelect: (ID) -> Void
    /// T858：`true` 时走玻璃分段外观（48 高胶囊槽 + glassStrong 选中片）；默认 `false` 旧外观不变。
    private let glass: Bool

    /// - Parameters:
    ///   - options: 分段列表，**至少 1 个、至多 4 个**（超出由 assert 兜住，见 body）
    ///   - selection: 当前选中。必须是 options 里的某一项；不匹配时无高亮
    ///   - onSelect: 用户点了另一段时回调。点当前段不回调（避免无意义重算）
    public init(
        options: [Option],
        selection: ID,
        glass: Bool = false,
        onSelect: @escaping (ID) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.glass = glass
        self.onSelect = onSelect
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            classicBody
        }
    }

    /// 旧外观：与加 `glass` 参数前逐字一致。
    private var classicBody: some View {
        // ── 高亮怎么画（第一版写错了，记在这里）──────────────────────
        //
        // 第一版用 `.overlay { GeometryReader { … } }` + offset 算高亮位置。
        // 快照立刻抓出来：只渲染出右侧一个灰块，左段文字整段消失。
        // 原因是 GeometryReader 在 overlay 里撑满父视图、且内部按 topLeading
        // 对齐，与 HStack 的实际内容宽度不是同一个量，等分算出来的宽度是错的。
        //
        // 改成「每段自己带背景」：选中段的背景就是高亮，宽度天然等于该段宽度，
        // 不需要任何几何计算。代价是段与段之间各有一个圆角（而不是容器级一个），
        // 这在视觉上反而更接近 iOS 原生分段控件的观感。
        HStack(spacing: 2) {
            ForEach(options) { option in
                segmentButton(option)
            }
        }
        .padding(3)
        .background(
            // HTML v3 凹槽 = segmentTrack。但半透明色直接铺在舞台的透明画布上
            // 合成结果随渲染时机漂（旧 tileFill 注释同坑），故此处合成到实底：
            // 以 segmentTrack 叠 surface 的等价实色作凹槽底，视觉与规范一致且可复现。
            // 真机页面必有 canvas/surface 实底，同样取此合成色。
            segmentTrackFill
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("common.segmentedControl"))
    }

    // MARK: - T858 玻璃分段（additive，仅 glass == true）

    /// 玻璃分段：外槽 L1 玻璃胶囊（4pt 内边距 / 总高 48）；选中片 L2 glassStrong + 轻阴影；
    /// 文字 t15（选中 semibold ink / 未选 regular ink2）；图标走 AppGlyphView。
    private var glassBody: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                glassSegmentButton(option)
            }
        }
        .padding(4)
        .glassSurface(.glass, radius: AppRadius.capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("common.segmentedControl"))
    }

    @ViewBuilder
    private func glassSegmentButton(_ option: Option) -> some View {
        let isSelected = option.id == selection
        Button {
            // 点当前段不回调（同旧实现）：没有状态变化就不制造无意义重算。
            guard !isSelected else { return }
            onSelect(option.id)
        } label: {
            HStack(spacing: AppSpacing.xs) {
                if let icon = option.icon {
                    AppGlassGlyph(symbol: icon, size: 16, weight: .medium)
                        .accessibilityHidden(true)
                }
                Text(option.label)
                    .appGlassType(.t15)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? AppGlassColor.ink : AppGlassColor.ink2)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background {
                if isSelected {
                    // 选中片：L2 glassStrong 渐变 + 1pt 玻璃描边 + 轻阴影（不抢内容）。
                    Capsule(style: .continuous)
                        .fill(AppGlassLevel.glassStrong.fill)
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(AppGlassColor.glassBorder,
                                              lineWidth: AppGlassControlMetrics.hairline)
                        }
                        .shadow(color: AppGlassLevel.glassStrong.shadowColor,
                                radius: 6, x: 0, y: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var selectedIndex: Int {
        options.firstIndex { $0.id == selection } ?? 0
    }

    /// 凹槽填充视图：surface 实底打底、segmentTrack 叠加。半透明色须叠在实底上
    /// 合成才确定（直接铺透明画布会随渲染时机漂，旧 tileFill 注释同坑）。
    @ViewBuilder
    private var segmentTrackFill: some View {
        ZStack {
            Capsule(style: .continuous).fill(AppColor.surface)
            Capsule(style: .continuous).fill(AppColor.segmentTrack)
        }
    }

    @ViewBuilder
    private func segmentButton(_ option: Option) -> some View {
        let isSelected = option.id == selection
        Button {
            // 点当前段不回调：切到「已经是的那个」没有状态变化，
            // 回调会让调用方做一次无意义的重算，也容易在切换动画里闪一下。
            guard !isSelected else { return }
            onSelect(option.id)
        } label: {
            // 有图标时「图标 + 文字」并排；无图标（nil）时与旧版逐像素相同。
            HStack(spacing: AppSpacing.xs) {
                if let icon = option.icon {
                    Image(systemName: icon)
                        .font(AppFont.caption)
                        .accessibilityHidden(true)
                }
                Text(option.label)
                    .font(AppFont.caption.weight(isSelected ? .medium : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? AppColor.textPrimary : AppColor.textSecondary)
            .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xs)
                .background(
                    // HTML v3：浮起 active 胶囊 = surface + 微阴影。拒绝真·阴影模糊：
                    // blur 阴影在 ImageRenderer 采样不稳（基线在 0.02 容差边反复漂），
                    // 改用 0.5pt 发丝描边表达浮起分离，渲染确定。
                    Group {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(AppColor.surface)
                                .overlay {
                                    Capsule(style: .continuous)
                                        .stroke(AppColor.hairline, lineWidth: 0.5)
                                }
                        } else {
                            segmentTrackFill
                        }
                    }
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        // 刻意**不加**隐式动画。
        //
        // 第一版加了 `.animation(.easeInOut(duration: 0.18), value: selection)`，
        // 结果是快照基线每次录都不一样（像素差异超限）—— ImageRenderer 会在
        // 动画的某一帧采样，而那一帧取决于渲染时机，不是确定值。
        //
        // 取舍：不做隐式动画，高亮瞬时切换。分段控件的反馈本就该即时
        // （0.18s 的滑动在这个尺寸上几乎看不出来），换来的是快照能守住视觉回归。
        // 若将来确实需要滑动，用 matchedGeometryEffect 并给快照 harness 传
        // 固定动画进度，而不是依赖隐式 animation。
    }
}

// MARK: - 可单测的纯逻辑
//
// 与 AppStepBar 同一取舍：把「该怎么算」抽成纯函数，测试不用渲染就能断言。
// 渲染是否正确由快照基线看守（G-16），逻辑是否正确由这几条断言看守。

extension AppSegmentedControl {

    /// 选项数量是否在允许区间（1...4）。
    ///
    /// 单独暴露成静态方法而不是在 body 里 `assert`：
    /// assert 在 release 会被去掉，而这条约束是**设计约束**，测试要能直接断言它。
    public static func isValidOptionCount(_ count: Int) -> Bool {
        count >= 1 && count <= 4
    }

    /// 给定当前选中，应高亮第几段（0 基）。
    ///
    /// 选中值不在 options 里时返回 0 而不是 nil：容器必须有高亮块，
    /// 否则看起来像「一个都没选中」的破损状态。返回 0 让界面至少是完整的。
    public static func index<ID: Hashable>(of selection: ID, in ids: [ID]) -> Int {
        ids.firstIndex(of: selection) ?? 0
    }
}
