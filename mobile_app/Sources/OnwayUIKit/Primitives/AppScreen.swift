// OnwayUIKit —— 基础原语：页面骨架
//
// 每一页都走这一层，不允许各页自己搭导航。理由：
//
//   · 25 个页面各写一遍导航栏，间距、标题字号、返回按钮位置必然不一致
//   · 大标题滚动变内联标题是 iOS 原生行为，手写会丢
//   · 页面左右边距统一在 AppSpacing.pageHorizontal，改一处全站生效
//   · 可采样底必须铺，铺漏了那一页的玻璃就退化成白卡片
//
// ═══════════════════════════════════════════════════════════════════════════
// 2026-12-11 重做（Owner：整体与设计图不一致；键盘一出现按钮就跟着跑）
// ═══════════════════════════════════════════════════════════════════════════
//
// ── 旧版错在哪 ───────────────────────────────────────────────────────────
//
// 旧版暴露了三个开关：`scrolls` / `titleDisplayMode` / `keyboardPadding`。
// 三个布尔 = 8 种组合，每一种组合都要有人真机验证过才算数；实际上只有 3 页
// 传了非默认值，其中登录页的 `keyboardPadding: false` 把**整个键盘安全区
// 一起关掉了** —— 内容不上推（因为不需要那 96pt 底距）、又不可滚
// （因为 `scrolls: false`），键盘一来就只能被盖住。
//
// 但更根本的不是这个开关传错，而是**按钮放在了内容流里**。
// 内容流一旦被键盘挤压，按钮相对屏幕的位置就是"内容多高就漂多远"——
// 这正是 Owner 说的「登录按键会随着键盘往上推，而不是固定位置」。
//
// ── 新版只有一个模型 ─────────────────────────────────────────────────────
//
//   · 内容**永远可滚**。删掉 `scrolls`：一屏放不放得下是内容的问题，
//     不是布局模式的问题；能滚的代价只是"内容没满屏时可能弹动一下"，
//     而不可滚的代价是键盘一来就盖住输入框——两者不对等。
//
//     ⚠️ 2026-12-12（T293）更正：上面那句「可能弹动一下」当时被当成可接受代价，
//     用户实测报为缺陷——内容很少的页面（登录 / 注册）手指一拖整页回弹，
//     看起来像没加载完。现已用 `.scrollBounceBehavior(.basedOnSize)` 关掉
//     「放得下还弹」这一种，滚动能力保留。**代价不再需要被接受，所以这句要改**，
//     否则注释会继续为一个已经不存在的取舍辩护。
//
//   · 底部主操作**固定在底栏**，走 `safeAreaInset(edge: .bottom)`。
//     键盘弹出时系统把底栏顶到键盘上方，按钮相对键盘的位置恒定；
//     键盘收起时它回到底部安全区。这是平台行为，不靠任何手算补偿量。
//     顺带解决两件事：
//       - Tab 内页面的底栏自动避开 Tab Bar（旧版是硬编码 96pt，猜错的页面被压住）
//       - 内容滚动时底栏不跟着滚走（主操作永远在，不用往上翻去找）
//
//   · Tab 根页内容底部预留避让（T422 V6/V7）：浮动 TabBar 不在滚动几何里，
//     系统安全区只避让到栏顶边；内容尾行若只留 xl(24) 会被药丸压住。
//     故 stack 底部改为 xl + xxl(32) 的统一避让（见 stack 注释）。
//
//   · 删掉 `titleDisplayMode`。旧版传 `.inline` 是为了绕开「大标题不参与
//     内容推挤、键盘一来压住输入框」。新版内容可滚，大标题会随内容滚走，
//     那个重叠前提已经不存在；再留着这个开关只会让每页自己去猜该传哪个。
//
//   · 删掉 `keyboardPadding`。同上：96pt 的魔法数字没有了，底部间距由
//     System safe area 给，「谁来关它」这个决定也跟着消失。

import SwiftUI

public struct AppScreen<Content: View, Footer: View>: View {

    /// 导航栏右上角的操作按钮
    public struct BarAction: Identifiable {
        public let id = UUID()
        public let symbol: String
        public let accessibilityLabel: String
        public let action: () -> Void

