// OnwayUIKit —— 基础原语：分步进度条
//
// 四步流程（包裹 → 地点 → 时间 → 复核）顶部的那条。
// 刻意做得很轻：3pt 高、无文字、无数字。理由是「第几步」属于辅助信息，
// 不该和页面标题抢注意力。

import SwiftUI

public struct AppStepBar: View {

    private let current: Int
    private let total: Int

    /// - Parameters:
    ///   - current: 当前第几步（1 起）。越界会被夹到 1...total，不崩。
    ///   - total: 总步数，至少 1
    public init(current: Int, total: Int = 4) {
        self.total = max(total, 1)
        self.current = min(max(current, 1), self.total)
    }

    public var body: some View {
        HStack(spacing: AppSpacing.xs) {
            ForEach(1...total, id: \.self) { index in
                Capsule()
                    .fill(index <= current ? AppColor.primary : AppColor.tileFill)
                    .frame(height: 3)
            }
        }
        .padding(.vertical, AppSpacing.xs)
        // 进度条不念给读屏听——步数在标题的 subtitle 里已经说了（"Step 2 of 4"）
        .accessibilityHidden(true)
    }

    // MARK: - 可单测的纯逻辑

    /// 夹过界的当前步。测试直接断言它，不用渲染。
    public var normalizedCurrent: Int { current }

    /// 某一格是否已完成。
    public func isComplete(_ index: Int) -> Bool { index <= current }
}
