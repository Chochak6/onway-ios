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

/// T868：推入页隐藏底部悬浮玻璃 TabBar 的偏好信号。
///
/// `HidesTabBarOnPush`（T747 口径：推入页无底栏）在 iOS 上同时置这个偏好为 true；
/// `MainTabView` 用 `onPreferenceChange` 读取它，推入子页时把 `AppGlassTabBar` 收起来，
/// 回根页偏好回落到 false 自动恢复。不走系统 `.toolbar(.hidden, for: .tabBar)`（那只对系统
/// TabView 的系统栏生效，对自绘悬浮栏无效）。
public struct AppTabBarHiddenKey: PreferenceKey {
    public static let defaultValue: Bool = false
    public static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

public struct AppGlassTabBar<ID: Hashable>: View {

    /// 整条胶囊高 68pt（含 6pt 内边距 → Tab 选中胶囊高 56）。
    public static var height: CGFloat { 68 }
    /// 距屏幕左右 20pt。
    public static var horizontalInset: CGFloat { AppSpacing.pageHorizontal }
    /// 距底部安全区 18pt。
    public static var bottomInset: CGFloat { 18 }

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
        HStack(spacing: 0) {
            ForEach(items) { item in
                tabButton(item)
            }
        }
        .padding(6)
        .frame(height: Self.height)
        .glassSurface(.floating, radius: AppRadius.capsule)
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
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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

/// 当前可见子树里是否有推入页（多页 reduce 取或）。
///
/// 推入页用 `HidesTabBarOnPush` 发这个偏好；`MainTabView` 收到后直接无动画设置
/// `UITabBar.isHidden`（见 `AppTabBarController`），不再让 SwiftUI 的 toolbar 隐藏去驱动系统动画。
public struct PushedPageKey: PreferenceKey {
    public static let defaultValue: Bool = false
    public static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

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

    /// 立即（无动画）设置底栏显隐。
    ///
    /// `tabBar.isHidden` + 去掉进行中的动画 + 清 layer 动画，三者一起做才能做到
    /// 「不滑入、不淡入、不留半透明残影」。
    ///
    /// T1082：布局用**整窗** `layoutIfNeeded()`（原来只布局 `tabBar.superview`，
    /// 包不住导航转场之后系统对整棵视图层级做的布局）。
    public static func setHidden(_ hidden: Bool) {
        guard let tabBar = current()?.tabBar, tabBar.isHidden != hidden else { return }
        UIView.performWithoutAnimation {
            tabBar.layer.removeAllAnimations()
            tabBar.isHidden = hidden
            tabBar.alpha = hidden ? 0 : 1
            if let window = tabBar.window { window.layoutIfNeeded() } else { tabBar.superview?.layoutIfNeeded() }
        }
    }

    // MARK: - T1097：底栏跟随交互式 pop 手势

    /// 给每个 Tab 的 `UINavigationController` 装上观察：
    ///   · delegate（`willShow`）负责 push 隐藏 / pop 目标准备；
    ///   · `interactivePopGestureRecognizer` 的状态决定底栏在**拖动过程中**是否可见。
    public static func installNavigationObservers() {
        guard let tab = current() else { return }
        for case let nav as UINavigationController in tab.children {
            if nav.delegate is TabBarNavigationDelegate { continue }
            nav.delegate = TabBarNavigationDelegate.shared
            nav.interactivePopGestureRecognizer?.addTarget(
                TabBarNavigationDelegate.shared,
                action: #selector(TabBarNavigationDelegate.handlePopGesture(_:))
            )
        }
        // T1100：Tab 切换不会触发 willShow/didShow，需要单独同步一次当前 Tab 栈顶的状态。
        if tab.delegate !== TabBarNavigationDelegate.shared {
            tab.delegate = TabBarNavigationDelegate.shared
        }
    }

    /// 立即（无动画）设置**指定** UITabBarController 的底栏（测试/多窗口用）。
    public static func setHidden(_ hidden: Bool, in tab: UITabBarController) {
        let tabBar = tab.tabBar
        guard tabBar.isHidden != hidden else { return }
        UIView.performWithoutAnimation {
            tabBar.layer.removeAllAnimations()
            tabBar.isHidden = hidden
            tabBar.alpha = hidden ? 0 : 1
            if let window = tabBar.window { window.layoutIfNeeded() } else { tabBar.superview?.layoutIfNeeded() }
        }
    }

