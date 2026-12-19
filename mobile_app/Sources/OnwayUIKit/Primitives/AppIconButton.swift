// OnwayUIKit —— 基础原语：图标圆钮（T802，原生化重塑 ③）
//
// ## 从哪来
//
// 原来它是 `SendReviewView.swift` 里的 `private struct AmountStepButton`：
// 页面自己造的一个 44pt 圆钮，而且因为「页面层不能写裸 `Button(`（G-14）」
// 用 `.onTapGesture` + `.accessibilityAddTraits(.isButton)` 伪装成按钮。
//
// 那是最不该有的一种写法：
//   · 自己造组件（本该是共享原语）；
//   · 用 onTapGesture **绕门禁** —— 门禁禁 Button 本意是「用 AppButton」，
//     绕过去之后按下态、高亮、无障碍的按钮语义全得手写；
//   · onTapGesture 不参与 SwiftUI 的 `isEnabled` / `.disabled(...)` 语义，
//     调用处只能自己压 `.opacity(...)` 假装禁用。
//
// ## 现在
//
// 骨架是**原生 `Button` + `.buttonStyle(.plain)`**：点按、命中测试、无障碍的
// 「按钮」语义都由系统给。外观仍是我们这套 token（圆形、描边、primary 符号），
// 因为原生没有「44pt 描边圆钮」这个控件 —— 这是在原生之上加样式，不是造控件。
//
// 与 `AppButton` 的分工：`AppButton` 是**带文字的胶囊主/次按钮**；
// 本原语是**只有图标的圆形按钮**（金额 ±、其它图标型圆钮）。两者都基于原生 Button。

import SwiftUI

/// 图标圆钮：圆形底 + 细描边 + 居中的 SF Symbol。
///
/// 语义上与原生 `Button` 完全一致（`.buttonStyle(.plain)`）：
///   · 可点、可聚焦、VoiceOver 念作按钮；
///   · 调用处 `.disabled(...)` / `.opacity(...)` 照常生效（不再需要 onTapGesture 伪装）。
public struct AppIconButton: View {

    /// 公开给调用处的变体。目前只有「描边圆钮」一种（T772 设计稿 `.rb`）。
    public enum Style: Sendable {
        /// 44pt 圆 · `primaryBorderSoft` 描边 · `surface` 底 · `primary` 符号（金额 ± 用的就是这档）。
        case outlined
    }

    private let symbol: String
    private let accessibilityLabel: String
    private let style: Style
    private let action: () -> Void

    /// - Parameters:
    ///   - symbol: SF Symbol 名（走 `AppIcon` 登记名，不写裸字符串）。
    ///   - accessibilityLabel: 读屏念的名字（纯图标按钮必须给，否者只念 "button"）。
    ///   - style: 外观变体，默认 `.outlined`（与 T772 金额 ± 一致）。
    ///   - action: 点按回调。
    public init(
        symbol: String,
        accessibilityLabel: String,
        style: Style = .outlined,
        action: @escaping () -> Void
    ) {
        self.symbol = symbol
        self.accessibilityLabel = accessibilityLabel
        self.style = style
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(AppFont.title.weight(.medium))
                .foregroundStyle(AppColor.primary)
                .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                .background {
                    Circle().fill(AppColor.surface)
                }
                .overlay {
                    switch style {
                    case .outlined:
                        Circle().strokeBorder(AppColor.primaryBorderSoft, lineWidth: 1.5)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
