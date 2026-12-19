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
