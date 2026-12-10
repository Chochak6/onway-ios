// OnwayUIKit —— 基础原语：按钮（自绘）
//
// 全项目**唯一**的按钮实现。页面不得直接写 Button(...)，必须用 AppButton（门禁 G-14）。
//
// 为什么自绘而不用系统 Button：
// 1. **快照可验证**：实测 ImageRenderer 在无 GUI 会话下画不出系统 Button
//    （渲染成黄色禁止符或空白框），含按钮的组件快照等于没测。自绘可 100% 渲染。
// 2. **风格统一**：系统 Button 的圆角/内边距/字重随 iOS 版本变化，是"不统一"的来源。
//    自绘走项目 token，跨版本稳定。
// 3. **可控**：颜色/圆角/触控高度完全由 token 决定，不被系统覆盖。
//
// 代价已补：按下反馈用 scale + 透明度模拟，无障碍 trait 手动补齐。
//
// 5 态：default / pressed / disabled / loading / error（error 由外层行内提示承载）

import SwiftUI

public struct AppButton: View {

    public enum Style {
        /// 主操作。填充 primary 色
        case primary
        /// 次操作。描边，透明底
        case secondary
        /// 文字操作（「再想想」「跳过」）
        case text
        /// 淡底强调（设计图的「I have delivered it」这类次要主操作）。
        ///
        /// 视觉：`primaryContainer` 淡青底 + `primary` 文字，无描边。
        /// 为什么需要它：设计图（DesignPreview 的 DKPrimaryButton.tinted）里有这个形态，
        /// 而组件库此前只有 primary/secondary/text/danger 四档。
        ///
        /// 不加它的话，页面只能自己拼「text 样式 + 手铺 background」——
        /// 那正是 gate G-13 要挡的「每页自己组一套 UI」。
        /// 缺的样式应该补进组件库，不是让调用方绕过。
        case tinted
        /// 危险操作（取消订单等破坏性动作）
        case danger
    }

    private let title: String
    private let style: Style
    private let isLoading: Bool
    private let isEnabled: Bool
    private let action: () -> Void

    @Environment(\.isEnabled) private var envEnabled
    @State private var isPressed = false

    public init(
        _ title: String,
        style: Style = .primary,
        isLoading: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.style = style
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.action = action
    }

    /// 实际是否可用。加载中必须同时禁用——只转圈还点得动 = 打回。
    private var effectivelyEnabled: Bool {
        isEnabled && !isLoading && envEnabled
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity)
            .frame(minHeight: AppTouchTarget.standard)
            .background(backgroundShape)
            .overlay(overlayShape)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.button))
            // 按下反馈：轻微缩放 + 降透明度。系统 Button 的动画自绘要自己做。
            .scaleEffect(isPressed ? 0.97 : 1.0)
            .opacity(isPressed ? 0.85 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isPressed)
            // 触控：用 DragGesture 模拟点按，保留按下视觉
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.button))
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard effectivelyEnabled, !isPressed else { return }
                        isPressed = true
                    }
                    .onEnded { value in
                        let wasPressed = isPressed
                        isPressed = false
                        guard effectivelyEnabled, wasPressed else { return }
                        // 只有在按钮范围内抬手才算点击
                        guard value.location.y >= 0,
                              value.location.y <= AppTouchTarget.standard + AppSpacing.md
                        else { return }
                        action()
                    }
            )
            // 无障碍：自绘按钮必须显式声明这些，系统 Button 会自动给
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isLoading ? L10n.text("a11y.button.loading", [title]) : title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(effectivelyEnabled ? [] : [.isStaticText])
            .accessibilityHint(isLoading ? L10n.text("a11y.button.loadingHint") : "")
            .allowsHitTesting(effectivelyEnabled)
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        HStack(spacing: AppSpacing.sm) {
            if isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(foregroundColor)
            }
            if !isLoading {
                Text(title)
                    .font(AppFont.headline)
                    .foregroundStyle(foregroundColor)
            }
        }
    }

    // MARK: - 背景

    private var backgroundColor: Color {
        guard effectivelyEnabled else {
            // 禁用态：用边框色做底，文字用 textDisabled，保证不是纯色块
            return style == .text ? .clear : AppColor.border.opacity(0.6)
        }
        switch style {
        case .primary:
            // 主按钮用**专用的深底 token**，不用 brand 色。
            // 这是 Grok 的做法，也是全站最省色的方案：深色胶囊在任何背景下
            // 都是最高对比，品牌青只留给「可点的文字」（secondary / text）。
            // 品牌色一旦铺满按钮，屏幕上就到处都是青，界面开始「像模板」。
            //
            // ⚠ 2026-12-11 改：以前这里返回 `AppColor.textPrimary`，
            // 浅色正确、深色变成纯白实心块（textPrimary 深色下近白）。
            // 现在用 `primaryActionFill` —— 深浅都保持深底，不再随模式反转。
            // 实证：VERIFY-20261211 的 /tmp/onway-verify/x-dark-login.png
            return AppColor.primaryActionFill
        case .danger:
            return AppColor.danger
        case .tinted:
            return AppColor.primaryContainer
        case .secondary, .text:
            return .clear
        }
    }

    @ViewBuilder
    private var backgroundShape: some View {
        if style == .text {
            Color.clear
        } else {
            RoundedRectangle(cornerRadius: AppRadius.button)
                .fill(backgroundColor)
        }
    }

    @ViewBuilder
    private var overlayShape: some View {
        if style == .secondary {
            RoundedRectangle(cornerRadius: AppRadius.button)
                .strokeBorder(
                    effectivelyEnabled ? AppColor.primary : AppColor.border,
                    lineWidth: 1
                )
        }
    }

    private var foregroundColor: Color {
        guard effectivelyEnabled else { return AppColor.textDisabled }
        switch style {
        case .primary:
            // 与填充色配对：填充恒为深底 → 文字恒为浅字。
            // 以前写 `AppColor.background`（浅色下是白，深色下是深色），
            // 恰好与同样会反转的 textPrimary 填充凑成一对，深色下成了白底黑字。
            // 现在两边都用不反转的专用 token，关系恒定。
            return AppColor.primaryActionLabel
        case .secondary, .text, .tinted:
            return AppColor.primary
        case .danger:
            return AppColor.onPrimary
        }
    }
}

// MARK: - Previews
//
// 每个态一个。自绘的好处：这些 preview 在 macOS 上也能正确渲染。

#Preview("Primary") {
    AppButton("确认下单") {}
        .padding()
}

#Preview("Secondary") {
    AppButton("再想想", style: .secondary) {}
        .padding()
}

#Preview("Text") {
    AppButton("跳过", style: .text) {}
        .padding()
}

#Preview("Danger") {
    AppButton("取消订单", style: .danger) {}
        .padding()
}

#Preview("Loading") {
    AppButton("提交中", isLoading: true) {}
        .padding()
}

#Preview("Disabled") {
    AppButton("已禁用", isEnabled: false) {}
        .padding()
}

#Preview("深色模式") {
    VStack(spacing: AppSpacing.md) {
        AppButton("确认下单") {}
        AppButton("再想想", style: .secondary) {}
        AppButton("取消订单", style: .danger) {}
    }
    .padding()
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3 大字号") {
    AppButton("确认下单") {}
        .padding()
        .dynamicTypeSize(.accessibility3)
}
