import XCTest

/// T868 全局收口（玻璃重设计 ⑫）：结构断言。
///
/// 1. `AppScreen` 页面底 = 玻璃画布（经 `AppBackdrop(glass: true)` → `AppGlassCanvas`）；`AppBackdrop` 保留兼容。
/// 2. `MainTabView` 底部菜单 = **系统原生 `TabView(selection:)` + `.tabItem`**（T995 用户直接指令：
///    「底部菜单换成原生玻璃的，不要用自绘的」）→ 不再用自绘 `AppGlassTabBar` 作底栏。
/// 3. 推入页隐藏底栏：`HidesTabBarOnPush` 的 `.toolbar(.hidden, for: .tabBar)`（T747 口径）；
///    `MainTabView` 不再消费 `AppTabBarHiddenKey` 偏好（T868 的自绘浮条消费端已随 T995 移除）。
final class T868GlassClosureTests: XCTestCase {

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/OnwayUITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // mobile_app
        let url = root.appendingPathComponent(path)
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testAppScreenUsesGlassCanvasBackdrop() throws {
        let screen = try source("Sources/OnwayUIKit/Primitives/AppScreen.swift")
        XCTAssertTrue(screen.contains("AppBackdrop(glass: true)"), "AppScreen 页面底必须走玻璃画布（AppBackdrop(glass: true) → AppGlassCanvas）")
        XCTAssertFalse(screen.contains("AppBackdrop()\n                .ignoresSafeArea()"), "AppScreen 不得再退回旧的纯色 AppBackdrop()")

        let backdrop = try source("Sources/OnwayUIKit/Primitives/AppBackdrop.swift")
        XCTAssertTrue(backdrop.contains("if glass {"), "AppBackdrop 保留兼容：glass 直通 AppGlassCanvas")
        XCTAssertTrue(backdrop.contains("AppColor.canvas"), "AppBackdrop(glass: false) 仍保留旧纯色兼容档")
    }

    func testMainTabViewUsesNativeTabView() throws {
        let app = try source("OnwayApp/OnwayApp.swift")
        // T995：用户要求原生玻璃底栏 → 系统 TabView + tabItem，不再自绘。
        XCTAssertTrue(app.contains("TabView(selection: $selection)"), "MainTabView 必须用系统原生 TabView(selection:)")
        XCTAssertTrue(app.contains(".tabItem { Label(L10n.text(MainTab.home.titleKey), systemImage: MainTab.home.systemImage) }"))
        XCTAssertTrue(app.contains(".tabItem { Label(L10n.text(MainTab.orders.titleKey), systemImage: MainTab.orders.systemImage) }"))
        XCTAssertTrue(app.contains(".tabItem { Label(L10n.text(MainTab.me.titleKey), systemImage: MainTab.me.systemImage) }"))
        XCTAssertTrue(app.contains(".tag(MainTab.home)") && app.contains(".tag(MainTab.orders)") && app.contains(".tag(MainTab.me)"))
        XCTAssertTrue(app.contains(".tint(AppGlassColor.teal)"), "选中项用现有 teal token（不写死色值）")
        XCTAssertFalse(app.contains("AppGlassTabBar(items:"), "不得再用自绘 AppGlassTabBar 作底栏")
        XCTAssertFalse(app.contains("hidesGlassTabBar"), "旧自绘浮条的隐藏状态已移除")
        XCTAssertFalse(app.contains(".onPreferenceChange(AppTabBarHiddenKey.self)"), "旧浮条偏好消费端已移除")
        // 不自绘任何 tab bar 背景/胶囊。
        XCTAssertFalse(app.contains("glassSurface(.floating)"), "不得自绘浮条玻璃底")

        // 三页仍是各自根（保活交给系统 TabView 默认行为）。
        XCTAssertTrue(app.contains("page(.home)") && app.contains("page(.orders)") && app.contains("page(.me)"))
        XCTAssertTrue(app.contains("private func page(_ tab: MainTab) -> some View"), "page(_:) 仍是各 Tab 根页面的唯一入口")
        XCTAssertTrue(app.contains("@State private var selection: MainTab = .home"), "重登后默认回首页")
    }

    func testGlassTabBarItemsUseGlyphViewAndAccessibility() throws {
        let bar = try source("Sources/OnwayUIKit/Components/AppGlassTabBar.swift")
        XCTAssertTrue(bar.contains("AppGlyphView(item.glyph"), "图标走 AppGlyphView（换图标就绪）")
        XCTAssertTrue(bar.contains(".foregroundStyle(isSelected ? AppGlassColor.teal : AppGlassColor.ink3)"), "选中 teal / 未选中 ink3")
        XCTAssertTrue(bar.contains(".accessibilityLabel(item.title)"))
        XCTAssertTrue(bar.contains(".accessibilityAddTraits(isSelected ? .isSelected : [])"))
        XCTAssertTrue(bar.contains("public struct AppTabBarHiddenKey: PreferenceKey"), "推入页隐藏偏好 key 在玻璃 TabBar 组件里")
    }

