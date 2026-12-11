// OnwayUIKit —— 设计 token：间距与圆角
//
// 4pt 网格。来源：DESIGN-SYSTEM.md v1.0 §4
// 禁止在页面里写裸数值（如 .padding(16)），必须用这里的常量。

import CoreGraphics

public enum AppSpacing {
    /// 4pt —— 最小间距，用于图标与文字之间
    public static let xs: CGFloat = 4
    /// 8pt —— 紧凑间距
    public static let sm: CGFloat = 8
    /// 12pt —— 组件内间距
    public static let md: CGFloat = 12
    /// 16pt —— 卡片内边距
    ///
    /// 只用于卡片内部，**不是页面左右边距** —— 那个是 `pageHorizontal`(20)。
    /// 历史注释曾写「卡片内边距、页面左右边距」，但页面边距早就是 20 了，
    /// 那半句会让人以为页面该用 16。
    public static let lg: CGFloat = 16
    /// 24pt —— 区块之间
    public static let xl: CGFloat = 24
    /// 32pt —— 大区块之间
    public static let xxl: CGFloat = 32

    /// 页面左右边距。全站统一 20，不逐页调整。
    public static let pageHorizontal: CGFloat = 20
    /// 卡片内部统一内边距
    public static let cardPadding: CGFloat = 16
}

public enum AppRadius {
    /// 6pt —— 小元素（标签、徽章）
    public static let sm: CGFloat = 6
    /// 8pt —— 输入框
    public static let md: CGFloat = 8
    /// 12pt —— 卡片、按钮
    public static let lg: CGFloat = 12
    /// 9999 —— 胶囊（全圆角）
    public static let capsule: CGFloat = 9999

    // MARK: - 语义别名（DESIGN-SYSTEM §4.2 的元素名）
    //
    // COMPONENTS.md 按「元素」引用圆角（Radius.input / Radius.button / Radius.card），
    // 而 DESIGN-SYSTEM §4.2 给的是数值（输入框 8 / 按钮 12 / 卡片 12）。
    // 这里做一层别名，让组件代码写 `Radius.input` 而不是猜 `md` 还是 `lg`——
    // 猜错就是视觉漂移，这正是组件库要消灭的东西。
    //
    // 统一 `.continuous` 曲率（DESIGN-SYSTEM §4.2：不用 `.circular`，那是 Android 观感）。

    /// 输入框圆角 8pt（= md）
    public static let input: CGFloat = 8
    /// 按钮圆角 12pt（= lg）
    public static let button: CGFloat = 12
    /// 卡片圆角 12pt（= lg）
    public static let card: CGFloat = 12
}

public enum AppTouchTarget {
    /// HIG 底线 44pt（不可低于）
    public static let minimum: CGFloat = 44
    /// 本项目标准 48pt（留余量）
    public static let standard: CGFloat = 48
}

// MARK: - 图标底托
//
// 列表行左侧那个圆角方块。尺寸与圆角必须成 token：散在各处的话，
// 每加一个页面就会多出一种「差不多大」的底托。
//
// 为什么单独一组而不并进 AppSpacing：它不是「间距」，是「尺寸」。
// 混在间距里，下一个人会以为 28 是个间距值，拿去做 padding。

public enum AppTile {
    /// 边长
    public static let size: CGFloat = 28
    /// 圆角
    public static let radius: CGFloat = 8
}
