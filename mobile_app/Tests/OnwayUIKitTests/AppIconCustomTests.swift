// AppIconCustomTests —— T504 补：15 个统一风格图标的真遍历测试
//
// 为什么存在：`AppIcon.allCustomIconNames` 之前只有定义、零引用，而
// `AppIcon.swift` 注释却声称「测试会核对 Bundle 是否齐全」——不实声明。
// PR #189 被 T521 打回时远端在 `cargo-documents` 处 fatal、本地全绿：
// `Image(_:bundle:)` 在 macOS 对 SPM `.module` 按名查 catalog 的行为
// 本地 Xcode 27.2 与远端 26.6 不一致。macOS 分支已改走按文件 URL 读裸 SVG，
// 本测试是这条路的常设守卫：15 名逐个走公开入口取图、渲染落盘断言非空。
//
// ⚠️ 测试里不能自己拼 `Bundle.module.url(...)`：测试 target 的 `.module`
// 指测试 bundle、不是 OnwayUIKit 的，拼出来永远查不到（实测全 MISSING）。
// 唯一正确的验证方式是走 `AppIcon.templateImage(named:)` 公开入口——
// 它内部的 `.module`（OnwayUIKit 模块内解析）才指对地方。
//
// 断言什么：渲染结果的位图里**非背景像素数 > 0 且尺寸 > 0**。
// 用「非背景像素」而不是「文件存在」：文件存在但解码成空白也要被抓到
// （Image(_:bundle:) 查不到时渲染的就是空白图，文件检查发现不了）。

import XCTest
import SwiftUI
import AppKit
@testable import OnwayUIKit
import OnwaySnapshotSupport

@MainActor
final class AppIconCustomTests: XCTestCase {

    /// 15 名全清单完整（数量与构成钉住，防止有人静默删名）。
    func testCustomIconInventoryIsComplete() {
        XCTAssertEqual(AppIcon.allCustomIconNames.count, 15)
        XCTAssertEqual(Set(AppIcon.allCustomIconNames).count, 15, "15 个名字必须互不重复")
    }

    /// 逐名取图并渲染：每一名都必须画出非空白内容。
    ///
    /// 模板图的画法是 `currentColor` 描边；渲染到白底上，非背景像素就是
    /// 描边本身。查不到图时 `templateImage` 直接 fatalError、测试进程崩——
    /// 这是期望的硬失败信号（不能静默变绿）；查到但解码成空白则在这里红。
    func testEveryCustomIconRendersNonBlank() throws {
        for name in AppIcon.allCustomIconNames {
            let view = AppIcon.templateImage(named: name)
                .frame(width: 48, height: 48)
                .background(Color.white)
            let image = try XCTUnwrap(
                SnapshotHarness.render(view, size: CGSize(width: 48, height: 48)),
                "渲染「\(name)」返回空"
            )
            XCTAssertGreaterThan(image.width, 0, "「\(name)」渲染宽度为 0")
            XCTAssertGreaterThan(image.height, 0, "「\(name)」渲染高度为 0")

            // 逐像素数非背景（非纯白）像素：模板图查不到时全白、这里必须 > 0。
            let rep = try XCTUnwrap(
                NSBitmapImageRep(cgImage: image),
                "「\(name)」无法转位图"
            )
            var nonWhite = 0
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide {
                    guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    if c.redComponent < 0.98 || c.greenComponent < 0.98 || c.blueComponent < 0.98 {
                        nonWhite += 1
                    }
                }
            }
            XCTAssertGreaterThan(
                nonWhite, 0,
                "「\(name)」渲染全白（模板图没命中或解码成空白）——\(name)"
            )
        }
    }
}
