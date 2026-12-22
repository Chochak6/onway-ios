import SwiftUI

/// 一个玻璃 Tab 的描述（id + 语义图标 + 文案）。
public struct AppGlassTab<ID: Hashable>: Identifiable {
    public let id: ID
    /// 语义图标 key（走 `AppGlyphView`）。
    public let glyph: AppGlyph
    /// Tab 文案（调用方本地化后传入）。
    public let title: String

    public init(id: ID, glyph: AppGlyph, title: String) {
        self.id = id
        self.glyph = glyph
        self.title = title
    }
}

public struct AppGlassTabBar<ID: Hashable>: View {

    /// 整条胶囊高 68pt（含 6pt 内边距 → Tab 选中胶囊高 56）。
    public static var height: CGFloat { 68 }
    /// 距屏幕左右 20pt。
    public static var horizontalInset: CGFloat { AppSpacing.pageHorizontal }
    /// 距底部安全区 18pt。
    public static var bottomInset: CGFloat { 18 }
    /// 整条底栏占位（含底部间距）：`safeAreaInset` 之外的页面内容要用它让位（T1117）。
    public static var totalHeight: CGFloat { height + bottomInset }

    private let items: [AppGlassTab<ID>]
    @Binding private var selection: ID
    private let onSelect: ((ID) -> Void)?

    public init(
        items: [AppGlassTab<ID>],
        selection: Binding<ID>,
        onSelect: ((ID) -> Void)? = nil
    ) {
        self.items = items
        self._selection = selection
        self.onSelect = onSelect
    }

    public var body: some View {
        let content = HStack(spacing: 0) {
            ForEach(items) { item in
                tabButton(item)
            }
        }
        .padding(6)
        .frame(height: Self.height)

        // T1117：iOS 26+ 用系统真 Liquid Glass（`.glassEffect`），17–25 回退材质 + 既有描边/阴影。
        Group {
            #if os(iOS)
            if #available(iOS 26.0, *) {
                content
                    .glassEffect(.regular, in: .capsule)
            } else {
                content
                    .glassSurface(.floating, radius: AppRadius.capsule)
            }
            #else
            content
                .glassSurface(.floating, radius: AppRadius.capsule)
            #endif
        }
        .padding(.horizontal, Self.horizontalInset)
        .padding(.bottom, Self.bottomInset)
    }

    private func tabButton(_ item: AppGlassTab<ID>) -> some View {
        let isSelected = item.id == selection
        return Button {
            selection = item.id
            onSelect?(item.id)
        } label: {
            VStack(spacing: 2) {
                AppGlyphView(item.glyph, size: 22, weight: isSelected ? .semibold : .medium)
                Text(item.title)
                    .appGlassType(.t11)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? AppGlassColor.teal : AppGlassColor.ink3)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height - 12)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(AppGlassColor.soft2)
                }
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .frame(minHeight: AppTouchTarget.minimum)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
    }
}

// MARK: - Previews

private enum PreviewTab: Hashable { case home, orders, me }

private let previewTabs: [AppGlassTab<PreviewTab>] = [
    .init(id: .home, glyph: .home, title: "Home"),
    .init(id: .orders, glyph: .orders, title: "Orders"),
    .init(id: .me, glyph: .me, title: "Me"),
]

#Preview("玻璃 TabBar · 首页选中") {
    ZStack(alignment: .bottom) {
        AppGlassCanvas()
        AppGlassTabBar(items: previewTabs, selection: .constant(.home))
    }
    .frame(height: 200)
}

#Preview("玻璃 TabBar · 深色") {
    ZStack(alignment: .bottom) {
        AppGlassCanvas()
        AppGlassTabBar(items: previewTabs, selection: .constant(.orders))
    }
    .frame(height: 200)
    .preferredColorScheme(.dark)
}


// MARK: - 原生 TabBar 的无动画显隐（T1076）

#if canImport(UIKit)
import UIKit

