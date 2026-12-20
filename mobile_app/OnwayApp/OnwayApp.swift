// OnwayApp —— iOS App 外壳
//
// 存在的唯一理由：在此之前这个包只有 library，**没有任何 App 入口**。
// 所有界面验证都是离屏的（`ImageRenderer` 烘图 + `swift test`），
// 从来没有一帧真正显示在屏幕上过。离屏渲染正确 ≠ 界面能用：
// 键盘会不会遮住输入框、点击有没有反应、登录成功后跳不跳页，一条都没验过。
//
// 本文件现在管两件事：
//   1. 未认证 → 认证流程（AuthFlowRoot：登录页起步，可切到注册页）
//   2. 已认证 → 四 Tab 壳（Send / Carry / Orders / Me）
//
// ═══════════════════════════════════════════════════════════════════════════
// 2026-12-11 修订：三个 Tab + 页内分段 → 四个 Tab（推翻 2026-12-10 的裁定）
// ═══════════════════════════════════════════════════════════════════════════
//
// 上一版把「发布寄件」与「发布承运路线」做成**首页内的分段**
// （`HomeView` 里的 `AppSegmentedControl`），理由是「同一个账号的两种工作流，
// 不是两种身份」。那条理由在**账号模型**上仍然成立 —— 它至今没错：
// 一个 User 账号既能寄件也能承运，没有「切换身份」这件事。
//
// 但「账号模型上没有身份切换」**推不出**「界面上不该有两个入口」。
// 这是上一版把两件事混成一件的地方：
//
//   · 账号模型（谁能做什么）—— 一个账号，两种工作流，无身份。
//   · 信息架构（入口怎么摆）—— 两条工作流各有自己的首页、自己的表单链、
//     自己的订单视图。它们不是同一个页面的两种内容，是**两个不同的首页**。
//
// 把两条完整工作流塞进一个页面的分段里，代价是：
//   · 分段控件常驻首屏，占掉设计图里留给「主操作卡」的位置
//   · 两段共用一条导航栈，B 组（寄件 4 步）与 C 组（承运 5 步）的返回目标
//     会在同一个栈里互相干扰
//   · 每个新页面都要回答「我在哪一段下」，而这个问题本身没有答案
//
// 现在按设计图对齐：四个根 Tab，各自一条导航栈。
// 基准：`mobile_app/DesignPreview/DesignPreview/DesignPreviewApp.swift` 的
// `MainTabView`，渲染效果见 `docs/design/glass-shots-v2/` 的 04-send-home /
// 14-carry-home。
//
// ⚠ 那条**不能**跟着一起丢的约束：仍然没有「身份」概念。
//   Tab 是**入口分组**，不是身份选择。所以：
//     · 不做「你还没成为承运方」这类提示
//     · 不做注册时的身份二选一
//     · 不在任何地方写 sender / carrier 这类把人当身份的名词
//   文案里用动词（Send / Carry），与 `HomeSegment` 当初的命名取舍同源。

import SwiftUI
import OnwayDomain
import OnwayData
import OnwayUI
import OnwayUIKit

@main
struct OnwayApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

// MARK: - 根视图：认证 ↔ 四 Tab 壳

/// 根视图。只做一件事：决定当前该显示认证流程还是 Tab 壳。
///
/// 状态只有 `isAuthenticated` 一个布尔，刻意不做更复杂的会话模型——
/// 真正的会话状态（token 过期、401 踢出）属于后续卡，这里先给一个
/// 能真的登录进去、看到首页的最小可运行外壳。
struct RootView: View {

    @State private var isAuthenticated = false

    /// 全 App 的依赖，在根视图里构造一次。
    ///
    /// 为什么放在这里而不是 `OnwayApp`：`AppDependencies` 标了 `@MainActor`，
    /// 由视图持有最省事；`@State` 保证只构造一次，不会因为重绘反复 new。
    ///
    /// ⚠️ T279 之前 `AppDependencies` **根本不在 Xcode 工程里**（pbxproj 零引用），
    /// 所以这一行从来没被执行过 —— `AppEnvironment.mode` 不管写什么，
    /// 对运行中的 App 都没有影响。文件已加进工程，现在它真的生效了。
    @State private var dependencies = AppDependencies()

