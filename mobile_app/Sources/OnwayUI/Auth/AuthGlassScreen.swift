// OnwayUI —— T859 认证三页专用：玻璃页面外壳（AuthGlassScreen）
//
// 为什么需要它：`AppScreen` 的底色写死 `AppBackdrop()`（旧纯色 canvas），且轨迹是
// ScrollView 内部 background —— 玻璃画布的柔光会被 ScrollView 视口裁掉，页脚下方
// 出现一条纯色带（T859 模拟器实测）。AppScreen 不在 T859 allowed 内，故在 Auth 模块
// 下沉这一个 **GlassScreen 外壳**：同一套滚动/键盘行为，只把背景换成 `AppGlassCanvas`
// 并隐藏系统导航栏（玻璃页的大标题由内容层绘制）。
//
// 与 AppScreen 逐条对齐的部分（不新建行为）：
//   · 内容左右 `AppSpacing.pageHorizontal`、底部 `xl + xxl` 呼吸距、撑满宽度左对齐
//   · `ScrollView`：隐藏指示条 / 关系统滚动底 / 拖动收键盘（interactively）/
//     `.scrollBounceBehavior(.basedOnSize)`（内容不满一屏不弹）
//   · `footer`：`safeAreaInset(edge: .bottom)`（T747，内容为它避让）+ 键盘弹出时
//     footer 视觉钉回物理屏底（T840 同算法，见 `footerKeyboardOffset`）
//   · **根不 ignoresSafeArea(.keyboard)**：键盘安全区由 ScrollView 自己尊重，
//     聚焦框/行内错误不会被键盘切掉（T840 / PR#296 的口径）
//
// additive：新类型，只被 Auth 三页的 `A1WelcomeView` / `LoginView` / `RegisterView` 调用；
// 旧 `AppScreen` 与其它页面 0 改动。

import SwiftUI
import OnwayUIKit
#if os(iOS)
import UIKit
#endif

/// 玻璃认证页外壳（仅 Auth 三页用；不是通用组件，通用玻璃页壳待 OnwayUIKit 统一收口）。
struct AuthGlassScreen<Content: View, Footer: View>: View {

    private let content: Content
    private let footer: Footer
    @State private var footerKeyboardOffset: CGFloat = 0

    private var hasFooter: Bool { Footer.self != EmptyView.self }

    init(
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                content
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        // 玻璃画布铺在 ScrollView 自身上：不受其内容视口裁切，整屏（含状态栏、
        // 页脚下方与 home indicator 区）都是连续的薄荷/淡蓝柔光底。
        .background {
            AppGlassCanvas()
        }
        // T747/T840：底栏走 safeAreaInset；键盘弹出时视觉下移回物理屏底。
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if hasFooter {
                AppFooterBar { footer }
                    .offset(y: footerKeyboardOffset)
            }
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            updateFooterKeyboardOffset(from: note, animation: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            updateFooterKeyboardOffset(from: note, animation: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
            resetFooterKeyboardOffset(from: note)
        }
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    // MARK: - 键盘避让（T840 同算法，逐字沿用 AppScreen）

    /// 纯函数：键盘可见时 footer 需要视觉下移的距离（仅底部停靠、横跨整窗的系统键盘）。
    static func footerKeyboardOffset(
        keyboardFrameInWindow: CGRect,
        windowBounds: CGRect,
        windowBottomSafeArea: CGFloat
    ) -> CGFloat {
        guard keyboardFrameInWindow.width >= windowBounds.width - 1 else { return 0 }
        let overlap = windowBounds.maxY - keyboardFrameInWindow.minY
        guard overlap > windowBottomSafeArea else { return 0 }
        return overlap - windowBottomSafeArea
    }

    #if os(iOS)
    private static func keyboardAnimationDuration(from notification: Notification) -> Double {
        (notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
    }

    private func updateFooterKeyboardOffset(from notification: Notification, animation: Bool) {
        guard hasFooter,
              let window = UIApplication.shared.connectedScenes
                  .compactMap({ $0 as? UIWindowScene })
                  .flatMap(\.windows)
                  .first(where: { $0.isKeyWindow }),
              let screenFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }
        let duration = Self.keyboardAnimationDuration(from: notification)
        let frameInWindow = window.convert(screenFrame, from: nil)
        let target = Self.footerKeyboardOffset(
            keyboardFrameInWindow: frameInWindow,
            windowBounds: window.bounds,
            windowBottomSafeArea: window.safeAreaInsets.bottom
        )
        guard target != footerKeyboardOffset else { return }
        if animation {
            withAnimation(.easeOut(duration: duration)) { footerKeyboardOffset = target }
        } else {
            footerKeyboardOffset = target
        }
    }

    private func resetFooterKeyboardOffset(from notification: Notification) {
        guard footerKeyboardOffset != 0 else { return }
        let duration = Self.keyboardAnimationDuration(from: notification)
        withAnimation(.easeOut(duration: duration)) { footerKeyboardOffset = 0 }
    }
    #endif
}
