import XCTest

/// T918 · 「我的」推入页浮条修复的结构断言。
///
/// 守住 T908 实测的两条 P1 的根因不再回来：
/// 1) Account 六子页共用的 `AccountGlassScreen`、`SavedRoutesView`、`HistoryView` 必须发
///    推入期间收起底栏（T1109 起由 `AppTabBarController` 的导航 delegate 统一处理，页面侧无声明）；
///    而 Tab 根页 `ProfileView` **不得**挂它（根页浮条必须保留）。
/// 2) `OrderHistoryPage` 与 `HistoryContent` 给 `OrdersListContent` 的 `onSelectOrder` 必须是有动作的
///    （不再是 `{ _ in }` / 默认空闭包），并通过 `navigationDestination(item:)` push `OrderDetailView`。
final class T918MyPushedPagesFixTests: XCTestCase {

    private func packageRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    private func codeLines(_ relativePath: String) throws -> [String] {
        let url = packageRoot().appendingPathComponent(relativePath)
        let text = try String(contentsOf: url, encoding: .utf8)
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }

    private let account = "Sources/OnwayUI/Profile/AccountSubpages.swift"
    private let saved = "Sources/OnwayUI/SavedRoutes/SavedRoutesView.swift"
    private let history = "Sources/OnwayUI/History/HistoryView.swift"
    private let profile = "Sources/OnwayUI/Profile/ProfileView.swift"

    func testPushedPagesHideFloatingTabBar() throws {
        for (name, path) in [
            ("AccountSubpages (AccountGlassScreen / 6 子页)", account),
            ("SavedRoutesView", saved),
            ("HistoryView", history),
        ] {
            let lines = try codeLines(path)
            // T1109：推入页挂真实实现的 HidesTabBarOnPush（无动画锁 tabBar）；孤儿偏好不得再出现。
            XCTAssertTrue(
                lines.contains { $0.contains(".modifier(HidesTabBarOnPush())") },
                "\(name)：推入页必须隐藏底栏"
            )
            XCTAssertFalse(
                lines.contains { $0.contains("AppTabBarHiddenKey") },
                "\(name)：不得再用已删除的旧偏好 key"
            )
        }
    }

    func testProfileRootKeepsFloatingTabBar() throws {
        let lines = try codeLines(profile)
        XCTAssertFalse(
            lines.contains { $0.contains("HidesTabBarOnPush") || $0.contains("AppTabBarHiddenKey") },
            "ProfileView 是 Tab 根页：不得发隐藏浮条的偏好（根页浮条必须保留）"
        )
    }

    func testAccountGlassScreenHidesTabBar() throws {
        let lines = try codeLines(account)
        // 六个子页共用同一个壳：壳里挂一处 HidesTabBarOnPush 即覆盖全部六页。
        XCTAssertTrue(lines.contains { $0.contains("struct AccountGlassScreen<Content: View>: View") })
        XCTAssertTrue(lines.contains { $0.contains(".modifier(HidesTabBarOnPush())") },
                      "T1109：壳里挂真实实现的隐藏修饰器")
        // T1011（用户指令）：推入页不再隐藏系统导航栏（左上角改 iOS 原生返回按钮）。
        XCTAssertFalse(lines.contains { $0.contains(".modifier(GlassNavBarHiddenModifier())") },
                       "AccountGlassScreen 不应再隐藏系统导航栏（原生返回按钮要显示）")
    }

