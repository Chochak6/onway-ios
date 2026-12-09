// OnwayUI —— 首页 H-01：可离屏渲染的内容层
//
// 规格来源：
// - docs/design/IA-FLOW.md v0.3 §2.4.2 / §2.4.3（2026-12-10 修订）
// - docs/design/SCREENS.md v1.1 H-01
//
// 与 LoginContent / RegisterContent 同一套拆法（全项目 25 个页面都要遵守）：
//
//   HomeContent  ← 纯内容（本文件）：无 AppScreen、无 ScrollView、无导航，可离屏渲染
//   HomeView     ← 外壳（HomeView.swift）：AppScreen { 分段控件 + HomeContent }
//
// 为什么必须拆：`AppScreen` 的 body 是 `ScrollView`，`ImageRenderer` 没有滚动宿主、
// 不布局 scroll content，整页渲染只剩背景 → 拿不到像素基线 → 门禁 G-16 判 0 张。
// 抽成普通 VStack 才能离屏渲染。
//
// ─────────────────────────────────────────────────────────────────
// 两条门禁（G-13 / G-14）在这个文件里的落点
// ─────────────────────────────────────────────────────────────────
//
//   G-13 页面不得自绘样式：本文件不出现 Button（裸的）/ TextField / 自绘背景，
//        一切视觉部件都从 OnwayUIKit 取（CardContainer / AppButton / AppIcon）。
//        「入口卡整体可点」也不自己做手势，交给 CardContainer(isInteractive:)
//        与 AppButton —— 两者都已带按压反馈与无障碍特征。
//
//   G-14 不写裸数值：间距只走 AppSpacing.*，圆角只走 AppRadius.*，
//        字号只走 AppFont.*。文件里找不到 4 / 8 / 12 / 16 这类字面量。
//
// 本文件**不得**出现：AppScreen、ScrollView、navigationTitle、toolbar。
// 也不得出现 sender / carrier 身份字样（见下方「身份语义」一节）。

import SwiftUI
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 首页入口卡的全部可见文案。
///
/// 与 `LoginCopy` 同一取舍：文案集中在一处，快照测试与 `allStrings` 比对的就是它。
/// 这样「不得出现身份语义文案」这条禁止项可以被机器断言，
/// 而不是靠 review 时人眼扫一遍。
public enum HomeCopy {

    // MARK: 寄件段

    public static var sendTitle: String { L10n.text("home.send.entry.title") }
    public static var sendBody: String { L10n.text("home.send.entry.body") }
    public static var sendAction: String { L10n.text("home.send.entry.action") }

    // MARK: 承运段

    public static var carryTitle: String { L10n.text("home.carry.entry.title") }
    public static var carryBody: String { L10n.text("home.carry.entry.body") }
    public static var carryAction: String { L10n.text("home.carry.entry.action") }

    /// 本页所有可见文案。渲染顺序即清单顺序。
    ///
    /// 供测试逐一断言「不含身份字样」。新增文案必须同时加进来，
    /// 否则那条断言就有漏网的位置。
    public static var allStrings: [String] {
        [sendTitle, sendBody, sendAction, carryTitle, carryBody, carryAction]
    }

    /// 出现即违规的身份语义片段（大小写不敏感）。
    ///
    /// 为什么是这几个词：
    ///   · sender / carrier —— 名词，听起来像账号身份。本项目明确规定
    ///     「同一个 User 账号的两种工作流，不是账号属性」（IA-FLOW §3.1）。
    ///   · 「切换身份 / 切换模式」—— IA-FLOW §3.2 第 2 条禁止项。
    ///   · 「当前身份 / 当前模式」—— 同上，任何「当前模式」指示器都不许有。
    ///   · 「你好承运方」—— 把工作流当身份打招呼的典型错法。
    ///
    /// 中文侧注意：允许出现「承运」这个词本身（它是业务关系名词，
    /// 例如「承运路线」），禁止的是把它当作**人的身份**来称呼。
    /// 所以这里只钉「你好承运方」「承运方」这类**称呼**，而不是「承运」二字。
    static let forbiddenIdentityPhrases: [String] = [
        "sender", "carrier",
        "切换身份", "切换模式", "当前身份", "当前模式",
        "你好承运方", "你好，承运方", "承运方",
    ]
}

// MARK: - 首页内容

/// 首页某一分段下的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 只渲染 `sections` 里的块，顺序即 `HomeSection.allCasesFor(_:)` 给的顺序——
/// 视图不决定「谁在上谁在下」，那是 `HomeSegment.swift` 里定好的数据。
public struct HomeContent: View {

    // MARK: 依赖

    private let sections: [HomeSection]
    private let onSendEntry: () -> Void
    private let onCarryEntry: () -> Void

    // MARK: 初始化