/// 直接从 UIKit 层拿到当前 `UITabBarController` 的 tabBar 并**无动画**显隐。
///
/// 为什么不用 `.toolbar(.hidden, for: .tabBar)`：那是 SwiftUI 的状态驱动，
/// pop 回根页时系统要到转场末尾（真机实测 ~0.43s）才把底栏恢复出来，
/// 期间首页悬浮卡先贴底、随后被顶起。
/// 这里改由根容器直接操作 `tabBar.isHidden`，包在 `performWithoutAnimation` 里，
/// 并在 `path` 变化时立刻执行（pop 开始前就恢复），底栏因此**首帧原位出现、不重建**。
@MainActor
public enum AppTabBarController {

    /// 从 key window 的视图层级里找 `UITabBarController`。
    public static func current() -> UITabBarController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        let root = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
        return find(in: root)
    }

    private static func find(in controller: UIViewController?) -> UITabBarController? {
        guard let controller else { return nil }
        if let tab = controller as? UITabBarController { return tab }
        for child in controller.children {
            if let tab = find(in: child) { return tab }
        }
        if let presented = controller.presentedViewController {
            return find(in: presented)
        }
        return nil
    }

    /// 给每个 Tab 的 `UINavigationController` 与 `UITabBarController` 装上 delegate。
    ///
    /// T1103：delegate 只做一件事 —— 在 `willShow` / `didSelect` 时给**目标控制器**设置
    /// 原生的 `hidesBottomBarWhenPushed`，让系统转场把底栏一起滑动（手势期间即露出）。
    public static func installNavigationObservers() {
        guard let tab = current() else { return }
        for case let nav as UINavigationController in tab.children {
            if nav.delegate is TabBarNavigationDelegate { continue }
            nav.delegate = TabBarNavigationDelegate.shared
        }
        if tab.delegate !== TabBarNavigationDelegate.shared {
            tab.delegate = TabBarNavigationDelegate.shared
        }
        restoreSystemTabBar()
    }

    /// 把底栏交回系统：清掉我们以前手动设置的状态（`isHidden` / `alpha` / 残留动画）。
    ///
    /// T1109（P1）：**只在安装时调用**，用来清掉历史版本留下的残留。转场中不再调用它 ——
    /// 之前 willShow 里无条件写回 `isHidden = false`，等于把推入页刚隐藏的底栏又显示出来
    /// （87B 实测订单详情/关于页仍有 TabBar）。转场期间的显隐由 `apply(hidden:)` 负责。
    public static func restoreSystemTabBar() {
        guard let tabBar = current()?.tabBar else { return }
        UIView.performWithoutAnimation {
            tabBar.layer.removeAllAnimations()
            tabBar.isHidden = false
            tabBar.alpha = 1
        }
    }

    /// T1109（P1）：无动画地把底栏锁到目标状态。
    ///
    /// 为什么不能只靠 `hidesBottomBarWhenPushed`：那个属性设在被展示的 VC 上，而 SwiftUI 的推入页
    /// 由 `NavigationStack` 管理、承载 VC 与 `UITabBarController` 的层级关系并不保证属性生效；
    /// 同时 iOS 26/27 在转场里会用结束帧重新布局 chrome。直接在真正生效的 `UITabBarController.tabBar`
    /// 上无动画赋值（T1076 已验证能隐藏），转场首帧即终态。
    ///
    /// 同时保留 `hidesBottomBarWhenPushed`（在 willShow 里设），让**交互式 pop 时系统把底栏纳入转场**、
    /// 随手势进度滑入、取消自动复原。
    /// 当前可见推入页的数量（T1114）。
    @MainActor public static var depth: Int = 0

    /// 按深度应用：有推入页就隐藏，回根（0）就显示。
    public static func applyFromDepth() {
        // 回根时用 path/栈深兜底，避免计数因异常路径残留。
        let count = (current()?.selectedViewController as? UINavigationController)?.viewControllers.count ?? 1
        let shouldHide = depth > 0 || count > 1
        apply(hidden: shouldHide)
    }

    public static func apply(hidden: Bool) {
        guard let tabBar = current()?.tabBar else { return }
        UIView.performWithoutAnimation {
            tabBar.layer.removeAllAnimations()
            tabBar.isHidden = hidden
            tabBar.alpha = hidden ? 0 : 1
            tabBar.superview?.layoutIfNeeded()
        }
    }
}