    /// 启动时是否已由「自动登录」判定为已认证。
    ///
    /// 只在 DEBUG 且带 `-uitest-autologin` 时才可能为真，其余情况恒为 false
    /// （默认行为不变：进欢迎页）。判定本身走真实链路，见下方
    /// `.task` 与 `UITestAutoLogin` 的注释。
    @State private var didBootstrapUITestSession = false

    var body: some View {
        Group {
            if isAuthenticated || didBootstrapUITestSession {
            // 已认证：四 Tab 壳。
            //
            // 外面不再套 NavigationStack——每个 Tab 自己的页面（HomeView 等）
            // 内部已经有 AppScreen 提供的导航骨架；再套一层会让标题出现两次。
            MainTabView(dependencies: dependencies, onSignOut: { signOut() })
                // 定位从根注入，Tab 根页面保持零参构造（G-23 依赖这个形状）。
                .environment(\.locationProvider, dependencies.location)
            } else {
            // 未认证：认证流程。
            //
            // AppScreen 用 `.navigationTitle` + `.toolbar` 渲染标题与导航栏，
            // 两者都需要 NavigationStack 祖先。没有它，页面能显示但**标题不会出现**
            // （首次截图就是这样：内容正确，顶部空着）。
            NavigationStack {
                AuthFlowRoot(
                    tokenStore: dependencies.tokenStore,
                    onAuthenticated: { isAuthenticated = true }
                )
            }
            }
        }
        // T749：全窗口键盘收起规则（只在这里装一次）。
        //
        // 规则：点任一可编辑输入控件（SwiftUI TextField / SecureField、
        // ObservableField 的原生输入、AppSheet 抽屉里的输入）→ 不收键盘，
        // 让该控件正常聚焦/切焦点；点其它任何地方（页面空白、按钮、非输入控件、
        // 抽屉/弹窗里也一样）→ 收键盘，且**不拦截**该次点击。
        //
        // 为什么装在窗口层而不是每个页面：原来挂在 `AppScreen` 的 overlay 上，
        // 于是 AppSheet 抽屉、弹窗、任何 overlay 里的点按都不在覆盖范围；
        // 且判定只看「当前第一响应者」，切换输入框会被误判成落在外面而收键盘。
        // 挂在 RootView（窗口根）后，所有页面与所有弹层共用同一套规则。
        .keyboardDismissOnOutsideTap()
        .task {
            // T557：仅在 DEBUG + 带 `-uitest-autologin` 时生效；
            // 其余情况这里什么都不做（`bootstrapUITestSessionIfRequested` 第一行就返回）。
            #if DEBUG
            if !didBootstrapUITestSession {
                didBootstrapUITestSession = Self.bootstrapUITestSessionIfRequested(
                    dependencies: dependencies
                )
            }
            #endif
        }
    }

    /// T919：真正的登出动作（「退出登录」确认后才走到这里）。
    ///
    /// 三件事：
    ///  1. **清 token**：`dependencies.tokenStore.clear()`（与 `AuthFlowRoot` 注入的同一份 store；
    ///     `AuthRepository` 没有服务端 logout 接口，现有会话就靠 tokenStore 这一份）；
    ///  2. 撤掉 UI 测试自动登录态 `didBootstrapUITestSession`（否则 tab 壳的入口条件仍为真）；
    ///  3. `isAuthenticated = false` → 回到认证流程的初始态（A1 欢迎页）。
    ///
    /// 登出后 `MainTabView` 整体移出层级，`selection` / 各页 `@State` 随之销毁；
    /// 重新登录会新建一份 Tab 壳（默认回到首页 Tab，状态干净）。
    private func signOut() {
        try? dependencies.tokenStore.clear()
        didBootstrapUITestSession = false
        isAuthenticated = false
    }
}

// MARK: - 自动登录引导（T557）

#if DEBUG
extension RootView {