    /// 按分段构造：渲染该分段应有的全部内容块。
    ///
    /// 这是唯一对外入口。刻意**不**提供 `init(sections:)` 那种「调用方自己决定渲染哪些块」
    /// 的重载：块的归属与顺序是 `HomeSegment.swift` 里的数据（`allCasesFor`），
    /// 不该由视图层挑，否则两段的布局会逐渐分叉。
    ///
    /// 注：`allCasesFor(_:)` 是 internal 的（骨架没有公开它），所以这里不能在
    /// public 默认参数里引用它；直接把它写进 init 体内就没有这个问题。
    /// - Parameters:
    ///   - segment: 当前分段
    ///   - onSendEntry: 点「发布寄件请求」入口。跳到 B1 包裹信息
    ///   - onCarryEntry: 点「发布承运路线」入口。跳到 C1 路线起终点
    public init(
        segment: HomeSegment,
        onSendEntry: @escaping () -> Void = {},
        onCarryEntry: @escaping () -> Void = {}
    ) {
        self.sections = HomeSection.allCasesFor(segment)
        self.onSendEntry = onSendEntry
        self.onCarryEntry = onCarryEntry
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // ForEach 的 id 用 section 自身：块数量固定（每段 1 个），
            // 但用显式 id 而非索引，将来一段放多块时顺序变化不会错位复用。
            ForEach(sections, id: \.self) { section in
                entryCard(for: section)
            }
        }
    }

    // MARK: - 入口卡

    /// 入口卡。两段**共用同一个实现**，只有文案与回调不同。
    ///
    /// 为什么强制共用：SCREENS.md H-01 要求「两段卡片布局、间距、字号完全一致，
    /// 仅文案与目标路由不同」。写两份布局会在后续改动里逐渐分叉，
    /// 而分叉后没人会记得当初是因为什么分开的。
    @ViewBuilder
    private func entryCard(for section: HomeSection) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                // 标题行：图标 + 标题。图标随分段变，但布局槽位一致。
                HStack(spacing: AppSpacing.sm) {
                    // 图标名只能从 AppIcon 的登记表取，页面里不写裸字符串
                    // （UIKIT-MAPPING §3）。裸字符串写错不报错、不崩、
                    // 只渲染成空白，且只有 AppIcon.allSymbolNames 的测试能发现。
                    Image(systemName: symbolName(for: section))
                        .font(AppFont.subheadline.weight(AppIcon.weightSmall))
                        .foregroundStyle(AppColor.primary)

                    Text(title(for: section))
                        .font(AppFont.headline)
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(body(for: section))
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                // 主按钮。用 AppButton(.primary) 而不是自绘：
                // 按压反馈、禁用态、加载态、无障碍特征全在原语里。
                // style 显式写出 .primary —— 虽然它就是默认值，
                // 但 SCREENS.md H-01 点名要求 .primary，写出来让规格可 grep。
                AppButton(actionTitle(for: section), style: .primary, action: action(for: section))
            }
        }
    }

    // MARK: - 分段 → 内容映射
    //
    // 这四个 switch 是**穷尽的**：HomeSegment 加第三个 case 时编译器会报错，
    // 逼着人回来补映射，而不是让某个 else 分支悄悄兜住新分段。

    private func title(for section: HomeSection) -> String {
        switch section {
        case .sendEntry:  return HomeCopy.sendTitle
        case .carryEntry: return HomeCopy.carryTitle
        }
    }

    private func body(for section: HomeSection) -> String {
        switch section {
        case .sendEntry:  return HomeCopy.sendBody
        case .carryEntry: return HomeCopy.carryBody
        }
    }

    private func actionTitle(for section: HomeSection) -> String {
        switch section {
        case .sendEntry:  return HomeCopy.sendAction
        case .carryEntry: return HomeCopy.carryAction
        }
    }

    private func symbolName(for section: HomeSection) -> String {
        // 图标取自 SCREENS.md H-01「图标（SF Symbols）」一行：shippingbox / car。
        // 这两个名字在 AppIcon 里已有登记常量（Cargo.box / Nav.carry），
        // 且都在 allSymbolNames 的核对清单里——不写裸字符串。
        switch section {
        case .sendEntry:  return AppIcon.Cargo.box
        case .carryEntry: return AppIcon.Nav.carry
        }
    }

    private func action(for section: HomeSection) -> () -> Void {
        switch section {
        case .sendEntry:  return onSendEntry
        case .carryEntry: return onCarryEntry
        }
    }
}

// MARK: - Previews

#Preview("Home · Send") {
    HomeContent(segment: .send)
        .padding(AppSpacing.pageHorizontal)
}

#Preview("Home · Carry") {
    HomeContent(segment: .carry)
        .padding(AppSpacing.pageHorizontal)
}
