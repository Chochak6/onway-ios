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

    var body: some View {
        if isAuthenticated {
            // 已认证：四 Tab 壳。
            //
            // 外面不再套 NavigationStack——每个 Tab 自己的页面（HomeView 等）
            // 内部已经有 AppScreen 提供的导航骨架；再套一层会让标题出现两次。
            MainTabView()
                // 定位从根注入，Tab 根页面保持零参构造（G-23 依赖这个形状）。
                .environment(\.locationProvider, dependencies.location)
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

    @State private var selection: MainTab = .home

    var body: some View {
        TabView(selection: $selection) {
            // 首页用**真实**的 HomeView，不是占位页。
            HomeView()
                .tabItem {
                    Label(L10n.text(MainTab.home.titleKey), systemImage: MainTab.home.systemImage)
                }
                .tag(MainTab.home)

            // 承运没有独立 Tab（T337 撤掉）。
            //
            // 原来这里是 `CarryHomeView()` 的第 2 个 Tab，而首页顶上还有
            // 一个 Send / Carry 分段 —— 同一个功能两个入口，且**路由状态是分开的**：
            // 从 Tab 进来返回时回承运首页，从分段进来返回时回首页，两条栈互不相干。
            // 用户裁定「顺路带可以移除了，统一首页切换」，所以只留分段那一个入口。
            //
            // 承运段的内容与它下面的 C1→C2→C3 流程仍完整可用：
            // 内容由 `HomeView` 注入 `CarryHomeContent`，路由走 `HomeView.HomeRoute`
            // 的 `.carryRoute / .carryCapacity / .carryRestrictions` 三条。

            // 订单用**真实**的订单列表页（T173），不再是占位空态。
            OrdersListView()
                .tabItem {
                    Label(L10n.text(MainTab.orders.titleKey), systemImage: MainTab.orders.systemImage)
                }
                .tag(MainTab.orders)

            // 「我的」用**真实**的个人中心页（T177），不再是占位空态。
            // 四个 Tab 至此全部接上真实页面。
            ProfileView()
                .tabItem {
                    Label(L10n.text(MainTab.me.titleKey), systemImage: MainTab.me.systemImage)
                }
                .tag(MainTab.me)
        }
        // ── TabBar 不透明（T376）────────────────────────────────────────────
        //
        // ## 修的是什么
        //
        // 改前 TabBar 是半透明材质，内容滚到它下面会**直接透出来**。实测三页都能看到：
        //   · 首页 Send → `Saved addresses` 文字透过 TabBar
        //   · 订单列表  → 第 4 条订单的 `Picked up at 14:05` / `RM 24.00` 透出来
        //   · 我的      → `Sign out` 按钮透出来
        //
        // 这是「玻璃感太重」没修完的那一半：上一轮把 `CardContainer` 的 glassEffect
        // 去了、`AppScreen` 的 material 换了，**但 TabBar 没动** ——
        // 卡片实心了、底部还是玻璃，一半实一半虚。用户原话「整体玻璃感太重，影响查看效率」。
        //
        // 同一个根因还制造了第二个症状：`我的`页静止态 `Sign out`（y 789~841）
        // 压在 TabBar（y 791 起）上，看着像「被压住/重叠」。content 比视口高约 120pt 是正常的，
        // **不需要给任何页面加 padding** —— 把 TabBar 变成不透明，滚过去的内容就被正常遮住。
        //
        // ## 为什么要两条一起写（它们服务于两个不同系统版本）
        //
        // 实测（iPhone 17 Pro / iOS 26.0，用红色诊断色验证「TabBar 区域红色像素占比 0.0%」）：
        //
        //   iOS 17~25 —— 经典 TabBar，`.toolbarBackground` **有效**
        //   iOS 26    —— 浮动 TabBar，`.toolbarBackground` 与 `UITabBarAppearance`
        //                 **全部被忽略**（三个实验都试过，红色都没出来）
        //
        // 所以 iOS 26 需要另一个开关：`scrollEdgeEffectStyle(.hard, for: .bottom)`（iOS 26 新增）。
        // 它把底部边缘效果从「柔和渐隐」改成「硬边切断」—— 内容到 TabBar 上沿就被遮掉，
        // 不再渐变穿透。实测有效：`Saved addresses` 与图钉/箭头图标全部消失，
        // 内容在胶囊上沿被干净切断。
        //
        // 两条都写、各自带可用性守卫，才能在 17.0 起的整个部署区间都正确。
        //
        // ## 为什么用 `AppColor.surface`
        //
        // `surface` 是「卡片/容器背景」，TabBar 属于 chrome/容器，语义对得上，
        // 且与页面底有一个可测的亮度台阶（浅 #FFFFFF vs #F8FAFC，深 #111827 vs #0B1220）。
        // 没用 `background`（与页面同色，界线消失）；没用 `canvas`（它是「玻璃卡片背后的
        // 极淡底」，本卡方向正是去玻璃，语义相反且带偏绿底调）。
        .tabBarBackground()
    }
}

// MARK: - TabBar 不透明

private extension View {

    /// 让 TabBar 不透明（T376）。
    ///
    /// 拆成扩展是为了把 `#available` 的守卫收在一处：
    /// `scrollEdgeEffectStyle` 是 iOS 26 新增，而本工程部署目标 17.0，
    /// 直接写在 body 里会让 17/18 编译不过。
    @ViewBuilder
    func tabBarBackground() -> some View {
        // iOS 17~25：经典 TabBar，背景色直接生效
        self
            .toolbarBackground(AppColor.surface, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            // 让编译器看到「上面两条在任何版本都成立」，同时把 iOS 26 的硬边接上
            .hardBottomScrollEdge()
    }

    /// iOS 26：底部边缘效果改硬边。
    ///
    /// 只在 26.0+ 存在，低版本原样返回。
    /// 少这一条时，iOS 26 的浮动 TabBar 会把下方内容渐变穿透（见 T376 的实测截图）。
    @ViewBuilder
    private func hardBottomScrollEdge() -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectStyle(.hard, for: .bottom)
        } else {
            self
        }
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

    init(onAuthenticated: @escaping () -> Void = {}) {
        self.onAuthenticated = onAuthenticated
    }

    // 首屏是**欢迎页**（Owner 2026-12-11 修订，推翻 2026-12-09 的「首屏是登录」）。
    //
    // 上一版的理由（老用户多于新用户，注册页不该占首屏）至今成立，
    // 但它推不出「首屏该是登录页」—— 设计图里首屏是 A1 欢迎页：
    // icon 居中 + 品牌字 + 两个并列入口。登录与注册都从那里进，
    // 两种用户各点一次，谁都不吃亏。
    //
    // 这不再是「注册 vs 登录谁占首屏」的二选一，因为首屏既不是注册也不是登录。
    @State private var step: Step = .welcome
    @State private var viewModel = AuthViewModel(
        repository: AuthRoot.makeRepository(),
        tokenStore: InMemoryAuthTokenStore()
    )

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
    MainTabView()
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
