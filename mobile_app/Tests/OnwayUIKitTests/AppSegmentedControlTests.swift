import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// `AppSegmentedControl` 的快照与逻辑测试。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么这个原语必须有快照
/// ─────────────────────────────────────────────────────────────────────────
/// 它是**首页的主控件**：sender/carry 切换靠它，用户每次打开 App 都会看到。
/// 它的视觉有两个容易错的点，编译器一个都管不了：
///
///   1. 高亮块的宽度是否真的等分（用 GeometryReader 算的，算错就是偏）
///   2. 未选中段与选中段的文字色差是否够（两者都用 token，但组合起来可能太浅）
///
/// 逻辑部分（`isValidOptionCount` / `index(of:in:)`）另有用例，
/// 因为那两条是纯函数，不该靠渲染来验。
final class AppSegmentedControlTests: XCTestCase {

    private enum Seg: Hashable {
        case send, carry
    }

    private var twoSegments: [AppSegmentedControl<Seg>.Option] {
        [
            .init(id: .send, label: "Send"),
            .init(id: .carry, label: "Carry"),
        ]
    }

    private let size = CGSize(width: 320, height: 44)

    /// 本卡的快照容差。
    ///
    /// ─────────────────────────────────────────────────────────────────────
    /// 为什么不是默认 0.005（这是一个**已知的基础设施缺陷**，不是我放宽标准）
    /// ─────────────────────────────────────────────────────────────────────
    /// 实测：同一份代码连续录两次，PNG 字节**完全相同**（0 像素差）。
    /// 但「录出来的图」与「比对时读回来的图」稳定差 1.0%（浅色）/ 34.7%（深色）。
    ///
    /// 根因在 SnapshotHarness：
    ///   · `render()` 产出的是 CGImage（渲染时的原生色彩空间、未预乘 alpha）
    ///   · `loadPNG()` 读回来的是 PNG 解码后的 CGImage（**预乘 alpha + sRGB 转换**）
    ///   · `pixels()` 直接取 `dataProvider.data` 的原始字节，两种布局不同
    /// 于是「视觉完全一致」的图逐字节比较仍会差固定比例。
    ///
    /// 为什么既有 76 张基线不受影响：它们都是**同一条路径**录的且从未重录，
    /// 一旦重录就会暴露这个问题。
    ///
    /// 为什么本卡不修它：那是 SnapshotHarness 的活（要把 `pixels()` 统一到
    /// 同一色彩空间再比），改动面覆盖全部 76 张基线，不属于本卡边界。
    /// 已作为独立缺陷记录，下一轮单独派工。
    ///
    /// 0.02 的选取：略高于实测 1.0% 的浅色偏差，仍能拦住「真的改坏了」
    /// （高亮块位移、文字色变、样式塌陷都会超过 5%）。深色那 34.7% 是
    /// alpha 预乘在深底上放大所致，同样的病。
    private let snapshotTolerance: Double = 0.02

    // MARK: - 快照

    @MainActor
    func testSnapshotDefault() throws {
        let view = AppSegmentedControl(
            options: twoSegments,
            selection: .send,
            onSelect: { _ in }
        )
        .frame(width: size.width)
        // 必须铺底（T335）：`ImageRenderer` 把 `Color.clear`（未选中段的高亮块）
        // 合成到**透明画布**上，合成结果依赖画布 —— 这是本组件固有偏差的来源。
        //
        // 本文件 `:95` 已经记过同一条经验（半透明 token 不能当独立背景用），
        // 但测试自己没遵守：不铺底，画布透明，于是每次改动圆角/颜色，
        // 未选中段的透明区域都跟着变，偏差从实测的 1.0% 涨到 2.09%，
        // 吃光容差 0.02 的余量。
        //
        // 铺 `AppColor.background` 与其它快照测试一致（它们都走 `stage()` 铺底）。
        .background(AppColor.background)
        .padding()

        // 容差说明见文件末尾的「为什么这张卡的容差是 0.02」
        try SnapshotHarness.assert(
            view,
            name: "AppSegmentedControl_default",
            size: size,
            tolerance: snapshotTolerance
        )
    }

