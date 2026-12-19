import CoreGraphics

public enum AppSpacing {
    /// 4pt —— 最小间距，用于图标与文字之间
    public static let xs: CGFloat = 4
    /// 8pt —— 紧凑间距
    public static let sm: CGFloat = 8
    /// 12pt —— 组件内间距
    public static let md: CGFloat = 12
    /// 16pt —— 卡片内边距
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
    /// 8pt —— 小元素（标签、徽章）
    public static let sm: CGFloat = 8
    /// 10pt —— 图标托等小位阶（44pt 触控目标的半圆角）
    public static let md: CGFloat = 10
    /// 14pt —— 中位阶（输入框、按钮、列表行）
    public static let lg: CGFloat = 14
    /// 9999 —— 胶囊（全圆角）
    public static let capsule: CGFloat = 9999

    // MARK: - 语义别名（DESIGN-SYSTEM §4.2 的元素名）

    /// 输入框圆角 14pt（= lg）
    public static let input: CGFloat = 14
    /// 按钮圆角 14pt（= lg）
    public static let button: CGFloat = 14
    /// 卡片圆角 24pt（T795 升级：Apple Maps iOS 26 浮层抽屉观感，圆角/高度比 ≥ 1/7）
    public static let card: CGFloat = 24
    /// 抽屉 / 弹窗容器圆角 36pt（T795 新增：Apple Maps iOS 26 外抽屉实测弧度约 37pt，取 36 对齐 4pt 网格）
    public static let sheet: CGFloat = 36
}

/// 描边粗细。
public enum AppStroke {
    /// 1pt —— 分隔线、时间线连接线、可选描边。
    public static let hairline: CGFloat = 1
}

public enum AppTouchTarget {
    /// HIG 底线 44pt（不可低于）
    public static let minimum: CGFloat = 44
    /// 本项目标准 48pt（留余量）
    public static let standard: CGFloat = 48
}

// MARK: - 图标底托

public enum AppTile {
    /// 边长
    public static let size: CGFloat = 28
    /// 圆角
    public static let radius: CGFloat = 8
}