    /// 当前 Tab 的导航栈是否在根页（没有则视为根）。
    public static func selectedTabIsAtRoot() -> Bool {
        guard let tab = current() else { return true }
        guard let nav = tab.selectedViewController as? UINavigationController else { return true }
        return nav.viewControllers.count <= 1
    }

    /// 立即同步当前 Tab 的栈深到底栏（无动画）。
    public static func syncTabBarToSelectedStack() {
        setHidden(!selectedTabIsAtRoot())
    }

    /// 交互式 pop 期间直接设置底栏（不带跳变）。
    ///
    /// 与 `setHidden` 的区别：这里**不清 layer 动画**，也不强制整窗布局，
    /// 好让底栏跟着转场进度自然露出；只在状态变化的那一帧无动画地赋值。
    public static func setHiddenForInteractiveTransition(_ hidden: Bool) {
        guard let tabBar = current()?.tabBar, tabBar.isHidden != hidden else { return }
        UIView.performWithoutAnimation {
            tabBar.isHidden = hidden
            tabBar.alpha = hidden ? 0 : 1
        }
    }
}

/// T1082：导航转场前的底栏显隐。
///
/// `willShow` 里目标控制器是导航栈根（`viewControllers.first`，即 pop 的目标）→ 立即显示；
/// 否则（push）→ 立即隐藏。全部包在 `performWithoutAnimation` 里，并清掉 layer 上的动画，
/// 让转场首帧就是终态，而不是转场结束后再补。
public final class TabBarNavigationDelegate: NSObject, UINavigationControllerDelegate, UITabBarControllerDelegate {

    public static let shared = TabBarNavigationDelegate()

    /// T1100：最近一次转场的导航控制器（判断手势取消用它的 transitionCoordinator）。
    private weak var activeNavigation: UINavigationController?

    public override init() { super.init() }

    // MARK: UITabBarControllerDelegate（T1100：Tab 切换不同步）

    public func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        // 切到的 Tab 可能正停在推入页：按其栈深立即同步底栏。
        let isRoot = ((viewController as? UINavigationController)?.viewControllers.count ?? 1) <= 1
        AppTabBarController.setHidden(!isRoot)
    }

    public func navigationController(
        _ navigationController: UINavigationController,
        willShow viewController: UIViewController,
        animated: Bool
    ) {
        activeNavigation = navigationController
        // pop 目标是根页时**先不显示**：交给手势观察按进度露出；
        // 非交互式 pop（左上返回按钮 / 程序化）没有手势，由下面的 didShow 兜底。
        let isRoot = viewController === navigationController.viewControllers.first
        if isRoot { return }
        AppTabBarController.setHidden(true)
    }

    /// T1100：所有 pop 的兜底（含非交互式：点左上返回按钮、程序化 `popViewController`）。
    ///
    /// `willShow` 在根页时故意不置位（让手势按进度露出），但非手势 pop 没有手势回调，
    /// 若不在这里兜底，底栏就只剩 SwiftUI 偏好那条「太晚」的路径，偏好不回落时甚至永久隐藏。
    public func navigationController(
        _ navigationController: UINavigationController,
        didShow viewController: UIViewController,
        animated: Bool
    ) {
        let isRoot = navigationController.viewControllers.count <= 1
        AppTabBarController.setHidden(!isRoot)
    }

    /// 交互式 pop 手势（系统右滑返回）。
    ///
    /// 用户录屏基准：手势一开始底栏就出现，并随一级页面滑入被逐步露出；
    /// 取消时不得残留。这里按手势状态驱动：
    ///   · `.began`  → 立即无动画显示（转场此时才启动，底栏与内容同步）
    ///   · `.ended`  → 手势完成：保持显示；被取消：无动画重隐藏
    @objc func handlePopGesture(_ gesture: UIGestureRecognizer) {
        switch gesture.state {
        case .began:
            AppTabBarController.setHiddenForInteractiveTransition(false)
        case .ended:
            // T1100：取消判断改读**转场所属的导航控制器**的 transitionCoordinator
            // （原来从 rootViewController 取，取不到时会把「已取消」当成「已完成」，底栏残留）。
            let cancelled = activeNavigation?.transitionCoordinator?.isCancelled ?? false
            if cancelled {
                AppTabBarController.setHiddenForInteractiveTransition(true)
            } else {
                AppTabBarController.setHiddenForInteractiveTransition(false)
            }
        case .cancelled, .failed:
            AppTabBarController.setHiddenForInteractiveTransition(true)
        default:
            break
        }
    }
}
#endif
