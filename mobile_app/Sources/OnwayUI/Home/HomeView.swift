// OnwayUI —— 首页 H-01：外壳（导航骨架 + 页内分段）
//
// 规格来源：
// - docs/design/IA-FLOW.md v0.3 §2.4.1 / §2.4.2（2026-12-10 修订）
// - docs/design/SCREENS.md v1.1 H-01
//
// 与 LoginView / RegisterView 同一套拆法：
//
//   HomeContent  ← 纯内容（HomeContent.swift）：可离屏渲染，快照拍的就是它
//   HomeView     ← 外壳（本文件）：AppScreen + 分段控件 + 内容编排
//
// 为什么内容不在这个文件里：`AppScreen` 的 body 是 `ScrollView`，
// `ImageRenderer` 渲染不了 scroll content，整页只剩背景 → 门禁 G-16 判 0 张。
//
// ─────────────────────────────────────────────────────────────────
// 本文件只做三件事
// ─────────────────────────────────────────────────────────────────
//   1. 套 AppScreen 导航骨架（标题）
//   2. 放 AppSegmentedControl，把选中态接进 HomeSegmentState
//   3. 按当前分段渲染对应 HomeContent
//
// 视觉细节一律在 HomeContent.swift；本文件不写任何卡片布局与字号。

import SwiftUI
import OnwayUIKit

// MARK: - 首页外壳

/// 首页。
///
/// 页内分段 `Send` / `Carry` 承载两条工作流的入口。
///
/// ⚠ 这不是「身份切换」。分段切换的是**看什么**（视图内容），不是**我是谁**。
///   所以：没有「当前模式」指示器、没有切换确认弹窗、没有账号角色概念。
///   账号模型仍是「同一个 User 账号的两种工作流」（IA-FLOW §3.1）。
public struct HomeView: View {

    // MARK: 状态

    /// 分段状态机。用 `@State` 持有 `HomeSegmentState` 而不是裸 `HomeSegment`：
    /// 「点当前段不重算」这条逻辑在状态机里（select 返回 Bool），
    /// 放在值类型里就能被单测直接断言，不需要起 SwiftUI。
    @State private var segmentState: HomeSegmentState

    /// 是否由外部传入初始分段（深链 `/home?segment=carry` 用）。
    private let onSendEntry: () -> Void
    private let onCarryEntry: () -> Void

    /// 本 Tab 内的导航路径。
    ///
    /// 为什么在 `HomeView` 自己身上放 `NavigationStack`，而不是让 `OnwayApp`
    /// 统一管：三个根 Tab 各自是独立的导航栈（IA-FLOW §2.2「Tab 各自一栈」），
    /// 在 `OnwayApp` 里放一个共用栈会让「从订单页返回」回到首页。
    ///
    /// 本卡只挂一条目的：`/send/parcel`（B1）。
    /// 后续 B2–B4 依次压栈即可，不需要改这里的结构。
    @State private var path: [HomeRoute] = []

    // MARK: 初始化

    /// - Parameters:
    ///   - initialSegment: 初始分段。默认 `.send`（主路径：寄件是交易起点）。
    ///     深链 `/home?segment=carry` 时传 `.carry`
    ///   - onSendEntry: 点「发布寄件请求」→ B1 包裹信息
    ///   - onCarryEntry: 点「发布承运路线」→ C1 路线起终点
    public init(
        initialSegment: HomeSegment = .send,
        onSendEntry: @escaping () -> Void = {},
        onCarryEntry: @escaping () -> Void = {}
    ) {
        self._segmentState = State(initialValue: HomeSegmentState(selected: initialSegment))
        self.onSendEntry = onSendEntry
        self.onCarryEntry = onCarryEntry
    }

    // MARK: - Body

    public var body: some View {
        // NavigationStack 包在外面：AppScreen 的 `.navigationTitle` 需要栈祖先，
        // 否则标题不会出现（与 OnwayApp 里那段注释是同一件事）。
        //
        // `path` 是类型化路由（数组），不走字符串硬编码——IA-FLOW §2.3
        // 明确要求「路由要有唯一事实来源，禁止字符串硬编码」。
        NavigationStack(path: $path) {
            homeScreen
                .navigationDestination(for: HomeRoute.self) { route in
                    destination(for: route)
                }
        }
    }

