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
//
// ── T870（玻璃重设计 ②c，additive）────────────────────────────────────────
// `AppAlertStyle.glass`：不改默认系统弹窗；新增 `AppGlassAlertDialog`（玻璃强卡
// 28 圆角 + 标题 22/700 + 说明 15/400 ink2 + 取消/确认胶囊钮），由 `AppAlert` 在
// `.glass` 皮肤下以 overlay 呈现。**默认 `.system` 走原 `.alert(...)` 代码一字未动**。
// 加载/错误两态沿用同一语义：loading 两钮禁用 + 转圈；error 在卡内显示 danger 行。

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

/// 弹窗皮肤（T870 additive）。
public enum AppAlertStyle: Sendable {
    /// 旧默认：系统 `.alert`（规格 §2.8.3）。
    case system
    /// 玻璃：`AppGlassAlertDialog` 浮层卡（`glassStrong` / 28 圆角）。
    case glass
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
    private let style: AppAlertStyle
    private let onConfirm: () -> Void
    private let onCancel: () -> Void

    public init(
        isPresented: Binding<Bool>,
        config: AppAlertConfig,
        phase: Phase = .idle,
        style: AppAlertStyle = .system,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self._isPresented = isPresented
        self.config = config
        self.phase = phase
        self.style = style
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        switch style {
        case .system:
            systemAlert(content: content)
        case .glass:
            glassAlert(content: content)
        }
    }

    // MARK: 旧默认（T870 未改一个修饰器：系统弹窗与旧行为等价）

    private func systemAlert(content: Content) -> some View {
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
                            Text(L10n.text("common.processing"))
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

    // MARK: 玻璃（T870 新增；AppGlassAlertDialog 浮层）

    private func glassAlert(content: Content) -> some View {
        content.overlay {
            if isPresented {
                ZStack {
                    // 遮罩：让底层内容退后（AppGlassColor.ink 低透，浅深同源）。
                    AppGlassColor.ink.opacity(0.28)
                        .ignoresSafeArea()
                    AppGlassAlertDialog(
                        config: config,
                        phase: phase,
                        onConfirm: onConfirm,
                        onCancel: onCancel
                    )
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                }
            }
        }
    }
}

/// 玻璃风格的确认弹窗卡（T870 新增）。
///
/// 结构：`glassStrong` 玻璃卡（28 圆角）+ 标题 `t22` ink + 说明 `t15` ink2 +
/// 可选 loading / error 行 + 两枚胶囊钮（取消：软玻璃；确认：`btnBg`/`btnInk`，
/// 破坏性动作用 `danger`）。两钮在 loading 期间禁用（规格 §2.8.4）。
/// 无障碍：整卡 `contain`，标题/说明/按钮各自可被读屏读到。
public struct AppGlassAlertDialog: View {

    private let config: AppAlertConfig
    private let phase: AppAlert.Phase
    private let onConfirm: () -> Void
    private let onCancel: () -> Void

    public init(
        config: AppAlertConfig,
        phase: AppAlert.Phase = .idle,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self.config = config
        self.phase = phase
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    private var isLoading: Bool {
        if case .loading = phase { return true }
        return false
    }

    private var confirmTitle: String {
        isLoading ? "…" : config.confirmTitle
    }

    public var body: some View {
        VStack(alignment: .center, spacing: 0) {
            Text(config.title)
                .appGlassType(.t22)
                .foregroundStyle(AppGlassColor.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(config.message)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, AppGlassAlertMetrics.titleMessageGap)

            phaseLine
                .padding(.top, AppSpacing.sm)

            HStack(spacing: AppGlassAlertMetrics.buttonGap) {
                Button {
                    onCancel()
                } label: {
                    Text(config.cancelTitle)
                        .appGlassType(.t15)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: AppGlassAlertMetrics.buttonHeight)
                        .glassSurface(.glass, radius: AppRadius.capsule)
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isLoading)
                .opacity(isLoading ? 0.5 : 1)

                Button {
                    onConfirm()
                } label: {
                    Text(confirmTitle)
                        .appGlassType(.t15)
                        .fontWeight(.semibold)
                        .foregroundStyle(confirmForeground)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: AppGlassAlertMetrics.buttonHeight)
                        .background(
                            Capsule(style: .continuous).fill(confirmFill)
                        )
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isLoading)
                .opacity(isLoading ? 0.5 : 1)
            }
            .padding(.top, AppGlassAlertMetrics.bodyButtonGap)
        }
        .padding(AppGlassAlertMetrics.cardPadding)
        .frame(maxWidth: .infinity)
        .glassSurface(.glassStrong, radius: AppGlassRadius.card)
        .accessibilityElement(children: .contain)
    }

    /// 确认钮填色：破坏性 → danger；普通 → btnBg（新设计深色钮在深色是浅薄荷）。
    private var confirmFill: Color {
        config.isDestructive ? AppGlassColor.danger : AppGlassColor.btnBg
    }

    /// 确认钮字色：破坏性 → btnInk（浅色下为白，深色为深字）；普通 → btnInk。
    private var confirmForeground: Color {
        AppGlassColor.btnInk
    }

    @ViewBuilder
    private var phaseLine: some View {
        switch phase {
        case .loading:
            // 不画 ProgressView：`ImageRenderer` 离屏会把系统 ProgressView 退化成黄色占位符
            // （同 AppButton 文件头记录的 AppKit 文本/系统控件退化）。loading 的可见反馈 =
            // 两钮禁用置灰 + 进行中文字；真机按钮同时禁用防重复提交（规格 §2.8.4 语义不变）。
            HStack(spacing: AppSpacing.xs) {
                AppGlyphView(.clock, size: 14, weight: .regular)
                    .foregroundStyle(AppGlassColor.ink2)
                    .accessibilityHidden(true)
                Text(L10n.text("common.processing"))
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
            }
        case .error(let message):
            Text(message)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.danger)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        case .idle:
            EmptyView()
        }
    }
}

/// `AppGlassAlertDialog` 的间距常量（新设计网格：内边距 20、两钮间距 10、钮高 48）。
private enum AppGlassAlertMetrics {
    static let cardPadding: CGFloat = 20
    static let titleMessageGap: CGFloat = 8
    static let bodyButtonGap: CGFloat = 18
    static let buttonGap: CGFloat = 10
    static let buttonHeight: CGFloat = 48
}

extension View {
    /// 挂一个二次确认弹窗。
    public func appAlert(
        isPresented: Binding<Bool>,
        config: AppAlertConfig,
        phase: AppAlert.Phase = .idle,
        style: AppAlertStyle = .system,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void = {}
    ) -> some View {
        modifier(
            AppAlert(
                isPresented: isPresented,
                config: config,
                phase: phase,
                style: style,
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


#Preview("Default") {
    AppAlertPreviewHost(config: appAlertPreviewCancelConfig, phase: .idle)
}

#Preview("Destructive") {
    AppAlertPreviewHost(config: appAlertPreviewCancelConfig, phase: .idle)
}

#Preview("Loading") {
    AppAlertPreviewHost(config: appAlertPreviewCancelConfig, phase: .loading)
}

#Preview("Error") {
    AppAlertPreviewHost(
        config: appAlertPreviewCancelConfig,
        phase: .error("取消失败：订单状态已变化，请刷新后重试。")
    )
}

#Preview("Dark") {
    AppAlertPreviewHost(config: appAlertPreviewCancelConfig, phase: .idle)
        .preferredColorScheme(.dark)
}

#Preview("AX3") {
    AppAlertPreviewHost(config: appAlertPreviewCancelConfig, phase: .idle)
        .environment(\.dynamicTypeSize, .accessibility3)
}
