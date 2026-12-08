// OnwayUIKit —— 基础原语：二次确认弹窗
//
// 规格来源：COMPONENTS.md §2.8（AppAlert）
//
// 二次确认与破坏性操作确认。出现页面：B10 取消确认（Confirm / Keep it）、
// C5 接受确认、D1 登出确认。
//
// 五态（规格 §2.8.4）：
// - default  系统 alert
// - loading  确认后 alert **保持打开**并显示 ProgressView，禁用两个按钮
//            （状态不确定时不许退出——沿用 STATE-MATRIX B10 要求）
// - disabled 确认按钮 .disabled(true)
// - error    alert 内行内错误文字 + 重试
// - empty    N/A
//
// 规格 §2.8.3 明确：**用系统 `.alert`，不自绘对话框。**
// 深色/AX3 由系统自动处理，不干预（规格 §2.8.6/§2.8.7：不限制 message 行数）。

import SwiftUI

/// 弹窗配置。与 `AppAlert` 分离，便于 ViewModel 持有一份可测试的描述。
///
/// 为什么不直接暴露 `isPresented` 给调用方：那会把「弹窗什么时候该开」这个
/// 业务判断漏到页面里。用一份纯数据描述 + 组件自己的 `isPresented` 绑定，
/// 配置可以脱离 UI 单测。
public struct AppAlertConfig: Equatable {
    public let title: String
    /// 必须说明后果（规格 §2.8.2）。这条靠 code review 与文案审核保证。
    public let message: String
    public let confirmTitle: String
    public let cancelTitle: String
    public let isDestructive: Bool

    public init(
        title: String,
        message: String,
        confirmTitle: String,
        cancelTitle: String = "Keep it",
        isDestructive: Bool = false
    ) {
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle
        self.cancelTitle = cancelTitle
        self.isDestructive = isDestructive
    }
}

public struct AppAlert: ViewModifier {

    // MARK: - 状态
    //
    // 规格 §2.8.4 的 loading / error 都发生在「已点确认之后」，
    // 所以需要一个独立于 alert 是否显示的进行中状态。

    /// 确认操作的结果态。
    public enum Phase: Equatable {
        case idle
        case loading
        case error(String)
    }

    private let config: AppAlertConfig
    @Binding private var isPresented: Bool
    private let phase: Phase
    private let onConfirm: () -> Void
    private let onCancel: () -> Void

    public init(
        isPresented: Binding<Bool>,
        config: AppAlertConfig,
        phase: Phase = .idle,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self._isPresented = isPresented
        self.config = config
        self.phase = phase
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    public func body(content: Content) -> some View {
        content
            .alert(config.title, isPresented: $isPresented) {
                // 取消按钮：loading 时也禁用——状态不确定时两个按钮都不许点，
                // 否则用户可能在请求进行中关掉弹窗，看不到真实的失败结果。
                Button(config.cancelTitle, role: .cancel) {
                    onCancel()
                }
                .disabled(phase == .loading)

                Button(
                    phase == .loading ? "…" : config.confirmTitle,
                    role: config.isDestructive ? .destructive : nil
                ) {
                    onConfirm()
                }
                .disabled(phase == .loading)
            } message: {
                // 规格 §2.8.7：不限制 message 行数，也不做截断
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(config.message)

                    switch phase {
                    case .loading:
                        // 规格 §2.8.4：loading 时 alert 保持打开并显示进行中提示
                        HStack(spacing: AppSpacing.xs) {
                            ProgressView().controlSize(.small)
                            Text("处理中…")
                        }
                        .font(AppFont.caption)
                    case .error(let message):
                        // 规格 §2.8.4：alert 内行内错误 + 重试
                        Text(message)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.danger)
                    case .idle:
                        EmptyView()
                    }
                }
            }
    }
}

extension View {
    /// 挂一个二次确认弹窗。
    public func appAlert(
        isPresented: Binding<Bool>,
        config: AppAlertConfig,
        phase: AppAlert.Phase = .idle,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void = {}
    ) -> some View {
        modifier(
            AppAlert(
                isPresented: isPresented,
                config: config,
                phase: phase,
                onConfirm: onConfirm,
                onCancel: onCancel
            )
        )
    }
}

// MARK: - Previews
//
// 规格 §2.8.8 基线清单：default / destructive / loading / dark / ax3
//
// 说明：系统 alert 是**运行时**弹层，无法在静态 Preview 画布里渲染出弹窗本体。
// 因此这里的 Preview 展示「触发 alert 的页面态 + 配置」，弹窗本体由系统负责。
// snapshot 基线同理——只拍可渲染的宿主内容，不假装拍得到系统弹窗。

private let cancelConfig = AppAlertConfig(
    title: "Cancel this order?",
    message: "取消后承运方将看到该订单已取消，已产生的状态记录不会被删除。",
    confirmTitle: "Confirm",
    cancelTitle: "Keep it",
    isDestructive: true
)

#Preview("Default") {
    AlertHost(config: cancelConfig, phase: .idle)
}

#Preview("Destructive") {
    AlertHost(config: cancelConfig, phase: .idle)
}

#Preview("Loading") {
    AlertHost(config: cancelConfig, phase: .loading)
}

#Preview("Error") {
    AlertHost(config: cancelConfig, phase: .error("取消失败：订单状态已变化，请刷新后重试。"))
}

#Preview("Dark") {
    AlertHost(config: cancelConfig, phase: .idle)
        .preferredColorScheme(.dark)
}

#Preview("AX3") {
    AlertHost(config: cancelConfig, phase: .idle)
        .environment(\.dynamicTypeSize, .accessibility3)
}

/// 预览宿主：展示配置与当前 phase，证明 modifier 接线正确。
private struct AlertHost: View {
    let config: AppAlertConfig
    let phase: AppAlert.Phase

    @State private var isPresented = false

    var body: some View {
        VStack(spacing: AppSpacing.md) {
            Text(config.title).font(AppFont.headline)
            Text("phase: \(String(describing: phase))")
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)

            AppButton("显示确认弹窗", style: .danger) {
                isPresented = true
            }
        }
        .padding(AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.background)
        .appAlert(
            isPresented: $isPresented,
            config: config,
            phase: phase,
            onConfirm: {}
        )
    }
}
