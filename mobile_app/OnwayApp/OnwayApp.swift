// OnwayApp —— iOS App 外壳
//
// 存在的唯一理由：在此之前这个包只有 library，**没有任何 App 入口**。
// 所有界面验证都是离屏的（`ImageRenderer` 烘图 + `swift test`），
// 从来没有一帧真正显示在屏幕上过。离屏渲染正确 ≠ 界面能用：
// 键盘会不会遮住输入框、点击有没有反应、登录成功后跳不跳页，一条都没验过。
//
// 本文件现在管两件事：
//   1. 未认证 → 认证流程（AuthFlowRoot：登录页起步，可切到注册页）
//   2. 已认证 → 三 Tab 壳（首页 / 订单 / 我的）
//
// 根结构为什么是三个 Tab：见 `docs/design/IA-FLOW.md` v0.3 §2.4.1。
// 「发布寄件」与「发布承运路线」是**首页内的分段**（`HomeView` 里的
// `AppSegmentedControl`），不是两个并列 Tab——把它们做成 Tab，
// 等于把「同一个账号的两种工作流」错说成「两种身份」。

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

// MARK: - 根视图：认证 ↔ 三 Tab 壳

/// 根视图。只做一件事：决定当前该显示认证流程还是 Tab 壳。
///
/// 状态只有 `isAuthenticated` 一个布尔，刻意不做更复杂的会话模型——
/// 真正的会话状态（token 过期、401 踢出）属于后续卡，这里先给一个
/// 能真的登录进去、看到首页的最小可运行外壳。
struct RootView: View {

    @State private var isAuthenticated = false

    var body: some View {
        if isAuthenticated {
            // 已认证：三 Tab 壳。
            //
            // 外面不再套 NavigationStack——每个 Tab 自己的页面（HomeView 等）
            // 内部已经有 AppScreen 提供的导航骨架；再套一层会让标题出现两次。
            MainTabView()
        } else {
            // 未认证：认证流程。
            //
            // AppScreen 用 `.navigationTitle` + `.toolbar` 渲染标题与导航栏，
            // 两者都需要 NavigationStack 祖先。没有它，页面能显示但**标题不会出现**
            // （首次截图就是这样：内容正确，顶部空着）。
            NavigationStack {
                AuthFlowRoot(onAuthenticated: { isAuthenticated = true })
            }
        }
    }
}

// MARK: - 三 Tab 壳

/// 三个根 Tab。
///
/// 用 `enum` 而不是散落的 `tag` 整数：`switch` 能穷尽检查，
/// 将来加 Tab 时编译器会指出所有需要补的地方。
enum MainTab: Hashable, CaseIterable {

    case home
    case orders
    case me

    /// Tab 文案的 L10n key。key 与文案里都只有视图名，没有身份名词。
    var titleKey: String {
        switch self {
        case .home:   return "home.tab.home"
        case .orders: return "home.tab.orders"
        case .me:     return "home.tab.me"
        }
    }

    /// SF Symbol 名。与 `DESIGN-SYSTEM` 的图标口径一致，不引入自定义图标资源。
    var systemImage: String {
        switch self {
        case .home:   return "shippingbox"
        case .orders: return "list.bullet.rectangle"
        case .me:     return "person.crop.circle"
        }
    }
}

/// Tab 壳。三个 Tab 各自是一个页面根，彼此不共享导航栈。
struct MainTabView: View {

    @State private var selection: MainTab = .home

    var body: some View {
        TabView(selection: $selection) {
            // 首页用**真实**的 HomeView，不是占位页。
            HomeView()
                .tabItem {
                    Label(L10n.text(MainTab.home.titleKey), systemImage: MainTab.home.systemImage)
                }
                .tag(MainTab.home)

            // 订单与我的本轮只放占位页：不做业务，只为让壳结构完整可点。
            OrdersPlaceholderView()
                .tabItem {
                    Label(L10n.text(MainTab.orders.titleKey), systemImage: MainTab.orders.systemImage)
                }
                .tag(MainTab.orders)

            MePlaceholderView()
                .tabItem {
                    Label(L10n.text(MainTab.me.titleKey), systemImage: MainTab.me.systemImage)
                }
                .tag(MainTab.me)
        }
    }
}

