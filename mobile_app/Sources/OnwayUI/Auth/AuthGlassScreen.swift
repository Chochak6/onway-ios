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
        .background {
            AppGlassCanvas()
        }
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
