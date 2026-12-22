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
    /// T1103：之后底栏完全由 `hidesBottomBarWhenPushed` 的原生转场驱动，
    /// 不再在转场之外改这些属性（那会被系统快照/结束帧覆盖，表现为结束才出现）。
    public static func restoreSystemTabBar() {
        guard let tabBar = current()?.tabBar else { return }
        UIView.performWithoutAnimation {
            tabBar.layer.removeAllAnimations()
            tabBar.isHidden = false
            tabBar.alpha = 1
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
        top.hidesBottomBarWhenPushed = nav.viewControllers.count > 1
        AppTabBarController.restoreSystemTabBar()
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
        AppTabBarController.restoreSystemTabBar()
    }
}
#endif