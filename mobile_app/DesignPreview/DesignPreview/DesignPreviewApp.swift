import SwiftUI

@main
struct DesignPreviewApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// 截图时用 launch argument 直接跳到某一屏：
///   xcrun simctl launch <udid> com.gp08.designpreview --screen login
/// 不带参数时进 Gallery 总览。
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
        case "login":    LoginScreen()
        case "send":     SendRequestScreen()
        case "match":    MatchingResultsScreen()
        case "orders":   OrderListScreen()
        case "empty":    EmptyStatesScreen()
        case "form":     FormComponentsScreen()
        default:         MainTabView()
        }
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Gallery", systemImage: "square.grid.2x2") {
                GalleryScreen()
            }
            Tab("Screens", systemImage: "rectangle.on.rectangle") {
                ScreensIndex()
            }
        }
    }
}
