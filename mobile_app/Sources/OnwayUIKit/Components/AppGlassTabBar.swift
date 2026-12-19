// OnwayUIKit —— T869 玻璃重设计 ②b：悬浮胶囊 TabBar
//
// 设计依据：README §2.5「TabBar：左右 20、底部 18、高 68、胶囊；图标 22、文字 11；
// 选中胶囊 --soft2 + teal」；组件板 components/09-tabbar.png（首页 / 订单 / 我的 三态）。
//
// 特点：
//   · 整条是 L3 浮层玻璃（`AppGlassLevel.floating` + 胶囊圆角）——浅色白玻璃、深色墨绿玻璃；
//   · 每个 Tab 是**原生 `Button` + `.buttonStyle(.plain)`**（系统按钮语义、读屏、触控）；
//   · 选中项背后一块 `AppGlassColor.soft2` 软底胶囊 + `AppGlassColor.teal` 图标/文字；
//     未选中用 `ink3`（弱字色），只靠文字/图标色 + 软底表达，不依赖颜色 alone（读屏有 .isSelected）；
//   · 图标走 `AppGlyphView`（现在回退 SF Symbols；将来换 iconset 只改 imageset）。
//
// additive：新类型，不改系统 `TabView`（`OnwayApp` 仍用系统底栏）；页面卡可在玻璃页面里直接调用。
//
// 用法：
//   ```swift
//   AppGlassTabBar(
//       items: [
//           .init(id: .home, glyph: .home, title: "首页"),
//           .init(id: .orders, glyph: .orders, title: "订单"),
//           .init(id: .me, glyph: .me, title: "我的"),
//       ],
//       selection: $tab
//   )
//   ```
//   通常放在 `.safeAreaInset(edge: .bottom)` 里（自带左右 20 / 底 18 留白）。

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

    private let items: [AppGlassTab<ID>]
    @Binding private var selection: ID
    private let onSelect: ((ID) -> Void)?

    /// - Parameters:
    ///   - items: Tab 数组（顺序即展示顺序）。
    ///   - selection: 选中 id 绑定。
    ///   - onSelect: 选中回调（可选；纯绑定切换可不传）。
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
        // L3 浮层玻璃：胶囊（9999 圆角）+ 1pt 玻璃描边 + 内高光 + 浮层投影（深浅自动）。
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
