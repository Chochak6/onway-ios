// OnwayUIKit —— 基础原语：按钮（基于原生 `Button` + `ButtonStyle`）
//
// 全项目**唯一**的按钮实现。页面不得直接写 Button(...)，必须用 AppButton（门禁 G-14）。
//
// T800（用户 2026-12-19 硬命令：「把纯手绘的全部总结起来，将整个项目的 UI 全部用原生提供的
// 组件去修改……原生组件已经修复好了，给了最完美的匹配机制」）：
// **触控与无障碍底座换成原生 `Button`** —— 不再用 DragGesture 手写点击判定。
//   · 点击/命中/无障碍（isButton trait、VoiceOver 读「按钮」、Switch Control、焦点）
//     全由系统 `Button` 提供，不再手写 traits；
//   · 按下反馈（原先手写 `@State isPressed` + scale/opacity）改用原生
//     `ButtonStyle.Configuration.isPressed`（见 `AppButtonStyle`）；
//   · 禁用态走原生 `.disabled(!effectivelyEnabled)`；
//   · 外观（Capsule 胶囊、各 style 配色、isLoading 转圈、尺寸档位）保持不变。
//
// 历史（已被 T800 推翻）：曾因「ImageRenderer 在无 GUI 会话下画不出系统 Button
// （报黄）而自绘」。T800 实测：原生 `Button` 在 ImageRenderer 下**可以**正常出图
// （见 PR 里的 `AppButton_*` 快照），该理由不再成立。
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
        /// 实心红底的破坏性主操作（取消订单等）。
        ///
        /// **与 `.destructive` 的区别，两个都要留着**：
        ///   · `.danger`       = 实心红底，用于「立即执行且不可撤销」的**主操作**
        ///                        （取消订单：点下去就没了，所以必须刺眼）
        ///   · `.destructive`  = 无底红字，用于「次要入口里的危险动作」
        ///                        （退出登录：危险但不是不可撤销，重新登录即可）
        /// 用错方向的代价是具体的：给「退出登录」套实心红块，等于把一个
        /// 可逆动作画成不可逆的视觉重量，用户会不敢点；反过来给「取消订单」
        /// 用无底红字，则会低估一次真正不可撤销的操作。
        case danger
        /// 无底红字的危险动作（退出登录等）。
        ///
        /// 视觉：填充透明、文字 `AppColor.danger` —— 与 `.text` 的唯一区别就是
        /// 文字色（`.text` 是品牌青）。
        ///
        /// 为什么单开一档而不是让页面自己 `foregroundStyle(.red)`：
        /// 那正是门禁 G-13 要挡的「每页自己组一套 UI」。同理也不能复用 `.text`
        /// 再在外面套颜色 —— `AppButton` 的文字色由 style 决定，
        /// 外层覆写对自绘按钮无效（文字在 content 里，不在视图修饰器链上）。
        ///
        /// 为什么不做成 `.text(色: .danger)` 这种带参 case：`.text` 的语义是
        /// 「文字操作」，把颜色变成参数之后，判定「这处该用什么颜色」就落到了
        /// 25 个页面各自手里 —— 那正是色板漂移的起点。
        case destructive
    }

    private let title: String
    private let style: Style
    private let isLoading: Bool
    private let isEnabled: Bool
    /// 前置图标（SF Symbol 名）。`nil` = 不画图标，纯文字按钮。
    ///
    /// 只接受 `AppIcon` 里的符号名 —— 裸字符串写错时编译通过、运行渲染成空白，
    /// 本项目为此踩过两次。默认 `nil` 保证既有 25 个调用点零改动。
    private let symbol: String?
    /// 按钮最小高度。默认 50（HTML v3 规格 `minHeight: 50pt`）。
    private let height: CGFloat
    /// 描边粗细（仅 `.secondary` 生效）。默认 1 = 加这个参数前的行为。
    private let strokeWidth: CGFloat
    /// T858 玻璃重设计：`true` 时用 AppGlass* token 的玻璃按钮外观；默认 `false` 保持旧外观逐像素不变。
    private let glass: Bool
    private let action: () -> Void

    @Environment(\.isEnabled) private var envEnabled

    public init(
        _ title: String,
        style: Style = .primary,
        isLoading: Bool = false,
        isEnabled: Bool = true,
        symbol: String? = nil,
        height: CGFloat = 50,
        strokeWidth: CGFloat = 1,
        glass: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.style = style
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.symbol = symbol
        self.height = height
        self.strokeWidth = strokeWidth
        self.glass = glass
        self.action = action
    }

    /// 实际是否可用。加载中必须同时禁用——只转圈还点得动 = 打回。
    private var effectivelyEnabled: Bool {
        isEnabled && !isLoading && envEnabled
    }

    public var body: some View {
        // T800：原生 `Button` 承载点按与无障碍；外观（胶囊/配色/尺寸）由 label + 修饰器照旧。
        Button(action: action) {
            if glass {
                glassLabel
            } else {
                label
            }
        }
        .buttonStyle(AppButtonStyle(
            isPressedScale: 0.97,
            isPressedOpacity: 0.85,
            animation: .easeOut(duration: 0.12)
        ))
        // 禁用：原生 `.disabled`（系统自动处理命中与无障碍「不可用」语义）。
        // 实际可用 = 外部 isEnabled && 非 loading && 环境 isEnabled。
        .disabled(!effectivelyEnabled)
        // 无障碍：trait（isButton）与「不可用」由系统 Button + disabled 提供；
        // 这里只补**文案**方面的信息（运行/加载中读什么、提示什么）。
        .accessibilityLabel(isLoading ? L10n.text("a11y.button.loading", [title]) : title)
        .accessibilityHint(isLoading ? L10n.text("a11y.button.loadingHint") : "")
    }

    /// 按钮外观（不含量命中的手势）：胶囊 + 底色 + 描边 + 内容 + 尺寸档位。
    private var label: some View {
        content
            .frame(maxWidth: .infinity)
            // HTML v3 规格：`minHeight: 50pt · radius: .capsule · font: 17pt Semibold`。
            // 全胶囊（Capsule）而非 14pt 方角；高度默认 50（显式传 height 的调用方不变，如详情页 56/46）。
            .frame(minHeight: height)
            .background(backgroundShape)
            .overlay(overlayShape)
            .clipShape(Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
    }

    // MARK: - T858 玻璃外观（additive，仅 glass == true）

    /// 玻璃按钮的通用底座：内容 + 满宽 + 高度。外观再由 `glassLabel` 按 style 套玻璃。
    private var glassBase: some View {
        glassContent
            .frame(maxWidth: .infinity)
            .frame(minHeight: height)
    }

    @ViewBuilder
    private var glassLabel: some View {
        if style == .secondary, effectivelyEnabled {
            // 次按钮：L2 glassStrong 胶囊（渐变 + 玻璃描边 + 轻阴影），文字品牌青。
            glassBase.glassSurface(.glassStrong, radius: AppRadius.capsule)
        } else {
            glassBase
                .background(glassBackgroundShape)
                .clipShape(Capsule(style: .continuous))
                .contentShape(Capsule(style: .continuous))
        }
    }

    @ViewBuilder
    private var glassContent: some View {
        HStack(spacing: AppSpacing.sm) {
            if isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(glassForegroundColor)
            }
            if !isLoading, let symbol {
                // T858：玻璃控件图标统一走 AppGlyphView（经 AppGlassGlyph 桥；旧符号仍保持 SF Symbol 现状）。
                AppGlassGlyph(symbol: symbol, size: 16, weight: .semibold)
                    .foregroundStyle(glassForegroundColor)
                    .accessibilityHidden(true)
            }
            if !isLoading {
                Text(title)
                    .appGlassType(.t17)
                    .foregroundStyle(glassForegroundColor)
            }
        }
        .padding(.horizontal, AppSpacing.lg)
    }

    @ViewBuilder
    private var glassBackgroundShape: some View {
        if isTextOnlyStyle {
            Color.clear
        } else if !effectivelyEnabled {
            Capsule(style: .continuous).fill(AppGlassColor.disabled)
        } else {
            switch style {
            case .primary:
                Capsule(style: .continuous).fill(AppGlassColor.btnBg)
            case .danger:
                Capsule(style: .continuous).fill(AppGlassColor.danger)
            case .tinted:
                // 淡底强调：品牌青柔底（不投重影）。
                Capsule(style: .continuous).fill(AppGlassColor.soft)
            case .secondary, .text, .destructive:
                // secondary 启用态已在 glassLabel 里走 glassSurface；此处只兜禁用（上面分支）
                // 与文字类（透明底）。
                Color.clear
            }
        }
    }

    private var glassForegroundColor: Color {
        guard effectivelyEnabled else { return AppGlassColor.disabledInk }
        switch style {
        case .primary, .danger:
            return AppGlassColor.btnInk
        case .secondary, .text, .tinted:
            return AppGlassColor.teal
        case .destructive:
            return AppGlassColor.danger
        }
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
            // 前置图标：纯装饰（标题已表达动作），读屏跳过。
            // 与文字共用 foregroundColor，禁用态才不会出现「灰字配亮图标」。
            if !isLoading, let symbol {
                Image(systemName: symbol)
                    .font(AppFont.headline)
                    .foregroundStyle(foregroundColor)
                    .accessibilityHidden(true)
            }
            if !isLoading {
                Text(title)
                    .font(AppFont.headline)
                    .foregroundStyle(foregroundColor)
            }
        }
        // 横向内边距。
        //
        // ## 为什么必须有（这是个真实的显示缺陷）
        //
        // 原来这里没有任何 padding。全宽用法（`.frame(maxWidth: .infinity)`）
        // 时外层有大量空白，看不出问题；但 `CandidateCard` 这类横排场景会用
        // `.fixedSize(horizontal: true)` 把按钮收成理想宽度 —— 那时宽度正好
        // 等于文字宽度，**零内边距**，紧接着的
        // `.clipShape(RoundedRectangle(cornerRadius: 12))` 就直接切进文字：
        // 「Request」两端的 R 和 t 被圆角吃掉。
        //
        // 已复现在 `CandidateCard_default.png`（那是修之前的基线）。
        //
        // 用 `AppSpacing.lg`（16pt）而不是更小的值：圆角是 12pt，
        // 内边距小于圆角时文字必然进入圆角切掉的区域。
        .padding(.horizontal, AppSpacing.lg)
    }

    // MARK: - 背景

    private var backgroundColor: Color {
        guard effectivelyEnabled else {
            // 禁用态：用 tileFill 做底（border 旧 token 收敛，T529 C17），文字 textDisabled，不是纯色块。
            return isTextOnlyStyle ? .clear : AppColor.tileFill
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
        case .secondary, .text, .destructive:
            return .clear
        }
    }

    /// 是否「只画文字、不画底」的样式。
    ///
    /// 抽成一个属性而不是在两处各写一遍 `style == .text`：
    /// 加 `.destructive` 时如果只改了一处，会出现「按钮没有背景色块、
    /// 但禁用态却画了灰底」这种半对半错的状态 —— 而门禁与基线都抓不到
    /// （禁用态的 `.destructive` 目前没有基线）。
    ///
    /// `backgroundShape` / `backgroundColor` 两处都读它，加新样式时不会漏。
    private var isTextOnlyStyle: Bool {
        switch style {
        case .text, .destructive:
            return true
        case .primary, .secondary, .tinted, .danger:
            return false
        }
    }

    @ViewBuilder
    private var backgroundShape: some View {
        if isTextOnlyStyle {
            Color.clear
        } else {
            Capsule(style: .continuous)
                .fill(backgroundColor)
        }
    }

    @ViewBuilder
    private var overlayShape: some View {
        if style == .secondary {
            // border 旧 token 收敛（T529 C17）：禁用描边走 hairline（0.5pt 发丝线同色系）。
            // 注：禁用描边仍为 strokeWidth（默认 1pt），色改 hairline 后线上alpha 更低，
            // 与 tileFill 禁用底成套，禁用语义不变。
            Capsule(style: .continuous)
                .strokeBorder(
                    effectivelyEnabled ? AppColor.primary : AppColor.hairline,
                    lineWidth: strokeWidth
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
        case .destructive:
            // 无底红字。用 `AppColor.danger` 与 `.danger` 同一个红：
            // 两档的区别只该在**填充**，不该在红本身 ——
            // 否则同一个 App 里会出现两种「危险红」，用户无从建立语义。
            // 深浅色都由 danger 这个 dynamic token 自适应
            // （light #B91C1C / dark #F87171），不在这里再写一层反转。
            return AppColor.danger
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

#Preview("Destructive") {
    AppButton("退出登录", style: .destructive) {}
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

// MARK: - T800：按下反馈改用原生 ButtonStyle（configuration.isPressed）

/// 原生 `ButtonStyle`：按下时缩放 + 略降透明度（与原 DragGesture 手写的视觉一致）。
///
/// 为什么用 `ButtonStyle` 而不是继续 `@State isPressed`：
///   · 按下状态来自 `configuration.isPressed` —— 由系统 Button 的 press 生命周期驱动；
///   · 长按、滑出取消、手势冲突、多指等边界由 UIKit/SwiftUI 处理，不再自己判坐标。
private struct AppButtonStyle: ButtonStyle {
    let isPressedScale: CGFloat
    let isPressedOpacity: Double
    let animation: Animation

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? isPressedScale : 1.0)
            .opacity(configuration.isPressed ? isPressedOpacity : 1.0)
            .animation(animation, value: configuration.isPressed)
    }
}