    func testOrderHistoryOrderCardNavigatesToDetail() throws {
        let lines = try codeLines(account)
        XCTAssertTrue(
            lines.contains { $0.contains("onSelectOrder: { selectedOrderId = $0 }") },
            "OrderHistoryPage 的订单卡 onSelectOrder 必须写回 selectedOrderId（不能是空闭包）"
        )
        XCTAssertFalse(
            lines.contains { $0.contains("onSelectOrder: { _ in }") },
            "OrderHistoryPage 不得再有 onSelectOrder 空实现（T908 P1-2 死按钮）"
        )
        XCTAssertTrue(
            lines.contains { $0.contains(".navigationDestination(item: $selectedOrderId)") },
            "OrderHistoryPage 必须用 navigationDestination(item:) 接住选中的订单"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("OrderDetailView(detail: OrderDetailSampleData.detail(for: orderId))") },
            "订单历史点卡必须进 OrderDetailView 详情页（复用既有详情）"
        )
    }

    func testHistoryOrderCardNavigatesToDetail() throws {
        let lines = try codeLines(history)
        // T938：状态 + navigationDestination(item:) 提到 HistoryView 根（ScrollView 外）。
        // T931 实测：挂在 HistoryContent（ScrollView 内部）时，Home 栈推入的这条路径不触发。
        XCTAssertTrue(
            lines.contains { $0.contains("HistoryContent(orders: orders, onSelectOrder: { selectedOrderId = $0 })") },
            "HistoryView 必须把 onSelectOrder 接到自己的 selectedOrderId"
        )
        XCTAssertTrue(
            lines.contains { $0.contains(".navigationDestination(item: $selectedOrderId)") },
            "HistoryView 根（ScrollView 外）必须用 navigationDestination(item:) 接住选中的订单"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("OrderDetailView(detail: OrderDetailSampleData.detail(for: orderId))") },
            "历史页点卡必须进 OrderDetailView 详情页"
        )
        // T964：设计 19 历史页无分段 → 不再有写死的 `section: .completed`（T957 P2 假控件已移除）；
        // 卡片改为自己排只读列表并直接回调 `onSelectOrder(order.id)`。
        XCTAssertFalse(lines.contains { $0.contains("section: .completed") })
        XCTAssertFalse(lines.contains { $0.contains("OrdersListContent(") })
        XCTAssertFalse(lines.contains { $0.contains("AppSegmentedControl") })
        XCTAssertTrue(lines.contains { $0.contains("onSelectOrder(order.id)") })

        // 守住 T938：navigationDestination 不得再挂回 HistoryContent（位于 ScrollView 内部）。
        guard let contentStart = lines.firstIndex(where: { $0.contains("struct HistoryContent: View") }) else {
            XCTFail("HistoryView.swift 缺少 HistoryContent"); return
        }
        let contentLines = Array(lines[contentStart...])
        XCTAssertFalse(
            contentLines.contains { $0.contains(".navigationDestination(") },
            "HistoryContent 内不得再挂 navigationDestination（T931：Home 栈下不触发，须在 HistoryView 根上）"
        )
        XCTAssertTrue(
            contentLines.contains { $0.contains("onSelectOrder(order.id)") },
            "HistoryContent 的只读卡片必须回调 onSelectOrder（不能走默认空闭包）"
        )
    }

    /// T938：Home 栈的 `.savedRoutes` / `.history` destination 必须在 destination 层显式挂
    /// 推入页不得再引用已删除的隐藏修饰器（T1109）。
    func testHomeStackDestinationsHideFloatingTabBar() throws {
        let lines = try codeLines("Sources/OnwayUI/Home/HomeView.swift")
        for anchor in ["case .savedRoutes:", "case .history:"] {
            guard let caseIdx = lines.firstIndex(where: { $0 == anchor || $0.hasPrefix(anchor) }) else {
                XCTFail("HomeView 缺少 \(anchor)"); continue
            }
            var block: [String] = []
            for line in lines[(caseIdx + 1)...] {
                if line.hasPrefix("case ") || line.hasPrefix("default:") { break }
                block.append(line)
                if block.count > 12 { break }
            }
            // T1109：no-op 已删；改为断言这些 destination 仍经鉴定的推入出口（不隐藏系统栏、交原生 delegate）。
            XCTAssertFalse(
                block.contains { $0.contains("HidesTabBarOnPush") || $0.contains(".toolbar(.hidden, for: .tabBar)") },
                "HomeView 的 \(anchor) destination 不得再声明手动隐藏（底栏由导航 delegate 统一处理）"
            )
        }
    }
}
