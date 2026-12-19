// OnwayUIKit · AppSheet：底部抽屉（原生 sheet + NavigationStack/toolbar；glass 档走玻璃画布）。
import SwiftUI

/// 抽屉配置。与视图分离，便于单测与预览。
public struct AppSheetConfig {
    public let title: String
    public let detents: Set<PresentationDetent>
    /// 用户能否用下拉手势关闭。loading 时置 false。
    public let isDismissible: Bool
    public let showsCloseButton: Bool
    /// T869：玻璃抽屉开关（默认 `false` = 旧外观）。
    public let glass: Bool

    public init(
        title: String,
        detents: Set<PresentationDetent> = [.medium, .large],
        isDismissible: Bool = true,
        showsCloseButton: Bool = true,
        glass: Bool = false
    ) {
        self.title = title
        self.detents = detents
        self.isDismissible = isDismissible
        self.showsCloseButton = showsCloseButton
        self.glass = glass
    }
}

/// 抽屉内容态。
public enum AppSheetPhase: Equatable {
    case idle
    case loading(String)
    case error(String, retryTitle: String)
}

public struct AppSheetModifier<SheetContent: View>: ViewModifier {

    private let config: AppSheetConfig
    private let phase: AppSheetPhase
    @Binding private var isPresented: Bool
    private let onClose: () -> Void
    private let onRetry: () -> Void
    private let content: () -> SheetContent

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        isPresented: Binding<Bool>,
        config: AppSheetConfig,
        phase: AppSheetPhase = .idle,
        onClose: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        @ViewBuilder content: @escaping () -> SheetContent
    ) {
        self._isPresented = isPresented
        self.config = config
        self.phase = phase
        self.onClose = onClose
        self.onRetry = onRetry
        self.content = content
    }

    public func body(content host: Content) -> some View {
        host.sheet(isPresented: $isPresented) {
            sheetBody
        }
    }

    private var sheetBody: some View {
        NavigationStack {
            sheetContent
                .navigationTitle(config.title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    if config.showsCloseButton {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(L10n.text("a11y.close")) {
                                onClose()
                                isPresented = false
                            }
                        }
                    }
                }
        }
        .background {
            if config.glass {
                AppGlassCanvas()
            } else {
                AppColor.surface
            }
        }
        .presentationDetents(effectiveDetents)
        .presentationCornerRadius(config.glass ? AppGlassRadius.sheet : AppRadius.sheet)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(shouldBlockDismiss)
        .accessibilityAddTraits(.isModal)
    }

    private var sheetContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    switch phase {
                    case .idle:
                        content()
                    case .loading(let message):
                        LoadingIndicator(style: .centered, label: message)
                    case .error(let message, let retryTitle):
                        errorBody(message: message, retryTitle: retryTitle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - 错误体

    private func errorBody(message: String, retryTitle: String) -> some View {
        VStack(spacing: AppSpacing.md) {
            Image(systemName: "exclamationmark.triangle")
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.danger)
                .accessibilityHidden(true)

            Text(message)
                .font(AppFont.callout)
                .foregroundStyle(AppColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            AppButton(retryTitle, style: .secondary, action: onRetry)
                .frame(maxWidth: AppSpacing.xxl * 6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 派生行为

    private var shouldBlockDismiss: Bool {
        guard !config.isDismissible else { return false }
        if case .error = phase { return false }
        return true
    }

    private var effectiveDetents: Set<PresentationDetent> {
        guard dynamicTypeSize >= .accessibility1 else { return config.detents }
        return config.detents.union([.large])
    }
}

extension View {
    /// 挂一个底部抽屉。
    public func appSheet<SheetContent: View>(
        isPresented: Binding<Bool>,
        config: AppSheetConfig,
        phase: AppSheetPhase = .idle,
        onClose: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        @ViewBuilder content: @escaping () -> SheetContent
    ) -> some View {
        modifier(
            AppSheetModifier(
                isPresented: isPresented,
                config: config,
                phase: phase,
                onClose: onClose,
                onRetry: onRetry,
                content: content
            )
        )
    }
}

// MARK: - 独立可渲染的抽屉内容体

public struct AppSheetBody<Content: View>: View {
    private let config: AppSheetConfig
    private let phase: AppSheetPhase
    private let onClose: () -> Void
    private let onRetry: () -> Void
    private let content: () -> Content

    public init(
        config: AppSheetConfig,
        phase: AppSheetPhase = .idle,
        onClose: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.config = config
        self.phase = phase
        self.onClose = onClose
        self.onRetry = onRetry
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            header

            switch phase {
            case .idle:
                content()
            case .loading(let message):
                LoadingIndicator(style: .centered, label: message)
            case .error(let message, let retryTitle):
                VStack(spacing: AppSpacing.md) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(AppFont.titleLarge)
                        .foregroundStyle(AppColor.danger)
                        .accessibilityHidden(true)
                    Text(message)
                        .font(AppFont.callout)
                        .foregroundStyle(AppColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    AppButton(retryTitle, style: .secondary, action: onRetry)
                }
                .frame(maxWidth: .infinity)
            }

            Spacer(minLength: 0)
        }
        .padding(AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            if config.glass {
                AppGlassCanvas()
            } else {
                AppColor.background
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(config.title)
                .font(config.glass ? AppGlassType.t22.font : AppFont.titleLarge)
                .foregroundStyle(config.glass ? AppGlassColor.ink : AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: AppSpacing.sm)

            if config.showsCloseButton {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(AppFont.subheadline)
                        .foregroundStyle(config.glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                }
                .accessibilityLabel(L10n.text("a11y.close"))
            }
        }
    }
}

// MARK: - Previews

private let scheduleConfig = AppSheetConfig(
    title: "Schedule pickup",
    detents: [.medium, .large]
)

private let previewSheetHeight: CGFloat = 420

#Preview("Medium") {
    AppSheetBody(config: scheduleConfig) {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Today").font(AppFont.headline)
            Text("Now · Anytime · All day").font(AppFont.body)
                .foregroundStyle(AppColor.textSecondary)
            Text("Tomorrow").font(AppFont.headline)
            Text("Afternoon · Evening").font(AppFont.body)
                .foregroundStyle(AppColor.textSecondary)
        }
    }
    .frame(height: previewSheetHeight)
}

#Preview("Loading Non-dismissible") {
    AppSheetBody(
        config: AppSheetConfig(title: "Schedule pickup", isDismissible: false),
        phase: .loading("正在保存时间窗…")
    ) {
        EmptyView()
    }
    .frame(height: previewSheetHeight)
}

#Preview("Error") {
    AppSheetBody(
        config: scheduleConfig,
        phase: .error("保存失败，请重试。", retryTitle: "Retry")
    ) {
        EmptyView()
    }
    .frame(height: previewSheetHeight)
}

#Preview("Medium Dark") {
    AppSheetBody(config: scheduleConfig) {
        Text("深色下内部底色用 background").font(AppFont.body)
    }
    .frame(height: previewSheetHeight)
    .preferredColorScheme(.dark)
}

#Preview("Medium AX3") {
    AppSheetBody(config: scheduleConfig) {
        Text("AX3 下 medium 装不下时会自动补 large detent").font(AppFont.body)
    }
    .frame(height: previewSheetHeight)
    .environment(\.dynamicTypeSize, .accessibility3)
}
