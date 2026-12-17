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
#if canImport(UIKit)
import UIKit
#endif

/// 导航标题形态（T422 V5，T747 提到文件级）。
///
/// 为什么不在 `AppScreen` 里做嵌套类型：`AppScreen` 是泛型类型，引用它的嵌套类型
/// 必须把两个泛型参数写全（`AppScreen<A, B>.TitleDisplayMode`），而这两个参数与
/// 「标题大/小」毫无关系；写在页面参数上还会把泛型推断串到页面自己的返回类型。
/// 提到文件级后，调用方直接写 `AppScreenTitleDisplayMode.inline` 或 `.inline`。
public enum AppScreenTitleDisplayMode: Sendable, Equatable {
    case large
    case inline
}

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
    /// 兼容别名：枚举本体已提到文件级（T747）—— 它是纯值类型、与泛型无关，
    /// 嵌在泛型类型里会让调用方被迫写 `AppScreen<X, Y>.TitleDisplayMode`，
    /// 还容易把泛型参数推断串到页面自己的返回类型上。
    public typealias TitleDisplayMode = AppScreenTitleDisplayMode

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
        // ── 顶部避让：完全交给系统，只避让一次（T522）──────────────────
        //
        // 历史：T477 曾在此加一层 GeometryReader 手算补量
        // 顶部安全区减固定常数，按主页展开态调的补量。子页面被 push
        // 进来后 safeAreaInsets.top 达 ~260pt（状态栏 + 大标题展开区 +
        // 导航栏区叠加计入），减 165 仍剩 ~95pt 补量，与系统已在
        // ScrollView 顶部为展开区预留的 106pt 叠加成约 200pt 纯空白
        // ——用户真机看到的「大空白、返回按钮飘空」即此。
        //
        // T522 删掉该补量：ScrollView 默认尊重安全区，大标题展开区由
        // 系统自然推到栏下；滚动滑入栏下的内容仍由 T502 的栏底
        // （canvas 挡穿透、顶部透明滚动浮现）遮挡，不回到穿透。
        // 若某页首行被栏底切半，正确做法是查该页的 titleDisplayMode，
        // 而不是在此再写死一个常数补量（常数必然在另一类页面上算错）。
        ScrollView {
            stack
        }
        // T522 修：原 `.contentMargins(.top, 0)` 把系统给大标题展开区
        // 预留的顶部边距清零，与上面删掉的手算补量叠加后首行被栏底切半。
        // 现删此行，让系统唯一一次避让（展开区自然推内容到栏下）。
        .scrollIndicators(.hidden)
        // Form / List 的默认底色会盖住背影，必须关掉
        .scrollContentBackground(.hidden)
        // 键盘出现时下拉收起，是全屏表单的标准手势。
        // `.interactively` 允许用户跟手拖动，比一拖就收更自然。
        .scrollDismissesKeyboard(.interactively)
        // T640/T655 键盘口径：点任意**非输入的空白区**收键盘；点输入框不收。
        //
        // T655 P0 修复（用户真机：点输入框键盘一闪即收）：T640 的
        // `simultaneousGesture(TapGesture)` 只判「点了」不判「点在哪」，而
        // 登录输入是 `ObservableField` 外层 `.onTapGesture { isFocused = true }`
        // （AppTextField.swift:485）——simultaneous 下同一次点击两个 onEnded
        // 都跑：外层先聚焦弹键盘，手势紧跟着 resign，自己刚聚焦就被自己退掉。
        //
        // 修法选**落点命中测试**（不用聚焦时间窗）：挂在最底层的 UIKit
        // 点按识别器（`KeyboardDismissTapCatcher`，不拦截触摸、与一切手势
        // 同时识别）拿到落点的 window 坐标，resign 前与当前第一响应者
        // （输入控件）在窗口中的 bounds 比对——落点在控件内 = 点的是输入框
        // 本身，不 resign；落点在控件外 = 空白区，resign。依据：判据是空间
        // 关系、确定性，不依赖先后时序竞态（时间窗法在慢速点击/连点下仍会
        // 误判）；`SpatialTapGesture` 的本地坐标在 ScrollView 里是随内容
        // 偏移的坐标系、拿不到 contentOffset 换算到 window，故走 UIKit
        // 识别器的 window 坐标。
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
        // T655 空白点按收集器（全屏 overlay 最底层）：祖先 view 的识别器能
        // 收到落在子控件上的触摸；cancelsTouchesInView=false + 同时识别
        // 保证不吞任何子元素操作，落点只用于「点是否在输入框内」判定。
        .overlay {
            #if canImport(UIKit)
            KeyboardDismissTapCatcher()
            #else
            EmptyView()
            #endif
        }
        // ── 底栏：**只让滚动内容避让，不盖内容**（T747）───────────────
        //
        // 历史（T640）：footer 曾放 `.overlay(alignment: .bottom)`，目的是让底栏
        // 「不随键盘上浮」。overlay 不参与布局 —— 内容区不会为它让出高度，
        // 于是最后一张卡被压在底栏下面（用户真机：Review 的金额卡被「提交请求」遮住，
        // 且必须下滑才能看到全部）。`stack` 底部那 56pt 只是尾部呼吸距，
        // 而 `AppFooterBar` 实测高约 69pt（44 按钮 + 12+12 padding + 0.5 分隔线），
        // 56 < 69，正好差一截。
        //
        // 修法：`.safeAreaInset(edge: .bottom)` —— 内容区由系统自动让出底栏高度，
        // 滚到底时最后一张卡完整可见，且**底栏仍然固定**（不是随内容滚走）。
        //
        // 键盘口径保持不变（T640/T655 两条都还在，只是不再靠 overlay 实现）：
        //   · 整页根继续 `.ignoresSafeArea(.keyboard, edges: .bottom)`：键盘弹起时
        //     ScrollView frame 不缩，底栏锚点不动 —— 即「footer 不随键盘上浮」；
        //   · 聚焦框可见性仍靠 ScrollView 系统滚动 + `.scrollDismissesKeyboard`；
        //   · T655 的 `KeyboardDismissTapCatcher` 挂在更底层 overlay，未动。
        // 换句话说：safeAreaInset 只负责「内容别被盖」，键盘行为一行没改。
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if hasFooter {
                footerBar
            }
        }
        #if os(iOS)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        #endif
        .navigationTitle(title)
        // navigationBarTitleDisplayMode / topBarLeading / topBarTrailing 都是 iOS 专有。
        // 快照测试跑在 macOS 宿主上，不加条件编译整个组件库在那里编不过——
        // 这是本项目已有的坑（见 AppTextField 的 keyboardType 处理）。
        #if os(iOS)
        .navigationBarTitleDisplayMode(titleDisplayMode == .inline ? .inline : .large)
        // ── 导航栏底（T471 引入、T502 收紧）：滚到栏下才浮现，顶部透明 ────
        //
        // T471 修的是「页面上滚时大标题与卡片文字叠在一起」：此前从未给
        // 导航栏任何背景，内容会从内联标题字下面穿过去。T471 的修法是
        // 强制可见的栏底 + 指定底色——底色可遮挡是对的，但强制可见
        // 按系统语义是「无论滚到哪都保持可见」，于是
        // 页面停在顶部时栏底也被强制画出，形成一条常驻背板（用户真机
        // 反馈「顶部又背板，不符合 UI 风格」）。
        //
        // T502 只去掉 `.visible` 一行：visibility 回到系统默认 `.automatic`，
        // 栏底随 List/ScrollView 的落点浮现——顶部透明、滚上去才出现底色，
        // 仍保留 T471 的 canvas 底色挡穿透。只用 SwiftUI 系统 API
        //（不自绘假栏、不引 UIKit appearance 代理、不加 hard 边缘效果）。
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

    /// T655：落点在当前第一响应者（输入控件）bounds 内时不退键盘。
    ///
    /// 落点是 window 坐标（UIKit 识别器 `location(in: window)`），控件 bounds
    /// 转到 window 后直接 `contains` 比对。无第一响应者（键盘本就没起）或
    /// 第一响应者不是视图类时无可退、直接返回。
    fileprivate static func dismissKeyboardIfTapIsOutsideFirstResponder(at windowPoint: CGPoint) {
        #if canImport(UIKit)
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: \.isKeyWindow),
            let responder = window.firstResponder,
            let responderView = responder as? UIView
        else { return }

        let responderFrame = responderView.convert(responderView.bounds, to: window)
        guard !responderFrame.contains(windowPoint) else { return }

        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
        #endif
    }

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
/// 透明悬浮（T635，用户真机亲指定版）：不铺任何底板、不画顶部分隔线——
/// 主按钮 / 进行中小卡本身悬浮在页面内容之上，内容滚到下面时从按钮
/// 两侧透出（这正是定版要的形态）。此前不透明 canvas 底 + hairline
/// 是一整块「背板」盯住底栏，用户明确不要。
/// 键盘避让仍靠外层 `safeAreaInset(.bottom)` 把整条顶上去，行为不变。
public struct AppFooterBar<Content: View>: View {

    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            // 底部留白只避开 home indicator；有 Tab Bar 时系统会再叠一层
            // 安全区，不需要手算 —— 旧版硬编码 96pt 猜错了几个页面。
            .padding(.bottom, AppSpacing.md)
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

#if canImport(UIKit)
private extension UIView {
    /// 当前第一响应者（UIKit 无现成公开 API，递归问子视图）。
    /// UIWindow 继承 UIView，本扩展一并覆盖。
    var firstResponder: UIResponder? {
        if isFirstResponder { return self }
        for subview in subviews {
            if let responder = subview.firstResponder { return responder }
        }
        return nil
    }
}

/// T655 空白点按收集器（UIViewRepresentable 桥）：识别器挂在窗口根视图上，
/// 只听、不拦截。
///
/// 不能挂在自身占位 `UIView` 上（真机实测收不到触摸）：本 view 在 overlay
/// 里是 ScrollView 的子视图，触摸命中点在内容视图上、不经过它。挂到
/// `window` 的根视图（整页的祖先）则一切触摸必经——命中测试在回调里做。
/// `cancelsTouchesInView = false` + delegate 同时识别：子元素的 Button /
/// 可点行 / 输入框点击全部照常被接收，本收集器只是事后拿到落点。
private struct KeyboardDismissTapCatcher: UIViewRepresentable {
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool { true }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let window = recognizer.view?.window else { return }
            let point = recognizer.location(in: window)
            AppScreen<EmptyView, EmptyView>.dismissKeyboardIfTapIsOutsideFirstResponder(at: point)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        // 延迟到下一轮 runloop：makeUIView 时尚在 hosting 链上、window 未定；
        // 下一轮 window 已就位时挂到 window 根视图。
        DispatchQueue.main.async { [weak view] in
            guard let host = view?.window?.subviews.first else { return }
            let recognizer = UITapGestureRecognizer(
                target: context.coordinator,
                action: #selector(Coordinator.handleTap(_:))
            )
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = context.coordinator
            host.addGestureRecognizer(recognizer)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
#endif