    // MARK: - T1048：返回主页时底栏与悬浮卡同步（无延迟弹出）

    /// `HidesTabBarOnPush` 只做系统底栏隐藏，不再写无消费端的偏好；
    /// footer 切换时关闭隐式动画，底栏与浮卡在同一帧到位。
    func testPopFromPushedPageKeepsTabBarInSync() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        let modifierStart = try XCTUnwrap(home.range(of: "struct HidesTabBarOnPush: ViewModifier {")?.lowerBound)
        // 只检查代码（注释里会写「不再用 .toolbar(.hidden, for: .tabBar)」，不能算命中）。
        let modifier = home[modifierStart...].prefix(700)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                guard let range = line.range(of: "//") else { return String(line) }
                return String(line[line.startIndex..<range.lowerBound])
            }
            .joined(separator: "\n")
        // T1079：改用偏好驱动 UIKit 无动画显隐（不再走 SwiftUI 的 toolbar 隐藏）。
        XCTAssertTrue(modifier.contains(".preference(key: PushedPageKey.self, value: true)"),
                      "推入页发 PushedPageKey 偏好")
        XCTAssertFalse(modifier.contains(".toolbar(.hidden, for: .tabBar)"),
                       "T1079：不再用 SwiftUI toolbar 隐藏（恢复要等转场结束）")
        XCTAssertFalse(modifier.contains(".preference(key: AppTabBarHiddenKey.self, value: true)"),
                       "不发无消费端的旧偏好（T868 遗留）")

        XCTAssertTrue(home.contains(".transaction { $0.animation = nil }"),
                      "T1048：footer 插入时不做隐式动画，避免底栏延迟弹出")
    }

    func testPushedPagesHideNativeTabBar() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertFalse(home.contains("content.toolbar(.hidden, for: .tabBar)"),
                       "T1079：不再由 SwiftUI toolbar 驱动底栏隐藏")

        let app = try source("OnwayApp/OnwayApp.swift")
        XCTAssertFalse(app.contains(".onPreferenceChange(AppTabBarHiddenKey.self)"), "旧浮条偏好不消费")
        XCTAssertTrue(app.contains(".onPreferenceChange(PushedPageKey.self)"),
                      "MainTabView 消费 PushedPageKey，驱动 UIKit 无动画显隐")
        XCTAssertTrue(app.contains("AppTabBarController.setHidden(pushed)"),
                      "通过 UITabBar.isHidden 直接控制（无动画）")

        // 内省与无动画实现本身
        let tabbar = try source("Sources/OnwayUIKit/Components/AppGlassTabBar.swift")
        for expected in ["public enum AppTabBarController", "UITabBarController",
                         "UIView.performWithoutAnimation", "tabBar.layer.removeAllAnimations()",
                         "tabBar.isHidden = hidden"] {
            XCTAssertTrue(tabbar.contains(expected), "AppTabBarController 缺 \(expected)")
        }
        // T1082：底栏必须在 pop **开始前**（willShow）就恢复，而不是等偏好回调。
        for expected in ["func installNavigationObservers()", "UINavigationController",
                         "willShow viewController: UIViewController",
                         "viewController === navigationController.viewControllers.first"] {
            XCTAssertTrue(tabbar.contains(expected), "willShow 时序实现缺 \(expected)")
        }
        let appSource = try source("OnwayApp/OnwayApp.swift")
        XCTAssertTrue(appSource.contains("AppTabBarController.installNavigationObservers()"),
                      "MainTabView 必须安装导航观察者")
        // T1097：底栏要跟随交互式 pop 手势进度，而不是只在 willShow 里一次性置位。
        for expected in ["interactivePopGestureRecognizer", "handlePopGesture",
                         "case .began", "setHiddenForInteractiveTransition(false)",
                         "setHiddenForInteractiveTransition(true)"] {
            XCTAssertTrue(tabbar.contains(expected), "手势驱动实现缺 \(expected)")
        }

        // Carry 两处页壳仍走 HidesTabBarOnPush（隐藏系统栏）。
        for path in ["Sources/OnwayUI/Carry/OrderProgressView.swift", "Sources/OnwayUI/Carry/TaskDetailView.swift"] {
            let view = try source(path)
            XCTAssertTrue(view.contains(".modifier(HidesTabBarOnPush())"), "\(path) 推入页要隐藏底栏")
        }
    }
}
