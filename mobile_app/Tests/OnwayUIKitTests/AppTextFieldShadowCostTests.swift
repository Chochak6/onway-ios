import XCTest
@testable import OnwayUIKit

/// 密码遮蔽串 `String(repeating:)` 的构造开销 —— **一份记录，不是一道看守**（T320 / T327）。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 先读这段：它**不能**防止那个回归
/// ─────────────────────────────────────────────────────────────────────────
///
/// 本文件全文**不引用 `AppTextField` / `ObservableField`**，只对
/// `String(repeating: "•", count: n)` 本身做微基准。所以：
///
///   · 有人把「每键重建遮蔽串」加回输入路径 → **本文件照样绿**
///   · 有人删掉 `displayText` 里那句 `String(repeating:)` → **本文件照样绿**
///
/// 它测的是「这个字符串操作有多贵」，不是「它有没有被调用」。
/// 名字叫 `ShadowCost` 而不是 `ShadowRegression` 就是这个原因。
///
/// ## 那它有什么用
///
/// **记录**：把「100 位逐键累计约 61µs、占一帧 0.37%」这个数量级钉在 CI 里。
///
/// 钉住它的价值不在于防回归，而在于**防过度优化**：
/// 下一个读到这段代码的人会看到「这条路径的绝对开销极小」，
/// 从而不会为了它去做复杂的缓存/差分渲染 —— 真正的浪费在别处
/// （T320 找到的是「同一段文字被排版两次」，那要渲染管线才量得到）。
///
/// ## 它守的唯一一件事
///
/// `String(repeating:)` 的增长阶仍然是二次的（`1+2+…+n = n(n+1)/2`）。
/// 如果哪天 Swift 标准库把它改成线性复制，这条断言会红 —— 那时要更新的是
/// **这段文字和这个数字**，而不是把门槛调低。
///
/// ## 一个已知的脆弱点（T327）
///
/// 它用**时序比值**代替**行为断言**，所以机器快慢会改变它。
/// 25 → 100 的窗口在 GitHub runner 上真的红过（6.59 < 8.0）；
/// 现在挪到 100 → 400（比值更接近二次的理论值，门槛有余量），详见下面那条测试的注释。
///
/// 更根本的修法是改成行为断言（统计 `displayText` 的求值次数），
/// 但那需要给 `AppTextField` 加测试钩子 —— 属另一张卡的事，见 T327 的汇报。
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

    /// **交替**测两个长度的累计开销，返回「长 / 短」的比值。
    ///
    /// ## 为什么不直接 `long / short`（T327 实测教训）
    ///
    /// 原来的写法是「先把 short 的 5 个样本测完，再测 long 的 5 个样本」。
    /// 那样**测量顺序本身就是偏差来源**：如果系统负载正好落在 short 那一段
    /// （CI 上很常见 —— 同机还有别的作业、首次分配、页错误），short 被抬高，
    /// 而 long 已在稳定状态下测，比值就被压低。
    ///
    /// 实测过这个坑：100 → 400 的窗口下，我本机热跑 10 次是 11.9×–15.1×，
    /// 但**构建后第一次**跑出过 7.95×（低于 8.0 门槛）。而把 short 在 long
    /// 之后再测一次，值几乎不变（59.4µs → 59.1µs）—— 说明不是「冷启动系统性偏差」，
    /// 是**瞬时噪声只打在其中一个序列上**。
    ///
    /// 交替测量让两段共享同一段系统状态：噪声同时落在两个序列上，
    /// 中位数再各自剔除离群点。**不改门槛、不改窗口**，只是让测量本身更稳。
    private func interleavedRatio(shortLength: Int, longLength: Int, rounds: Int = 9) -> Double {
        var shorts: [Double] = []
        var longs: [Double] = []
        for _ in 0..<rounds {
            shorts.append(cumulativeSeconds(totalLength: shortLength, samples: 1))
            longs.append(cumulativeSeconds(totalLength: longLength, samples: 1))
        }
        let s = shorts.sorted()[shorts.count / 2]
        let l = longs.sorted()[longs.count / 2]
        return l / max(s, 1)
    }

    /// **核心断言**：`String(repeating:)` 的逐键重建仍是二次增长 ——
    /// 长度翻 4 倍，开销应显著超过 4 倍。
    ///
    /// 用「翻 4 倍至少 8 倍开销」当门槛：线性会是 4×，二次会是 16×。
    /// 门槛取 8 是给测量抖动留余量，同时仍能区分线性和二次。
    ///
    /// ⚠️ 再说一次：它断言的是**这个字符串操作的增长阶**，
    /// 不是「输入路径有没有在调它」。见文件头的「先读这段」。
    func testPerKeystrokeShadowRebuildGrowsQuadratically() {
        // ── 测量窗口为什么是 100 → 400（T327）──────────────────────────
        //
        // 改前是 25 → 100，本机 10 次 10 次过，但 **GitHub runner 上红**：
        //   XCTAssertGreaterThan failed: ("6.59") is not greater than ("8.0")
        //
        // 不是测试写错，是**那个窗口的判别力不够**。评审人把窗口一路加大实测：
        //
        //   区间        实测比值   理论（线性 / 二次）
        //   25 → 100     10.1×      4× / 16×
        //   100 → 400    12.8×      4× / 16×
        //   200 → 800    14.2×      4× / 16×
        //
        // n 越大越接近二次的理论值。原因是 `String(repeating:)` 有一次
        // **与 n 无关的固定开销**（分配器 + 首地址准备），它在小 n 区间占的比重
        // 大，会把二次项压平：理论 16× 只测到 10.1×。慢机器上固定开销更贵，
        // 比值继续往下掉到 6.59 —— 于是跨过了门槛。
        //
        // 100 → 400 里固定开销已被摊薄，实测 12.8×，门槛 8.0 有 4.6× 余量，
        // 慢机器也过得去。
        //
        // **门槛 8.0 不动**：它区分的是「线性 4×」与「二次 16×」，8 正中间。
        // 为了让测试变绿去降门槛，等于把一个有判别力的断言改成没有。
        // 交替测量（见上面 `interleavedRatio` 的说明）：两段共享同一段系统状态，
        // 免得瞬时噪声只打在其中一段。门槛与窗口都不变。
        let ratio = interleavedRatio(shortLength: 100, longLength: 400)

        // 400/100 = 4 倍长度。二次 → 约 16×；线性 → 约 4×。

        XCTAssertGreaterThan(
            ratio, 8,
            """
            逐键重建 n 个圆点的总开销应呈二次增长。
            长度 100 → 400（4 倍）实测比值 \(String(format: "%.1f", ratio))×，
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
