import Foundation

/// 时间段。决定问候语用哪一个词。
public enum GreetingPeriod: Equatable, Sendable {
    case morning
    case afternoon
    case evening

    /// 从这个时刻（小时）开始算作该时段。
    static let morningStartHour = 5
    static let afternoonStartHour = 12
    static let eveningStartHour = 18

    /// 由当前时刻推出时段。
    public init(hour: Int) {
        let h = min(max(hour, 0), 23)
        if h < GreetingPeriod.morningStartHour {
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
    public var greetingKey: String {
        switch self {
        case .morning:   return "home.greeting.morning"
        case .afternoon: return "home.greeting.afternoon"
        case .evening:   return "home.greeting.evening"
        }
    }
}