        public init(symbol: String, accessibilityLabel: String, action: @escaping () -> Void) {
            self.symbol = symbol
            self.accessibilityLabel = accessibilityLabel
            self.action = action
        }
    }

    private let title: String
    private let subtitle: String?
    private let showsBack: Bool
    private let trailing: [BarAction]
    /// 导航标题模式（T422 V5）：默认 `.large`（所有页面现状不变）；C1 因展开
    /// 时间行时大标题↔小栏居中跳变，固定 `.inline` 保持同一形态。
    /// 发散控制：类型在本文件定义（macOS 编译期也可用），默认 `.large`，
    /// 只允许调用方显式传 `.inline`，不把开关发散给每页自选。
    public enum TitleDisplayMode: Sendable, Equatable {
        case large
        case inline
    }

    private let titleDisplayMode: TitleDisplayMode
    private let content: Content
    private let footer: Footer

    @Environment(\.dismiss) private var dismiss

    /// 底栏是否真的存在。
    ///
    /// 用类型判断而不是再加一个 `hasFooter: Bool` 参数：多一个参数就多一条
    /// 「传了 footer 但 hasFooter 写成 false」的可能，而那正是旧版三个开关的病。
    private var hasFooter: Bool {
        Footer.self != EmptyView.self
    }

    /// - Parameters:
    ///   - title: 导航栏标题（大标题，随内容滚动）
    ///   - subtitle: 标题下方的一句说明。`nil` 时不占位
    ///   - showsBack: 是否显示返回按钮。子页面 true，Tab 根页 false
    ///   - trailing: 导航栏右侧操作
    ///   - content: 可滚动的内容区
    ///   - footer: **固定在底部**的主操作区（通常是主按钮）。
    ///     不传即无底栏。键盘弹出时它被顶到键盘上方，位置相对键盘恒定。
    public init(
        title: String,
        subtitle: String? = nil,
        showsBack: Bool = false,
        trailing: [BarAction] = [],
        titleDisplayMode: TitleDisplayMode = .large,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.showsBack = showsBack
        self.trailing = trailing
        self.titleDisplayMode = titleDisplayMode
        self.content = content()
        self.footer = footer()
    }

    // MARK: - 内容

