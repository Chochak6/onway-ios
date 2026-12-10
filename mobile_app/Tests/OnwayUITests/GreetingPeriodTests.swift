import XCTest
@testable import OnwayUI

/// 首页问候语的时段判断。
///
/// 这是纯函数，所以边界可以逐个小时钉死 —— 不需要起 SwiftUI、不需要改系统时钟。
/// 这正是把它从视图里抽出来的理由：写在视图里就只能靠截图猜。
final class GreetingPeriodTests: XCTestCase {

    /// 逐个小时的完整映射表。
    ///
    /// 不用「测几个代表值」那种写法：这条规则的本质就是 24 个格子的划分，
    /// 值边界（4/5、11/12、17/18）恰恰是最容易写错的地方，
    /// 少测一个就少一个防线。
    func testEveryHourMapsToExpectedPeriod() {
        let expected: [(Int, GreetingPeriod)] = [
            (0, .evening), (1, .evening), (2, .evening), (3, .evening), (4, .evening),
            (5, .morning), (6, .morning), (7, .morning), (8, .morning),
            (9, .morning), (10, .morning), (11, .morning),
            (12, .afternoon), (13, .afternoon), (14, .afternoon),
            (15, .afternoon), (16, .afternoon), (17, .afternoon),
            (18, .evening), (19, .evening), (20, .evening),
            (21, .evening), (22, .evening), (23, .evening),
        ]
        for (hour, want) in expected {
            XCTAssertEqual(
                GreetingPeriod(hour: hour), want,
                "\(hour) 点应归入 \(want)"
            )
        }
    }

    /// 三个边界点单独再钉一次：改常量时这两处会一起报。
    func testBoundaryHours() {
        XCTAssertEqual(GreetingPeriod(hour: 4), .evening, "4 点还是夜深")
        XCTAssertEqual(GreetingPeriod(hour: 5), .morning, "5 点开始算早上")
        XCTAssertEqual(GreetingPeriod(hour: 11), .morning, "11 点仍是早上")
        XCTAssertEqual(GreetingPeriod(hour: 12), .afternoon, "12 点转下午")
        XCTAssertEqual(GreetingPeriod(hour: 17), .afternoon, "17 点仍是下午")
        XCTAssertEqual(GreetingPeriod(hour: 18), .evening, "18 点转晚上")
    }

    /// 越界输入不该崩，也不该产生第四种状态。
    ///
    /// 调用方传 25 或 -1 是它的问题，但问候语是首页第一行字 ——
    /// 这里崩了整个 App 起不来，比显示错一个问候糟糕得多。
    func testOutOfRangeHoursAreClamped() {
        XCTAssertEqual(GreetingPeriod(hour: 25), .evening)
        XCTAssertEqual(GreetingPeriod(hour: -1), .evening)
    }

    /// 每个时段都有对应的 L10n key，且互不重复。
    ///
    /// 这条守的是「三个 key 写成一模一样」那种复制粘贴错误 ——
    /// 那样三种时段会显示同一句话，而所有测试都是绿的。
    func testGreetingKeysAreDistinctAndNamespaced() {
        let keys = [GreetingPeriod.morning, .afternoon, .evening].map(\.greetingKey)
        XCTAssertEqual(Set(keys).count, 3, "三个时段的 key 必须互不相同")
        for key in keys {
            XCTAssertTrue(key.hasPrefix("home.greeting."), "key 应落在 home.greeting. 命名空间：\(key)")
        }
    }
}
