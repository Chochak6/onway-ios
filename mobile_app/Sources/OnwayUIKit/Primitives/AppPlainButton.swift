// OnwayUIKit —— 基础原语：通用内容按钮（T804）
//
// ## 为什么有它
//
// 页面里有不少「整行可点 / 整卡可点 / 行内文字动作 / 自定义形状的图标钮」。
// 以前这些地方写 `.onTapGesture { … }` + `.accessibilityAddTraits(.isButton)` 伪装：
//   · onTapGesture 不参与原生 Button 的按下跟踪、`.disabled(...)` 语义、读屏激活；
//   · 读屏只被手动声明成「按钮」，拿不到系统 Button 的完整行为。
// 但 G-14 不许页面层直接写 `Button(` / `Button {` —— 原生按钮要么用 `AppButton` /
// `AppIconButton`，要么把「通用内容按钮」下沉成原语。本原语就是这个通用底。
//
// ## 只给语义，不给外观
//
// 与 `AppButton`（带文字的胶囊按钮，自定字号/内边距）和 `AppIconButton`
// （44pt 描边圆钮）分工不同：这里的 `label` 由调用方给，视觉完全沿用调用处既有的
// token 与布局，外观零改。底座是原生 `Button` + `.buttonStyle(.plain)`：
//   · 点按、命中测试、无障碍的「按钮」角色由系统给；
//   · 调用处 `.disabled(...)` / `.opacity(...)` 照常生效；
//   · 不手写任何点击判定（没有 onTapGesture，也没有 DragGesture）。
//
// 用法：
//
//     AppPlainButton(action: onSelectJob) {
//         CardContainer { … }
//     }

import SwiftUI

/// 通用内容按钮：原生 `Button` + `.buttonStyle(.plain)`，外观由 `label` 决定。
public struct AppPlainButton<Label: View>: View {
    private let action: () -> Void
    /// T858：传 `.glass` / `.glassStrong` / `.soft` 时把 label 包进玻璃表面（默认 nil = 旧行为零变化）。
    private let glassLevel: AppGlassLevel?
    private let glassRadius: CGFloat
    private let label: Label

    /// - Parameters:
    ///   - action: 点按回调。
    ///   - glassLevel: 玻璃表面层级；`nil` 时不铺底（旧行为）。整卡/整行玻璃按钮传 `.glass` 或 `.glassStrong`。
    ///   - glassRadius: 玻璃圆角（默认 `AppGlassRadius.card`；胶囊用 `AppRadius.capsule`）。
    ///   - label: 按钮内容；视觉原样沿用调用处（不在这里加任何底色/内边距/字号）。
    public init(
        action: @escaping () -> Void,
        glassLevel: AppGlassLevel? = nil,
        glassRadius: CGFloat = AppGlassRadius.card,
        @ViewBuilder label: () -> Label
    ) {
        self.action = action
        self.glassLevel = glassLevel
        self.glassRadius = glassRadius
        self.label = label()
    }

    public var body: some View {
        Button(action: action) {
            if let glassLevel {
                label
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassSurface(glassLevel, radius: glassRadius)
            } else {
                label
            }
        }
        .buttonStyle(.plain)
    }
}
