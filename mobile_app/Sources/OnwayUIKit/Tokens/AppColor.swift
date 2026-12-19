import SwiftUI

#if canImport(UIKit)
import UIKit

private func dynamic(
    light: UInt32, dark: UInt32,
    lightAlpha: Double = 1, darkAlpha: Double = 1
) -> Color {
    Color(UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        let hex = isDark ? dark : light
        return UIColor(
            red:   CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue:  CGFloat(hex & 0xFF) / 255,
            alpha: CGFloat(isDark ? darkAlpha : lightAlpha)
        )
    })
}
#elseif canImport(AppKit)
import AppKit

private func dynamic(
    light: UInt32, dark: UInt32,
    lightAlpha: Double = 1, darkAlpha: Double = 1
) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let hex = isDark ? dark : light
        return NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green:   CGFloat((hex >> 8) & 0xFF) / 255,
            blue:    CGFloat(hex & 0xFF) / 255,
            alpha:   CGFloat(isDark ? darkAlpha : lightAlpha)
        )
    })
}
#else
private func dynamic(
    light: UInt32, dark: UInt32,
    lightAlpha: Double = 1, darkAlpha: Double = 1
) -> Color {
    Color(red: Double((light >> 16) & 0xFF) / 255,
          green: Double((light >> 8) & 0xFF) / 255,
          blue: Double(light & 0xFF) / 255,
          opacity: lightAlpha)
}
#endif

public enum AppColor {

    // MARK: - 品牌与背景

    /// 主品牌色。浅 #0F766E / 深 #5EEAD4
    public static let primary = dynamic(light: 0x0F766E, dark: 0x5EEAD4)

    /// 主色之上的文字。深色下必须用深色字——白字对 #2DD4BF 只有 1.86:1，不可读
    public static let onPrimary = dynamic(light: 0xFFFFFF, dark: 0x04211D)

    // MARK: - 主按钮（2026-12-11 新增，修深色模式视觉断裂）

    /// 主按钮填充色。**深浅反相**：浅色近黑，深色近白。
    public static let primaryActionFill = dynamic(light: 0x0F172A, dark: 0xF8FAFC)

    /// 主按钮上的文字色。**深浅反相**：浅色白，深色近黑。
    public static let primaryActionLabel = dynamic(light: 0xFFFFFF, dark: 0x0F172A)

    /// 页面背景。v3：浅 #F2F2F7 / 深 #000000（与 canvas 同值，Apple 系统底）。
    public static let background = dynamic(light: 0xF2F2F7, dark: 0x000000)

    /// 卡片/容器背景。v3：浅 #FFFFFF / 深 #1C1C1E。
    public static let surface = dynamic(light: 0xFFFFFF, dark: 0x1C1C1E)

    /// 分割线与边框（历史 token，数值保持；新描边语义见 hairline / outline）。
    public static let border = dynamic(light: 0xE2E8F0, dark: 0x1F2937)

    // MARK: - 文字

    /// 主文字。v3 深色 #F8FAFC（原 #F1F5F9 已按 HTML 表更新）。
    public static let textPrimary = dynamic(light: 0x0F172A, dark: 0xF8FAFC)

    /// 次要文字。浅 #4B5563 / 深 #9CA3AF（不变）。
    public static let textSecondary = dynamic(light: 0x4B5563, dark: 0x9CA3AF)

    /// 禁用态文字。v3：浅 #AEAEB2 / 深 #636366（Apple systemGray 系）。
    public static let textDisabled = dynamic(light: 0xAEAEB2, dark: 0x636366)

    /// 三级文字（T529 C19）：#8E8E93 明暗同值（Apple systemGray）。
    public static let textTertiary = dynamic(light: 0x8E8E93, dark: 0x8E8E93)

    // MARK: - 图标托底色

    /// 图标托 / 胶囊底 / 选中格底。v3：浅 rgba(118,118,128,0.10) / 深 rgba(255,255,255,0.09)。
    public static let tileFill = dynamic(
        light: 0x767680, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.09
    )

    // MARK: - T773 补齐（T767 v4 TOKENS.md §1.2/§1.3 定版）

    /// 首页 / Review 地址 tile 灰底（无外层白卡）。浅 #E9EBF1 / 深 #1C2128。
    public static let addressTileFill = dynamic(light: 0xE9EBF1, dark: 0x1C2128)

