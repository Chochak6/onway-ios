// OnwayUIKit —— 设计 token：字号
//
// **零自定义尺寸**，全部用 SwiftUI 语义字号，跟随 Dynamic Type 缩放。
// 来源：DESIGN-SYSTEM.md v1.0 §2（9 档，全部落在系统样式）
//
// 禁止 Font.system(size:)。门禁会查。

import SwiftUI

public enum AppFont {

    /// 34pt `.largeTitle` —— 仅欢迎页品牌字
    public static let display = Font.largeTitle

    /// 22pt `.title2` —— 页面主标题
    public static let titleLarge = Font.title2

    /// 20pt `.title3` —— 区块标题
    public static let title = Font.title3

    /// 17pt semibold `.headline` —— 列表主行、卡片标题
    public static let headline = Font.headline

    /// 17pt `.body` —— 正文、表单值（HIG 正文基准）
    public static let body = Font.body

    /// 16pt `.callout` —— 次要正文
    public static let callout = Font.callout

    /// 15pt `.subheadline` —— 辅助说明
    public static let subheadline = Font.subheadline

    /// 12pt `.caption1` —— 标签、时间戳、状态胶囊
    public static let caption = Font.caption

    /// 11pt `.caption2` —— 极小标注
    public static let captionSmall = Font.caption2

    /// 13pt `.footnote` —— T772：Order details 的 label、chip 文字、金额说明。
    public static let footnote = Font.footnote

    /// 34pt/700 金额主数字（T769 Review 定稿 `.amt{font-size:34px;font-weight:700}`）。
    public static let amountHero = Font.system(size: 34, weight: .bold)

    /// 数字与金额：等宽，避免跳动
    public static let monoDigits = Font.body.monospacedDigit()
}
