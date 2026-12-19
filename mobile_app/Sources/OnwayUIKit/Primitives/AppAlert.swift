import SwiftUI

/// 弹窗配置。与 `AppAlert` 分离，便于 ViewModel 持有一份可测试的描述。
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
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(config.message)

                    switch phase {
                    case .loading:
                        HStack(spacing: AppSpacing.xs) {
                            ProgressView().controlSize(.small)
                            Text(L10n.text("common.processing"))
                        }
                        .font(AppFont.caption)
                    case .error(let message):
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

    private var confirmFill: Color {
        config.isDestructive ? AppGlassColor.danger : AppGlassColor.btnBg
    }

    private var confirmForeground: Color {
        AppGlassColor.btnInk
    }

    @ViewBuilder
    private var phaseLine: some View {
        switch phase {
        case .loading:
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
