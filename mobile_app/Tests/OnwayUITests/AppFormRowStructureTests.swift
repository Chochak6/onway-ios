import XCTest
import SwiftUI
@testable import OnwayUIKit

/// `AppFormRow` / `AppFormDivider` 的结构契约。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么这两个组件靠结构断言而不是像素基线
/// ─────────────────────────────────────────────────────────────────────────
///
/// `AppFormRow` 有像素基线（`AppFormRow_default(_dark)` / `_error`），
/// 它要守的视觉（图标槽、标签字号、无描边）在 1x 图上看得见。
///
/// `AppFormDivider` **没有**像素基线，因为它是 0.5pt 发丝线 ——
/// 快照以 scale=1 渲染，0.5pt 落在亚像素上，实测两张基线各 142 字节，
/// 是纯背景。挂这种基线等于挂一个「改了也绿」的假测试。
///
/// 所以这个文件用**数值断言**补上分割线那三条真正会出错的东西。
/// 它们出错时像素图看不出来，但后果是真的：线从图标底下穿过、
/// 粗细变成系统 Divider 的 1pt、或颜色写死 hex 不跟深色模式。
final class AppFormRowStructureTests: XCTestCase {

    private var uiKitSourceDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
            .appendingPathComponent("Sources/OnwayUIKit/Primitives")
    }

    private func source(_ name: String) throws -> String {
        let url = uiKitSourceDirectory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("找不到 \(url.path)")
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// 去掉整行注释，只留代码 —— 否则说明性注释里的字样会误报。
    private func codeOnly(_ text: String) -> String {
        text.split(separator: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    // MARK: - 分割线

    /// 高度必须是 0.5，不是 1。
    ///
    /// 1pt 是系统 `Divider` 的粗细，在卡片里一行一条横杠很吵 ——
    /// 这正是当初不直接用 `Divider()` 的理由之一。
    func testDividerHeightIsHalfPoint() throws {
        let code = codeOnly(try source("AppFormRow.swift"))
        XCTAssertTrue(
            code.contains(".frame(height: 0.5)"),
            "AppFormDivider 必须是 0.5pt 发丝线。"
                + "改成 1 就变成系统 Divider 的粗细，卡片里会显得很吵。"
        )
    }

    /// 颜色必须取 token，不能写死 hex 或 Color.xxx。
    func testDividerUsesColorToken() throws {
        let code = codeOnly(try source("AppFormRow.swift"))
        XCTAssertTrue(
            code.contains(".fill(AppColor.border)"),
            "AppFormDivider 的颜色必须走 AppColor.border —— "
                + "写死 hex 会断开深色模式，写 Color.gray 则不受 token 统一。"
        )
    }

    /// 左侧缩进必须 = 图标槽 20 + AppSpacing.sm。
    ///
    /// 这条是**两者同源**的保证：`AppFormRow` 的图标槽是 `.frame(width: 20)`，
    /// 间距是 `AppSpacing.sm`。分割线若少缩进，线会从图标底下穿过去，
    /// 看起来像表格而不是表单 —— 而这种偏差在 0.5pt 的像素图里看不出来，
    /// 只能靠数值断言。
    func testDividerIndentMatchesRowIconSlot() throws {
        let code = codeOnly(try source("AppFormRow.swift"))

        // AppFormRow 的图标槽
        XCTAssertTrue(
            code.contains(".frame(width: 20, alignment: .leading)"),
            "AppFormRow 的图标槽必须是 20pt 宽。分割线的缩进按它算，改这里要同步改缩进。"
        )

        // 分割线的缩进
        XCTAssertTrue(
            code.contains(".padding(.leading, 20 + AppSpacing.sm)"),
            "AppFormDivider 的左侧缩进必须写成 `20 + AppSpacing.sm`，"
                + "与 AppFormRow 的图标槽（20）和间距（AppSpacing.sm）同源。"
                + "写死 magick number 会让两者在改动时分叉。"
        )
    }

    // MARK: - 表单行

    /// 行内不得出现描边 —— 卡片已经是容器，行里不该再套第二个框。
    ///
    /// 这是「输入账号密码不协调」那条反馈的直接根因：
    /// 旧形态是「卡片 → 白色描边框 → 输入」，层次比设计图多一层。
    func testRowHasNoStroke() throws {
        let code = codeOnly(try source("AppFormRow.swift"))
        XCTAssertFalse(
            code.contains(".stroke(") || code.contains(".strokeBorder("),
            "AppFormRow 不得给行加描边。卡片（CardContainer）本身就是容器，"
                + "行里再套一个框就是两层边框 —— 设计图里只有一层。"
        )
    }

    /// 图标必须来自 AppIcon，不能是裸字符串。
    ///
    /// 裸字符串符号名写错时编译通过、运行不崩、没有日志，只渲染成空白。
    /// 本项目已经踩过两次（`documents` / `suv` / `van` / `lorry` 都不存在）。
    func testRowIconComesFromAppIcon() throws {
        let code = codeOnly(try source("AppFormRow.swift"))
        XCTAssertFalse(
            code.contains("Image(systemName: \"envelope\")")
                || code.contains("Image(systemName: \"lock\")"),
            "图标名不得写成裸字符串，必须从 AppIcon 取（如 AppIcon.Field.email）。"
        )
    }

    /// 图标必须对 VoiceOver 隐藏。
    ///
    /// 标签（"Email"）已经把这一行说清楚了，图标再念一遍是噪音。
    func testRowIconIsAccessibilityHidden() throws {
        let code = codeOnly(try source("AppFormRow.swift"))
        XCTAssertTrue(
            code.contains(".accessibilityHidden(true)"),
            "AppFormRow 的图标是纯装饰，必须 .accessibilityHidden(true)，"
                + "否则 VoiceOver 会多念一个符号名。"
        )
    }

    /// 错误文案必须对齐到**文字列**，不顶到图标下面。
    func testErrorMessageAlignsToTextColumn() throws {
        let code = codeOnly(try source("AppFormRow.swift"))
        XCTAssertTrue(
            code.contains(".padding(.leading, 20 + AppSpacing.sm)"),
            "行内错误必须缩进到文字列（20 + AppSpacing.sm）。"
                + "不缩进的话错误提示会跑到图标底下，看起来像图标自己的说明。"
        )
    }
}