    /// 若本次启动带了自动登录参数，按**真实冷启动恢复链路**判定会话。
    ///
    /// 三步与用户重开 App 时完全一致：
    /// 1. 把一枚结构合法的 JWT 写进**容器那份** tokenStore
    /// 2. `AuthViewModel.restoreSession()` 解析它的 `exp` / `sub`
    /// 3. 只有 `session.isUsable` 为真才进已认证态
    ///
    /// 所以它验证的是真门禁，不是绕过门禁。token 过期或结构坏了会照样回到
    /// 欢迎页——这正好也是「默认行为不变」的自证。
    ///
    /// 用 `@MainActor` 是因为 `AuthViewModel` 与 `AppDependencies` 都是主隔离的。
    @MainActor
    static func bootstrapUITestSessionIfRequested(dependencies: AppDependencies) -> Bool {
        guard UITestAutoLogin.isRequested else { return false }

        do {
            try dependencies.tokenStore.write(UITestAutoLogin.sessionToken())
        } catch {
            // 写不进 token（Keychain 被锁等）→ 当未登录处理，绝不崩。
            return false
        }

        let viewModel = AuthViewModel(
            repository: dependencies.auth,
            tokenStore: dependencies.tokenStore
        )
        viewModel.restoreSession()
        return viewModel.session.isUsable
    }
}
#endif

// MARK: - 四 Tab 壳

/// 四个根 Tab。
///
/// 用 `enum` 而不是散落的 `tag` 整数：`switch` 能穷尽检查，
/// 将来加 Tab 时编译器会指出所有需要补的地方。
///
/// ⚠ 这个枚举**不是**身份模型。四个 case 是四个入口分组，
///   一个 User 账号同时拥有全部四个，不存在「我当前是哪个」。
enum MainTab: Hashable, CaseIterable {

    /// 寄件（Send）—— 设计图 tab 1
    case home
    /// 订单（Orders）—— 设计图 tab 3
    ///
    /// 承运（Carry）不再是一个独立 Tab（T337，用户裁定「顺路带可以移除了，
    /// 统一首页切换」）。承运入口在首页顶部的 Send / Carry 分段里，
    /// 与寄件共用同一页、同一栈 —— 撤掉这一 Tab 就是为了消掉
    /// 「同一个功能两个入口、路由状态还分开」的混乱。
    case orders
    /// 我的（Me）—— 设计图 tab 4
    case me

    /// Tab 文案的 L10n key。key 与文案里都只有视图名，没有身份名词。
    var titleKey: String {
        switch self {
        case .home:   return "home.tab.home"
        case .orders: return "home.tab.orders"
        case .me:     return "home.tab.me"
        }
    }

    /// T868：悬浮玻璃 TabBar 的语义图标 key（走 `AppGlyphView`；当前映射到 SF Symbols）。
    /// 与设计稿 `pages/04-send-home` 底栏一致：首页 = house / 订单 = list.bullet.rectangle / 我的 = person.crop.circle。
    var glyph: AppGlyph {
        switch self {
        case .home:   return .home
        case .orders: return .orders
        case .me:     return .me
        }
    }

    /// SF Symbol 名。与 `DESIGN-SYSTEM` 的图标口径一致，不引入自定义图标资源。
    ///
    /// 四个符号与设计图 `DKIcon.Nav` 一一对应，唯一一处有意不同见 `.home` 的注释。
    var systemImage: String {
        switch self {
        case .home:
            // 设计图 DKIcon.Nav.send 用的是 `paperplane`，本卡明确要求
            // `shippingbox`（包裹箱）。两者语义都能表达「寄件」，
            // 但 `shippingbox` 与本项目「包裹 / 体积 / 重量」这条主线更贴，
            // 且与 `.carry` 的 `car` 在轮廓上区分度更高（两个都是填充面时，
            // paperplane 与 car 在 20pt 下都偏细长）。
            // 这条差异由卡面指定，不是笔误。
            return "shippingbox"
        case .orders: return "list.bullet.rectangle"
        case .me:     return "person.crop.circle"
        }
    }
}

/// Tab 壳。四个 Tab 各自是一个页面根，彼此不共享导航栈。
struct MainTabView: View {

    /// 全 App 仓储组装（由 `RootView` 注入，与 `dependencies` 同一份）。
    ///
    /// T428 起把 `requests` 传给 `HomeView`：司机接单真调
    /// `RequestRepository.acceptRequest`。`HomeView()` 仍可零参构造
    /// （默认参数兜底，G-23 不破），这里显式传根注入的实例，
    /// 与 `orders` 现走种子默认的局限并存 —— 根注入统一是后续卡的事，
    /// 本卡只把接单链路接到根仓储，不顺手改取消链。
    let dependencies: AppDependencies

