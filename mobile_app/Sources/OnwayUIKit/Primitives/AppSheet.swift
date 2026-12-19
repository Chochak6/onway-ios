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
//
// T869（玻璃重设计 02b）：`AppSheetConfig` 加 **additive** `glass: Bool = false`。
//   · 默认 `false` = 旧 `AppColor.surface` 底 + 旧标题字阶（**一字未改**，旧页面/旧基线零漂移）；
//   · `true` = 抽屉底铺 T857 `AppGlassCanvas`、顶部圆角 `AppGlassRadius.sheet`（36）、
//     正文标题 `t22/ink`、关闭 `xmark` 用 `ink2`（设计板 `components/11-sheet.png`）。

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
        // T795（用户硬要求：弹窗一律基于 iOS 原生组件，不自造）：
        //   · grabber → **系统** `.presentationDragIndicator(.visible)`（不再手绘 Capsule）；
        //   · header 标题 + 关闭 → **原生** `NavigationStack` + `.toolbar`
        //     （`ToolbarItem(placement: .cancellationAction)`），不再手搓 28pt 圆按钮。
        NavigationStack {
            sheetContent
                .navigationTitle(config.title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    if config.showsCloseButton {
                        ToolbarItem(placement: .cancellationAction) {
                            // 关闭按钮始终可用 —— 包括 disabled 态（规格 §2.9.4：不许把用户关在里面）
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
        // T795：顶部大圆角 = `AppRadius.sheet`（36pt，Apple Maps iOS 26 浮层抽屉观感）。
        // T869：玻璃档走同为 36 的 `AppGlassRadius.sheet`。
        .presentationCornerRadius(config.glass ? AppGlassRadius.sheet : AppRadius.sheet)
        // 系统画的抓手，替代原手绘 Capsule。
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(shouldBlockDismiss)
        .accessibilityAddTraits(.isModal)
    }

    /// 抽屉内容区（标题与关闭已在原生 toolbar 里，这里只剩正文）。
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