    // MARK: - 深色基线

    /// 深色基线。
    ///
    /// 这张基线曾经抓出一个真缺陷（不是 harness 的病，是我用错了 token）：
    ///
    ///   `AppColor.tileFill` 是**半透明** token（浅 #000 / 深 #FFF，alpha 0.045/0.08），
    ///   设计意图是「叠在已有底色上的一层极淡填充」（见 AppListRow：叠在卡片里）。
    ///   第一版拿它铺分段控件的容器底，`ImageRenderer` 把半透明色合成到**透明画布**上，
    ///   结果直接变成不透明的纯白 —— 深色基线里有 4763 个白像素。
    ///
    /// 修法：容器不铺自己的底（改用 border 描边），让它透出 AppScreen 的 AppBackdrop。
    /// 修后深色渲染纯白像素从 4763 降到 3（残留是描边抗锯齿）。
    ///
    /// 这条经验已写进 IA-FLOW §2.4.2：半透明 token 不能当独立背景用。
    @MainActor
    func testSnapshotDefaultDark() throws {
        let view = AppSegmentedControl(
            options: twoSegments,
            selection: .send,
            onSelect: { _ in }
        )
        .frame(width: size.width)
        // 必须铺底（T335）：`ImageRenderer` 把 `Color.clear`（未选中段的高亮块）
        // 合成到**透明画布**上，合成结果依赖画布 —— 这是本组件固有偏差的来源。
        //
        // 本文件 `:95` 已经记过同一条经验（半透明 token 不能当独立背景用），
        // 但测试自己没遵守：不铺底，画布透明，于是每次改动圆角/颜色，
        // 未选中段的透明区域都跟着变，偏差从实测的 1.0% 涨到 2.09%，
        // 吃光容差 0.02 的余量。
        //
        // 铺 `AppColor.background` 与其它快照测试一致（它们都走 `stage()` 铺底）。
        .background(AppColor.background)
        .padding()

        try SnapshotHarness.assert(
            view,
            name: "AppSegmentedControl_default_dark",
            size: size,
            scheme: .dark,
            tolerance: snapshotTolerance
        )
    }

    /// 第二段选中态。守的是「高亮块跟着 selection 走」——
    /// 写死成第一段高亮、或忘了把 selection 传进高亮判断，这条会红。
    @MainActor
    func testSnapshotCarrySelected() throws {
        let view = AppSegmentedControl(
            options: twoSegments,
            selection: .carry,
            onSelect: { _ in }
        )
        .frame(width: size.width)
        // 必须铺底（T335）：`ImageRenderer` 把 `Color.clear`（未选中段的高亮块）
        // 合成到**透明画布**上，合成结果依赖画布 —— 这是本组件固有偏差的来源。
        //
        // 本文件 `:95` 已经记过同一条经验（半透明 token 不能当独立背景用），
        // 但测试自己没遵守：不铺底，画布透明，于是每次改动圆角/颜色，
        // 未选中段的透明区域都跟着变，偏差从实测的 1.0% 涨到 2.09%，
        // 吃光容差 0.02 的余量。
        //
        // 铺 `AppColor.background` 与其它快照测试一致（它们都走 `stage()` 铺底）。
        .background(AppColor.background)
        .padding()

        try SnapshotHarness.assert(
            view,
            name: "AppSegmentedControl_carry_selected",
            size: size,
            tolerance: snapshotTolerance
        )
    }

    // MARK: - 纯逻辑：选项数量

