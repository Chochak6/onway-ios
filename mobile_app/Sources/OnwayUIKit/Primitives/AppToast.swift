import SwiftUI

/// 轻提示的语义。规格只允许这两种，刻意不提供 `.error`。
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
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(AppSpacing.md)
        .background(AppColor.surface)
        .clipShape(Capsule(style: .continuous))
        .overlay {
            Capsule(style: .continuous)
                .stroke(AppColor.hairline, lineWidth: 0.5)
        }
        .shadow(color: AppShadow.mdColor, radius: AppShadow.mdRadius, y: AppShadow.mdOffsetY)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
        .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: 玻璃（T870 新增；14-feedback `.toast`）

    private var glassBody: some View {
        HStack(spacing: AppSpacing.sm) {
            AppGlyphView(tone.glassGlyph, size: 18, weight: .semibold)
                .foregroundStyle(AppGlassColor.ink)
                .accessibilityHidden(true)

            Text(message)
                .appGlassType(.t15)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, AppToastStyleMetrics.glassVerticalPadding)
        .glassSurface(.glassStrong, radius: AppRadius.capsule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private enum AppToastStyleMetrics {
    static let glassVerticalPadding: CGFloat = 10
}

private extension ToastTone {
    var glassGlyph: AppGlyph {
        switch self {
        case .success: return .check
        case .info:    return .info
        }
    }
}

// MARK: - 呈现修饰器（自动消失）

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
                        .padding(.horizontal, AppSpacing.md)
                        .padding(.bottom, AppSpacing.md)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isPresented)
            .task(id: isPresented) {
                guard isPresented else { return }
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
