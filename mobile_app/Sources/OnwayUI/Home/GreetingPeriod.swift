// OnwayUI —— 首页问候语
//
// 设计图（DesignPreview/SendHomeScreen.swift）的副标题是「Good afternoon, Meng」，
// 它随时间变化，不是一句固定文案。
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么单独成一个类型，而不是在视图里写一串 if
// ═══════════════════════════════════════════════════════════════════════════
//
// 「几点算早上」这条规则会被改（产品可能要求 5 点、可能要求 6 点）；
// 写死在视图里，改一次就要去视图里翻，且没法单独测。
// 抽成纯函数之后，「21:00 应该返回 evening」这种断言可以直接跑，
// 不需要起 SwiftUI、不需要改系统时钟。
//
// 与 `HomeSegmentState` / `LoginFormState` 同一取舍：判断逻辑是值/纯函数，
// 视图只负责把它渲染出来。

import Foundation

/// 时间段。决定问候语用哪一个词。
///
/// 用 enum 而不是直接返回字符串：将来要按时间段换图标、换配色、
/// 或者做「晚上不推送」这类策略时，判断点还在这里，不用再写一遍 if。
public enum GreetingPeriod: Equatable, Sendable {
    case morning
    case afternoon
    case evening

    /// 从这个时刻（小时）开始算作该时段。
    ///
    /// 边界选择的理由（不是随手取的）：
    ///   · 5 点：更早称为 "morning" 会让夜班用户觉得界面在阴阳怪气
    ///   · 12 点：正午是 "afternoon" 的天然起点，与日常语言一致
    ///   · 18 点：下班时间，用户对这个分界最敏感
    static let morningStartHour = 5
    static let afternoonStartHour = 12
    static let eveningStartHour = 18

    /// 由当前时刻推出时段。
    ///
    /// - Parameter hour: 24 小时制的钟点（0–23）。
    public init(hour: Int) {
        // 先夹到合法范围：调用方传 25 是它的问题，但这里不该崩、也不该返回 nil
        // 让视图层去处理一种「问候语缺失」的状态。
        let h = min(max(hour, 0), 23)
        if h < GreetingPeriod.morningStartHour {
            // 0–4 点：夜深，归到 evening。用 "Good evening" 而不是
            // "Good night" —— 后者在英语里接近道别，像是在赶用户走。
            self = .evening
        } else if h < GreetingPeriod.afternoonStartHour {
            self = .morning
        } else if h < GreetingPeriod.eveningStartHour {
            self = .afternoon
        } else {
            self = .evening
        }
    }

    /// 由当前时刻推出时段（便利构造，测试里可以传固定 Date）。
    public init(date: Date, calendar: Calendar = .current) {
        self.init(hour: calendar.component(.hour, from: date))
    }

    /// 问候语的 L10n key。
    ///
    /// 只有 key，没有文案 —— 文案在 catalog 里，这样加分语言不用改代码。
    public var greetingKey: String {
        switch self {
        case .morning:   return "home.greeting.morning"
        case .afternoon: return "home.greeting.afternoon"
        case .evening:   return "home.greeting.evening"
        }
    }
}
