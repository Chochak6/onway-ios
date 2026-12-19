// OnwayUIKit · AppScreen：页面骨架（ScrollView 内容 + footer + 键盘避让）。
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(Combine)
import Combine
#endif

/// 导航标题形态（T422 V5，T747 提到文件级）。
public enum AppScreenTitleDisplayMode: Sendable, Equatable {
    case large
    case inline
}

public struct AppScreen<Content: View, Footer: View>: View {

    /// 导航栏右上角的操作按钮
    public struct BarAction: Identifiable {
        public let id = UUID()
        public let symbol: String
        public let accessibilityLabel: String
        public let action: () -> Void

        public init(symbol: String, accessibilityLabel: String, action: @escaping () -> Void) {
            self.symbol = symbol
            self.accessibilityLabel = accessibilityLabel
            self.action = action
        }
    }

    private let title: String
    private let subtitle: String?
    private let showsBack: Bool
    private let trailing: [BarAction]
    /// 导航标题模式（T422 V5）：默认 `.large`（所有页面现状不变）；C1 因展开
    public typealias TitleDisplayMode = AppScreenTitleDisplayMode

    private let titleDisplayMode: TitleDisplayMode
    private let content: Content
    private let footer: Footer

    @Environment(\.dismiss) private var dismiss

    @State private var footerKeyboardOffset: CGFloat = 0

    private var hasFooter: Bool {
        Footer.self != EmptyView.self
    }

    public init(
        title: String,
        subtitle: String? = nil,
        showsBack: Bool = false,
        trailing: [BarAction] = [],
        titleDisplayMode: TitleDisplayMode = .large,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.showsBack = showsBack
        self.trailing = trailing
        self.titleDisplayMode = titleDisplayMode
        self.content = content()
        self.footer = footer()
    }

    // MARK: - 内容

    private var stack: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let subtitle {
                Text(subtitle)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .padding(.top, -AppSpacing.xs)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scrollContent: some View {
        ScrollView {
            stack
        }
        .scrollIndicators(.hidden)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .background {
            // T868 全局收口：页面统一底换成玻璃画布（T857 AppGlassCanvas）。
            // `AppBackdrop(glass: true)` 即 AppGlassCanvas；AppBackdrop 本体保留兼容（glass:false 仍是旧 AppColor.canvas）。
            AppBackdrop(glass: true)
                .ignoresSafeArea()
        }
    }

    public var body: some View {
        scrollContent
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if hasFooter {
                    footerBar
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
            #endif
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(titleDisplayMode == .inline ? .inline : .large)
        .toolbarBackground(AppColor.canvas, for: .navigationBar)
        .toolbar {
            if showsBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: AppIcon.Nav.back)
                    }
                    .accessibilityLabel("Back")
                }
            }
            ForEach(trailing) { item in
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: item.action) {
                        Image(systemName: item.symbol)
                    }
                    .accessibilityLabel(item.accessibilityLabel)
                }
            }
        }
        #endif
    }

    // MARK: - 键盘避让（T840）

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

    // MARK: - 底栏

    private var footerBar: some View {
        AppFooterBar { footer }
    }
}

// MARK: - 固定底栏

/// 固定在页面底部的操作区。
public struct AppFooterBar<Content: View>: View {

    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.md)
    }
}

// MARK: - 免写 Footer 的便捷构造

// MARK: - 键盘收起规则（T749）

/// 点按落点与「窗口里所有可编辑输入控件」的关系（纯几何，可单测）。
public enum KeyboardDismissRule {

    /// 落点是否命中**任一**可编辑输入控件。
    public static func shouldKeepKeyboard(
        tapPoint: CGPoint,
        editableFrames: [CGRect]
    ) -> Bool {
        editableFrames.contains { $0.contains(tapPoint) }
    }
}

extension AppScreen where Footer == EmptyView {

