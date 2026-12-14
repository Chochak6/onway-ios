// OnwayUIKit —— 基础原语：轻提示
//
// 规格来源：COMPONENTS.md §2.11（AppToast）
//
// **只用于成功，不用于字段错误**（规格 §2.11.1 铁律：字段错误必须行内）。
//
// 五态（规格 §2.11.4）：
// - default  显示 2s 后自动消失
// - loading  N/A —— Toast 是终态提示，不做 loading
// - disabled N/A —— Toast 不可交互
// - error    N/A —— **错误不走 Toast（铁律）**
// - empty    N/A
//
// 深色：底 surface(深)，**不用毛玻璃**——`accessibilityReduceTransparency`
// 开启时会失效（规格 §2.11.6）。

import SwiftUI

/// 轻提示的语义。规格只允许这两种，刻意不提供 `.error`。
///
/// 为什么类型里就不给 error：规格明确「错误不走 Toast」。
/// 把 error 做成编译期不可达，比在文档里写「禁止使用」可靠。
public enum ToastTone {
    case success
    case info

    var systemImage: String {
        switch self {
        case .success: return "checkmark.circle"
        case .info:    return "info.circle"
        }
    }

    var color: Color {
        switch self {
        case .success: return AppColor.success
        case .info:    return AppColor.info
        }
    }
}

public struct AppToast: View {

    private let message: String
    private let tone: ToastTone

    public init(message: String, tone: ToastTone = .success) {
        self.message = message
        self.tone = tone
    }

    public var body: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: tone.systemImage)
                .font(AppFont.subheadline)
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)

            Text(message)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textPrimary)
                // 规格 §2.11.7：文字换行，高度撑开，不截断
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(AppSpacing.md)
        .background(AppColor.surface)
        // HTML v3：胶囊 + shadow md（duration 默认 2.0s 已符合）。
        .clipShape(Capsule(style: .continuous))
        .overlay {
            Capsule(style: .continuous)
                .stroke(AppColor.hairline, lineWidth: 0.5)
        }
        // border 旧 token 收敛（T529 C17）：阴影色走 AppShadow.mdColor（HTML --shadow-md，明暗两套）。
        .shadow(color: AppShadow.mdColor, radius: AppShadow.mdRadius, y: AppShadow.mdOffsetY)
        // 合并为一个朗读单元：图标是装饰，只念文案
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

// MARK: - 呈现修饰器（自动消失）
//
// Toast 的「2s 后自动消失」是**行为**，不是视觉。抽成 modifier 让调用方
// 只说「现在提示这条」，不用自己管计时器与动画。

public struct AppToastModifier: ViewModifier {

    @Binding private var isPresented: Bool
    private let message: String
    private let tone: ToastTone
    private let duration: TimeInterval

    public init(
        isPresented: Binding<Bool>,
        message: String,
        tone: ToastTone = .success,
        duration: TimeInterval = 2.0
    ) {
        self._isPresented = isPresented
        self.message = message
        self.tone = tone
        self.duration = duration
    }

    public func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if isPresented {
                    AppToast(message: message, tone: tone)
                        // 规格 §2.11.7：最大宽度 = 屏宽 − 两边 Spacing.md
                        .padding(.horizontal, AppSpacing.md)
                        .padding(.bottom, AppSpacing.md)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isPresented)
            .task(id: isPresented) {
                guard isPresented else { return }
                // 到时间自动收起。用 task(id:) 而不是 Timer，页面消失时自动取消。
                try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
                if !Task.isCancelled {
                    isPresented = false
                }
            }
    }
}

extension View {
    /// 挂一条会自动消失的轻提示。
    public func appToast(
        isPresented: Binding<Bool>,
        message: String,
        tone: ToastTone = .success,
        duration: TimeInterval = 2.0
    ) -> some View {
        modifier(
            AppToastModifier(
                isPresented: isPresented,
                message: message,
                tone: tone,
                duration: duration
            )
        )
    }
}

// MARK: - Previews
//
// 规格 §2.11.8 基线清单：success / info / success_dark / success_ax3

#Preview("Success") {
    VStack {
        Spacer()
        AppToast(message: "运输状态已更新")
            .padding(AppSpacing.md)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.background)
}

#Preview("Info") {
    VStack {
        Spacer()
        AppToast(message: "已重新计算匹配结果", tone: .info)
            .padding(AppSpacing.md)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.background)
}

#Preview("Success Dark") {
    VStack {
        Spacer()
        AppToast(message: "运输状态已更新")
            .padding(AppSpacing.md)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("Success AX3") {
    VStack {
        Spacer()
        AppToast(message: "运输状态已更新，承运方将继续前往送达地址")
            .padding(AppSpacing.md)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}
