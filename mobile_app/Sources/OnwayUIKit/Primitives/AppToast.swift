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
//
// ── T870（玻璃重设计 ②c，additive）────────────────────────────────────────
// 新增 `AppToastStyle.glass`：`AppGlassLevel.glassStrong` 胶囊 + 玻璃描边 +
// 轻阴影（设计：components/14-feedback，`.toast`），**行内胶囊**（按内容宽，
// 不带 Spacer），文字 15/600 `AppGlassType.t15` + `AppGlassColor.ink`，
// 图标走 `AppGlyphView`（18pt 勾/信息）。**默认 `.standard` 的视图树一字未动**
// → 旧页面与旧快照 0 漂移。旧 `standard` 仍用 AppColor/AppFont（不迁，保持像素）。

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

/// 轻提示皮肤（T870 additive）。
public enum AppToastStyle: Sendable {
    /// 旧默认：surface 底 + 发丝描边 + `AppShadow` md（既有像素不变）。
    case standard
    /// 玻璃：`glassStrong` 胶囊 + 玻璃描边 + 轻阴影；行内按内容宽（14-feedback 板）。
    case glass
}

public struct AppToast: View {

    private let message: String
    private let tone: ToastTone
    private let style: AppToastStyle

    public init(message: String, tone: ToastTone = .success, style: AppToastStyle = .standard) {
        self.message = message
        self.tone = tone
        self.style = style
    }

    public var body: some View {
        switch style {
        case .standard:
            standardBody
        case .glass:
            glassBody
        }
    }

    // MARK: 旧默认（T870 未改一个修饰器：旧快照逐像素不变）

    private var standardBody: some View {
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

    // MARK: 玻璃（T870 新增；14-feedback `.toast`）

    /// 14-feedback 板：Toast 是**按内容宽的行内胶囊**（`display:inline-flex`，没有 Spacer）。
    private var glassBody: some View {
        HStack(spacing: AppSpacing.sm) {
            AppGlyphView(tone.glassGlyph, size: 18, weight: .semibold)
                .foregroundStyle(AppGlassColor.ink)
                .accessibilityHidden(true)

            Text(message)
                .appGlassType(.t15)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink)
                // 长文案仍换行（同 §2.11.7），行内胶囊随内容增高。
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, AppToastStyleMetrics.glassVerticalPadding)
        .glassSurface(.glassStrong, radius: AppRadius.capsule)
        // 合并为一个朗读单元：图标是装饰，只念文案
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// 14-feedback `.toast{padding:10px 16px}` 的纵向内边距：`AppSpacing` 没有 10pt 档。
private enum AppToastStyleMetrics {
    static let glassVerticalPadding: CGFloat = 10
}

private extension ToastTone {
    /// 玻璃 Toast 的语义图标（走 `AppGlyphView`，以后换图只改 AppGlyph 一处）。
    var glassGlyph: AppGlyph {
        switch self {
        case .success: return .check
        case .info:    return .info
        }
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
