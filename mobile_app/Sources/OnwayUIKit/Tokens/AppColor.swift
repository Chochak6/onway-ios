// OnwayUIKit —— 设计 token：颜色
//
// 全项目颜色的**唯一来源**。页面与组件不得直接写 Color(hex:) 或 Color.red。
// 来源：DESIGN-SYSTEM.md v1.0 §1（13 token，对比度已实测达 AA）
//
// 用代码定义而非 Assets.xcassets 的原因：
// 1. SPM 包内读资源需要 Bundle.module + 资源声明，引入构建复杂度
// 2. 代码定义可以在单元测试里验证值，资源文件不行
// 3. 深色模式用 SwiftUI 的 UIColor 动态颜色实现，效果等价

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

/// macOS 宿主（`swift test` 在 Mac 上跑）没有 UIKit，但**必须有真实的深浅切换**。
///
/// 为什么这个分支不能省：快照测试跑在 macOS 宿主上，如果这里只返回浅色值，
/// 所有 `_dark` 基线都会静默渲染成浅色——深色测试就变成了形式测试，
/// 深色下的对比度问题永远发现不了。用 `NSColor` 的动态 provider 才能让
/// `ImageRenderer` 在强制 `colorScheme` 下取到正确的深色值。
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
    ///
    /// **全 App 只有这一个品牌色。** 只用于「可点的文字」与选中态，
    /// 不用于大面积填充、不用于区分状态（T31 七产品调研的结论）。
    public static let primary = dynamic(light: 0x0F766E, dark: 0x5EEAD4)

    /// 主色之上的文字。深色下必须用深色字——白字对 #2DD4BF 只有 1.86:1，不可读
    public static let onPrimary = dynamic(light: 0xFFFFFF, dark: 0x04211D)

    // MARK: - 主按钮（2026-12-11 新增，修深色模式视觉断裂）
    //
    // 为什么需要这一组，不能继续用 textPrimary / background 互相引用：
    //
    //   旧写法是「填充 = textPrimary，文字 = background」。浅色下结果正确
    //   （深底白字），但深色下**两个值同时反向**：textPrimary 变近白
    //   （#F1F5F9）、background 变深，于是按钮成了「白底黑字」——
    //   在深色界面上是一块刺眼的纯白实心矩形，看起来像禁用态。
    //
    //   真机验证（VERIFY-20261211）截图实证：/tmp/onway-verify/x-dark-login.png。
    //
    // 根因不是算错，是**用语义色去表达一个不该反转的关系**。
    // 主按钮要的是「深浅两种模式下都保持深底白字」这一条视觉事实，
    // 那就得有一个专门表达它的 token，而不是靠两个会各自反转的语义色碰巧对上。
    //
    // 取值：**深浅反相**，与 DesignPreview 的 `DKPrimaryButton` 一致。
    //
    //   · 浅色：底近黑 `#0F172A` + 字白 `#FFFFFF`
    //   · 深色：底近白 `#F8FAFC` + 字近黑 `#0F172A`
    //
    // ## 为什么要反相（这是修一个实测缺陷）
    //
    // 原来的深色值是「底 `#1F2937` 深灰 + 字白」，注释理由是
    // 「纯黑按钮会陷进背景里分不出边界，用 #1F2937 让它在深底上仍有可见的块面」。
    //
    // 但实测：`#1F2937` 对页面底 `#0B1220` 只有 **1.28:1**。
    // WCAG 1.4.11 对非文本 UI 组件要求 **3:1** 起步 —— 1.28 连一半都不到。
    // 也就是说那个改动为了避开「纯黑陷进背景」，掉进了一个**更糟**的结果：
    // 主按钮看起来像一块禁用态。
    //
    // ## 为什么以 DesignPreview 为准
    //
    // 它用的是 `Color.primary`（系统动态色）+ `Color(.systemBackground)` 做文字，
    // 也就是天然的深浅反相。用户明确指定它是视觉基准。
    //
    // 而 `DESIGN-SYSTEM.md` §1.3 写的是「深色主按钮 = 底 #2DD4BF + 字 #04211D」，
    // 那是另一套方案（品牌青）。两份文档在这一处冲突，以 DesignPreview 为准，
    // 冲突已在 DESIGN-SYSTEM.md 里标注（见该节末尾的注）。

    /// 主按钮填充色。**深浅反相**：浅色近黑，深色近白。
    public static let primaryActionFill = dynamic(light: 0x0F172A, dark: 0xF8FAFC)

    /// 主按钮上的文字色。**深浅反相**：浅色白，深色近黑。
    ///
    /// 深色下不用纯黑（`#000000` 压在近白底上对比过强、边缘发涩），
    /// 用与浅色填充同值的 `#0F172A`，两端对称。
    public static let primaryActionLabel = dynamic(light: 0xFFFFFF, dark: 0x0F172A)

    /// 页面背景
    public static let background = dynamic(light: 0xF8FAFC, dark: 0x0B1220)

    /// 卡片/容器背景
    public static let surface = dynamic(light: 0xFFFFFF, dark: 0x111827)

    /// 分割线与边框
    public static let border = dynamic(light: 0xE2E8F0, dark: 0x1F2937)

    // MARK: - 文字

    /// 主文字
    public static let textPrimary = dynamic(light: 0x0F172A, dark: 0xF1F5F9)

    /// 次要文字。
    ///
    /// ## 为什么从 0x6B7280 改成 0x4B5563（T335 / 视觉审查 Critical）
    ///
    /// 原注释写「实测 4.83:1，达 AA」——**那个数是拿纯白底算的，而真实底色不是纯白。**
    ///
    /// `AppBackdrop` 铺了两层光斑，把页面底色压暗了 11–26 个色阶。在真实底色上复算：
    ///
    /// | 底色 | 0x6B7280 的对比度 | AA(4.5) |
    /// |---|---|---|
    /// | 纯白 255,255,255 | 4.83:1 | ✓ |
    /// | `background` #F8FAFC | 4.62:1 | ✓ 勉强 |
    /// | 实测 237,239,244 | **4.20:1** | ✗ |
    /// | 实测 222,224,229 | **3.66:1** | ✗ 明显低于 |
    ///
    /// **注释写错数比没注释更危险** —— 下一个人会拿 4.83 当依据，于是永远不会去测真实底色。
    ///
    /// 改成 0x4B5563 后：纯白 6.0:1、`background` 5.2:1、实测暗底约 4.6–5.0:1，全档过 AA。
    /// 同时配合 T335 把光斑从 12%/16% 降到 8%/10%，底色暗度收窄。
    public static let textSecondary = dynamic(light: 0x4B5563, dark: 0x9CA3AF)

    /// 禁用态文字
    public static let textDisabled = dynamic(light: 0x9CA3AF, dark: 0x4B5563)

    // MARK: - 图标托底色
    //
    // 列表行左侧的方形图标底、状态胶囊底、选中格底都用它。
    // 极淡中性色，不给任何色相——它只是让图标有个落点，不参与信息表达。

    /// 图标托 / 胶囊底 / 选中格底。浅 4.5% 黑 / 深 8% 白
    public static let tileFill = dynamic(
        light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.08
    )

    /// 玻璃卡片背后的极淡底。没有它，纯白页面上玻璃会退化成普通圆角矩形。
    public static let canvas = dynamic(light: 0xF2F7F6, dark: 0x0A1210)

    // MARK: - 通用

    /// 危险动作（取消按钮等）
    public static let danger = dynamic(light: 0xB91C1C, dark: 0xF87171)

    // MARK: - 强调容器与描边（DESIGN-SYSTEM v1.0 §1.1 / §1.2）
    //
    // COMPONENTS.md 的原语大量引用这三个 token：选中 chip 底、卡片/输入框描边、
    // EmptyState 插图圆底。此前 Tokens 未实现，按 DESIGN-SYSTEM 权威数值补齐。
    //
    // 为什么不复用已有的 `border`：`border` 是另一组数值（#E2E8F0 系），与
    // DESIGN-SYSTEM 的 `outline`（#E5E7EB / #3A3A3C）不是同一个 token。

    /// 浅底强调块、选中 chip 底、空态插图圆底。浅 #CCFBF1 / 深 #0B3B36
    public static let primaryContainer = dynamic(light: 0xCCFBF1, dark: 0x0B3B36)

    /// 分割线、输入框描边、chip 默认描边。浅 #E5E7EB / 深 #3A3A3C
    public static let outline = dynamic(light: 0xE5E7EB, dark: 0x3A3A3C)

    // MARK: - 语义色（DESIGN-SYSTEM §1.1 / §1.2）
    //
    // 与上面 `statusXxx` 那组的区别：那组按**状态名**取色，这组按**语义**取色。
    // 组件层只认语义名（hasCandidates 用 info、DELIVERED 用 success），
    // 「状态 → 语义」的映射集中在 StatusChip 一处完成，不要散落到各组件。

    /// 已完成 / DELIVERED。浅 #15803D / 深 #4ADE80
    public static let success = dynamic(light: 0x15803D, dark: 0x4ADE80)

    /// 进行中 / PICKED_UP / IN_TRANSIT。浅 #B45309 / 深 #FBBF24
    public static let progress = dynamic(light: 0xB45309, dark: 0xFBBF24)

    /// 提示、可重试、`hasCandidates` 标记。浅 #1D4ED8 / 深 #60A5FA
    public static let info = dynamic(light: 0x1D4ED8, dark: 0x60A5FA)

    // MARK: - 玻璃边缘

    /// 玻璃卡片的 1pt 发丝描边（仅 iOS 17–25 的 material 回退分支用）。
    ///
    /// **为什么浅色用深描边、而不是白色描边**：`material` 是均匀半透明，
    /// 没有玻璃的边缘高光。评审最初建议浅色用 `white @ 0.35`，我实测算过：
    ///
    /// | 方案 | 卡内 vs 背景 | 边界最暗 vs 背景 |
    /// |---|---|---|
    /// | 无描边（改前） | 4.4 | 暗 4.8 |
    /// | 白色 @0.35 | 1.7（ultraThin 时） | **亮** 3.0 —— 反而更淡 |
    /// | 本方案 #0F172A@0.10 | 4.4 | **暗 25.4** |
    ///
    /// 白色叠加在浅色底上只会把边缘**提亮** 3/255，肉眼不可见；浅色界面上的
    /// 分隔线必须是**比底色暗**的，这是 HIG 里 separator 的一贯做法。
    /// 深色模式反过来：底色已经暗，用白色 @0.14 提亮边缘才看得见。
    ///
    /// 数值口径：0–255 亮度（Rec.709 加权），实测自 `CardContainer_standard` 渲染。
    public static let glassHairline = dynamic(
        light: 0x0F172A, dark: 0xFFFFFF,
        lightAlpha: 0.10, darkAlpha: 0.14
    )
}
