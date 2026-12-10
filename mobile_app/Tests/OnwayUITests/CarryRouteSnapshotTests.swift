import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwaySnapshotSupport

/// C1（路线起终点与出行时间）的像素基线。
///
/// ## 为什么拍 `CarryRouteContent` 而不是 `CarryRouteView`
///
/// 与 `LoginView` / `RegisterView` / `HomeView` / `SendParcelView` 同一个原因：
/// `CarryRouteView` 的 body 是 `AppScreen`，内部是 ScrollView 家族；
/// `ImageRenderer` 没有滚动宿主，不布局 scroll content，整页只剩背景。
/// 内容层是普通 `VStack`，可以离屏渲染。
///
/// ## ⚠️ 基线里系统输入框是黄色禁止符，这是已知限制，不是 bug
///
/// `AppTextField` 内部是系统 `TextField`。在没有 GUI 会话的 `ImageRenderer` 里，
/// 系统控件渲染成**黄色禁止符占位**（与 `AppTextField_default.png`、
/// `SendParcelContent_default.png` 等既有基线一致）。
///
/// 因此这两张基线**只负责看守**：
/// - 三块区域的纵向节奏（起终点两行 → 两个时间 → 两个容量）
/// - `AddressInputRow` 的 P / D 圆标、描边与两行文案结构
/// - `AppDatePicker` 在「已选」态下的值文字与描边（`01 Jan 2000, 09:00` 这种固定串）
/// - 主按钮的高度与「下一步」文案
///
/// **不看守**：输入框内的字符渲染、光标、键盘。
///
/// ## 尺寸
///
/// 宽 358 = iPhone 390 减两侧 16pt 页边距，与既有 `SnapshotCoverageTests` 一致。
/// 高度按内容实际高度给足并留余量：**高度不足会把内容裁掉，然后被误读成布局回归**。
final class CarryRouteSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    // MARK: - 固定时刻

    /// 固定的出发/到达时刻。
    ///
    /// 为什么不用 `Date()`：`AppDatePicker` 的显示值会跟着系统时钟走，
    /// 基线每天都不一样 —— 那不是「视觉回归」，是测试自己在漂移。
    /// `AppDatePicker` 内部固定了 `dd MMM yyyy, HH:mm` 与 `Asia/Kuala_Lumpur`，
    /// 所以只要这里给定时区一致的固定 Date，渲染出来的串就恒等。
    private func fixedDate(day: Int, hour: Int) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = day
        components.hour = hour
        components.minute = 0
        components.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        guard let date = Calendar(identifier: .gregorian).date(from: components) else {
            XCTFail("固定时刻构造失败")
            return Date(timeIntervalSince1970: 0)
        }
        return date
    }

    // MARK: - 共用脚手架

    /// 给内容层套上页面底色与页边距。
    ///
    /// 不套 `AppColor.background` 的话画布是透明的，
    /// 深色基线在透明底上肉眼分不出深色到底生效没有。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    /// 一个六项齐全的草稿。
    ///
    /// 用「已填」而不是「全空」作为默认基线，因为全空时两个时间字段是
    /// 两个 `Select …` 次按钮，整页看起来只有一排按钮 —— 看不出
    /// `AppDatePicker` 与 `AddressInputRow` 的已填形态有没有被改坏。
    /// 全空态由下面那张单独的基线看守。
    private func filledDraft() -> CarryRouteDraft {
        CarryRouteDraft(
            origin: "Subang Jaya",
            destination: "Kuala Lumpur",
            departure: fixedDate(day: 12, hour: 9),
            arrival: fixedDate(day: 12, hour: 12),
            capacityWeight: "15",
            capacityVolume: "200"
        )
    }

    // MARK: - 已填 · 浅色

    @MainActor
    func testCarryRouteFilled() throws {
        try SnapshotHarness.assert(
            stage(CarryRouteContent(initialDraft: filledDraft())),
            name: "CarryRouteContent_filled",
            size: CGSize(width: width, height: 560)
        )
    }

    // MARK: - 已填 · 深色

    /// 深色基线。
    ///
    /// 卡面要求「至少 2 张：default + dark」，这一张就是 dark。
    /// 深色下 `AddressInputRow` 的 P 圆标（`textPrimary` 反成浅灰）
    /// 与 D 圆标（`progress` 变琥珀）都必须自动适配，不写第二套样式。
    @MainActor
    func testCarryRouteFilledDark() throws {
        try SnapshotHarness.assert(
            stage(CarryRouteContent(initialDraft: filledDraft())),
            name: "CarryRouteContent_filled_dark",
            size: CGSize(width: width, height: 560),
            scheme: .dark
        )
    }

    // MARK: - 全空 · 浅色（第三条，用于看守「未填态」）

    /// 全空态：两个地址行是 `.placeholder`、两个时间字段是「选择」按钮。
    ///
    /// 这张基线单独存在的理由：**未填态的呈现与已填态完全不同**
    /// （三类控件换成了另一批控件），只看已填态的两张，
    /// 「未填态被人改成了写入默认值」这种回归就拍不出来。
    @MainActor
    func testCarryRouteEmpty() throws {
        try SnapshotHarness.assert(
            stage(CarryRouteContent()),
            name: "CarryRouteContent_empty",
            size: CGSize(width: width, height: 520)
        )
    }
}
