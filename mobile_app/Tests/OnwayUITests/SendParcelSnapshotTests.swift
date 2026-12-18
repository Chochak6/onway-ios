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

    // MARK: - 默认态（未选：Size/Weight 行显示 Select 占位）

    @MainActor
    func testSendParcelDefault() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(
                kind: .constant(.parcel),
                dimensions: .constant(ParcelDimensions()),
                weight: .constant(""),
                otherName: .constant(""),
                quantity: .constant(1),
                note: .constant("")
            )),
            name: "SendParcelContent_default",
            size: CGSize(width: width, height: 560)
        )
    }

    // MARK: - 深色态

    @MainActor
    func testSendParcelDefaultDark() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(
                kind: .constant(.parcel),
                dimensions: .constant(ParcelDimensions()),
                weight: .constant(""),
                otherName: .constant(""),
                quantity: .constant(1),
                note: .constant("")
            )),
            name: "SendParcelContent_default_dark",
            size: CGSize(width: width, height: 560),
            scheme: .dark
        )
    }

    // MARK: - 已选态（T763：Size/Weight 从 draft 档位回显、Quantity 系统数字、Note 摘要）

    @MainActor
    func testSendParcelSelected() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(
                kind: .constant(.parcel),
                dimensions: .constant(ParcelDimensions(length: "40", width: "30", height: "20")),
                weight: .constant("3"),
                otherName: .constant(""),
                quantity: .constant(2),
                note: .constant("Handle with care — glass inside"),
                sizePreset: .constant(.medium),
                weightPreset: .constant(.three)
            )),
            name: "SendParcelContent_selected",
            size: CGSize(width: width, height: 560)
        )
    }

    @MainActor
    func testSendParcelSelectedDark() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(
                kind: .constant(.parcel),
                dimensions: .constant(ParcelDimensions(length: "40", width: "30", height: "20")),
                weight: .constant("3"),
                otherName: .constant(""),
                quantity: .constant(2),
                note: .constant("Handle with care — glass inside"),
                sizePreset: .constant(.medium),
                weightPreset: .constant(.three)
            )),
            name: "SendParcelContent_selected_dark",
            size: CGSize(width: width, height: 560),
            scheme: .dark
        )
    }

    /// XL 档：行值只显示 `XL`（三维在 sheet 里填）；重量自定义（无 weightPreset → Custom 回显）。
    @MainActor
    func testSendParcelXLCustomWeight() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(
                kind: .constant(.other),
                dimensions: .constant(ParcelDimensions(length: "120", width: "80", height: "60")),
                weight: .constant("7"),
                otherName: .constant("Furniture"),
                quantity: .constant(1),
                note: .constant(""),
                sizePreset: .constant(.extraLarge),
                weightPreset: .constant(nil)
            )),
            name: "SendParcelContent_xl_custom",
            size: CGSize(width: width, height: 560)
        )
    }

    /// 非法态（主表行红字）：weight 501 超上限 → Weight 行下红字。
    @MainActor
    func testSendParcelInvalidWeightShowsRowError() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(
                kind: .constant(.parcel),
                dimensions: .constant(ParcelDimensions(length: "40", width: "30", height: "20")),
                weight: .constant("501"),
                otherName: .constant(""),
                quantity: .constant(1),
                note: .constant(""),
                sizePreset: .constant(.medium),
                weightPreset: .constant(nil)
            )),
            name: "SendParcelContent_invalid_weight",
            size: CGSize(width: width, height: 580)
        )
    }

    /// blockerHint（T763 新语义）：只在「用户已提交过一次选择」后由外壳传入——
    /// 这里直接传串验证它渲染在说明句下方（不是常驻，默认态传 nil 时不存在）。
    @MainActor
    func testSendParcelBlockerHint() throws {
        try SnapshotHarness.assert(
            stage(SendParcelContent(
                kind: .constant(.parcel),
                dimensions: .constant(ParcelDimensions()),
                weight: .constant(""),
                otherName: .constant(""),
                quantity: .constant(1),
                note: .constant(""),
                blockerMessage: L10n.text("send.parcel.blocker.dimensions")
            )),
            name: "SendParcelContent_blocker",
            size: CGSize(width: width, height: 580)
        )
    }
}