    /// T919：登出回调由根（`RootView`）注入；Me 页 `ProfileView(onSignOut:)` 用。
    /// 默认空闭包只为 `#Preview` 保持 `MainTabView(dependencies:)` 可零改动构造。
    private let onSignOut: () -> Void

    init(dependencies: AppDependencies, onSignOut: @escaping () -> Void = {}) {
        self.dependencies = dependencies
        self.onSignOut = onSignOut
    }

    @State private var selection: MainTab = .home
    /// T868：推入页（`HidesTabBarOnPush` 置 `AppTabBarHiddenKey`）时隐藏底部悬浮玻璃栏。
    @State private var hidesGlassTabBar = false
    /// T919：「退出登录」原生确认弹窗的开关。点按钮只置真；确认才调 `onSignOut()`。
    @State private var isShowingSignOutConfirmation = false

    /// 玻璃 TabBar 的三项：语义 glyph 走 `AppGlyph`（当前 SF Symbols），文案走 L10n。
    private var glassTabs: [AppGlassTab<MainTab>] {
        MainTab.allCases.map { tab in
            AppGlassTab(id: tab, glyph: tab.glyph, title: L10n.text(tab.titleKey))
        }
    }

    var body: some View {
        // T868（玻璃重设计 ⑫ 全局收口）：底部栏换成设计稿的悬浮玻璃胶囊 `AppGlassTabBar`
        // （选中胶囊 soft2 + teal 图标/文案，画布透视浮层 `glassSurface(.floating)`，距底 18 / 左右 20 / 高 68）。
        //
        // 为什么不用系统 `TabView` 的自带底栏：
        //   · iOS 26 的 Liquid Glass 胶囊底是系统自画的样式（T503 实测 `.toolbarBackground` /
        //     `.toolbar(.hidden)` / `.toolbarVisibility` 均被忽略，藏不掉，见 T503/T572 记录）；
        //   · 设计稿 04/05/20/13 的底栏 = 高 68 的悬浮胶囊 + 选中 soft2 片 + teal；
        //     系统栏无法调成这个样式 → 只能「收起系统 TabView，等价方案自建三页容器」。
        //
        // 保活：三页常驻 ZStack，选中态切 `opacity` / `allowsHitTesting` / `accessibilityHidden`
        // —— 各页内部的 NavigationStack 路径与 `@State` 不销毁，与系统 TabView 的保活语义一致
        // （这是 T503 自绘容器用过、T572 之前实测过的同一套做法）。
        //
        // 推入页隐藏：仍然认 T747「推入页无底栏」——推入的页面挂着 `HidesTabBarOnPush`
        // （在 `NavigationStack` 目的地里），它除了保留原 `.toolbar(.hidden, for: .tabBar)`，
        // 还发 `AppTabBarHiddenKey` 偏好；这里 `onPreferenceChange` 收到 true 就把悬浮栏收起，
        // 回根页时偏好回落 false 自动恢复。
        ZStack {
            page(.home)
            page(.orders)
            page(.me)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !hidesGlassTabBar {
                AppGlassTabBar(items: glassTabs, selection: $selection)
            }
        }
        .onPreferenceChange(AppTabBarHiddenKey.self) { hidden in
            hidesGlassTabBar = hidden
        }
    }