// MARK: - 占位页
//
// 两页都走 AppScreen + EmptyStateView，不自绘任何样式：
// 颜色/字号/间距全由两个组件提供（门禁 G-13/G-14 的要求）。
// 标题走 .navigationTitle（AppScreen 负责），所以这里不需要额外导航栏。

/// 订单 Tab 的占位页。
///
/// 用 `.noData` 变体：确实是「还没有订单」，不是「算不出结果」也不是「请求失败」——
/// 后两者各自有专属变体与不同操作语义，混用会把「暂无数据」说成「出错了」。
private struct OrdersPlaceholderView: View {

    var body: some View {
        AppScreen(title: L10n.text(MainTab.orders.titleKey), scrolls: false) {
            EmptyStateView(
                variant: .noData,
                title: L10n.text("placeholder.orders.title"),
                message: L10n.text("placeholder.orders.message")
            )
        }
    }
}

/// 我的 Tab 的占位页。同样是 `.noData`。
private struct MePlaceholderView: View {

    var body: some View {
        AppScreen(title: L10n.text(MainTab.me.titleKey), scrolls: false) {
            EmptyStateView(
                variant: .noData,
                title: L10n.text("placeholder.me.title"),
                message: L10n.text("placeholder.me.message")
            )
        }
    }
}

// MARK: - 认证流程入口

/// 认证流程的最小宿主：注册页 / 登录页互相跳转。
///
/// 用真实的 `AuthViewModel`，但仓储是 `AuthRepositoryMock`——
/// 本期后端未接入，Mock 与 Live 共用同一个 `AuthRepository` 协议，
/// 将来换成真实实现时这个文件一行都不用改。
struct AuthFlowRoot: View {

    private enum Step {
        case register
        case login(prefillEmail: String)
    }

    /// 认证成功回调。由 `RootView` 传入，用于切到 Tab 壳。
    ///
    /// 两个页面共用同一个回调：登录成功与注册成功之后要做的事完全一样，
    /// 分成两个闭包只会让「有一处忘了接」变成可能。
    private let onAuthenticated: () -> Void

    init(onAuthenticated: @escaping () -> Void = {}) {
        self.onAuthenticated = onAuthenticated
    }

    // 首屏是**登录**，不是注册（Owner 2026-12-09 修订）。
    //
    // 理由：老用户多于新用户。把注册放在首屏，等于让每一个回访用户
    // 先看到「Create account」再找入口——他们每天都要多点一次。
    // 新用户则只需从登录页点一次「Create account」，代价小得多。
    @State private var step: Step = .login(prefillEmail: "")
    @State private var viewModel = AuthViewModel(
        repository: AuthRepositoryMock(),
        tokenStore: InMemoryAuthTokenStore()
    )

    var body: some View {
        switch step {
        case .register:
            RegisterView(
                viewModel: viewModel,
                onAuthenticated: onAuthenticated,
                onSignIn: { step = .login(prefillEmail: viewModel.lastSubmittedEmail) }
            )

        case .login(let prefillEmail):
            // 登录走两步（先账号 → 下一页密码），依据 Owner 2026-12-10 的要求。
            //
            // 用 `LoginStepView` 而不是 `LoginView`：后者是邮箱+密码同屏的老表单。
            //
            // **注册入口必须一起带过来。** 原 `LoginView.onCreateAccount` 是
            // `case .register` 的唯一入口；换成两步页后若不在这里接上，
            // `.register` 就成了死代码，新用户无法注册。
            // 这条已经踩过一次（T158 首版按错的卡面约束砍掉了注册入口），
            // 所以下面这个 `onCreateAccount` 不是可选项。
            LoginStepView(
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

#Preview("三 Tab 壳（已登录）") {
    MainTabView()
}
