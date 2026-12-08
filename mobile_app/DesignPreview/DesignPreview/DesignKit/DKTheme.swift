import SwiftUI

// ═══════════════════════════════════════════════════════════════════════════
// DKTheme —— UI 预览版设计 token
// ═══════════════════════════════════════════════════════════════════════════
//
// 设计方向（T31 七产品调研的结论，不是我的偏好）：
//
//   「颜色不该被赋予『区分』的职责。」
//
// 调研 Grok / Grab / Uber / Linear / Notion / Things 3 / Vercel 七个产品，
// 没有一个是彩虹状态色；6 个只有 1 个品牌色。Linear 的强调色占比不到 5%
// 像素。Things 3 的蓝色整个 App 只出现在 3 个地方。
//
// 所以本文件只有 **5 个色相**：
//   1. label（文字，含三档明度）
//   2. canvas / surface（背景，含两档层次）
//   3. accent（青，唯一品牌色）
//   4. success（绿，只给「已送达」）
//   5. danger（红，只给「取消」「错误」）
//
// 状态的区分交给**图标形状**，不交给颜色。这样色盲用户也能分——
// 之前 PICKED_UP 和 IN_TRANSIT 只能靠琥珀色深浅区分，那是个真 bug。

enum DK {

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 颜色
    // ─────────────────────────────────────────────────────────────────────

    enum Color2 {
        /// 页面底色。用系统语义色，深浅色自动切换，不写死 hex。
        static let canvas = Color(.systemGroupedBackground)

        /// 卡片面。玻璃下面垫一层，保证没背景采样时也不发灰。
        static let surface = Color(.secondarySystemGroupedBackground)

        /// 唯一品牌色。亮色下偏深（保证白底对比度），暗色下提亮。
        static let accent = Color(
            light: 0x0F766E,   // teal-700，白底对比度 4.9:1
            dark:  0x5EEAD4    // teal-300，深底对比度 9.8:1
        )

        /// 强调色的极淡填充。用于选中态、图标底托，不用于大面积。
        static let accentSoft = Color(
            light: 0x0F766E, dark: 0x5EEAD4, lightAlpha: 0.10, darkAlpha: 0.16
        )

        /// 成功。只给 DELIVERED 与「已完成」这类终态。
        static let success = Color(light: 0x047857, dark: 0x34D399)

        /// 危险。只给 CANCELLED、错误、销毁性操作。
        static let danger = Color(light: 0xB91C1C, dark: 0xF87171)

        /// 分割线。比系统 separator 更淡一档，避免卡片里全是横杠。
        static let hairline = Color(light: 0x000000, lightAlpha: 0.07,
                                    dark: 0xFFFFFF, darkAlpha: 0.10)

        /// 图标底托的填充（列表左侧方块）。
        static let tileFill = Color(light: 0x000000, lightAlpha: 0.045,
                                    dark: 0xFFFFFF, darkAlpha: 0.08)
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 间距
    // ─────────────────────────────────────────────────────────────────────

    enum Space {
        static let xxs: CGFloat = 4
        static let xs:  CGFloat = 8
        static let sm:  CGFloat = 12
        static let md:  CGFloat = 16
        static let lg:  CGFloat = 20
        static let xl:  CGFloat = 28
        static let xxl: CGFloat = 40

        /// 页面左右安全边距。全 25 页统一 20，不逐页调。
        static let page: CGFloat = 20
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 形状
    // ─────────────────────────────────────────────────────────────────────

    enum Radius {
        /// 卡片。16 是 Apple 自家 App 的常见值（Uber 的 2~6px 不要学，
        /// 那是 web 时代的锐利感，iOS 26 是圆的）。
        static let card: CGFloat = 16
        /// 表单行、小方块。
        static let control: CGFloat = 12
        /// 图标底托。
        static let tile: CGFloat = 10
        /// 模态 / 大面板。
        static let sheet: CGFloat = 28
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 字体
    // ─────────────────────────────────────────────────────────────────────
    //
    // 只用系统语义字号，不写 Font.system(size:)。理由：写死字号会断开
    // Dynamic Type，用户在设置里放大字号后界面不变，这是无障碍硬伤。

    enum Font2 {
        /// 页面主标题（大）。
        static let display = Font.largeTitle.weight(.bold)
        /// 页面标题（导航栏下的大标题）。
        static let title = Font.title.weight(.semibold)
        /// 区块标题。
        static let section = Font.headline
        /// 卡片主行文字。
        static let body = Font.body
        /// 次要说明。
        static let sub = Font.subheadline
        /// 辅助信息、时间戳。
        static let meta = Font.footnote
        /// 标签、胶囊。
        static let tag = Font.caption.weight(.medium)
        /// 数字强调（价格、重量）。等宽数字，避免跳动。
        static let numeric = Font.title3.weight(.semibold).monospacedDigit()
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 阴影
    // ─────────────────────────────────────────────────────────────────────
    //
    // 只用一层，且极淡。iOS 26 的层次靠材质与间距，不靠投影。
    // 用户明确要求「不要 AI 味」，重投影正是 AI 味的来源之一。

    enum Shadow {
        static let card = Color(light: 0x000000, lightAlpha: 0.05,
                                dark: 0x000000, darkAlpha: 0.30)
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// 双色工具：一处定义亮/暗，不给每页重复写字面色
// ═══════════════════════════════════════════════════════════════════════════

extension Color {
    /// 用 UIKit 的动态 provider 实现「一个值两种外观」。
    ///
    /// 必须是动态的：如果用 `@Environment(\.colorScheme)` 在 View 里判断，
    /// 快照测试与 ImageRenderer 都可能拿到没初始化的 scheme，渲染成错的颜色
    /// （这个坑本项目已经踩过一次，见 AppColor）。
    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            return UIColor(
                red:   CGFloat(((isDark ? dark : light) >> 16) & 0xFF) / 255,
                green: CGFloat(((isDark ? dark : light) >> 8) & 0xFF) / 255,
                blue:  CGFloat((isDark ? dark : light) & 0xFF) / 255,
                alpha: CGFloat(isDark ? darkAlpha : lightAlpha)
            )
        })
    }

    init(light: UInt32, lightAlpha: Double, dark: UInt32, darkAlpha: Double) {
        self.init(light: light, dark: dark, lightAlpha: lightAlpha, darkAlpha: darkAlpha)
    }
}
