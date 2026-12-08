// OnwayUIKit —— 设计 token：触觉反馈
//
// 全项目触觉反馈的**唯一来源**。页面与组件不得直接调
// UIImpactFeedbackGenerator / UINotificationFeedbackGenerator，
// 统一通过 .appHaptic(_:trigger:) 走 SwiftUI 原生 sensoryFeedback。
// 参考：DESIGN-SYSTEM.md token 约定（触觉同属设计 token，全走 token 不写魔法值）
//
// 用 SwiftUI sensoryFeedback（iOS 17+）而非 UIKit generator 的原因：
// 1. 项目 SwiftUI 优先，最低 iOS 26，无需 UIImpactFeedbackGenerator fallback
// 2. sensoryFeedback 由系统按场景调度，比手动 generator 更符合 HIG
// 3. 声明式触发（trigger 变化才触发），避免重复触发与生命周期问题

import SwiftUI

/// 触觉反馈类型 token。每个 case 对应一个系统 SensoryFeedback 值。
public enum AppHaptic {
    /// 成功（如提交成功）
    case success
    /// 警告（如删除确认前的提示）
    case warning
    /// 错误（如请求失败）
    case error
    /// 轻量选择（如 Tab/开关切换）
    case selection
    /// 轻冲击（如轻点）
    case impactLight
    /// 中冲击（如拖拽落位）
    case impactMedium

    /// 映射到系统的 SensoryFeedback 值。
    public var sensoryFeedback: SensoryFeedback {
        switch self {
        case .success:      return .success
        case .warning:      return .warning
        case .error:        return .error
        case .selection:    return .selection
        case .impactLight:  return .impact(weight: .light)
        case .impactMedium: return .impact(weight: .medium)
        }
    }
}

public extension View {
    /// 挂上触觉反馈：`trigger` 值发生变化时按 `haptic` 对应的系统触觉振动一次。
    ///
    /// - 用法：`.appHaptic(.success, trigger: viewModel.submitSucceeded)`
    func appHaptic(_ haptic: AppHaptic, trigger: some Equatable) -> some View {
        sensoryFeedback(haptic.sensoryFeedback, trigger: trigger)
    }
}
