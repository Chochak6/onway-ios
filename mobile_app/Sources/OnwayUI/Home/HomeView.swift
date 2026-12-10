// OnwayUI —— 首页 H-01（Tab 1 · Send）：外壳（导航骨架 + 内容编排）
//
// 规格来源：
// - docs/design/glass-shots-v2/04-send-home.png（设计图渲染效果）
// - mobile_app/DesignPreview/DesignPreview/Screens/SendHomeScreen.swift（基准源码）
// - docs/design/SCREENS.md v1.2 H-01
//
// 与 LoginView / RegisterView 同一套拆法：
//
//   HomeContent  ← 纯内容（HomeContent.swift）：可离屏渲染，快照拍的就是它
//   HomeView     ← 外壳（本文件）：AppScreen + 内容编排 + 本 Tab 的导航栈
//
// 为什么内容不在这个文件里：`AppScreen` 的 body 是 `ScrollView`，
// `ImageRenderer` 渲染不了 scroll content，整页只剩背景 → 门禁 G-16 判 0 张。
//
// ═══════════════════════════════════════════════════════════════════════════
// 2026-12-11 修订：删掉页内分段（`AppSegmentedControl` + `initialSegment`）
// ═══════════════════════════════════════════════════════════════════════════
//
// 上一版这里有一个 Send / Carry 分段控件，`HomeView` 用 `@State HomeSegmentState`
// 持有选中态，`initialSegment` 参数留给深链 `/home?segment=carry` 用。
//
// 现在整条链路都不再需要，理由见 `OnwayApp.swift` 顶部那段：
// 「承运」已经是**第二个根 Tab**，不再是本页的一个分段。于是：
//
//   · 分段控件 → 删（Tab Bar 承担了同一件事，留着等于两套并存的切换器）
//   · `HomeSegmentState` → 删（分段没了，状态机无对象可管）
//   · `initialSegment` 参数 → 删（深链改成 `/carry`，落到另一个 Tab，不再进本页）
//   · `HomeSegment.swift` 整个文件 → 删（枚举 + 状态机 + 区块归属一并消失）
//
// 这个文件**没有**引入任何替代品：本页从「两段内容 + 一个切换器」变成
// 「一段内容」，代码是变少的。删东西不需要补偿。
//
// ─────────────────────────────────────────────────────────────────
// 本文件只做三件事
// ─────────────────────────────────────────────────────────────────
//   1. 套 AppScreen 导航骨架（标题 "Onway"）
//   2. 持有本 Tab 的导航路径（`NavigationStack` + 类型化路由）
//   3. 渲染 `HomeContent`
//
// 视觉细节一律在 HomeContent.swift；本文件不写任何卡片布局与字号。

import SwiftUI
import OnwayUIKit

// MARK: - 首页外壳

/// 首页（Tab 1 · Send）。
///
/// ⚠ 这一页**不是**「寄件人的首页」，它是**寄件这条工作流的首页**。
///   区分很重要：前者暗示「你以寄件人身份登录」，后者只是「你在这里发起寄件」。
///   同一个 User 账号同时拥有本页与 `CarryHomeView`，不存在身份切换
///   （IA-FLOW §3.1）。所以本页没有「当前模式」指示器，也没有切换确认。
public struct HomeView: View {

    // MARK: 依赖

    private let onSendEntry: () -> Void

    /// 本 Tab 内的导航路径。
    ///
    /// 为什么在 `HomeView` 自己身上放 `NavigationStack`，而不是让 `OnwayApp`
    /// 统一管：四个根 Tab 各自是独立的导航栈（IA-FLOW §2.2「Tab 各自一栈」），
    /// 在 `OnwayApp` 里放一个共用栈会让「从订单页返回」回到首页。
    ///
    /// 本卡只挂一条目的：`/send/parcel`（B1）。
    /// 后续 B2–B4 依次压栈即可，不需要改这里的结构。
    @State private var path: [HomeRoute] = []

    // MARK: 初始化

    /// - Parameter onSendEntry: 点「发布寄件请求」时的外部回调（深链 / 埋点用）。
    ///   内部 push 仍会执行，所以传空闭包时按钮照样能跳。
    public init(onSendEntry: @escaping () -> Void = {}) {
        self.onSendEntry = onSendEntry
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
        // 标题用品牌字 "Onway"：SCREENS.md H-01「navigationTitle『Onway』
        // （或留空，用品牌字）」。品牌名不翻译，所以不走 L10n。
        AppScreen(title: "Onway") {
            // ─────────────────────────────────────────────────────────────
            // ⚠ 与 T170 的交接契约（本卡先按目标形态写，见下）
            // ─────────────────────────────────────────────────────────────
            // 这里调的是 **T170 落地后的** `HomeContent` 契约：
            //
            //     public init(onSendEntry: @escaping () -> Void = {})
            //
            // 两个变化，都由「承运变成第二个 Tab」直接推出：
            //
            //   1. `segment:` 消失 —— 分段不存在了，内容层不该再被问「你是哪一段」。
            //      内容层只剩一种内容：寄件首页。
            //
            //   2. `onCarryEntry` 消失 —— 本页**没有**承运入口了（它在 Carry Tab）。
            //      一个所有调用方都只能传 `{}` 的参数是死参数：它不表达任何意图，
            //      却会让人以为「这里本该有承运入口，只是没接」。
            //      按「用类型把错法堵死」的口径，它必须删掉而不是留着占位。
            //
            // 当前 `HomeContent.swift` 仍是旧签名（`segment:` + `onCarryEntry`），
            // 所以本文件与它在 T170 落地前**编不过**。这是卡面明确接受的中间态：
            // 本卡负责的范围内（`HomeView` / `OnwayApp` / `CarryHomeView` / Tests）
            // 不存在任何残留的分段引用；唯一编不过的位置在 T170 的 `HomeContent.swift`。
            //
            // 为什么不在本卡顺手把 `HomeContent` 也改了：它正被 T170 并行改造，
            // 两边同时改同一个文件必然互相覆盖。
            HomeContent(
                // 点「发布寄件请求」→ 压入 B1。
                //
                // 外部回调（onSendEntry）与内部导航**都执行**：
                // 外部回调给宿主一个 hook（将来接深链或埋点），
                // 内部 push 才是真正的页面跳转。只调外部回调的话，
                // 默认传空闭包的调用方那里按钮就是死的。
                onSendEntry: {
                    onSendEntry()
                    path.append(.sendParcel)
                }
            )
        }
    }

    // MARK: - 路由

    /// 本 Tab 内可压栈的页面。
    ///
    /// 用 enum 而不是字符串：新增一个页面时 `destination(for:)` 的 switch
    /// 会编译报错，逼着人把目标页补上。字符串路由漏一个只会静默什么都不发生。
    ///
    /// ⚠ `carryRoute` 保留是有意的：C1（路线起终点）在删掉页内分段之前
    ///   是由首页承运段 push 进来的。现在它的入口在 `CarryHomeView` 那一栈里，
    ///   但**本页这一条还不能删** —— 删了它，`HomeRoute` 就只剩一个 case，
    ///   而 C1 的调用方（`CarryRouteView`）此刻仍由本文件负责构造。
    ///   等 `CarryHomeView` 长出真正的承运首页（后续卡）时，这条随
    ///   `CarryRouteView` 的构造一起搬过去，那时本文件只剩 `sendParcel`。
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
}

// MARK: - Previews

#Preview("Home · Send") {
    HomeView()
}
