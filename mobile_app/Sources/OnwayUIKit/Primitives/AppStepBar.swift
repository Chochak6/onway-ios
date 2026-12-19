// OnwayUIKit —— 基础原语：分步进度条
//
// 四步流程（包裹 → 地点 → 时间 → 复核）顶部的那条。
// HTML v3：`height: 4pt · radius: .capsule · gap: 6pt`。无文字、无数字——
// 「第几步」是辅助信息，不和页面标题抢注意力。
//
// T869（玻璃重设计 02b）：加 **additive** 玻璃档 `glass: Bool = false`。
//   · 默认 `false` = 旧 `AppColor.primary` / `AppColor.tileFill`，**一字未改**；
//   · `true` = 设计板 `components/06-stepbar.png`：每段高 4、间隙 6、圆角胶囊，
//     已完成段用 `AppGlassColor.teal` + 青调柔光（`teal2` 低透 shadow），未达段 `AppGlassColor.strip`；
//     当前节点 halo（5pt = radius 2.5）由下一张卡的 Route thread 复用同一套颜色。

import SwiftUI

public struct AppStepBar: View {

    private let current: Int
    private let total: Int
    private let glass: Bool

    /// - Parameters:
    ///   - current: 当前第几步（1 起）。越界会被夹到 1...total，不崩。
    ///   - total: 总步数，至少 1
    ///   - glass: T869 玻璃档。默认 `false` = 旧外观（零漂移）。
    public init(current: Int, total: Int = 4, glass: Bool = false) {
        self.total = max(total, 1)
        self.current = min(max(current, 1), self.total)
        self.glass = glass
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            HStack(spacing: 6) {
                ForEach(1...total, id: \.self) { index in
                    Capsule()
                        .fill(isComplete(index) ? AppGlassColor.teal : AppGlassColor.strip)
                        .frame(height: 4)
                        // 柔光：只有已达段发光（浅色 teal2 低透，深色亮青），未达段无投影。
                        .shadow(
                            color: isComplete(index) ? AppGlassColor.teal2.opacity(0.55) : .clear,
                            radius: 3, x: 0, y: 0
                        )
                }
            }
            .padding(.vertical, AppSpacing.xs)
            .accessibilityHidden(true)
        } else {
            HStack(spacing: 6) {
                ForEach(1...total, id: \.self) { index in
                    Capsule()
                        .fill(index <= current ? AppColor.primary : AppColor.tileFill)
                        .frame(height: 4)
                }
            }
            .padding(.vertical, AppSpacing.xs)
            // 进度条不念给读屏听——步数在标题的 subtitle 里已经说了（"Step 2 of 4"）
            .accessibilityHidden(true)
        }
    }

    // MARK: - 可单测的纯逻辑

    /// 夹过界的当前步。测试直接断言它，不用渲染。
    public var normalizedCurrent: Int { current }

    /// 某一格是否已完成。
    public func isComplete(_ index: Int) -> Bool { index <= current }
}
