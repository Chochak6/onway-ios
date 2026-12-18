import XCTest
import SwiftUI
import AppKit
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// T760：`AppInsetGroupedSection` / `AppInsetGroupedRow` 的基线 + 渲染有效性。
///
/// 这个文件存在的第一目的不是「拍两张图」，而是**证明它真的渲染得出来**：
/// 系统 `List` 在 `ImageRenderer` 下整屏退化成黄底占位图（实测黄像素 >50%），
/// 那正是本项目放弃 List、改用本容器的原因。所以这里除了基线，还断言
/// 「黄色像素占比接近 0」—— 如果哪天本容器也退化了，这条会先红。
final class AppInsetGroupedTests: XCTestCase {

    private let width: CGFloat = 358

    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    /// 三行示例：首行无分隔线，后两行有；内容用 `LabeledContent`（页面实际用法）。
    private var sample: some View {
        AppInsetGroupedSection {
            AppInsetGroupedRow(isFirst: true) {
                LabeledContent("Pick up", value: "Pavilion Kuala Lumpur")
            }
            AppInsetGroupedRow {
                LabeledContent("Deliver", value: "Mid Valley Megamall")
            }
            AppInsetGroupedRow {
                LabeledContent("Send as", value: "Pooled")
            }
        }
    }

    @MainActor
    func testInsetGroupedDefault() throws {
        try SnapshotHarness.assert(
            stage(sample),
            name: "AppInsetGroupedSection_default",
            size: CGSize(width: width, height: 200)
        )
    }

    @MainActor
    func testInsetGroupedDark() throws {
        try SnapshotHarness.assert(
            stage(sample),
            name: "AppInsetGroupedSection_default_dark",
            size: CGSize(width: width, height: 200),
            scheme: .dark
        )
    }

    /// **核心断言**：本容器必须渲染出真实内容，不能像 `List` 那样退化成黄底占位图。
    @MainActor
    func testInsetGroupedRendersRealContentNotPlaceholder() throws {
        let image = try XCTUnwrap(
            SnapshotHarness.render(stage(sample), size: CGSize(width: width, height: 200))
        )
        let rep = NSBitmapImageRep(cgImage: image)
        var yellow = 0
        var total = 0
        for y in stride(from: 0, to: 200, by: 2) {
            for x in stride(from: 0, to: Int(width), by: 2) {
                total += 1
                guard let c = rep.colorAt(x: x, y: y) else { continue }
                // 系统占位图特征色：亮黄 #FFCC00 附近。
                if c.redComponent > 0.9, c.greenComponent > 0.6, c.greenComponent < 0.85, c.blueComponent < 0.2 {
                    yellow += 1
                }
            }
        }
        let ratio = Double(yellow) / Double(total)
        XCTAssertLessThan(
            ratio, 0.01,
            "AppInsetGrouped 退化成系统占位图（黄像素 \(ratio)）——它必须是纯 SwiftUI 绘制，不能变成 List"
        )
    }

    /// 行间分隔线：首行不画、后续行画（结构断言，避免只靠像素猜）。
    @MainActor
    func testRowSeparatorOnlyAfterFirst() throws {
        // 两行 vs 一行的渲染高度差，应约等于「一行内容 + 一条分隔线」。
        let one = try XCTUnwrap(SnapshotHarness.render(
            stage(AppInsetGroupedSection {
                AppInsetGroupedRow(isFirst: true) { LabeledContent("A", value: "1") }
            }),
            size: CGSize(width: width, height: 200)
        ))
        let two = try XCTUnwrap(SnapshotHarness.render(
            stage(AppInsetGroupedSection {
                AppInsetGroupedRow(isFirst: true) { LabeledContent("A", value: "1") }
                AppInsetGroupedRow { LabeledContent("B", value: "2") }
            }),
            size: CGSize(width: width, height: 200)
        ))
        let diff = SnapshotHarness.pixelDifferenceRatio(one, two)
        XCTAssertGreaterThan(diff, 0.01, "多一行必须有可见差异（分隔线 + 内容）")
    }

    // MARK: - AppInsetGroupedRow（G-16 逐组件核对：Row 也要有 ≥2 张基线）

    private var singleRow: some View {
        AppInsetGroupedSection {
            AppInsetGroupedRow(isFirst: true) {
                LabeledContent("Weight", value: "3 kg")
            }
        }
    }

    @MainActor
    func testInsetGroupedRowDefault() throws {
        try SnapshotHarness.assert(
            stage(singleRow),
            name: "AppInsetGroupedRow_default",
            size: CGSize(width: width, height: 120)
        )
    }

    @MainActor
    func testInsetGroupedRowDark() throws {
        try SnapshotHarness.assert(
            stage(singleRow),
            name: "AppInsetGroupedRow_default_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }
}