    /// 首页那一屏本身（不含导航栈）。
    private var homeScreen: some View {
        // scrolls: false —— 首页每段只有一张入口卡，一屏放得下，不需要滚动。
        //
        // 这不只是「用不上滚动」，而是**必须不滚动**：
        // `AppScreen` 的 `scrolls: true` 走 `ScrollView`，而 `ImageRenderer`
        // 没有滚动宿主、不布局 scroll content，整个首页渲染出来只剩背景——
        // 实测 390×844 全空、1708 字节。LoginView 出于同一原因也传 false。
        //
        // 实测说明（给以后要改这里的人）：把分段控件与入口卡放进可滚动容器后，
        // 首页就再也拿不到像素基线了，而 G-16 要求每个 View 有基线。
        // 将来首页内容真的长到一屏放不下时，正确做法是拆出可离屏渲染的内容层
        // 单独拍，而不是把这个参数改回 true。
        //
        // 标题用品牌字 "Onway"：SCREENS.md H-01「navigationTitle『Onway』
        // （或留空，用品牌字）」。品牌名不翻译，所以不走 L10n。
        AppScreen(title: "Onway", scrolls: false) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                segmentControl

                // 内容区：按当前分段渲染。
                //
                // 不用 .id(segment) 强制重建：重建会丢掉两段各自的滚动位置，
                // 而规格 §2.4.2「状态保持」要求切回时回到原来的位置。
                // 这里直接替换 content 视图即可——两段的块本来就没有滚动宿主。
                HomeContent(
                    segment: segmentState.selected,
                    // 点「发布寄件请求」→ 压入 B1。
                    //
                    // 外部回调（onSendEntry）与内部导航**都执行**：
                    // 外部回调给宿主一个hook（将来接深链或埋点），
                    // 内部 push 才是真正的页面跳转。只调外部回调的话，
                    // 默认传空闭包的调用方那里按钮就是死的——
                    // 正是这张卡要修的那个「点了没去处」。
                    onSendEntry: {
                        onSendEntry()
                        path.append(.sendParcel)
                    },
                    onCarryEntry: {
                        onCarryEntry()
                        path.append(.carryRoute)
                    }
                )
            }
        }
    }

    // MARK: - 路由

    /// 本 Tab 内可压栈的页面。
    ///
    /// 用 enum 而不是字符串：新增一个页面时 `destination(for:)` 的 switch
    /// 会编译报错，逼着人把目标页补上。字符串路由漏一个只会静默什么都不发生。
    ///
    /// 每条工作流的第一页各自一个 case。B2–B4、C2–C3 由后续卡接着加 ——
    /// 加的时候这个 switch 会编译报错，提醒把目标页补上。
    enum HomeRoute: Hashable {
        /// `/send/parcel` —— B1 包裹信息（T163）
        case sendParcel
        /// `/carry/route/places` —— C1 路线起终点与出行时间（T164）
        case carryRoute
    }

    @ViewBuilder
    private func destination(for route: HomeRoute) -> some View {
        switch route {
        case .sendParcel:
            // B1 的「下一步」暂时什么也不做：后续 B2 未实现。
            //
            // 这里**不**假装成功、也不弹「敬请期待」——
            // 一个明确的空回调比一个假提示诚实。后续卡接上 B2 时改这一行。
            SendParcelView(onNext: {})
        case .carryRoute:
            // C1 的「下一步」同样暂时什么也不做：C2 未实现。
            // 与上面同一条取舍：空回调比假提示诚实。
            CarryRouteView(onNext: { _ in })
        }
    }

    // MARK: - 分段控件

    private var segmentControl: some View {
        // options 用 HomeSegment.allCases 生成，保证「有哪些分段」只有 HomeSegment
        // 一处权威。将来加第三段时这里自动跟上，不需要再改这个文件。
        //
        // label 走 L10n key（home.segment.send / home.segment.carry），
        // 值就是动词 Send / Carry —— 名词 Sender / Carrier 在 key 与文案里都不出现。
        AppSegmentedControl(
            options: HomeSegment.allCases.map {
                AppSegmentedControl<HomeSegment>.Option(
                    id: $0,
                    label: L10n.text($0.titleKey)
                )
            },
            selection: segmentState.selected,
            onSelect: { selected in
                // select 返回「是否真的变化」。点当前段返回 false，
                // 原语本身也已经 guard 住不回调——两层兜底：
                // 原语变了这里仍然不会做无意义重算。
                //
                // 返回值暂不使用（首页无网络请求、无列表需要刷新），
                // 显式 discard 让「我知道它返回了东西但这里不用」可读，
                // 而不是看起来像忘了处理。
                _ = segmentState.select(selected)
            }
        )
    }
}

// MARK: - Previews

#Preview("Home · Send") {
    HomeView()
}

#Preview("Home · Carry") {
    HomeView(initialSegment: .carry)
}
