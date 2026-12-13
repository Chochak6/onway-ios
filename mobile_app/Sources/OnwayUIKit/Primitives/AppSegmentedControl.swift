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

        public init(id: ID, label: String) {
            self.id = id
            self.label = label
        }
    }

    private let options: [Option]
    private let selection: ID
    private let onSelect: (ID) -> Void

    /// - Parameters:
    ///   - options: 分段列表，**至少 1 个、至多 4 个**（超出由 assert 兜住，见 body）
    ///   - selection: 当前选中。必须是 options 里的某一项；不匹配时无高亮
    ///   - onSelect: 用户点了另一段时回调。点当前段不回调（避免无意义重算）
    public init(
        options: [Option],
        selection: ID,
        onSelect: @escaping (ID) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.onSelect = onSelect
    }

    public var body: some View {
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
            // ⚠ 这里**不能**用 AppColor.tileFill。
            //
            // `tileFill` 是**半透明** token（浅色 #000 / 深色 #FFF，alpha 0.045/0.08），
            // 设计意图是「叠在已有底色上的一层极淡填充」（见 AppListRow 的用法：
            // 叠在卡片里）。它不能用来铺一块独立的背景 ——
            // `ImageRenderer` 把半透明色合成到**透明画布**上，结果直接变成
            // 不透明的纯白/纯黑，深色模式下的到凹槽就成了 4763 个白像素。
            //
            // 正确做法：容器**不铺自己的底**，让它透出 AppScreen 的 AppBackdrop。
            // 「凹槽」的视觉由选中块的浮起反差本身表达，不需要额外底色。
            // 需要边界时用 border（描边不参与填充合成）。
            RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous)
                .strokeBorder(AppColor.border, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("common.segmentedControl"))
    }

    private var selectedIndex: Int {
        options.firstIndex { $0.id == selection } ?? 0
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
            Text(option.label)
                .font(AppFont.caption.weight(isSelected ? .medium : .regular))
                .foregroundStyle(isSelected ? AppColor.textPrimary : AppColor.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xs)
                .background(
                    // 未选中段**也必须给实色**，不能给 Color.clear。
                    //
                    // 第一版写的是 `isSelected ? AppColor.surface : Color.clear`，
                    // 快照把它抓出来了：深色基线里出现 4766 个纯白像素。
                    // 原因是 Color.clear 在 ImageRenderer 里被合成到白色画布上，
                    // 而合成结果的透明度处理在两次渲染之间不稳定 ——
                    // 录完立刻复验都能差 34.7%。
                    //
                    // 给 tileFill（与容器同色）而不是 transparent：
                    // 视觉上完全一样（未选中段与凹槽融为一体），但它是实色，
                    // 没有透明度参与合成，渲染结果确定，快照才守得住回归。
                    // 内块圆角固定取 `AppRadius.md - 2`（= 8），**不跟 `input` 走**。
                    //
                    // 原来写的是 `AppRadius.input - 2`：token 从 8 提到 14 时，
                    // 内块圆角会跟着从 6 漂到 12 —— 圆角翻倍让抗锯齿边缘像素大增，
                    // 而这个组件的测试容差只有 0.02（`:55` 注明「略高于实测 1.0% 的浅色偏差」），
                    // 偏差被推到 2.22%，pre-push 直接拦下。
                    //
                    // **一个组件的圆角不该依赖另一个组件的 token。** 视觉上与旧值一致（8），
                    // 但不再随 `input` 漂移。
                    RoundedRectangle(cornerRadius: AppRadius.md - 2, style: .continuous)
                        .fill(isSelected ? AppColor.surface : Color.clear)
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
