import XCTest
import SwiftUI
import OnwayUIKit
import OnwaySnapshotSupport

/// T804（原生化重塑 ⑤）—— 新原语 `AppPlainButton`（原生 `Button` + `.buttonStyle(.plain)` 的通用内容按钮）
/// 的像素基线 + 页面层「不再用 `onTapGesture` 伪装按钮」的守卫。
///
/// G-16：每个 `public struct X: View` 至少 2 张基线（default + dark）。本原语只有 `T804` 新增，
/// 两张基线守的是「label 原样呈现」——它自己不加任何外观（颜色/内边距/字号都由调用方给）。
final class T804AppPlainButtonTests: XCTestCase {

    private let width: CGFloat = 358

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    /// 代表性的行内容（外观归调用方；本原语只提供按钮语义）。
    private func sampleRow() -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: AppIcon.Field.saved)
                .font(AppFont.body)
                .foregroundStyle(AppColor.primary)
                .accessibilityHidden(true)
            Text("Saved routes")
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)
            Spacer(minLength: AppSpacing.xs)
            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)
        }
        .padding(.vertical, AppSpacing.sm)
        .contentShape(Rectangle())
    }

    // MARK: - 像素基线（default / dark）

    @MainActor
    func testPlainButtonDefault() throws {
        try SnapshotHarness.assert(
            stage(AppPlainButton(action: {}) { sampleRow() }),
            name: "AppPlainButton_default",
            size: CGSize(width: width, height: 64)
        )
    }

    @MainActor
    func testPlainButtonDark() throws {
        try SnapshotHarness.assert(
            stage(AppPlainButton(action: {}) { sampleRow() }),
            name: "AppPlainButton_default_dark",
            size: CGSize(width: width, height: 64),
            scheme: .dark
        )
    }

    // MARK: - 原语本体：原生 Button，不手写点击判定

    private func primitiveSource() throws -> String {
        try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUIKit/Primitives/AppPlainButton.swift"),
            encoding: .utf8
        )
    }

    /// 只看代码行：注释里解释「不用什么」会提到那些词（与 G-14 lint 同口径剥注释）。
    private func codeOnly(_ source: String) -> String {
        source.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { line in
                let t = line.trimmingCharacters(in: .whitespaces)
                return !t.hasPrefix("//") && !t.hasPrefix("/*") && !t.hasPrefix("*")
            }
            .joined(separator: "\n")
    }

    func testPlainButtonIsNativeButtonAndHasNoTapGesture() throws {
        let code = codeOnly(try primitiveSource())
        XCTAssertTrue(code.contains("public struct AppPlainButton<Label: View>: View"),
                      "AppPlainButton 是 public 泛型 View（页面层可传任意 label）")
        XCTAssertTrue(code.contains("Button(action: action)"),
                      "T804：底座是原生 Button(action:)")
        XCTAssertTrue(code.contains(".buttonStyle(.plain)"),
                      "T804：用原生 .buttonStyle(.plain) 保持调用处外观")
        XCTAssertFalse(code.contains("onTapGesture"),
                       "T804：AppPlainButton 内部不含 onTapGesture（不许手写点击判定）")
        XCTAssertFalse(code.contains("DragGesture"),
                       "T804：不含 DragGesture")
        XCTAssertFalse(code.contains("simultaneousGesture"),
                       "T804：不挂 simultaneouslyGesture 兜底")
        XCTAssertFalse(code.contains("accessibilityAddTraits"),
                       "T804：isButton 语义由原生 Button 给，不手补 trait")
    }

    // MARK: - 页面层：零 onTapGesture 伪装按钮

    func testOnwayUIPageLayerHasNoOnTapGesture() throws {
        let fm = FileManager.default
        let root = packageRoot.appendingPathComponent("Sources/OnwayUI")
        var offenders: [String] = []
        if let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let url as URL in en where url.pathExtension == "swift" {
                let lines = try String(contentsOf: url, encoding: .utf8)
                    .split(separator: "\n", omittingEmptySubsequences: false)
                for (i, raw) in lines.enumerated() {
                    let t = raw.trimmingCharacters(in: .whitespaces)
                    // 注释里提到这个名字（历史说明）不算：和 G-14 lint 同一口径
                    if t.hasPrefix("//") || t.hasPrefix("*") || t.hasPrefix("/*") { continue }
                    if t.contains("onTapGesture") {
                        offenders.append("\(url.lastPathComponent):\(i + 1)")
                    }
                }
            }
        }
        XCTAssertTrue(offenders.isEmpty,
                      "T804：页面层不得再留 onTapGesture 伪装按钮（丢原生双击/读屏按钮语义）：\(offenders)")
    }

    /// 19 处原 tap 站点的 11 个文件都改为调 `AppPlainButton`（不是删掉交互）。
    func testFormerTapSitesNowUsePlainButton() throws {
        let files = [
            "Sources/OnwayUI/Home/HomeContent.swift",
            "Sources/OnwayUI/Home/HomeView.swift",
            "Sources/OnwayUI/Home/HomeAddressEditSheet.swift",
            "Sources/OnwayUI/Orders/OrdersListView.swift",
            "Sources/OnwayUI/Orders/OrderDetailView.swift",
            "Sources/OnwayUI/Carry/CarryHomeView.swift",
            "Sources/OnwayUI/Carry/CarryAvailableView.swift",
            "Sources/OnwayUI/Carry/CarryRouteView.swift",
            "Sources/OnwayUI/Carry/OrderProgressView.swift",
            "Sources/OnwayUI/Map/MapPickerView.swift",
            "Sources/OnwayUI/Send/SendReviewView.swift"
        ]
        for rel in files {
            let text = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertTrue(text.contains("AppPlainButton("), "\(rel) 应改走 AppPlainButton")
        }
        // 19 处动作原样保留（抽查语义锚点仍存在）
        let home = try String(contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/Home/HomeContent.swift"), encoding: .utf8)
        XCTAssertTrue(home.contains("AppPlainButton(action: onSwap)"), "互换钮动作保留")
        XCTAssertTrue(home.contains("AppPlainButton(action: onTapRow)"), "地址行动作保留")
        XCTAssertTrue(home.contains("AppPlainButton(action: onSavedRoutes)"), "保存路线动作保留")
        XCTAssertTrue(home.contains("AppPlainButton(action: onHistory)"), "历史动作保留")
    }
}