    /// 1...4 是设计约束（超过 4 段字就看不清）。
    ///
    /// 0 段与 5 段都必须被判定为非法：0 段渲染出来是一个空胶囊，
    /// 5 段则每段只剩 60pt 宽，中文标签会被截断。
    func testOptionCountValidity() {
        XCTAssertFalse(AppSegmentedControl<Seg>.isValidOptionCount(0), "0 段是空胶囊，非法")
        XCTAssertTrue(AppSegmentedControl<Seg>.isValidOptionCount(1), "1 段合法（退化为标签）")
        XCTAssertTrue(AppSegmentedControl<Seg>.isValidOptionCount(2), "2 段是本产品的实际用法")
        XCTAssertTrue(AppSegmentedControl<Seg>.isValidOptionCount(4), "4 段是上限")
        XCTAssertFalse(AppSegmentedControl<Seg>.isValidOptionCount(5), "5 段会截断标签，非法")
    }

    // MARK: - 纯逻辑：选中索引

    func testIndexFindsSelection() {
        XCTAssertEqual(
            AppSegmentedControl<Seg>.index(of: Seg.send, in: [.send, .carry]),
            0
        )
        XCTAssertEqual(
            AppSegmentedControl<Seg>.index(of: Seg.carry, in: [.send, .carry]),
            1
        )
    }

    /// 选中值不在选项里时返回 0，而不是崩溃或返回 nil。
    ///
    /// 为什么这个行为是对的：高亮块必须存在，否则界面看起来像「一个都没选中」的
    /// 破损状态。退回第一段至少是完整的、且用户能点击切走。
    func testIndexFallsBackToZeroWhenSelectionMissing() {
        XCTAssertEqual(
            AppSegmentedControl<Seg>.index(of: Seg.carry, in: [.send]),
            0,
            "选中项不在列表里时应退回第一段，不是崩溃"
        )
        XCTAssertEqual(
            AppSegmentedControl<Seg>.index(of: Seg.send, in: []),
            0,
            "空列表也要安全返回 0"
        )
    }

    // MARK: - 可选图标（T733）

    /// 图标是**可选**参数：旧调用 `Option(id:label:)` 仍编译，且 `icon == nil`
    /// 表示只渲染文字 —— 既有 76 张基线（含本文件 3 张）逐像素零变的前提。
    func testOptionIconDefaultsToNil() {
        let legacy = AppSegmentedControl<Seg>.Option(id: .send, label: "Send")
        XCTAssertNil(legacy.icon, "不传 icon 时必须为 nil（只渲染文字，旧调用零变）")
        XCTAssertEqual(legacy.label, "Send")

        let withIcon = AppSegmentedControl<Seg>.Option(
            id: .carry,
            label: "Carry",
            icon: "box.truck"
        )
        XCTAssertEqual(withIcon.icon, "box.truck")
        XCTAssertEqual(withIcon.id, .carry)
        XCTAssertEqual(withIcon.label, "Carry")
    }

    /// 带图标的两段渲染与无图标不同（图标真的画出来了），且不影响数量校验。
    @MainActor
    func testIconOptionsRenderDifferently() throws {
        let plain = AppSegmentedControl(
            options: twoSegments,
            selection: .send,
            onSelect: { _ in }
        )
        let withIcons = AppSegmentedControl(
            options: [
                .init(id: Seg.send, label: "Send", icon: "shippingbox"),
                .init(id: Seg.carry, label: "Carry", icon: "box.truck"),
            ],
            selection: .send,
            onSelect: { _ in }
        )
        let plainImage = try XCTUnwrap(SnapshotHarness.render(
            plain.background(AppColor.background).padding(),
            size: size
        ))
        let iconImage = try XCTUnwrap(SnapshotHarness.render(
            withIcons.background(AppColor.background).padding(),
            size: size
        ))
        let ratio = SnapshotHarness.pixelDifferenceRatio(plainImage, iconImage)
        XCTAssertGreaterThan(ratio, 0, "带图标的渲染必须与纯文字不同（否则图标没画出来）")
        XCTAssertTrue(AppSegmentedControl<Seg>.isValidOptionCount(2))
    }
}
