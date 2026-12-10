// OnwayUI —— 承运首页（Tab 2 · Carry）：**占位壳**
//
// ═══════════════════════════════════════════════════════════════════════════
// 本文件此刻刻意只是占位，不是「还没写完」
// ═══════════════════════════════════════════════════════════════════════════
//
// 设计图里那张完整的承运首页（`docs/design/glass-shots-v2/14-carry-home.png`，
// 基准源码 `DesignPreview/DesignPreview/Screens/CarryHomeScreen.swift`）有：
//
//   1. 大标题 Carry + 副标题问候
//   2. 主操作卡（图标 + 「Carry something」+ 说明 + 右箭头，整块可点）
//   3. 区块标题 In progress + See all
//   4. 进行中的承运任务卡（状态胶囊 + 单号 + 货物/重量/价格 + 起终点）
//   5. 区块标题 Quick actions
//   6. 快捷入口行（Saved routes / Availability）
//   7. 底部边界说明（Cash on delivery / 禁运品提示）
//
// 这些**不在本卡**。本卡只负责一件事：把四个根 Tab 的壳结构补完整 ——
// 少一个 Tab，四个页面的导航前提（各自一栈、互不干扰）就不成立，
// 而那是后续所有承运页面（C1–C9）的公共前提。
//
// 所以这里先落一个「确实存在、确实可点、文案诚实」的页面，
// 而不是把设计图那张半成品地抄一遍再让后续卡返工。
//
// ─────────────────────────────────────────────────────────────────
// 为什么用 `.noData` 而不是别的变体
// ─────────────────────────────────────────────────────────────────
// `EmptyStateView` 三个变体的语义是硬分开的（见 EmptyStateView.swift 顶部）：
//
//   · `.noData`      业务上就是没有数据 —— 本页**正是**这一态：
//                    承运首页的数据源（进行中的承运任务）本期不存在。
//   · `.noMatch`     系统算过了，确实没有匹配结果（重试无意义）
//   · `.routeFailure` 系统没算出来（可重试）
//
// 用后两个会把「还没接后端」说成「算不出」或「出错了」，那是产品对错问题，
// 不是文案偏好问题。所以这里只能是 `.noData`，且**不挂**重试按钮
// （重试一个不存在的数据源没有任何意义）。
//
// 同样刻意不写「敬请期待」：一个诚实的空态比一个假承诺好。
// 页面有内容的那天，这个文件整个被替换掉，不留过渡痕迹。

import SwiftUI
import OnwayUIKit

/// 承运首页（Tab 2 · Carry）。本卡为占位壳，见文件头。
///
/// 外壳形态与 `OrdersPlaceholderView` / `MePlaceholderView` 保持一致：
/// `AppScreen` 提供导航骨架与背景，`EmptyStateView` 提供空态视觉。
/// 不自己画任何颜色 / 字号 / 间距（门禁 G-13 / G-14）。
///
/// 为什么是 `public`：它要被 `OnwayApp`（另一个 module）当作 Tab 根页使用。
/// `OrdersPlaceholderView` / `MePlaceholderView` 能留在 `private`，
/// 是因为它们就写在 `OnwayApp.swift` 里；本页属于 `OnwayUI`，
/// 跨 module 必须是 `public`。
///
/// 为什么不加参数：占位壳没有任何可配置项。等设计图那张做进来时，
/// 需要的是数据（进行中的任务列表），那时候参数才该出现 ——
/// 现在先加一个空 init 只会变成将来要删的噪音。
public struct CarryHomeView: View {

    public init() {}

    public var body: some View {
        AppScreen(title: L10n.text(MainTabCopy.carryTitleKey)) {
            EmptyStateView(
                variant: .noData,
                title: L10n.text("placeholder.carry.title"),
                message: L10n.text("placeholder.carry.message")
            )
        }
    }
}

// MARK: - 文案 key 的单一来源

/// 承运首页用到的 Tab 文案 key。
///
/// `OnwayUI` 不能反向 import `OnwayApp`（依赖方向：App → UI，不是 UI → App），
/// 所以 `MainTab.carry.titleKey` 在这里拿不到。两边都写死字符串的后果是
/// 改 Tab 名时只改一处、另一处静默显示旧名 —— 所以这里集中一个常量，
/// 由 `OnwayApp` 那边的 `MainTab.titleKey` 与它对齐。
///
/// 刻意做成 `enum` + `static let` 而不是散在视图里：
/// 将来承运页多起来时，「承运这一 Tab 叫什么」仍然只有一处可查。
enum MainTabCopy {
    /// 与 `OnwayApp` 的 `MainTab.carry.titleKey` 必须一致。
    static let carryTitleKey = "home.tab.carry"
}

// MARK: - Previews

#Preview("Carry · 占位壳") {
    // 外面套 NavigationStack：`AppScreen` 的 `.navigationTitle` 需要栈祖先，
    // 否则标题不出现（与 OnwayApp 里那段注释是同一件事）。
    NavigationStack {
        CarryHomeView()
    }
}
