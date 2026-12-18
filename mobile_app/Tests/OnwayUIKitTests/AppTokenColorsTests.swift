import XCTest
import SwiftUI
import AppKit
@testable import OnwayUIKit

/// T773：补齐 token 的单测（T767 v4 TOKENS.md §1.2/§2；§1.3 的 segmentTrack 改值本卡暂缓，见下）。
///
/// 为什么要有这组：`AppColor` 全是 `dynamic(light:dark:)`，同一 token 在浅/深
/// 两套外观下是两个值——不亲眼解析 RGB，写错 hex 或忘了给 dark 值，编译、
/// 截图扫一眼都可能看不出来。这里按 `NSAppearance` 实际解析并断言 RGB/alpha。
///
/// 字号：`AppFont` 全部是 SwiftUI 语义字号（门禁禁止 `Font.system(size:)`），
/// 解析出的 pt 随平台语义档（iOS footnote 13 / largeTitle 34；macOS 宿主
/// swift test 为 10 / 26）。断言按当前平台校验「确实落在语义档上」，并用
/// Font 相等性锁定 amountHero 的 bold + monospacedDigit 组合。
final class AppTokenColorsTests: XCTestCase {

    // MARK: - 解析工具

    /// 在指定浅/深外观下把 `Color` 解析成 sRGB 的 0–255 分量与 alpha。
    private func resolved(
        _ color: Color,
        scheme: ColorScheme
    ) -> (r: Int, g: Int, b: Int, a: Double)? {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        var out: (r: Int, g: Int, b: Int, a: Double)?
        let convert = {
            guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return }
            out = (
                r: Int((srgb.redComponent * 255).rounded()),
                g: Int((srgb.greenComponent * 255).rounded()),
                b: Int((srgb.blueComponent * 255).rounded()),
                a: Double(srgb.alphaComponent)
            )
        }
        if let appearance {
            appearance.performAsCurrentDrawingAppearance(convert)
        } else {
            convert()
        }
        return out
    }

    // MARK: - 颜色：新增 3 个

    func testNewSemanticColorsResolveLightAndDark() throws {
        // addressTileFill：浅 #E9EBF1（T781 修值，原 #F6F7F9 比背景 #F2F2F7 更浅）/ 深 #1C2128
        let tileLight = try XCTUnwrap(resolved(AppColor.addressTileFill, scheme: .light))
        let tileDark = try XCTUnwrap(resolved(AppColor.addressTileFill, scheme: .dark))
        XCTAssertEqual(tileLight.r, 0xE9)
        XCTAssertEqual(tileLight.g, 0xEB)
        XCTAssertEqual(tileLight.b, 0xF1)
        XCTAssertEqual(tileLight.a, 1, accuracy: 0.001)
        XCTAssertEqual(tileDark.r, 0x1C)
        XCTAssertEqual(tileDark.g, 0x21)
        XCTAssertEqual(tileDark.b, 0x28)
        XCTAssertEqual(tileDark.a, 1, accuracy: 0.001)
        XCTAssertNotEqual(tileLight.r, tileDark.r, "addressTileFill 浅深值必须不同（不是单值常量）")

        // primaryContainerSoft：浅 #E6F2F0 / 深 rgba(45,212,191,.12)
        let softLight = try XCTUnwrap(resolved(AppColor.primaryContainerSoft, scheme: .light))
        let softDark = try XCTUnwrap(resolved(AppColor.primaryContainerSoft, scheme: .dark))
        XCTAssertEqual(softLight.r, 0xE6)
        XCTAssertEqual(softLight.g, 0xF2)
        XCTAssertEqual(softLight.b, 0xF0)
        XCTAssertEqual(softLight.a, 1, accuracy: 0.001)
        XCTAssertEqual(softDark.r, 0x2D)
        XCTAssertEqual(softDark.g, 0xD4)
        XCTAssertEqual(softDark.b, 0xBF)
        XCTAssertEqual(softDark.a, 0.12, accuracy: 0.01)
        XCTAssertNotEqual(softLight.r, softDark.r, "primaryContainerSoft 浅深值必须不同")

        // primaryBorderSoft：浅 #B7CFCB / 深 #2E514C
        let borderLight = try XCTUnwrap(resolved(AppColor.primaryBorderSoft, scheme: .light))
        let borderDark = try XCTUnwrap(resolved(AppColor.primaryBorderSoft, scheme: .dark))
        XCTAssertEqual(borderLight.r, 0xB7)
        XCTAssertEqual(borderLight.g, 0xCF)
        XCTAssertEqual(borderLight.b, 0xCB)
        XCTAssertEqual(borderLight.a, 1, accuracy: 0.001)
        XCTAssertEqual(borderDark.r, 0x2E)
        XCTAssertEqual(borderDark.g, 0x51)
        XCTAssertEqual(borderDark.b, 0x4C)
        XCTAssertEqual(borderDark.a, 1, accuracy: 0.001)
        XCTAssertNotEqual(borderLight.r, borderDark.r, "primaryBorderSoft 浅深值必须不同")
    }

    // MARK: - 颜色：segmentTrack 本卡保持既有值（改值留给收尾卡）

    func testSegmentTrackKeepsExistingValue() throws {
        // T767 TOKENS §1.3 把 segmentTrack 标为 [改值]（#E0E0E6 / rgba .26），但改值
        // 牵动 47 张已入库快照；T773 收窄为只加 3 个新色，此值不动 —— 本断言防误改。
        // 既有值：浅 rgba(118,118,128,0.12) / 深 rgba(118,118,128,0.24)。
        let light = try XCTUnwrap(resolved(AppColor.segmentTrack, scheme: .light))
        let dark = try XCTUnwrap(resolved(AppColor.segmentTrack, scheme: .dark))
        XCTAssertEqual(light.r, 0x76)
        XCTAssertEqual(light.g, 0x76)
        XCTAssertEqual(light.b, 0x80)
        XCTAssertEqual(light.a, 0.12, accuracy: 0.01)
        XCTAssertEqual(dark.r, 0x76)
        XCTAssertEqual(dark.g, 0x76)
        XCTAssertEqual(dark.b, 0x80)
        XCTAssertEqual(dark.a, 0.24, accuracy: 0.01)
    }

    // MARK: - 字号：新增 footnote / amountHero

    @MainActor
    func testTypographyTokensResolveToSemanticSizes() throws {
        // 跨版本锁定定义：footnote 是系统语义 footnote（iOS 13pt / macOS 同文法档），
        // semibold 走同一字族的 .weight(.semibold)；amountHero 必须是
        // largeTitle + bold + monospacedDigit（等宽数字防金额跳动）。
        XCTAssertEqual(AppFont.footnote, Font.footnote, "footnote 必须用系统语义字号，不是自造尺寸")
        XCTAssertEqual(
            AppFont.footnote.weight(.semibold),
            Font.footnote.weight(.semibold),
            "footnote 600 必须由 .weight(.semibold) 派生"
        )
        XCTAssertEqual(
            AppFont.amountHero,
            Font.largeTitle.weight(.bold).monospacedDigit(),
            "amountHero 必须是 largeTitle + bold + monospacedDigit"
        )

        // Font.resolve(in:) 需 iOS 26 / macOS 26；宿主较旧时只跑上面的定义锁定。
        if #available(macOS 26.0, iOS 26.0, tvOS 26.0, watchOS 26.0, *) {
            let context = EnvironmentValues().fontResolutionContext

            // footnote：400 常规、13pt（iOS 语义档）；macOS 宿主测试为同档 10pt。
            let footnote = AppFont.footnote.resolve(in: context)
            #if os(iOS)
            XCTAssertEqual(footnote.pointSize, 13, accuracy: 0.01, "footnote 必须落在 13pt 语义档")
            #else
            XCTAssertEqual(footnote.pointSize, 10, accuracy: 0.01, "macOS 宿主 footnote 语义档；iOS 为 13pt")
            #endif
            XCTAssertEqual(footnote.weight, .regular, "footnote 基础态是 400")
            // 600：`.weight(.semibold)` 可用且仍是同一语义档。
            let semibold = AppFont.footnote.weight(.semibold).resolve(in: context)
            XCTAssertEqual(semibold.pointSize, footnote.pointSize, accuracy: 0.01)
            // Weight 解析值是 Float 精度（0.30000001…），用 Mirror 取数值带精度比对 600 档。
            XCTAssertEqual(
                try XCTUnwrap(Self.numericWeight(semibold.weight)),
                try XCTUnwrap(Self.numericWeight(.semibold)),
                accuracy: 0.001,
                "footnote semibold 必须解析为 600"
            )

            // amountHero：34pt/700 等宽数字（iOS 语义档）；macOS 宿主为同档 26pt。
            let hero = AppFont.amountHero.resolve(in: context)
            #if os(iOS)
            XCTAssertEqual(hero.pointSize, 34, accuracy: 0.01, "amountHero 必须落在 34pt 语义档")
            #else
            XCTAssertEqual(hero.pointSize, 26, accuracy: 0.01, "macOS 宿主 largeTitle 语义档；iOS 为 34pt")
            #endif
            XCTAssertEqual(
                try XCTUnwrap(Self.numericWeight(hero.weight)),
                try XCTUnwrap(Self.numericWeight(.bold)),
                accuracy: 0.001,
                "amountHero 是 700"
            )
        }
    }

    /// 读取 SwiftUI `Font.Weight` 的数值分量（其 `.value` 为 package 级、测试不可直接读；
    /// Mirror 拿存储字段，仅供本测试带精度比较 400/600/700 档）。
    private static func numericWeight(_ weight: Font.Weight) -> Double? {
        for child in Mirror(reflecting: weight).children {
            if let v = child.value as? Double { return v }
            if let v = child.value as? CGFloat { return Double(v) }
            if let v = child.value as? Float { return Double(v) }
        }
        return nil
    }
}
