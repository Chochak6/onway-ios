// OnwayApp —— iOS App 外壳
//
// 存在的唯一理由：在此之前这个包只有 library，**没有任何 App 入口**。
// 所有界面验证都是离屏的（`ImageRenderer` 烘图 + `swift test`），
// 从来没有一帧真正显示在屏幕上过。离屏渲染正确 ≠ 界面能用：
// 键盘会不会遮住输入框、点击有没有反应、注册成功后跳不跳页，一条都没验过。
//
// 本轮范围刻意极小：
//   · 只做窗口 + 认证流程入口（注册页起步，可切到登录页）
//   · 不做 TabView、不做路由体系、不做业务功能
// 目的是给后续「UI driver」任务一个能真的跑起来、真的被点的宿主。

import SwiftUI
import OnwayDomain
import OnwayData
import OnwayUI

@main
struct OnwayApp: App {
    var body: some Scene {
        WindowGroup {
            // AppScreen 用 `.navigationTitle` + `.toolbar` 渲染标题与导航栏，
            // 两者都需要 NavigationStack 祖先。没有它，页面能显示但**标题不会出现**
            // （首次截图就是这样：内容正确，顶部空着）。
            NavigationStack {
                AuthFlowRoot()
            }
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
                onAuthenticated: {},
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
                onAuthenticated: {},
                onCreateAccount: { step = .register }
            )
        }
    }
}

#Preview {
    AuthFlowRoot()
}
