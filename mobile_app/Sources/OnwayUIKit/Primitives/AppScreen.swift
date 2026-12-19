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
//     T840 更正键盘口径（取代这里旧版「系统把底栏顶到键盘上方」）：
//       · 根不再 `.ignoresSafeArea(.keyboard)` —— ScrollView 尊重键盘，键盘弹起时
//         视口缩到键盘顶，系统自动把聚焦框滚进可视区；
//       · footer 仍在 `safeAreaInset(edge: .bottom)`（T747：内容为它让出高度），
//         键盘可见时这段 inset 给聚焦框下方留出缓冲，行内错误/下一字段不被键盘切掉；
//       · footer 自己不能随键盘上浮（T640/T655：钉在屏幕底部被键盘盖住可以）——
//         监听键盘 frame 算出位移，用 `.offset(y:)` 把它视觉移回物理屏底；
//         键盘收起位移归 0，布局/绘制与原状完全一致（离屏快照不含键盘，零影响）。
//     顺带解决两件事：Tab 内页面底栏自动避开 Tab Bar；内容滚动时底栏不跟着滚走。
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
#if canImport(Combine)
import Combine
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

    /// T840：键盘可见时把 footerBar 视觉下移回屏幕物理底部（盖在键盘下面）的距离。
    /// 键盘收起时恒为 0 —— 此时布局/绘制与 T747 完全一致，离屏基线不受影响。
    @State private var footerKeyboardOffset: CGFloat = 0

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
    ///     不传即无底栏。T840：键盘弹起时底栏不随键盘上浮（钉在物理屏底、
    ///     被键盘盖住；下方仍保留 safeAreaInset 给内容缓冲）；键盘收起回到底部安全区。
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

    private var scrollContent: some View {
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
    }

    public var body: some View {
        scrollContent
            // T840：Footer 仍走 `safeAreaInset(edge: .bottom)`（T747：内容为它避让），
            // 键盘弹起时这段 inset 继续给 ScrollView 提供聚焦框下方的缓冲，行内错误/下一字段
            // 不被键盘切掉。ScrollView 的视口收缩与聚焦框滚动完全交给系统（根不再忽略键盘）。
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if hasFooter {
                    footerBar
                        .offset(y: footerKeyboardOffset)
                }
            }
            #if os(iOS)
            // T840：键盘通知只用于量 footer 的视觉位移（让底栏仍钉在屏底、盖在键盘下面，
            // 不随键盘上浮）；不手算 ScrollView inset / 不 scrollTo 聚焦框。
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                updateFooterKeyboardOffset(from: note, animation: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                updateFooterKeyboardOffset(from: note, animation: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
                resetFooterKeyboardOffset(from: note)
            }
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

    // MARK: - 键盘避让（T840）

    /// 纯函数：键盘可见时 footer 需要视觉下移的距离（仅底部停靠、横跨整窗的系统键盘）。
    ///
    /// - 当前布局：根尊重键盘 → footer 被键盘安全区顶到键盘顶 `keyboardFrame.minY`；
    /// - 目标位置：屏幕物理底部减去窗口底部安全区（home indicator）—— 与键盘收起时一致；
    /// - 位移 = `overlap - windowBottomSafeArea`（overlap = windowBounds.maxY - keyboardFrame.minY）。
    ///
    /// 浮动 / 拆分键盘（宽度小于整窗）不压缩 ScrollView，也不位移 footer（返回 0）。
    static func footerKeyboardOffset(
        keyboardFrameInWindow: CGRect,
        windowBounds: CGRect,
        windowBottomSafeArea: CGFloat
    ) -> CGFloat {
        guard keyboardFrameInWindow.width >= windowBounds.width - 1 else { return 0 }
        let overlap = windowBounds.maxY - keyboardFrameInWindow.minY
        guard overlap > windowBottomSafeArea else { return 0 }
        return overlap - windowBottomSafeArea
    }

    #if os(iOS)
    private static func keyboardAnimationDuration(from notification: Notification) -> Double {
        (notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
    }

    private func updateFooterKeyboardOffset(from notification: Notification, animation: Bool) {
        guard hasFooter,
              let window = UIApplication.shared.connectedScenes
                  .compactMap({ $0 as? UIWindowScene })
                  .flatMap(\.windows)
                  .first(where: { $0.isKeyWindow }),
              let screenFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }
        let duration = Self.keyboardAnimationDuration(from: notification)
        let frameInWindow = window.convert(screenFrame, from: nil)
        let target = Self.footerKeyboardOffset(
            keyboardFrameInWindow: frameInWindow,
            windowBounds: window.bounds,
            windowBottomSafeArea: window.safeAreaInsets.bottom
        )
        guard target != footerKeyboardOffset else { return }
        if animation {
            withAnimation(.easeOut(duration: duration)) { footerKeyboardOffset = target }
        } else {
            footerKeyboardOffset = target
        }
    }

    private func resetFooterKeyboardOffset(from notification: Notification) {
        guard footerKeyboardOffset != 0 else { return }
        let duration = Self.keyboardAnimationDuration(from: notification)
        withAnimation(.easeOut(duration: duration)) { footerKeyboardOffset = 0 }
    }
    #endif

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
/// 透明悬浮（T635，用户真机亲指定版）：不铺任何底板、不画顶部分隔线——
/// 主按钮 / 进行中小卡本身悬浮在页面内容之上，内容滚到下面时从按钮
/// 两侧透出（这正是定版要的形态）。此前不透明 canvas 底 + hairline
/// 是一整块「背板」盯住底栏，用户明确不要。
/// 键盘避让（T840）：外层 `AppScreen` 仍用 `safeAreaInset(.bottom)` 为内容保留底栏高度的
/// 滚动缓冲；键盘弹起时 `AppScreen` 用 `offset` 把底栏视觉移回物理屏底（被键盘盖住、
/// 不上浮，T640/T655），键盘收起 offset 归零、位置/渲染与基线一致。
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

// MARK: - 键盘收起规则（T749）

/// 点按落点与「窗口里所有可编辑输入控件」的关系（纯几何，可单测）。
///
/// 规则（用户真机原话）：「点文本输入框（含切到另一个输入框）不收键盘；
/// 点其它任何地方都要收键盘」。
///
/// 为什么不再只比「当前第一响应者」：那样「点另一个输入框」会被判成落在外面
/// （落点不在当前 responder 里），于是切换输入框时键盘先被收掉、再被新控件
/// 重新唤起 —— 用户看到的就是「一闪」。
public enum KeyboardDismissRule {

    /// 落点是否命中**任一**可编辑输入控件。
    ///
    /// - Parameters:
    ///   - tapPoint: 落点（与 `editableFrames` 同一坐标空间，运行时是 window 坐标）
    ///   - editableFrames: 窗口内所有 `UITextField` / `UITextView` 的 frame（同一坐标空间）
    /// - Returns: `true` = 点在输入控件上 → **不收**键盘；`false` = 收键盘
    public static func shouldKeepKeyboard(
        tapPoint: CGPoint,
        editableFrames: [CGRect]
    ) -> Bool {
        editableFrames.contains { $0.contains(tapPoint) }
    }
}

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

// MARK: - T869 玻璃页头 / 导航辅助（additive）

/// 玻璃页头的步骤信息（第 n 步，共 total 步）。
///
/// 只承载两个数：页头据此选字阶（有步骤 → `t34`，普通页 → `t40`）并画 `AppStepBar(glass: true)`。
public struct AppGlassPageStep: Equatable, Sendable {
    public let current: Int
    public let total: Int

    /// - Parameters: current 超出范围时由 `AppStepBar` 夹取（与本条一致，不崩）。
    public init(current: Int, total: Int = 4) {
        self.current = current
        self.total = max(total, 1)
    }
}

/// T869 玻璃页头：毛玻璃返回圆钮（44×44）+ 大标题 + 副标题 + 可选玻璃步骤条。
///
/// 对照设计 `components/10-nav.png` 与步骤页（如 22-carry-step2-time）：
///   · 返回圆钮顶边距屏幕顶 54pt（`AppGlassBackButton.topInset`）；
///   · 步骤页标题 `t34`（普通页 `t40`）、副标题 `t15/ink2`、步骤条 `AppStepBar(glass: true)`；
///   · 全部颜色/字阶来自 `AppGlass*`，深浅自动跟随；图标走 `AppGlyphView`（经 AppGlassBackButton）。
///
/// 不改 `AppScreen` 既有系统导航栏：旧页面继续用旧 chrome（零漂移）；
/// 玻璃页面把本页头放在内容顶部即可（可与 `AppGlassCanvas` / `AppGlassCard` 自由组合）。
///
/// 用法：
/// ```swift
/// ZStack {
///     AppGlassCanvas()
///     ScrollView {
///         VStack(alignment: .leading, spacing: AppSpacing.lg) {
///             AppGlassPageHeader(
///                 title: "时间",
///                 subtitle: "第 2 步，共 4 步",
///                 step: AppGlassPageStep(current: 2, total: 4),
///                 backLabel: "返回",
///                 onBack: { dismiss() }
///             )
///             …
///         }
///         .padding(.horizontal, AppSpacing.pageHorizontal)
///     }
/// }
/// ```
public struct AppGlassPageHeader: View {

    private let title: String
    private let subtitle: String?
    private let step: AppGlassPageStep?
    private let backLabel: String
    private let onBack: (() -> Void)?

    /// - Parameters:
    ///   - title: 页面大标题（步骤页 `t34`、普通页 `t40`）。
    ///   - subtitle: 标题下的一句说明（`t15/ink2`）；`nil` 不占位。
    ///   - step: 步骤信息；非 nil 时画 `AppStepBar(glass: true)`，并把标题字阶降到 `t34`。
    ///   - backLabel: 返回圆钮的读屏文案（调用方本地化；如 "返回"）。
    ///   - onBack: 返回动作；`nil` 不画返回圆钮（Tab 根页）。
    public init(
        title: String,
        subtitle: String? = nil,
        step: AppGlassPageStep? = nil,
        backLabel: String = "Back",
        onBack: (() -> Void)? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.step = step
        self.backLabel = backLabel
        self.onBack = onBack
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let onBack {
                AppGlassBackButton(accessibilityLabel: backLabel, action: onBack)
                Spacer().frame(height: AppSpacing.md)
            }

            Text(title)
                .appGlassType(step == nil ? .t40 : .t34)
                .foregroundStyle(AppGlassColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if let subtitle {
                Text(subtitle)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }

            if let step {
                AppStepBar(current: step.current, total: step.total, glass: true)
                    .padding(.top, AppSpacing.sm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if canImport(UIKit)
extension UIView {
    /// 当前第一响应者（UIKit 无现成公开 API，递归问子视图）。
    /// UIWindow 继承 UIView，本扩展一并覆盖。
    var firstResponder: UIResponder? {
        if isFirstResponder { return self }
        for subview in subviews {
            if let responder = subview.firstResponder { return responder }
        }
        return nil
    }

    /// 本视图子树里所有**可编辑文本输入控件**在 `window` 里的 frame（T749）。
    ///
    /// 覆盖 SwiftUI `TextField` / `SecureField`（底层都是 `UITextField`）、
    /// `ObservableField` 的原生输入、`AppSheet` 抽屉里的输入 —— 它们同在一个
    /// 窗口层级下，只要遍历整棵子树就能全部拿到，不依赖页面是否用 `AppScreen`。
    func editableTextFrames(in window: UIWindow) -> [CGRect] {
        var frames: [CGRect] = []
        collectEditableTextFrames(into: &frames, window: window)
        return frames
    }

    private func collectEditableTextFrames(into frames: inout [CGRect], window: UIWindow) {
        let isEditableText = (self is UITextField) || (self is UITextView)
        // `isUserInteractionEnabled` 为假的控件点不到，不算「可点进去的输入框」；
        // 但 SwiftUI 会把真正的输入控件包一层容器，容器本身不可交互、控件可交互，
        // 所以这里只跳过**控件自身**不可交互的情况。
        if isEditableText, isUserInteractionEnabled, !isHidden, alpha > 0.01 {
            frames.append(convert(bounds, to: window))
        }
        for subview in subviews {
            subview.collectEditableTextFrames(into: &frames, window: window)
        }
    }
}

/// 全窗口键盘收起收集器（T749）：挂在窗口根视图上，**只听不拦截**。
///
/// 与 T655 那版的关键差别：
///   · 判定从「是否落在当前第一响应者内」改成「是否落在**任一**输入控件内」
///     —— 切换输入框不再误收键盘；
///   · 安装位置从 `AppScreen` 的 overlay 提到窗口层（`RootView` 一次），
///     因此 `AppSheet` 抽屉、弹窗、任何 overlay 里的点按同样被覆盖；
///   · 全窗口只装一次（同一 window 上重复调用会复用已有识别器，不叠加）。
private struct KeyboardDismissTapCatcher: UIViewRepresentable {

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// 识别器挂在窗口根视图上，同一窗口只允许一个（防重复安装）。
        static let recognizerName = "OnwayKeyboardDismissTap"

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool { true }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let window = recognizer.view?.window else { return }
            let point = recognizer.location(in: window)

            // 点在任一输入控件上 → 保持键盘，让该控件正常聚焦 / 切换焦点。
            let frames = window.editableTextFrames(in: window)
            guard !KeyboardDismissRule.shouldKeepKeyboard(tapPoint: point, editableFrames: frames)
            else { return }

            // 点到别处 → 收键盘。不拦截该次点击：识别器
            // `cancelsTouchesInView = false` + 同时识别，按钮/行照常生效。
            //
            // `resignFirstResponder` 走 `sendAction` 而非直接对 responder 调用：
            // 这样 SwiftUI 的 `@FocusState` / `ObservableField` 的焦点绑定能收到
            // 系统的 resign 事件并同步为 false（真机实测：直接 resign 控件实例
            // 时 SwiftUI 的绑定会滞后一拍，下一次点同一输入框要先「重置」一次）。
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil, from: nil, for: nil
            )
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        // 延迟到下一轮 runloop：makeUIView 时尚在 hosting 链上、window 未定。
        DispatchQueue.main.async { [weak view] in
            guard let host = view?.window?.subviews.first else { return }
            // 同一窗口只装一次：已经装过就不再叠加（RootView 重建不会积累识别器）。
            let alreadyInstalled = host.gestureRecognizers?.contains {
                $0.name == Coordinator.recognizerName
            } ?? false
            guard !alreadyInstalled else { return }

            let recognizer = UITapGestureRecognizer(
                target: context.coordinator,
                action: #selector(Coordinator.handleTap(_:))
            )
            recognizer.name = Coordinator.recognizerName
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = context.coordinator
            host.addGestureRecognizer(recognizer)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

private struct KeyboardDismissOnOutsideTapModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay {
            KeyboardDismissTapCatcher()
                .allowsHitTesting(false)
        }
    }
}

public extension View {
    /// 安装**全窗口**的键盘收起规则（T749），全 App 只装一次。
    ///
    /// 规则：点任一可编辑输入控件 → 不收键盘（正常聚焦/切焦点）；
    /// 点其它任何地方 → 收键盘，且不拦截该次点击。
    ///
    /// 挂载点：`OnwayApp.swift` 的 `RootView`（窗口层），因此覆盖所有
    /// `AppScreen` 页面、`AppSheet` 抽屉、弹窗与任何 overlay。
    /// 不要在单个页面上重复调用（同一窗口会复用识别器，但语义上只需要一次）。
    func keyboardDismissOnOutsideTap() -> some View {
        modifier(KeyboardDismissOnOutsideTapModifier())
    }
}
#endif