    /// 无固定底栏的页面。
    public init(
        title: String,
        subtitle: String? = nil,
        showsBack: Bool = false,
        trailing: [BarAction] = [],
        titleDisplayMode: TitleDisplayMode = .large,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            showsBack: showsBack,
            trailing: trailing,
            titleDisplayMode: titleDisplayMode,
            content: content,
            footer: { EmptyView() }
        )
    }
}

// MARK: - T869 玻璃页头 / 导航辅助（additive）

/// 玻璃页头的步骤信息（第 n 步，共 total 步）。
public struct AppGlassPageStep: Equatable, Sendable {
    public let current: Int
    public let total: Int

    public init(current: Int, total: Int = 4) {
        self.current = current
        self.total = max(total, 1)
    }
}

/// T869 玻璃页头：毛玻璃返回圆钮（44×44）+ 大标题 + 副标题 + 可选玻璃步骤条。
public struct AppGlassPageHeader: View {

    private let title: String
    private let subtitle: String?
    private let step: AppGlassPageStep?
    private let backLabel: String
    private let onBack: (() -> Void)?

    public init(
        title: String,
        subtitle: String? = nil,
        step: AppGlassPageStep? = nil,
        backLabel: String = "Back",
        onBack: (() -> Void)? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.step = step
        self.backLabel = backLabel
        self.onBack = onBack
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let onBack {
                AppGlassBackButton(accessibilityLabel: backLabel, action: onBack)
                Spacer().frame(height: AppSpacing.md)
            }

            Text(title)
                .appGlassType(step == nil ? .t40 : .t34)
                .foregroundStyle(AppGlassColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if let subtitle {
                Text(subtitle)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }

            if let step {
                AppStepBar(current: step.current, total: step.total, glass: true)
                    .padding(.top, AppSpacing.sm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if canImport(UIKit)
extension UIView {
    var firstResponder: UIResponder? {
        if isFirstResponder { return self }
        for subview in subviews {
            if let responder = subview.firstResponder { return responder }
        }
        return nil
    }

    func editableTextFrames(in window: UIWindow) -> [CGRect] {
        var frames: [CGRect] = []
        collectEditableTextFrames(into: &frames, window: window)
        return frames
    }

    private func collectEditableTextFrames(into frames: inout [CGRect], window: UIWindow) {
        let isEditableText = (self is UITextField) || (self is UITextView)
        if isEditableText, isUserInteractionEnabled, !isHidden, alpha > 0.01 {
            frames.append(convert(bounds, to: window))
        }
        for subview in subviews {
            subview.collectEditableTextFrames(into: &frames, window: window)
        }
    }
}

private struct KeyboardDismissTapCatcher: UIViewRepresentable {

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        static let recognizerName = "OnwayKeyboardDismissTap"

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool { true }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let window = recognizer.view?.window else { return }
            let point = recognizer.location(in: window)

            let frames = window.editableTextFrames(in: window)
            guard !KeyboardDismissRule.shouldKeepKeyboard(tapPoint: point, editableFrames: frames)
            else { return }

            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil, from: nil, for: nil
            )
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        DispatchQueue.main.async { [weak view] in
            guard let host = view?.window?.subviews.first else { return }
            let alreadyInstalled = host.gestureRecognizers?.contains {
                $0.name == Coordinator.recognizerName
            } ?? false
            guard !alreadyInstalled else { return }

            let recognizer = UITapGestureRecognizer(
                target: context.coordinator,
                action: #selector(Coordinator.handleTap(_:))
            )
            recognizer.name = Coordinator.recognizerName
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = context.coordinator
            host.addGestureRecognizer(recognizer)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

private struct KeyboardDismissOnOutsideTapModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay {
            KeyboardDismissTapCatcher()
                .allowsHitTesting(false)
        }
    }
}

public extension View {
    func keyboardDismissOnOutsideTap() -> some View {
        modifier(KeyboardDismissOnOutsideTapModifier())
    }
}
#endif
