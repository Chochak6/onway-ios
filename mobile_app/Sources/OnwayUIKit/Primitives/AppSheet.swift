// OnwayUIKit —— 基础原语：底部抽屉
//
// 规格来源：COMPONENTS.md §2.9（AppSheet）
//
// 底部抽屉与全屏模态。出现页面：B10 取消确认（若用 sheet 形态）、
// B3 时间窗选择（`Schedule pickup` 抽屉）、C3 货物限制多选。
//
// 五态（规格 §2.9.4）：
// - default  可下拉关闭
// - loading  **禁用关闭**（interactiveDismissDisabled(true)）；内容区显示 loading
// - disabled 关闭按钮仍可用（**不许把用户关在里面**）
// - error    抽屉内行内错误 + 重试，**抽屉不关**
// - empty    N/A
//
// 一个真正的坑（规格 §2.9.4 的 loading 与 disabled 相邻但含义相反）：
//   loading  → 禁止用户用下拉手势关掉，因为操作正在进行
//   disabled → 必须允许关闭，否则用户被困住
// 两者同时出现时，**可关闭优先**（用户不能被关在里面），因此
// interactiveDismissDisabled 只在 loading 且未 disabled 时生效。
//
// AX3：`.medium` detent 可能装不下 → 自动切 `.large`（规格 §2.9.7）。

import SwiftUI

/// 抽屉配置。与视图分离，便于单测与预览。
public struct AppSheetConfig {
    public let title: String
    public let detents: Set<PresentationDetent>
    /// 用户能否用下拉手势关闭。loading 时置 false。
    public let isDismissible: Bool
    public let showsCloseButton: Bool

    public init(
        title: String,
        detents: Set<PresentationDetent> = [.medium, .large],
        isDismissible: Bool = true,
        showsCloseButton: Bool = true
    ) {
        self.title = title
        self.detents = detents
        self.isDismissible = isDismissible
        self.showsCloseButton = showsCloseButton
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
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            // HTML v3：grabber 36×5pt 居中（系统 drag indicator 已覆盖时隐藏以免双份）。
            Capsule(style: .continuous)
                .fill(AppColor.textDisabled)
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)

            header

            ScrollView {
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
        .padding(.top, AppSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppColor.surface)
        .presentationDetents(effectiveDetents)
        // HTML v3：顶部大圆角 28pt。用 presentationBackground 圆角形态；
        // 内容背景已 surface，圆角由 sheet 容器裁切。
        .presentationCornerRadius(28)
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(shouldBlockDismiss)
        .accessibilityAddTraits(.isModal)
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(config.title)
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.textPrimary)
                // 规格 §2.9.7：标题允许换行，不截断
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: AppSpacing.sm)

            if config.showsCloseButton {
                // HTML v3：28pt 圆形关闭按钮（tileFill 圆底）。
                Button {
                    onClose()
                    isPresented = false
                } label: {
                    Image(systemName: "xmark")
                        .font(AppFont.caption.weight(.semibold))
                        .foregroundStyle(AppColor.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(AppColor.tileFill))
                }
                // 关闭按钮始终可用——包括 disabled 态（规格 §2.9.4：不许把用户关在里面）
                .accessibilityLabel(L10n.text("a11y.close"))
            }
        }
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

            // 规格 §2.9.4：error 态抽屉不关，只给重试
            AppButton(retryTitle, style: .secondary, action: onRetry)
                .frame(maxWidth: AppSpacing.xxl * 6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 派生行为

    /// 禁止下拉关闭的条件：
    /// 1. 正在进行中（isDismissible == false 是调用方表达这个意图的方式）
    /// 2. 且当前不是「内容已失败」——失败时要让用户能退出
    private var shouldBlockDismiss: Bool {
        guard !config.isDismissible else { return false }
        if case .error = phase { return false }
        return true
    }

    /// AX3 下 `.medium` 可能装不下，自动补上 `.large`（规格 §2.9.7）。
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
//
// 系统 sheet 是运行时弹层，静态 Preview / snapshot 抓不到弹层本身。
// 所以把「抽屉内部长什么样」抽成一个可直接渲染的视图：
// 这样 Preview 与 snapshot 都能真实拍到内容，而不是拍一个空宿主。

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

    // 注意：本结构体仅供 Preview / 快照。内容用裸 VStack 是刻意的——
    // ImageRenderer 不布局 ScrollView 内容（仓内已实测，见 gate.sh EXEMPT 说明），
    // 若在此包 ScrollView，快照只剩标题、正文整块消失，基线变假测试。
    // 真实运行时的 sheet 走 AppSheetModifier.sheetBody，那里有 ScrollView。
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
        .background(AppColor.background)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(config.title)
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: AppSpacing.sm)

            if config.showsCloseButton {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(AppFont.subheadline)
                        .foregroundStyle(AppColor.textSecondary)
                }
                .accessibilityLabel(L10n.text("a11y.close"))
            }
        }
    }
}

// MARK: - Previews
//
// 规格 §2.9.8 基线清单：medium / loading_nondismissible / error / medium_dark / medium_ax3

private let scheduleConfig = AppSheetConfig(
    title: "Schedule pickup",
    detents: [.medium, .large]
)

/// Preview 画布高度。
///
/// 这里**必须**给定高度：系统 sheet 是运行时弹层，Preview 里没有真实弹层可用，
/// 只能把抽屉内容体放进一个固定大小的画布来观察。这个高度用于模拟 `.medium` detent
/// 的可视区，**不是**给文字容器限高（规格 §1.2 禁止的是后者）。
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
