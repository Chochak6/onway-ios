import XCTest

/// T868 全局收口（玻璃重设计 ⑫）：结构断言。
///
/// 1. `AppScreen` 页面底 = 玻璃画布（经 `AppBackdrop(glass: true)` → `AppGlassCanvas`）；`AppBackdrop` 保留兼容。
/// 2. `MainTabView` 不再用系统 `TabView(selection:)`；改「三页常驻 ZStack 保活 + `AppGlassTabBar` 悬浮玻璃栏」。
/// 3. 推入页隐藏悬浮栏：`HidesTabBarOnPush` 发 `AppTabBarHiddenKey` 偏好，`MainTabView` `onPreferenceChange` 收起。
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

    func testMainTabViewUsesFloatingGlassTabBar() throws {
        let app = try source("OnwayApp/OnwayApp.swift")
        XCTAssertTrue(app.contains("AppGlassTabBar(items: glassTabs, selection: $selection)"), "MainTabView 底部栏必须是 AppGlassTabBar（悬浮玻璃胶囊）")
        XCTAssertFalse(app.contains("TabView(selection: $selection)"), "不得再用系统 TabView(selection:) 的 tabItem 底栏")
        XCTAssertFalse(app.contains(".tabItem {"), "不得再挂 .tabItem（系统底栏外观）")

        // 三页保活：同一 ZStack 里 page(.home)/page(.orders)/page(.me)，选中态只切可见性。
        XCTAssertTrue(app.contains("page(.home)"))
        XCTAssertTrue(app.contains("page(.orders)"))
        XCTAssertTrue(app.contains("page(.me)"))
        XCTAssertTrue(app.contains(".opacity(selection == tab ? 1 : 0)"), "非选中页只透明、不销毁（保活）")
        XCTAssertTrue(app.contains(".allowsHitTesting(selection == tab)"))
        XCTAssertTrue(app.contains(".accessibilityHidden(selection != tab)"))

        // 图标走 AppGlyph（AppGlyphView 渲染），文案走 L10n。
        XCTAssertTrue(app.contains("AppGlassTab(id: tab, glyph: tab.glyph, title: L10n.text(tab.titleKey))"))
        XCTAssertTrue(app.contains("case .home:   return .home"))
        XCTAssertTrue(app.contains("var glyph: AppGlyph"))
    }

    func testGlassTabBarItemsUseGlyphViewAndAccessibility() throws {
        let bar = try source("Sources/OnwayUIKit/Components/AppGlassTabBar.swift")
        XCTAssertTrue(bar.contains("AppGlyphView(item.glyph"), "图标走 AppGlyphView（换图标就绪）")
        XCTAssertTrue(bar.contains(".foregroundStyle(isSelected ? AppGlassColor.teal : AppGlassColor.ink3)"), "选中 teal / 未选中 ink3")
        XCTAssertTrue(bar.contains(".accessibilityLabel(item.title)"))
        XCTAssertTrue(bar.contains(".accessibilityAddTraits(isSelected ? .isSelected : [])"))
        XCTAssertTrue(bar.contains("public struct AppTabBarHiddenKey: PreferenceKey"), "推入页隐藏偏好 key 在玻璃 TabBar 组件里")
    }

    func testPushedPagesHideGlassTabBarThroughPreference() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(home.contains("content.toolbar(.hidden, for: .tabBar)"), "HidesTabBarOnPush 保留原系统栏隐藏（旧断言字面串，不动）")
        XCTAssertTrue(home.contains(".preference(key: AppTabBarHiddenKey.self, value: true)"), "HidesTabBarOnPush 同时发偏好信号给悬浮玻璃栏")

        let app = try source("OnwayApp/OnwayApp.swift")
        XCTAssertTrue(app.contains(".onPreferenceChange(AppTabBarHiddenKey.self)"), "MainTabView 读偏好收起玻璃栏")
        XCTAssertTrue(app.contains("if !hidesGlassTabBar {"), "推入页隐藏 / 根页恢复")

        // Carry 两处直接写 .toolbar(.hidden, for: .tabBar) 的页壳也改走 HidesTabBarOnPush（也发偏好）。
        for path in ["Sources/OnwayUI/Carry/OrderProgressView.swift", "Sources/OnwayUI/Carry/TaskDetailView.swift"] {
            let view = try source(path)
            XCTAssertTrue(view.contains(".modifier(HidesTabBarOnPush())"), "\(path) 需走 HidesTabBarOnPush 才会连玻璃栏一并隐藏")
            XCTAssertFalse(view.contains(".toolbar(.hidden, for: .tabBar)"), "\(path) 不应再只写系统栏隐藏")
        }
    }
}
