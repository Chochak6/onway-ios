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
        // T1129：不再钉一整行精确拼接（换行/提取局部变量就误报）；字段各自存在即语义成立。
        XCTAssertTrue(app.contains(".tabItem {"), "三个 Tab 必须用原生 .tabItem")
        for key in ["MainTab.home.titleKey", "MainTab.orders.titleKey", "MainTab.me.titleKey"] {
            XCTAssertTrue(app.contains("L10n.text(\(key))"), "\(key)：Tab 文案必须走 L10n")
        }
        for image in ["MainTab.home.systemImage", "MainTab.orders.systemImage", "MainTab.me.systemImage"] {
            XCTAssertTrue(app.contains(image), "\(image)：Tab 图标必须集中定义")
        }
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
        // T1109：孤儿的 AppTabBarHiddenKey 已删（无发送方/消费方）。
        XCTAssertFalse(bar.contains("AppTabBarHiddenKey"), "旧偏好 key 应已删除")
    }

    // MARK: - T1048：返回主页时底栏与悬浮卡同步（无延迟弹出）

    /// T1109：旧 no-op 修饰器已删除，底栏显隐交给原生 `hidesBottomBarWhenPushed`；
    /// footer 切换仍关闭隐式动画（T1048）。
    func testPopFromPushedPageKeepsTabBarInSync() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        // T1109：HidesTabBarOnPush 现在是真实实现（在 OnwayUIKit 内省 tabBar），不再是 no-op。
        let tabBarSource = try source("Sources/OnwayUIKit/Components/AppGlassTabBar.swift")
        XCTAssertTrue(tabBarSource.contains("public struct HidesTabBarOnPush: ViewModifier"),
                      "真实实现定义在 OnwayUIKit")
        // T1114：布尔锁改深度计数（appear +1 / disappear −1，>0 才隐藏）。
        // T1114/T1127：深度计数保留（1c7782e9 已验证能隐藏），并加了非破坏性校正防护。
        // T1129：拆成片段断言，重排/换行不误报，仍守住「appear +1 / disappear −1 且不为负」。
        XCTAssertTrue(tabBarSource.contains("AppTabBarController.depth += 1"),
                      "推入页出现时计数 +1")
        XCTAssertTrue(tabBarSource.contains("AppTabBarController.depth = max(0,"),
                      "推入页消失时计数 −1 且夹到非负（嵌套推入不会误显示）")
        XCTAssertTrue(tabBarSource.contains("AppTabBarController.depth - 1)"),
                      "推入页消失时计数 −1")
        XCTAssertTrue(tabBarSource.contains("let shouldHide = depth > 0 || count > 1"),
                      "按深度 + 栈深兜底决定隐藏")
        // P1-1 防护：计数残留时也要能回到「根页显示」。
        XCTAssertTrue(tabBarSource.contains("AppTabBarController.depth = isRoot ? 0 : max(AppTabBarController.depth, 1)"),
                      "Tab 切换时按目标栈深校正计数")
        XCTAssertTrue(tabBarSource.contains("depth = count > 1 ? max(depth, 1) : 0"),
                      "安装时按当前栈深校正计数")

        XCTAssertTrue(home.contains(".transaction { $0.animation = nil }"),
                      "T1048：footer 插入时不做隐式动画")
    }

    func testPushedPagesHideNativeTabBar() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertFalse(home.contains("content.toolbar(.hidden, for: .tabBar)"),
                       "不再由 SwiftUI toolbar 驱动底栏隐藏")

        // T1109（P1）：原生 hidesBottomBarWhenPushed + 无动画锁定 isHidden/alpha 两者并存。
        //   · 只靠 hidesBottomBarWhenPushed 时 87B 实测推入页仍有 TabBar（属性未生效），
        //     所以 willShow 里同时无动画锁定终态；restoreSystemTabBar 只在安装时清残留。
        let tabbar = try source("Sources/OnwayUIKit/Components/AppGlassTabBar.swift")
        for expected in ["viewController.hidesBottomBarWhenPushed = !isRoot",
                         "willShow viewController: UIViewController",
                         "UITabBarControllerDelegate",
                         "AppTabBarController.apply(hidden: !isRoot)",
                         "public static func apply(hidden: Bool)"] {
            XCTAssertTrue(tabbar.contains(expected), "原生+锁定方案缺 \(expected)")
        }
        for gone in ["setHiddenForInteractiveTransition", "handlePopGesture",
                     "interactivePopGestureRecognizer"] {
            XCTAssertFalse(tabbar.contains(gone), "旧手动显隐残留：\(gone)")
        }
        // willShow 里不得再无条件把 isHidden 写回 false（那正是 P1 的根因）。
        // T1129：不再用 prefix(900) 的字符窗口（加一行注释就可能把断言挤出窗口而假绿），
        // 改为切出 willShow 方法体（到下一个方法声明或文件末）再断言。
        let willShowRange = try XCTUnwrap(tabbar.range(of: "willShow viewController: UIViewController"))
        let afterWillShow = tabbar[willShowRange.lowerBound...]
        let willShowBody: Substring
        if let nextDeclaration = afterWillShow.range(of: "\n    public func ", options: [], range: afterWillShow.index(afterWillShow.startIndex, offsetBy: 1)..<afterWillShow.endIndex) {
            willShowBody = afterWillShow[..<nextDeclaration.lowerBound]
        } else {
            willShowBody = afterWillShow
        }
        XCTAssertFalse(willShowBody.contains("restoreSystemTabBar()"),
                       "willShow 不得再把底栏强制显示（P1 根因）")
        let appSource = try source("OnwayApp/OnwayApp.swift")
        XCTAssertFalse(appSource.contains("onPreferenceChange(PushedPageKey.self)"), "偏好链路已移除")
        XCTAssertTrue(appSource.contains("AppTabBarController.installNavigationObservers()"),
                      "MainTabView 必须安装导航观察者")

        // T1109：推入页必须挂真实实现的 HidesTabBarOnPush（内省 UITabBarController.tabBar）。
        for path in ["Sources/OnwayUI/Carry/OrderProgressView.swift", "Sources/OnwayUI/Carry/TaskDetailView.swift",
                     "Sources/OnwayUI/Home/HomeView.swift"] {
            let view = try source(path)
            XCTAssertTrue(view.contains(".modifier(HidesTabBarOnPush())"), "\(path)：推入页要隐藏底栏")
        }
        XCTAssertTrue(tabbar.contains("public struct HidesTabBarOnPush: ViewModifier"), "类型定义在 OnwayUIKit")
    }
}