/// T1103：交给系统原生的 `hidesBottomBarWhenPushed` 驱动底栏，而不是在转场之外手改 `isHidden/alpha`。
///
/// 背景（用户真机录屏实证）：手动置位 `UITabBar.isHidden` 后，系统在转场中仍用快照/结束帧重新布局了
/// chrome，底栏整段不可见、到结束帧才一次性出现（亮度 32.2 → 45.3 一帧跳变）。
/// 参考 App 的表现是「底栏作为转场的一部分随页面滑入」，这正是 `hidesBottomBarWhenPushed` 的原生行为：
/// 系统把 tabBar 纳入转场，交互式 pop 时随进度露出，取消时自动复原。
///
/// 做法：在 `willShow` 里给**目标控制器**设置 `hidesBottomBarWhenPushed = !isRoot`（库自己的属性），
/// 并清掉我们以前手动设过的 `isHidden/alpha`，让系统重新接管。
public final class TabBarNavigationDelegate: NSObject, UINavigationControllerDelegate, UITabBarControllerDelegate {

    public static let shared = TabBarNavigationDelegate()

    public override init() { super.init() }

    // MARK: UITabBarControllerDelegate

    public func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        // Tab 切换不触发 willShow：按目标 Tab 栈深给栈顶控制器设置原生属性。
        guard let nav = viewController as? UINavigationController, let top = nav.viewControllers.last else { return }
        let isRoot = nav.viewControllers.count <= 1
        top.hidesBottomBarWhenPushed = !isRoot
        // 切到停在推入页的 Tab 时必须立刻隐藏；切回根页必须立刻显示。
        AppTabBarController.apply(hidden: !isRoot)
    }

    // MARK: UINavigationControllerDelegate

    public func navigationController(
        _ navigationController: UINavigationController,
        willShow viewController: UIViewController,
        animated: Bool
    ) {
        let isRoot = viewController === navigationController.viewControllers.first
        // 关键：设在被展示的控制器上，系统才会在转场里带它一起滑。
        viewController.hidesBottomBarWhenPushed = !isRoot
        // T1109（P1）：同一时机无动画锁定终态（推入隐藏 / 回根显示）。
        // 顺序：先设属性再锁 isHidden，避免系统在属性变化时把 isHidden 拉回 false。
        AppTabBarController.apply(hidden: !isRoot)
    }
}
#endif

/// T1109（P1）：推入页出现时把真正生效的 `UITabBarController.tabBar` 无动画锁到隐藏，消失时锁回显示。
///
/// 为什么还要这一层：`hidesBottomBarWhenPushed` 设在被展示的 VC 上，而 SwiftUI 的推入页由
/// `NavigationStack` 管理、承载 VC 与 `UITabBarController` 的层级不保证属性生效（87B 实测订单详情、
/// 关于页仍有 TabBar）。这里在页面真正出现/消失的时机直接操作 tabBar（T1076 已验证能隐藏），
/// 且不清除 `hidesBottomBarWhenPushed`（手势返回时系统仍可把底栏纳入转场）。
///
/// 定义放在 `#if canImport(UIKit)` 之外：所有平台都要能引用它，内部再按平台处理。
public struct HidesTabBarOnPush: ViewModifier {

    public init() {}

    public func body(content: Content) -> some View {
        #if canImport(UIKit)
        // T1114：深度计数，而不是布尔锁。
        // 布尔锁在嵌套推入时会错：A 推 B，从 B 返回 A 时 B.onDisappear 锁「显示」，
        // 但 A 仍是推入页 → 底栏错误出现。计数 >0 就隐藏，归零才显示。
        content
            .onAppear { AppTabBarController.depth += 1; AppTabBarController.applyFromDepth() }
            .onDisappear { AppTabBarController.depth = max(0, AppTabBarController.depth - 1); AppTabBarController.applyFromDepth() }
        #else
        content
        #endif
    }
}