    /// 一个 Tab 的根页面。三页同时存在于层级里（保活）；非选中页透明且不接收点击/读屏。
    @ViewBuilder
    private func page(_ tab: MainTab) -> some View {
        Group {
            switch tab {
            case .home:
                HomeView(requests: dependencies.requests, routes: dependencies.routes)
            case .orders:
                OrdersListView(routes: dependencies.routes)
            case .me:
                // T919：必须把 onSignOut 传下去 —— 原来写 `ProfileView()` 用默认空闭包，
                // 「退出登录」点了没反应（T908 全量验收 P1-3）。
                //
                // 点按钮 → `ProfileView` 的 onSignOut 回调只把 `isShowingSignOutConfirmation` 置真
                // → 这里挂的**居中系统原义 `.alert`**（不手绘 chrome）：
                //   · 标题「退出登录？」+ 说明「退出后需重新登录。」（文案走 L10n → MeCopy）
                //   · 「取消」（role .cancel，可见可点）→ 留在我的页，不改状态
                //   · 「退出登录」（role .destructive）→ 才调 `onSignOut()`（RootView 清 token + 回认证）
                //
                // T939（T930 iOS 27 实机复测 P2-01/P2-02）：原 `.confirmationDialog` 在 iOS 26/27
                // 呈**锚定 popover** —— `role: .cancel` 被系统吸收成「点外部」，画面/AX 树里都没有
                // 可见的「取消」按钮；且红色确认按钮的命中区（y776..824）与底部悬浮玻璃 TabBar 的
                // 「订单」（y760..816）重叠：点按钮中心弹窗消失、却把 Tab 切到订单仍登录。改成
                // **居中 `.alert`**：两个按钮都在系统模态里可见、居中模态不与底部浮条命中区重叠。
                ProfileView(onSignOut: { isShowingSignOutConfirmation = true })
                    .alert(
                        MeCopy.signOutConfirmTitle,
                        isPresented: $isShowingSignOutConfirmation,
                        actions: {
                            Button(MeCopy.signOutCancel, role: .cancel) {
                                // 取消：什么都不做 —— 留在我的页，不改状态。
                            }
                            Button(MeCopy.signOutConfirm, role: .destructive) {
                                onSignOut()
                            }
                        },
                        message: {
                            Text(MeCopy.signOutConfirmMessage)
                        }
                    )
            }
        }
        .opacity(selection == tab ? 1 : 0)
        .allowsHitTesting(selection == tab)
        .accessibilityHidden(selection != tab)
    }
}



// MARK: - 认证流程入口

/// 认证流程的最小宿主：欢迎页 / 登录页 / 注册页三态切换。
///
/// 用真实的 `AuthViewModel`，但仓储是 `AuthRepositoryMock`——
/// 本期后端未接入，Mock 与 Live 共用同一个 `AuthRepository` 协议，
/// 将来换成真实实现时这个文件一行都不用改。
struct AuthFlowRoot: View {

    /// 认证流程的三个落点。用 `enum` 而不是散落的布尔：
    /// `switch` 能穷尽检查，将来加一步时编译器会指出所有需要补的地方。
    ///
    /// - `.welcome`：首屏。A1 欢迎页，两条入口（Create account / Sign in）
    /// - `.login(prefillEmail:)`：登录两步流程，带一个预填邮箱
    /// - `.register`：注册表单
    ///
    /// ⚠ 已知缺口：登录页 / 注册页**没有**回到 `.welcome` 的路径。
    ///   那需要一个 `onBack` 闭包，而 `LoginStepView` / `RegisterView` 的
    ///   `init` 里没有这个参数，`AppScreen` 的返回键又走 `@Environment(\.dismiss)`，
    ///   需要 `NavigationStack` 祖先 —— 本结构是三态切换，不是导航栈。
    ///   补齐要动那两个文件的签名，属于另一张卡，不在本卡范围内。
    private enum Step {
        case welcome
        case login(prefillEmail: String)
        case register
    }

    /// 认证成功回调。由 `RootView` 传入，用于切到 Tab 壳。
    ///
    /// 两个页面共用同一个回调：登录成功与注册成功之后要做的事完全一样，
    /// 分成两个闭包只会让「有一处忘了接」变成可能。
    private let onAuthenticated: () -> Void

    /// 注入的 token 存储（T557）。
    ///
    /// 默认 `nil` = 自建一份，保持 `AuthFlowRoot()` 零参可构造（`#Preview` 与
    /// 既有调用方不受影响）。`RootView` 会传容器那份，让登录写入与仓储读取
    /// 落在同一个实例上 —— 这正是 G-31 要防的登录态分裂。
    private let injectedTokenStore: (any AuthTokenStore)?

    // 首屏是**欢迎页**（Owner 2026-12-11 修订，推翻 2026-12-09 的「首屏是登录」）。
    //
    // 上一版的理由（老用户多于新用户，注册页不该占首屏）至今成立，
    // 但它推不出「首屏该是登录页」—— 设计图里首屏是 A1 欢迎页：
    // icon 居中 + 品牌字 + 两个并列入口。登录与注册都从那里进，
    // 两种用户各点一次，谁都不吃亏。
    //
    // 这不再是「注册 vs 登录谁占首屏」的二选一，因为首屏既不是注册也不是登录。
    @State private var step: Step = .welcome
    @State private var viewModel: AuthViewModel

