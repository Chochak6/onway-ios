import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport
import OnwayDomain

/// `AppChoiceGrid` 的像素基线与判定单测。
///
/// ## 为什么新组件必须自带基线（G-16）
///
/// 门禁要求每个 `public` View 至少 2 张基线（默认 + 深色）。这条不是形式主义：
/// 74 张基线曾经「够多」但全集中在 10 个组件上，另外 14 个一张都没有 ——
/// 其中 `AppList` 是泛型，`grep "struct X: View"` 根本抓不到它，一直没人发现。
///
/// 这个组件是 B1「货物类型四格」的载体，选中态有 3 处同时变化
/// （底色 / 描边 / 文字色）。任何一处被改坏，界面会变成「看起来能选、其实看不出选了哪个」，
/// 而没有基线时这种退化不会被任何人发现。
///
/// ## 这两张图各自守什么
///
/// | 基线 | 守什么 |
/// |---|---|
/// | `AppChoiceGrid_default` | 四格**等宽**（`LazyVGrid` + `.flexible()`，不是 HStack 按内容分配）|
/// | `AppChoiceGrid_default_dark` | 深色下选中态仍可辨：深青底 + 青描边 + 青字 |
final class AppChoiceGridTests: XCTestCase {

    private let width: CGFloat = 358

    // MARK: - 脚手架

    /// 给组件套页面底色与页边距。
    ///
    /// 用 `AppColor.background` 而不是 `AppBackdrop()`：后者在 macOS 宿主上
    /// 会退化成 material，深色基线在它上面与真机不一致。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AppColor.background)
    }

    /// 四格样例。用 `AppIcon.Cargo` 的四个真实符号，与 B1 页面同源。
    private var tiles: [AppChoiceTile<String>] {
        [
            AppChoiceTile(value: "documents", symbol: AppIcon.Cargo.documents, label: "Documents"),
            AppChoiceTile(value: "parcel",    symbol: AppIcon.Cargo.parcel,    label: "Parcel"),
            AppChoiceTile(value: "box",       symbol: AppIcon.Cargo.box,       label: "Box"),
            AppChoiceTile(value: "fragile",   symbol: AppIcon.Cargo.fragile,   label: "Fragile"),
        ]
    }

    // MARK: - 基线

    @MainActor
    func testChoiceGridDefault() throws {
        try SnapshotHarness.assert(
            stage(AppChoiceGrid(tiles: tiles, selection: .constant("parcel"))),
            name: "AppChoiceGrid_default",
            size: CGSize(width: width, height: 110)
        )
    }

    @MainActor
    func testChoiceGridDark() throws {
        try SnapshotHarness.assert(
            stage(AppChoiceGrid(tiles: tiles, selection: .constant("parcel"))),
            name: "AppChoiceGrid_default_dark",
            size: CGSize(width: width, height: 110),
            scheme: .dark
        )
    }

    // MARK: - 判定单测

    /// 四格在默认字号下是 4 列。
    func testColumnCountIsFourInRowByDefault() {
        XCTAssertEqual(
            AppChoiceGrid<String>.columnCount(tileCount: 4, isAccessibilitySize: false),
            4,
            "默认字号必须一行四格 —— 拆成两行会让「一眼看全四类」失效"
        )
    }

    /// AX 档切 2 列（2×2）。
    ///
    /// 这条是**这台机器上唯一能守住 AX 行为的手段**：`ImageRenderer` 不缩放
    /// Dynamic Type 字号（仓库既有 `AppListRow_ax3.png` 也渲染成正常字号），
    /// 所以「AX 下不截断」既拍不出来、也没法肉眼比较。
    func testColumnCountDropsToTwoAtAccessibilitySizes() {
        XCTAssertEqual(
            AppChoiceGrid<String>.columnCount(tileCount: 4, isAccessibilitySize: true),
            2,
            "AX 档必须切 2×2：4 列等分在 AX3 下会把 Documents 截成 Docu…"
        )
    }

    /// 3 格时 AX 档也只切到 2 列，不会切出「1 列」的怪异布局。
    func testColumnCountNeverExceedsTileCount() {
        XCTAssertEqual(AppChoiceGrid<String>.columnCount(tileCount: 3, isAccessibilitySize: false), 3)
        XCTAssertEqual(AppChoiceGrid<String>.columnCount(tileCount: 3, isAccessibilitySize: true), 2)
        XCTAssertEqual(AppChoiceGrid<String>.columnCount(tileCount: 1, isAccessibilitySize: true), 1)
    }

    /// 空选项时返回 1（`LazyVGrid` 需要至少 1 列，否则不渲染）。
    ///
    /// 不返回 0：`Array(repeating:count: 0)` 会让 `LazyVGrid` 的 columns 为空，
    /// 在 SwiftUI 里那是未定义行为而不是「什么都不画」。
    func testColumnCountFallsBackToOneWhenEmpty() {
        XCTAssertEqual(AppChoiceGrid<String>.columnCount(tileCount: 0, isAccessibilitySize: false), 1)
    }

    /// 四个符号都是系统里真实存在的（`AppIcon` 之外的二次确认）。
    ///
    /// `grep` 抓不到「符号名写错」——它编译通过、不崩、没有日志，只渲染成空白。
    /// 这个项目为此踩过两次（B1 的 `documents`、C2 的 `suv`），
    /// 所以凡是用到符号的组件都补一道路径。
    func testTileSymbolsExistInSystemLibrary() {
        for name in [
            AppIcon.Cargo.documents, AppIcon.Cargo.parcel,
            AppIcon.Cargo.box, AppIcon.Cargo.fragile,
        ] {
            XCTAssertNotNil(
                NSImage(systemSymbolName: name, accessibilityDescription: nil),
                "SF Symbol 不存在，该格图标会渲染成空白：\(name)"
            )
        }
    }
}