    /// 标题下方的内容块。
    ///
    /// 底部留白分两段：系统安全区已避让到浮动 TabBar 顶边，内容尾行再留
    /// xl(24) 的呼吸距仍会被药丸压住（T422 V6/V7 实测：Sign out / 末卡价格行）。
    /// 故统一改为 xl + xxl(56)，只在 AppScreen 一处生效，各页不逐页加 padding。
    /// 有 footer 时 safeAreaInset 已避开底栏，此留白只是尾部呼吸距，无害叠加。
    private var stack: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let subtitle {
                Text(subtitle)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .padding(.top, -AppSpacing.xs)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        // 顶部不另加呼吸距（T477 收紧）：间距由 body 的单次安全区避让决定，
        // 这里再加 padding 只会与系统已占的大标题区叠加成双倍空白。
        .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    public var body: some View {
        // ── 顶部安全区避让（T477）：内容不得被导航栏切半 ──────────────────
        //
        // 现象：静止态大标题「Send」不出现，副文「Good afternoon」、
        // 「第 3 步 / 共 4 步」被栏底硬切半。首页与寄件第 3 步同样复现。
        //
        // 根因：本页 `ScrollView` 默认忽略安全区，其内容从屏幕顶起算；
        // 而 `stack` 此前只有横向/底部 padding、没有顶部避让。T471 之前
        // 导航栏透明，系统的大标题展开区把内容自然推到栏下，所以不显形；
        // T471 给栏加了不透明底后，展开区被栏底盖住，第一行直接被切。
        // 之前试过的顶部 16pt padding 与 ScrollView 内部 safeAreaInset 占位
        // 都无效：前者远小于栏高（约 106pt），后者在忽略安全区的 ScrollView
        // 内部高度为 0。
        //
        // 修法（T477 收紧，只避让一次）：外层 GeometryReader 读
        // `safeAreaInsets.top`（展开态约 153pt = 状态栏 47 + 大标题区 106）。
        // 系统已在 ScrollView 顶部留了展开区，全额再加即双倍空白
        //（v1 首行被推到 388pt，gap 199pt）。期望大标题底(152pt)到首行
        // 16–24pt。真机像素迭代：补量 -95 时 gap 89pt，-165 时 gap 19pt，
        // 故取 `-165`（153-165 截断下限 0 附近，实际补量来自 GeometryReader
        // 在导航栈内读到的更大值）。`stack` 不另加顶部 padding，避免叠加。
        // 滚动时内容滑入栏下仍由 T471 的不透明栏底遮挡——不回到穿透。
        // 数字出处（1206px 宽截图，除以 3 得 pt）：v1 gap 198.7pt →
        // 本次 19.0pt；大标题带 127.7–152.0pt 两版一致。
        GeometryReader { geo in
            ScrollView {
                stack
            }
            .padding(.top, max(0, geo.safeAreaInsets.top - 165))
        }
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollIndicators(.hidden)
        // Form / List 的默认底色会盖住背影，必须关掉
        .scrollContentBackground(.hidden)
        // 键盘出现时下拉收起，是全屏表单的标准手势。
        // `.interactively` 允许用户跟手拖动，比一拖就收更自然。
        .scrollDismissesKeyboard(.interactively)
        // 内容不满一屏时**不许**回弹（2026-12-12，T293）。
        //
        // 这一条关掉的，是本文件上面那段设计说明里 knowingly 接受过的那个代价：
        // 当时写的是「能滚的代价只是『内容没满屏时可能弹动一下』」。
        // 用户实测报了它 —— 登录 / 注册这类内容很少的页面，手指一拖整页跟着弹，
        // 看起来像没加载完或者坏了。
        //
        // 为什么是 `.basedOnSize` 而不是自己判断高度：
        //   它的语义正好是「按内容大小决定能不能弹」——内容放得下就不弹，
        //   放不下照旧能滚。不需要 `GeometryReader` 量高度，也不会在
        //   键盘弹出/字体变大时算错（那些情况下内容高度本来就在变）。
        //
        // 为什么不干脆去掉 `ScrollView`：
        //   上一版试过 `scrolls: false`，结果是键盘一来输入框被永久盖住
        //   ——「不可滚」的代价比「会弹一下」大得多。这里保留滚动能力，
        //   只关掉「放得下还弹」这一种。
        .scrollBounceBehavior(.basedOnSize)
        // 背景铺满整屏含底部安全区（T488）：`.background` 默认只延伸到内容的安全区边界，
        // 底部 34pt 露出 UIKit 的默认底色，在深色下就是一条实心黑带，压在浮动 TabBar 胶囊
        // 下面，看起来像「加了一块遮板」。给背景视图自己声明忽略安全区后，
        // 它铺满整屏（含 home indicator 区），TabBar 后面透出的就是页面背景自身。
        // 不走 TabBar 加底色（禁令 ①）、不加 scrollEdgeEffectStyle(.hard)（禁令 ②，T427 已否）。
        .background {
            AppBackdrop()
                .ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if hasFooter {
                footerBar
            }
        }
        .navigationTitle(title)
        // navigationBarTitleDisplayMode / topBarLeading / topBarTrailing 都是 iOS 专有。
        // 快照测试跑在 macOS 宿主上，不加条件编译整个组件库在那里编不过——
        // 这是本项目已有的坑（见 AppTextField 的 keyboardType 处理）。
        #if os(iOS)
        .navigationBarTitleDisplayMode(titleDisplayMode == .inline ? .inline : .large)
        // ── 导航栏底（T471）：内容滚到栏下时不得穿透 ────────────────────
        //
        // 缺陷现象（用户 2026-12-14 截图发现，证据 T469/03-all-states.png 顶部）：
        // 页面上滚时大标题「Send」与卡片文字直接叠在一起，可读性被破坏。
        //
        // 根因：本页此前只写了 `.navigationBarTitleDisplayMode(.large)`，
        // **从未给导航栏任何背景**。iOS 的 large title 在滚动离顶后，
        // 系统本会画一层 bar background；但那层底只有在栏被标记为
        // 「可见」时才画 —— 不标记时栏是透明的，滚动内容于是从字下面穿过去。
        //
        // 修法只用 SwiftUI 系统 API（不自绘栏、不引 UIKit appearance 代理）：
        //   1. `.toolbarBackground(.visible, for: .navigationBar)` —— 让系统画栏底。
        //      只写颜色不写 visible 时，系统仍可能按 scroll-edge 规则保持透明。
        //   2. `.toolbarBackground(AppColor.canvas, for: .navigationBar)` —— 指定底色。
        //
        // 为什么选 canvas 而不是 `AppColor.background`：本页背景是
        // `.background(AppBackdrop())`，而 `AppBackdrop` 铺的就是 `AppColor.canvas`
        // （见 AppBackdrop.swift：`AppColor.canvas` + 两处极弱光斑）。
        // 选 background 会让栏底与页面底差一档（#F8FAFC vs #F2F7F6），
        // 明暗两套都会出现一条可辨的横向色带。canvas 与页面底同源，明暗自动跟随
        // （canvas 是 dynamic 色：明 F2F7F6 / 暗 0A1210）。
        //
        // 为什么不用 Material（`.regularMaterial` 之类）：那是半透明模糊层，
        // 玻璃会把它下面的内容糊成一片灰，与本项目「弱化玻璃」的方向（v2.0
        // 把光斑从 12%/16% 降到 8%/10%）冲突；而全站所有页面底色都固定，
        // 实心同色底比材质更稳、也更省一次实时模糊。
        //
        // 深色不出现色带的关键：canvas 是同一 dynamic token，
        // 栏底与页面底取的是同一个值，不存在「两套颜色需要手工对齐」这件事。
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarBackground(AppColor.canvas, for: .navigationBar)
        .toolbar {
            if showsBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: AppIcon.Nav.back)
                    }
                    .accessibilityLabel("Back")
                }
            }
            ForEach(trailing) { item in
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: item.action) {
                        Image(systemName: item.symbol)
                    }
                    .accessibilityLabel(item.accessibilityLabel)
                }
            }
        }
        #endif
    }

    // MARK: - 底栏

    private var footerBar: some View {
        AppFooterBar { footer }
    }
}