    init(
        tokenStore: (any AuthTokenStore)? = nil,
        onAuthenticated: @escaping () -> Void = {}
    ) {
        self.injectedTokenStore = tokenStore
        self.onAuthenticated = onAuthenticated
        // 注入为空时自建一份：`AuthFlowRoot()` 仍可零参构造（#Preview 依赖这点）。
        self._viewModel = State(
            initialValue: AuthViewModel(
                repository: AuthRoot.makeRepository(),
                tokenStore: tokenStore ?? InMemoryAuthTokenStore()
            )
        )
    }

    var body: some View {
        switch step {
        case .welcome:
            // A1 欢迎页。两个入口都是「往下走一步」，没有第三方登录、
            // 没有「跳过」—— 未认证状态下 App 里没有别的地方可去。
            //
            // `onSignIn` 传空串而不是 `viewModel.lastSubmittedEmail`：
            // 从欢迎页进来的是「还没提交过任何东西」的人，
            // 预填一个上次的邮箱会让他以为自己填错了。
            A1WelcomeView(
                onCreateAccount: { step = .register },
                onSignIn: { step = .login(prefillEmail: "") }
            )

        case .register:
            RegisterView(
                viewModel: viewModel,
                onAuthenticated: onAuthenticated,
                onSignIn: { step = .login(prefillEmail: viewModel.lastSubmittedEmail) }
            )

        case .login(let prefillEmail):
            // 登录用**一屏两字段**的 `LoginView`（Email + Password 同屏 + Sign in 固定底栏）。
            //
            // 2026-12-11 改回：推翻 2026-12-10 的「两步登录」（先账号 → 下一页密码）。
            // 基准回到 DesignPreview/DesignPreview/Screens/A3LoginScreen.swift ——
            // 设计图就是一屏两字段，改动前 Owner 明确要求整体以 DesignPreview 为准。
            //
            // ⚠ 这里曾经接的是 `LoginStepView`（两步版），而 T169 重做的
            // `LoginView` 新形态（AppFormRow + footer）**没有任何入口** ——
            // 用户在真机上根本看不到它。这是真机验证（VERIFY-20261211）抓出来的：
            // 「T169 标了 verified，但真机看不到它的成果」。
            //
            // `LoginStepView` 文件仍然保留（它有自己的测试），但不再是产品路径。
            // 是否删除另开卡判断 —— 删它要先处理它那批 LoginStep* 测试。
            //
            // **注册入口必须带过来。** 它是 `case .register` 的唯一入口；
            // 漏掉的话新用户无法注册（T158 踩过一次）。
            LoginView(
                viewModel: viewModel,
                prefilledEmail: prefillEmail,
                onAuthenticated: onAuthenticated,
                onCreateAccount: { step = .register }
            )
        }
    }
}

// MARK: - Previews

#Preview("认证流程（未登录）") {
    NavigationStack {
        AuthFlowRoot()
    }
}

#Preview("四 Tab 壳（已登录）") {
    MainTabView(dependencies: AppDependencies())
}

// MARK: - 认证仓储的构造

/// 认证仓储的唯一构造点。
///
/// ## 为什么 Debug 下预置一个账号
///
/// 注册表单在键盘弹起时，底部的 `Create account` 按钮会盖住 `Display name`
/// 字段（`AppScreen` 的 footer 用 `safeAreaInset`，键盘把它顶上来的同时
/// 表单没跟着让位）。结果是**自动化与人工都很难把注册流程走完**——
/// 键盘一出，显示名那一格就点不到了。
///
/// 这个缺陷是注册页自己的布局问题，与下单流程无关；但验证下单流程必须先过
/// 认证这一关。所以在 Debug 构建里预置一个固定账号，Release 不预置。
///
/// 密码只用于本地 Debug 构建，不是任何真实服务的凭据。
private enum AuthRoot {

    static func makeRepository() -> AuthRepositoryMock {
        #if DEBUG
        return AuthRepositoryMock(
            seededEmail: "dev@onway.local",
            password: "Onway1234",
            userId: "U-DEV",
            displayName: "Meng"
        )
        #else
        return AuthRepositoryMock()
        #endif
    }
}
