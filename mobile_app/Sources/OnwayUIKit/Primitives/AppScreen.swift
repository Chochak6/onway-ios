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
    /// 导航栏标题形态。
    ///
    /// 为什么不直接用系统的 `NavigationBarItem.TitleDisplayMode`：
    /// 那个类型在 macOS 上是 **unavailable**，而快照测试跑在 macOS 宿主上
    /// （`swift build` / `swift test` 都在 Mac 上），直接暴露它整个组件库编不过。
    /// 这是本仓库已有的跨平台坑（同 AppTextField 的 `keyboardType`、AppScreen 的
    /// `.toolbar`）。所以这里定义一层与平台无关的枚举，只在 `#if os(iOS)` 里转换。
    public enum TitleDisplayMode: Sendable {
        /// 大标题，随内容滚动放大。默认值，其余页面都用它。
        case large
        /// 小标题，固定在导航栏里。内容不滚动且含输入框时用它避免键盘重叠（T162）。
        case inline
    }

    private let scrolls: Bool
    /// 导航栏标题的显示方式。
    ///
    /// 默认 `.large`（大标题），其余页面的行为**一个字都没变**——它们没有键盘，
    /// 大标题正是本项目想要的视觉（iOS 标准大标题导航）。
    ///
    /// 传 `.inline` 的场景：**内容不滚动、且页面内有输入框**的页面（认证两页）。
    /// 原因见 `body` 里那段键盘重叠的说明——`.large` 大标题在键盘弹出时不参与推挤，
    /// 会和上移的内容重叠；`.inline` 的小标题属于导航栏本身，随导航栏一起移动，不重叠。
    private let titleDisplayMode: TitleDisplayMode
    /// 是否在内容底部叠加键盘安全区内边距。
    ///
    /// 默认 `true`（保持 HomeView 等既有页面的基线不变）。
    /// 认证两页传 `false`：它们内容较长，叠这一层会把内容整体上推约 60pt，
    /// 直接顶进导航栏标题所在的那一行（T162 真机实测：标题 y=73、Email 标签 y=72）。
    private let keyboardPadding: Bool
    private let content: Content

    @Environment(\.dismiss) private var dismiss

    /// - Parameters:
    ///   - scrolls: 内容是否可滚动。默认 `true`；一屏放得下的页面传 `false`。
    ///   - titleDisplayMode: 导航栏标题形态。默认 `.large`；
    ///     内容不滚动且含输入框的页面传 `.inline`（避免键盘弹出时大标题压住内容）。
    public init(
        title: String,
        subtitle: String? = nil,
        showsBack: Bool = false,
        trailing: [BarAction] = [],
        scrolls: Bool = true,
        titleDisplayMode: TitleDisplayMode = .large,
        keyboardPadding: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.showsBack = showsBack
        self.trailing = trailing
        self.scrolls = scrolls
        self.titleDisplayMode = titleDisplayMode
        self.keyboardPadding = keyboardPadding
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
        // 底部留白：有 Tab Bar 的页面要留 96pt（iOS 26 浮动 Tab Bar 高度），
        // 否则最后一行会被 Tab Bar 压住、滚动到底也露不出来。
        //
        // 但**全屏模态认证页没有 Tab Bar**，这 96pt 纯属白占。T162 实测：
        // 注册页键盘弹出时，这 96pt 把内容整体抬高约 60pt，标题直接顶进状态栏
        // （y=16，与 11:14 时钟重叠）。所以复用 `keyboardPadding` 这个开关一并关掉。
        .padding(.bottom, keyboardPadding ? 96 : 0)
    }

    public var body: some View {
        // ── 键盘弹出时大标题压住内容（T162，真机缺陷） ──────────────────────
        //
        // 现象：`scrolls: false` 的页面点开键盘后，内容被 `safeAreaPadding(.bottom)`
        // 整体上推，而 `navigationTitle` 的**大标题属于导航栏、不参与这个推挤**，
        // 两者各自定位 → 标题直接压在 Email 输入框 / 错误提示上。
        // 只有真机或模拟器能复现：`ImageRenderer` 里没有键盘，`safeAreaPadding` 效果为 0，
        // 所以此前所有离屏快照都是绿的。
        //
        // 三个候选方案的取舍：
        //
        // ①（采用）给 AppScreen 加 `titleDisplayMode` 参数，认证两页传 `.inline`。
        //    `.inline` 的小标题是导航栏自身的一部分，随导航栏一起移动，不与内容重叠；
        //    改动只落在 AppScreen + 两个调用点，不碰任何 Content 层，
        //    也完全不改变 `scrolls: true` 那条分支。
        //
        // ② 认证页改用页内自绘标题、不用 navigationTitle。
        //    不选：这要把标题从 `LoginView` / `RegisterView` 移到 `LoginContent` /
        //    `RegisterContent` 里，否则标题和内容仍会分开定位。而那两个 Content 文件
        //    不在本卡 allowed_files 内（它们承载快照基线，改动会牵动 4 张基线）。
        //    更根本的是：自绘标题等于放弃系统导航栏的滚动放大、返回手势联动、
        //    VoiceOver 的 header trait，为修一个重叠去换掉平台行为，代价不对等。
        //
        // ③ 换回滚动容器（`scrolls: true`）。
        //    不选：Owner 明确要求认证页不可滚动（内容一屏放得下，能滚会让人以为
        //    下面还有东西），这条已实测通过，是产品决定，不能为了修 bug 回退。
        //    何况滚动容器里大标题同样不参与内容推挤，重叠未必消失，只是变成
        //    「滚一下才看得到」——那是把缺陷藏起来，不是修掉。
        Group {
            if scrolls {
                ScrollView {
                    stack
                }
                .scrollIndicators(.hidden)
                // Form / List 的默认底色会盖住背影，必须关掉
                .scrollContentBackground(.hidden)
            } else {
                // 不滚动分支。**必须是纯静态布局，不能放任何滚动容器**（T162 结论）。
                //
                // 三个试过并失败的做法，写在这儿免得后人重走一遍：
                //
                // ✗ `.safeAreaPadding(.bottom)`（T152 的写法）：**无条件**把内容上推
                //   一整屏键盘高度，哪怕本来放得下。注册页内容底边 520pt、键盘上方
                //   可用 573pt，本来装得下却硬推约 60pt，Email 顶到 y=72 与标题行重叠。
                //
                // ✗ 换成 `ScrollView`（即使配 `.scrollBounceBehavior(.basedOnSize)`）：
                //   `ImageRenderer` 没有滚动宿主、不布局 scroll content，整页离屏只剩背景。
                //   `HomeSegmentSnapshotTests` 当场报「与只有背景的图相似度 100%」——
                //   HomeView 用的同样是 `scrolls: false`。
                //   **这是硬约束：`scrolls: false` 必须能离屏渲染出内容。**
                //
                // ✗ `ViewThatFits` 套「静态 + 滚动」两支：离屏度量与真机不同，
                //   仍会落到滚动支，Home 快照依旧空白。
                //
                // 所以这里保持纯静态、**不加任何键盘修饰**，布局交给 SwiftUI 默认行为。
                // 标题重叠的修复在导航栏一侧（`titleDisplayMode: .inline`），不在这里。
                stack
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    // T152 加的键盘内边距，现在**可关**（`keyboardPadding`）。
                    //
                    // 为什么不能一刀切：它把内容整体上推整个键盘高度。
                    //   · HomeView 内容短，加了等于 no-op，删掉反而改它的基线
                    //     （`HomeSegmentSnapshotTests` 会报 20% 像素差异）；
                    //   · 认证页内容长，加了就把 Email 顶到 y=72、与标题行 y=73 重叠。
                    // 所以做成参数：默认 `true` 保住 Home 等既有页面，
                    // 认证两页传 `false` 关掉，标题重叠由 `titleDisplayMode: .inline` 兜。
                    //
                    // 注：用三元表达式把边距算成数值，而不是 `if` 包 modifier——
                    // 后者会让两条分支的视图类型不同，`some View` 推不出来。
                    .safeAreaPadding(.bottom, keyboardPadding ? nil : 0)
            }
        }
        .background(AppBackdrop())
        .navigationTitle(title)
        // navigationBarTitleDisplayMode / topBarLeading / topBarTrailing 都是 iOS 专有。
        // 快照测试跑在 macOS 宿主上，不加条件编译整个组件库在那里编不过——
        // 这是本项目已有的坑（见 AppTextField 的 keyboardType 处理）。
        #if os(iOS)
        // 平台枚举 → 系统枚举的转换只在这里做（`NavigationBarItem` 在 macOS 不可用）。
        .navigationBarTitleDisplayMode(
            titleDisplayMode == .inline ? .inline : .large
        )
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