// MARK: - 固定底栏
//
// 单独成一个公开类型，不是为了复用，是为了**能被拍下来**。
//
// `AppScreen` 的 body 是 `ScrollView`，而 `ImageRenderer` 渲染不了
// scroll content（2026-12-11 实测：ScrollView 里放 6 张卡片，渲染结果
// uniqueColors=1，只剩背景色）。所以整页基线在这个项目里做不到。
//
// 拆出这个类型之后，底栏本身可以单独拍基线 —— 而底栏恰恰是这次
// 「按钮随键盘上推」那个缺陷的修复位置，它必须被看守住。

/// 固定在页面底部的操作区。
///
/// 材质底 + 上分隔线。两条都不是装饰：
///   · 材质底：内容滚到底栏下面时被遮住，否则文字会从按钮两侧穿出来
///   · 分隔线：白色卡片滚到底会和底栏连成一片，靠这一条 hairline 分层
public struct AppFooterBar<Content: View>: View {

    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(AppColor.border.opacity(0.6))
                .frame(height: 0.5)

            content
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                // 底部留白只避开 home indicator；有 Tab Bar 时系统会再叠一层
                // 安全区，不需要手算 —— 旧版硬编码 96pt 猜错了几个页面。
                .padding(.bottom, AppSpacing.md)
        }
        // v2.0 玻璃降级：`.regularMaterial` → 不透明底色。
        //
        // 页面本身不需要毛玻璃 —— 它后面就是 `AppBackdrop` 的光斑。铺 material
        // 等于在光斑上再糊一层半透膜，卡片透出来的就是「光斑 + 膜」两层叠加，
        // 这正是用户说的「玻璃感太重」。
        .background(AppColor.canvas)
    }
}

// MARK: - 免写 Footer 的便捷构造
//
// 绝大多数页面没有固定底栏。Swift 能靠默认参数推断出 `Footer == EmptyView`，
// 所以 `AppScreen(title: "Orders") { … }` 照旧能编译，不用各处写第二个闭包。

extension AppScreen where Footer == EmptyView {

    /// 无固定底栏的页面。
    public init(
        title: String,
        subtitle: String? = nil,
        showsBack: Bool = false,
        trailing: [BarAction] = [],
        titleDisplayMode: TitleDisplayMode = .large,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            showsBack: showsBack,
            trailing: trailing,
            titleDisplayMode: titleDisplayMode,
            content: content,
            footer: { EmptyView() }
        )
    }
}