    /// 分段控件轨道底。v3 新增：浅 rgba(118,118,128,0.12) / 深 rgba(118,118,128,0.24)。
    public static let segmentTrack = dynamic(
        light: 0x767680, dark: 0x767680, lightAlpha: 0.12, darkAlpha: 0.24
    )

    /// P 徽标淡底、选中 chip / size 底、当前 stop 光环。浅 #E6F2F0 / 深 rgba(45,212,191,0.12)。
    public static let primaryContainerSoft = dynamic(
        light: 0xE6F2F0, dark: 0x2DD4BF, darkAlpha: 0.12
    )

    /// 竖向点线、未到 stop 边、虚线空态、note 虚线框。浅 #B7CFCB / 深 #2E514C。
    public static let primaryBorderSoft = dynamic(light: 0xB7CFCB, dark: 0x2E514C)

    /// 页面画布底。v3：浅 #F2F2F7 / 深 #000000（AppBackdrop 铺它，纯色无光斑）。
    public static let canvas = dynamic(light: 0xF2F2F7, dark: 0x000000)

    // MARK: - 通用

    /// 危险动作（取消按钮等）
    public static let danger = dynamic(light: 0xB91C1C, dark: 0xF87171)

    // MARK: - 强调容器与描边（v3 对齐 HTML 表）

    /// 浅底强调块、选中 chip 底、空态插图圆底（primary-soft）。
    public static let primaryContainer = dynamic(
        light: 0x0F766E, dark: 0x5EEAD4, lightAlpha: 0.10, darkAlpha: 0.14
    )

    /// 分割线、输入框描边、chip 默认描边（outline）。
    public static let outline = dynamic(
        light: 0x3C3C43, dark: 0xFFFFFF, lightAlpha: 0.16, darkAlpha: 0.16
    )

    /// 发丝分隔线（1pt 细线）。v3：浅 rgba(60,60,67,0.12) / 深 rgba(255,255,255,0.11)。
    public static let hairline = dynamic(
        light: 0x3C3C43, dark: 0xFFFFFF, lightAlpha: 0.12, darkAlpha: 0.11
    )

    // MARK: - 语义色（与 `statusXxx` 那组按状态取色的区别：这组按语义取色，

    /// 已完成 / DELIVERED。浅 #15803D / 深 #4ADE80
    public static let success = dynamic(light: 0x15803D, dark: 0x4ADE80)

    /// 进行中 / PICKED_UP / IN_TRANSIT。浅 #B45309 / 深 #FBBF24
    public static let progress = dynamic(light: 0xB45309, dark: 0xFBBF24)

    /// 提示、可重试、`hasCandidates` 标记。浅 #1D4ED8 / 深 #60A5FA
    public static let info = dynamic(light: 0x1D4ED8, dark: 0x60A5FA)

    // MARK: - 状态底（v3 新增，与语义色同源的浅底）

    /// 成功胶囊/提示底。浅 rgba(21,128,61,0.12) / 深 rgba(74,222,128,0.16)。
    public static let successBg = dynamic(
        light: 0x15803D, dark: 0x4ADE80, lightAlpha: 0.12, darkAlpha: 0.16
    )

    /// 进行中胶囊底。浅 rgba(180,83,9,0.12) / 深 rgba(251,191,36,0.16)。
    public static let progressBg = dynamic(
        light: 0xB45309, dark: 0xFBBF24, lightAlpha: 0.12, darkAlpha: 0.16
    )

    /// 信息胶囊底。浅 rgba(29,78,216,0.12) / 深 rgba(96,165,250,0.16)。
    public static let infoBg = dynamic(
        light: 0x1D4ED8, dark: 0x60A5FA, lightAlpha: 0.12, darkAlpha: 0.16
    )

    /// 危险胶囊底。浅 rgba(185,28,28,0.10) / 深 rgba(248,113,113,0.16)。
    public static let dangerBg = dynamic(
        light: 0xB91C1C, dark: 0xF87171, lightAlpha: 0.10, darkAlpha: 0.16
    )

    // MARK: - 玻璃边缘

    /// 玻璃卡片的 1pt 发丝描边（仅 iOS 17–25 的 material 回退分支用）。
    public static let glassHairline = dynamic(
        light: 0x3C3C43, dark: 0xFFFFFF, lightAlpha: 0.12, darkAlpha: 0.11
    )
}
