// OnwayUIKit —— 基础原语：页面骨架
//
// 每一页都走这一层，不允许各页自己搭导航。理由：
//
//   · 25 个页面各写一遍导航栏，间距、标题字号、返回按钮位置必然不一致
//   · 大标题滚动变内联标题是 iOS 原生行为，手写会丢
//   · 页面左右边距统一在 AppSpacing.pageHorizontal，改一处全站生效
//   · 可采样底必须铺，铺漏了那一页的玻璃就退化成白卡片

import SwiftUI

public struct AppScreen<Content: View>: View {

    /// 导航栏右上角的操作按钮
    public struct BarAction: Identifiable {
        public let id = UUID()
        public let symbol: String
        public let accessibilityLabel: String
        public let action: () -> Void

        public init(symbol: String, accessibilityLabel: String, action: @escaping () -> Void) {
            self.symbol = symbol
            self.accessibilityLabel = accessibilityLabel
            self.action = action
        }
    }

    private let title: String
    private let subtitle: String?
    private let showsBack: Bool
    private let trailing: [BarAction]
    /// 是否让内容可滚动。
    ///
    /// 默认 `true`，其余 25 个页面的行为**一个字都没变**——它们多数内容超一屏，
    /// 不给滚动就是内容被裁。
    ///
    /// 传 `false` 的场景：内容确实一屏放得下（认证两页）。那种页面能滚动的体验是
    /// 「内容没满屏却还在弹动」，用户会下意识以为下面还有东西（Owner 人工检查提出）。
    private let scrolls: Bool
    private let content: Content

    @Environment(\.dismiss) private var dismiss

    /// - Parameter scrolls: 内容是否可滚动。默认 `true`；一屏放得下的页面传 `false`。
    public init(
        title: String,
        subtitle: String? = nil,
        showsBack: Bool = false,
        trailing: [BarAction] = [],
        scrolls: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.showsBack = showsBack
        self.trailing = trailing
        self.scrolls = scrolls
        self.content = content()
    }

    /// 标题下方的内容块。滚动与非滚动两种容器共用这一份，
    /// 保证「换个容器」不会顺带改掉内边距或层级。
    private var stack: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let subtitle {
                Text(subtitle)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .padding(.top, -AppSpacing.xs)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        // 底部要留出 iOS 26 浮动 Tab Bar 的高度。
        // 留 40 会让最后一行被 Tab Bar 压住，滚动到底也露不出来。
        .padding(.bottom, 96)
    }

    public var body: some View {
        // 内容部分抽出来复用，两种容器下完全一致。
        // 只换容器，不换内容——否则「不滚动」会连带把内边距也改掉。
        Group {
            if scrolls {
                ScrollView {
                    stack
                }
                .scrollIndicators(.hidden)
                // Form / List 的默认底色会盖住背影，必须关掉
                .scrollContentBackground(.hidden)
            } else {
                // 不滚动：内容直接铺在页面里。
                // 仍然留 `maxHeight: .infinity, alignment: .top`，让内容从顶部开始排，
                // 而不是被垂直居中——居中会让表单看起来「飘在屏幕中间」。
                stack
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .background(AppBackdrop())
        .navigationTitle(title)
        // navigationBarTitleDisplayMode / topBarLeading / topBarTrailing 都是 iOS 专有。
        // 快照测试跑在 macOS 宿主上，不加条件编译整个组件库在那里编不过——
        // 这是本项目已有的坑（见 AppTextField 的 keyboardType 处理）。
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if showsBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: AppIcon.Nav.back)
                    }
                    .accessibilityLabel("Back")
                }
            }
            ForEach(trailing) { item in
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: item.action) {
                        Image(systemName: item.symbol)
                    }
                    .accessibilityLabel(item.accessibilityLabel)
                }
            }
        }
        #endif
    }
}
