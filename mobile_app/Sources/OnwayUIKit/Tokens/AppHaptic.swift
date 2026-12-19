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
    func appHaptic(_ haptic: AppHaptic, trigger: some Equatable) -> some View {
        sensoryFeedback(haptic.sensoryFeedback, trigger: trigger)
    }
}
