// OnwayUIKit —— 设计 token：颜色
//
// 全项目颜色的**唯一来源**。页面与组件不得直接写 Color(hex:) 或 Color.red。
// 来源：docs/design/APPLE-UI-COMPONENTS.html（v3 商用规格）`:root` × dark 表
// （T515 对齐；此前来源 DESIGN-SYSTEM.md v1.0 §1 的数值已按 v3 表更新，
//  语义名保持不变，仅换值，另新增 segmentTrack 与四个状态底）。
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
    ///
    /// 历史注释（T335）：原 0x6B7280 在真实暗底上只有 3.66–4.20:1、低于 AA，
    /// 故改 0x4B5563。v3 起画布为纯色（光斑已删），真实底色即 token 值本身，
    /// 该结论的暗底前提不再成立，但数值本身与 HTML 表一致，保持不变。
    public static let textSecondary = dynamic(light: 0x4B5563, dark: 0x9CA3AF)

    /// 禁用态文字。v3：浅 #AEAEB2 / 深 #636366（Apple systemGray 系）。
    public static let textDisabled = dynamic(light: 0xAEAEB2, dark: 0x636366)

    /// 三级文字（T529 C19）：#8E8E93 明暗同值（Apple systemGray）。
    /// 只补令牌，本轮改动不批量替换现有 textDisabled 使用点（避免基线整批漂移），
    /// 后续组件按需引用。
    public static let textTertiary = dynamic(light: 0x8E8E93, dark: 0x8E8E93)

    // MARK: - 图标托底色
    //
    // 列表行左侧的方形图标底、状态胶囊底、选中格底都用它。
    // 极淡中性色，不给任何色相——它只是让图标有个落点，不参与信息表达。

    /// 图标托 / 胶囊底 / 选中格底。v3：浅 rgba(118,118,128,0.10) / 深 rgba(255,255,255,0.09)。
    public static let tileFill = dynamic(
        light: 0x767680, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.09
    )

    // MARK: - T773 补齐（T767 v4 TOKENS.md §1.2/§1.3 定版）

    /// 首页 / Review 地址 tile 灰底（无外层白卡）。浅 #E9EBF1 / 深 #1C2128。
    /// T773 新增（T767 TOKENS §1.2）；T781 修值：原 #F6F7F9 比页面背景 #F2F2F7 **更浅**
    /// （对比度仅 1.04:1），真机上灰 tile 与背景同色、看不出「一块灰底」。
    /// 设计稿源 `~/.dsh/evidence/T767/src/t767_base.py` 的 `--tile:#E9EBF1` 才是正确值，
    /// 导出图 `02-home-filled-light.png` 采样同样是 (233,235,241)。
    /// 对比度：浅 vs 背景 #F2F2F7 ≈1.10:1（仅造型；ink #0F172A 在其上 16.65:1）；
    /// 深 vs 背景 #0B0D10 ≈1.2:1（仅造型）。
    public static let addressTileFill = dynamic(light: 0xE9EBF1, dark: 0x1C2128)

    /// 分段控件轨道底。v3 新增：浅 rgba(118,118,128,0.12) / 深 rgba(118,118,128,0.24)。
    ///
    /// T773：T767 TOKENS §1.3 对它的 [改值]（浅 #E0E0E6 / 深 rgba(118,118,128,.26)）
    /// 本卡未落——改值会牵动 47 张已入库快照，待后续收尾卡统一重录，故值保持不动。
    public static let segmentTrack = dynamic(
        light: 0x767680, dark: 0x767680, lightAlpha: 0.12, darkAlpha: 0.24
    )

    /// P 徽标淡底、选中 chip / size 底、当前 stop 光环。浅 #E6F2F0 / 深 rgba(45,212,191,0.12)。
    /// T773 新增（T767 TOKENS §1.2），与既有 `primaryContainer`（10% primary）独立语义、共存。
    /// 对比度：浅 vs 背景 #F2F2F7 ≈1.03:1；品牌 #0F766E 在其上 4.78:1（AA ✓）。
    public static let primaryContainerSoft = dynamic(
        light: 0xE6F2F0, dark: 0x2DD4BF, darkAlpha: 0.12
    )

    /// 竖向点线、未到 stop 边、虚线空态、note 虚线框。浅 #B7CFCB / 深 #2E514C。
    /// T773 新增（T767 TOKENS §1.2）。对比度：浅 vs 背景 #F2F2F7 ≈1.47:1、深 vs #0B0D10 ≈2.22:1（仅造型，不承载文字）。
    public static let primaryBorderSoft = dynamic(light: 0xB7CFCB, dark: 0x2E514C)

    /// 页面画布底。v3：浅 #F2F2F7 / 深 #000000（AppBackdrop 铺它，纯色无光斑）。
    public static let canvas = dynamic(light: 0xF2F2F7, dark: 0x000000)

    // MARK: - 通用

    /// 危险动作（取消按钮等）
    public static let danger = dynamic(light: 0xB91C1C, dark: 0xF87171)

    // MARK: - 强调容器与描边（v3 对齐 HTML 表）

    /// 浅底强调块、选中 chip 底、空态插图圆底（primary-soft）。
    /// v3：浅 rgba(15,118,110,0.10) / 深 rgba(94,234,212,0.14)。
    public static let primaryContainer = dynamic(
        light: 0x0F766E, dark: 0x5EEAD4, lightAlpha: 0.10, darkAlpha: 0.14
    )

    /// 分割线、输入框描边、chip 默认描边（outline）。
    /// v3：浅 rgba(60,60,67,0.16) / 深 rgba(255,255,255,0.16)。
    public static let outline = dynamic(
        light: 0x3C3C43, dark: 0xFFFFFF, lightAlpha: 0.16, darkAlpha: 0.16
    )

    /// 发丝分隔线（1pt 细线）。v3：浅 rgba(60,60,67,0.12) / 深 rgba(255,255,255,0.11)。
    public static let hairline = dynamic(
        light: 0x3C3C43, dark: 0xFFFFFF, lightAlpha: 0.12, darkAlpha: 0.11
    )

    // MARK: - 语义色（与 `statusXxx` 那组按状态取色的区别：这组按语义取色，
    // 组件层只认语义名，「状态 → 语义」映射集中在 StatusChip 一处。）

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
    ///
    /// v3 起与 `hairline` 同值（原自定义 #0F172A@0.10 / 白@0.14 已按 HTML 表
    /// 对齐为 rgba(60,60,67,0.12) / rgba(255,255,255,0.11)），保留语义名
    /// 供玻璃分支继续引用，不另造取色路径。
    public static let glassHairline = dynamic(
        light: 0x3C3C43, dark: 0xFFFFFF, lightAlpha: 0.12, darkAlpha: 0.11
    )
}
