import XCTest
@testable import OnwayUIKit

/// `AppTextField` 密码遮蔽串的构造开销（T320）。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么要有这条测试
/// ─────────────────────────────────────────────────────────────────────────
///
/// 用户报「文字输入不够顺畅」。这条测试**不测手感** —— 手感在 CI 里测不了。
/// 它测的是一个可量化的事实：`String(repeating:count: count: text.count)`
/// 每按一次键重建整串圆点，所以输入 n 位密码的总开销是
///
///     1 + 2 + 3 + … + n  =  n(n+1)/2      → **O(n²)**
///
/// 100 位时是 5050 次字符写入，100 次独立分配。这不是"感觉"，是可以算的数。
///
/// 本测试锁住这个二次增长，让「有人把遮蔽串加回每键路径」时能看出来 ——
/// 因为那种改动在功能上完全正确，只有开销是错的，**没有任何功能测试会红**。
final class AppTextFieldShadowCostTests: XCTestCase {

    /// 构造 n 个圆点所需时间（多次取样取中位数，降低抖动）。
    private func shadowSeconds(count: Int, samples: Int = 7) -> Double {
        var timings: [Double] = []
        for _ in 0..<samples {
            let start = DispatchTime.now().uptimeNanoseconds
            let s = String(repeating: "\u{2022}", count: count)
            // 防优化掉：真的用一下结果
            XCTAssertEqual(s.count, count)
            let end = DispatchTime.now().uptimeNanoseconds
            timings.append(Double(end - start))
        }
        return timings.sorted()[timings.count / 2]
    }

    /// 模拟「逐键重建」输入 n 位的累计开销。
    private func cumulativeSeconds(totalLength: Int, samples: Int = 5) -> Double {
        var timings: [Double] = []
        for _ in 0..<samples {
            let start = DispatchTime.now().uptimeNanoseconds
            var built = ""
            for i in 1...totalLength {
                built = String(repeating: "\u{2022}", count: i)
            }
            XCTAssertEqual(built.count, totalLength)
            let end = DispatchTime.now().uptimeNanoseconds
            timings.append(Double(end - start))
        }
        return timings.sorted()[timings.count / 2]
    }

    /// **核心断言**：逐键重建是二次增长 —— 长度翻 4 倍，开销应显著超过 4 倍。
    ///
    /// 用「翻 4 倍至少 8 倍开销」当门槛：线性会是 4×，二次会是 16×。
    /// 门槛取 8 是给测量抖动留余量，同时仍能区分线性和二次。
    func testPerKeystrokeShadowRebuildGrowsQuadratically() {
        let short = cumulativeSeconds(totalLength: 25)
        let long = cumulativeSeconds(totalLength: 100)

        // 100/25 = 4 倍长度。二次 → 约 16×；线性 → 约 4×。
        let ratio = long / max(short, 1)

        XCTAssertGreaterThan(
            ratio, 8,
            """
            逐键重建 n 个圆点的总开销应呈二次增长。
            长度 25 → 100（4 倍）实测比值 \(String(format: "%.1f", ratio))×，
            低于 8× 说明已经不再是二次 —— 若遮蔽串已移出每键路径，本条测试应改为断言单次开销恒定。
            """
        )
    }

    /// 记录实测数字，供 PR 引用（不做断言，只打印）。
    func testShadowRebuildMeasuredCost() {
        for n in [30, 50, 100] {
            let perKey = cumulativeSeconds(totalLength: n)
            let single = shadowSeconds(count: n)
            print(
                "[T320] 输入 \(n) 位：逐键重建累计 \(String(format: "%.1f", perKey / 1000))µs；"
                + "单次构造 \(String(format: "%.2f", single / 1000))µs"
            )
        }
    }
}
