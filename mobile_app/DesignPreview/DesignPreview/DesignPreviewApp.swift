import SwiftUI

@main
struct DesignPreviewApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// 路由：截图时用 launch argument 直接跳到某一屏
//   xcrun simctl launch <udid> com.onway.designpreview --screen b1
// 不带参数时进四个根 Tab。
//
// 注意：这是一个 switch，**同一个字符串出现两次时只有第一个生效**，
// 而且编译器只给 warning 不报错。之前 "send" 同时指向旧 SendRequestScreen
// 与新 SendHomeScreen，截图抓到的是旧页——一整轮截图白做。
// 所以下面每个 key 只允许出现一次，新增页面前先搜一遍。
// ═══════════════════════════════════════════════════════════════════════════

struct RootView: View {
    private var requestedScreen: String? {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "--screen"), args.count > idx + 1 {
            return args[idx + 1]
        }
        return nil
    }

    var body: some View {
        switch requestedScreen {
        // —— 认证 ——
        case "a1":      A1WelcomeScreen()
        case "a2":      nav(A2RegisterScreen())
        case "a3":      nav(A3LoginScreen())

        // —— 寄件流程 ——
        case "send":    nav(SendHomeScreen())
        case "b1":      nav(B1ParcelScreen())
        case "b2":      nav(B2PlacesScreen())
        case "b3":      nav(B3TimeScreen())
        case "b4":      nav(B4ReviewScreen())

        // —— 匹配 ——
        case "b5":      nav(B5MatchesScreen())
        case "b6":      nav(B6CandidateDetailScreen())

        // —— 订单 ——
        case "b9":      nav(B9OrderDetailScreen())
        case "b10":     B10CancelScreen()
        case "b11":     nav(B11TimelineScreen())

        // —— 承运 ——
        case "carry":   nav(CarryHomeScreen())
        case "c1":      nav(C1RouteScreen())
        case "c2":      nav(C2CapacityScreen())
        case "c3":      nav(C3RestrictionsScreen())
        case "c4":      nav(C4AvailableJobsScreen())
        case "c5":      nav(C5TaskDetailScreen())
        case "c8":      nav(C8ProgressScreen())
        case "c9":      nav(C9CompleteScreen())

        // —— 追踪（M-10-08 / 09 / 10）——
        // 一页两视角：d2 = 承运方，d2s = 寄件方（无 Open in Maps）。
        // 其余键是同一页的不同状态，录进来是为了逐张截图，不是新页面：
        //   d2pick   承运方 · 已取件 PICKED_UP（光标在第 2 格 Pickup，
        //            标题必须是取件口径 —— 这个状态原来没有键，矛盾就藏在
        //            唯一没被截图覆盖的地方）
        //   d2spick  寄件方 · 已取件 PICKED_UP
        //   d2sdrop  寄件方 · 已取件后（验证胶囊不再说 to pickup）
        //   d2done   承运方 · 已送达（验证胶囊只剩距离、无主按钮）
        //   d2load / d2err / d2cancel 加载 / 错误 / 已取消
        // 注意：SCREENS.md §3.9 把 "D2" 用作「编辑资料」（本期不出稿），
        // 文件名沿用任务卡的 D2TrackOrderScreen，页面编号是否重编待产品确认。
        case "d2":      nav(D2TrackOrderScreen(viewer: .carrier))
        case "d2s":     nav(D2TrackOrderScreen(viewer: .sender, status: .accepted))
        case "d2pick":  nav(D2TrackOrderScreen(viewer: .carrier, status: .pickedUp))
        case "d2spick": nav(D2TrackOrderScreen(viewer: .sender, status: .pickedUp))
        case "d2sdrop": nav(D2TrackOrderScreen(viewer: .sender, status: .inTransit))
        case "d2done":  nav(D2TrackOrderScreen(viewer: .carrier, status: .delivered))
        case "d2load":  nav(D2TrackOrderScreen(viewer: .carrier, phase: .loading))
        case "d2err":   nav(D2TrackOrderScreen(viewer: .carrier, phase: .error))
        case "d2cancel": nav(D2TrackOrderScreen(viewer: .sender, status: .cancelled))

        // —— 其它 ——
        case "o1":      nav(O1OrderListScreen())
        case "d1":      nav(D1ProfileScreen())
        case "states":  nav(StateGalleryScreen())

        // —— 整体 ——
        case "tabs":    MainTabView()
        default:        MainTabView()
        }
    }

    private func nav<V: View>(_ view: V) -> some View {
        NavigationStack { view }
    }
}

/// 四个根 Tab：Send / Carry / Orders / Me（SCREENS.md A-01 裁定，不是三 Tab）
/// 形态交给系统的 TabView，不自定义、不做胶囊容器。
struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Send", systemImage: DKIcon.Nav.send) {
                NavigationStack { SendHomeScreen() }
            }
            Tab("Carry", systemImage: DKIcon.Nav.carry) {
                NavigationStack { CarryHomeScreen() }
            }
            Tab("Orders", systemImage: DKIcon.Nav.orders) {
                NavigationStack { O1OrderListScreen() }
            }
            Tab("Me", systemImage: DKIcon.Nav.me) {
                NavigationStack { D1ProfileScreen() }
            }
        }
        .tint(DK.Color2.accent)
    }
}
