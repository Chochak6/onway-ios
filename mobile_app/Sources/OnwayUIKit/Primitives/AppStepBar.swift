import SwiftUI

public struct AppStepBar: View {

    private let current: Int
    private let total: Int
    private let glass: Bool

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
            .accessibilityHidden(true)
        }
    }

    // MARK: - 可单测的纯逻辑

    /// 夹过界的当前步。测试直接断言它，不用渲染。
    public var normalizedCurrent: Int { current }

    /// 某一格是否已完成。
    public func isComplete(_ index: Int) -> Bool { index <= current }
}
