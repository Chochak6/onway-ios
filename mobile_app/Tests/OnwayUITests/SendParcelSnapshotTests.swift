import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwaySnapshotSupport

/// B1 包裹信息页的像素基线。
///
/// ## 为什么拍 `SendParcelContent` 而不是 `SendParcelView`
///
/// 与 `RegisterView` / `LoginView` / `HomeView` / `LoginStepView` 完全同一原因：
/// 外壳的 body 是 `AppScreen`，内部是 ScrollView 家族；`ImageRenderer` 没有滚动宿主，
/// 不渲染 scroll content，整页只剩背景 → 拿不到基线。
/// 内容层是普通 `VStack`，可离屏渲染。
///
/// ## ⚠️ 基线里系统输入框是黄色禁止符，这是已知限制，不是 bug
///
/// `AppTextField` 内部是系统 `TextField`。在没有 GUI 会话的 `ImageRenderer` 里，
/// 系统控件渲染成**黄色禁止符占位**（与既有 `AppTextField_default.png`、
/// `LoginStepContent_email.png` 等基线一致）。
///
/// 因此这两张基线**只负责看守**：
/// - 顶部 `AppStepBar` 的四格进度（第 1 格亮、其余暗）——这是 B1 的流程位置标记
/// - 三字段分组（类型 / 尺寸三格 / 重量）的纵向节奏与卡片内边距
/// - 尺寸三格**并排**且各带单位后缀（SCREENS B1「单位必须随数值出现」）
/// - 底部「下一步」按钮的高度与禁用态
/// - 深色 token（`AppColor.background` / `surface` / `textPrimary` / `textSecondary`）
///
/// **不看守**：输入框内的文字渲染、Picker 弹出的菜单、键盘。
final class SendParcelSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    /// 给内容层套页面底色与页边距。
    ///
    /// 不套 `AppColor.background` 的话画布是透明的，
    /// 深色基线在透明底上肉眼分不出深色到底生效没有。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // MARK: - 默认态

    @MainActor
    func testSendParcelDefault() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(kind: .constant(.parcel), dimensions: .constant(ParcelDimensions()), weight: .constant(""), otherName: .constant(""), vehicleClass: .constant(nil), specificModel: .constant(nil), hasAttemptedNext: .constant(false))),
            name: "SendParcelContent_default",
            size: CGSize(width: width, height: 430)
        )
    }

    // MARK: - 深色态

    @MainActor
    func testSendParcelDefaultDark() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(kind: .constant(.parcel), dimensions: .constant(ParcelDimensions()), weight: .constant(""), otherName: .constant(""), vehicleClass: .constant(nil), specificModel: .constant(nil), hasAttemptedNext: .constant(false))),
            name: "SendParcelContent_default_dark",
            size: CGSize(width: width, height: 430),
            scheme: .dark
        )
    }
}
