import SwiftUI
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 欢迎页全部可见文案（设计 01-auth-welcome，T921）。
public enum A1WelcomeCopy {

    public static var headline: String { L10n.text("a1.welcome.headline") }
    public static var intro: String { L10n.text("a1.welcome.intro") }

    public static var sendTitle: String { L10n.text("a1.welcome.sendTitle") }
    public static var sendSubtitle: String { L10n.text("a1.welcome.sendSubtitle") }
    public static var carryTitle: String { L10n.text("a1.welcome.carryTitle") }
    public static var carrySubtitle: String { L10n.text("a1.welcome.carrySubtitle") }

    public static var getStarted: String { L10n.text("a1.welcome.getStarted") }
    public static var signIn: String { L10n.text("a1.welcome.signIn") }

    /// 渲染顺序即清单顺序。快照/文案测试按此顺序比对。
    public static var allStrings: [String] {
        [
            headline, intro,
            sendTitle, sendSubtitle,
            carryTitle, carrySubtitle,
            getStarted, signIn,
        ]
    }
}

// MARK: - 欢迎页内容层

/// 欢迎页的全部视觉内容。**不含任何导航或滚动容器。**
public struct A1WelcomeContent: View {

    private let onCreateAccount: () -> Void
    private let onSignIn: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var tileSide: CGFloat = 96
    @ScaledMetric(relativeTo: .body) private var cardIconSide: CGFloat = 44

    public init(
        onCreateAccount: @escaping () -> Void = {},
        onSignIn: @escaping () -> Void = {}
    ) {
        self.onCreateAccount = onCreateAccount
        self.onSignIn = onSignIn
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heroBlock
                .padding(.top, AppSpacing.xxl * 2)

            Spacer(minLength: AppSpacing.lg)

            cardStack
            AppButton(A1WelcomeCopy.getStarted, style: .primary, glass: true) {
                onCreateAccount()
            }
            .padding(.top, AppSpacing.lg)

            AppButton(A1WelcomeCopy.signIn, style: .text, height: AppTouchTarget.minimum, glass: true) {
                onSignIn()
            }
            .padding(.top, AppSpacing.xs)
        }
        .padding(.bottom, AppSpacing.xxl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 英雄区

    private var heroBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            AppGlyphView(.box, size: 42, weight: .regular)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: tileSide, height: tileSide)
                .glassSurface(.glassStrong, radius: AppGlassRadius.card)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Text(A1WelcomeCopy.headline)
                    .appGlassType(.t40)
                    .foregroundStyle(AppGlassColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text(A1WelcomeCopy.intro)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 两张入口卡

    private var cardStack: some View {
        VStack(spacing: AppSpacing.sm) {
            entryCard(
                glyph: .box,
                title: A1WelcomeCopy.sendTitle,
                subtitle: A1WelcomeCopy.sendSubtitle,
                action: onCreateAccount
            )

            entryCard(
                glyph: .route,
                title: A1WelcomeCopy.carryTitle,
                subtitle: A1WelcomeCopy.carrySubtitle,
                action: onCreateAccount
            )
        }
    }

    private func entryCard(
        glyph: AppGlyph,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        AppPlainButton(action: action, glassLevel: .glass, glassRadius: AppGlassRadius.card) {
            HStack(spacing: AppSpacing.md) {
                AppGlyphView(glyph, size: 24, weight: .regular)
                    .foregroundStyle(AppGlassColor.teal)
                    .frame(width: cardIconSide, height: cardIconSide)
                    .glassSurface(.soft, radius: AppGlassRadius.iconTile)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(title)
                        .appGlassType(.t17)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.ink)
                    Text(subtitle)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)

                Spacer(minLength: AppSpacing.xs)

                AppGlyphView(.chevronRight, size: 14, weight: .semibold)
                    .foregroundStyle(AppGlassColor.ink3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 欢迎页（外壳）

/// 欢迎页外壳。
public struct A1WelcomeView: View {

    // MARK: 依赖

    private let onCreateAccount: () -> Void
    private let onSignIn: () -> Void

    // MARK: 初始化

    public init(
        onCreateAccount: @escaping () -> Void = {},
        onSignIn: @escaping () -> Void = {}
    ) {
        self.onCreateAccount = onCreateAccount
        self.onSignIn = onSignIn
    }

    // MARK: - Body

    public var body: some View {
        AuthGlassScreen(content: {
            A1WelcomeContent(
                onCreateAccount: onCreateAccount,
                onSignIn: onSignIn
            )
            .containerRelativeFrame(.vertical)
        })
    }

}


// MARK: - 品牌头（登录 / 注册 / 欢迎共用）

/// 居中图标托 + 品牌字（T649）。
public struct AuthBrandHeader: View {

    private let tagline: String?

    @ScaledMetric(relativeTo: .largeTitle) private var tileSide: CGFloat = 96

    public init(tagline: String? = nil) {
        self.tagline = tagline
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            iconTile

            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(L10n.text("app.name"))
                    .appGlassType(.t40)
                    .foregroundStyle(AppGlassColor.ink)
                    .accessibilityAddTraits(.isHeader)

                if let tagline {
                    Text(tagline)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var iconTile: some View {
        AppGlyphView(.box, size: 42, weight: .regular)
            .foregroundStyle(AppGlassColor.teal)
            .frame(width: tileSide, height: tileSide)
            .glassSurface(.glassStrong, radius: AppGlassRadius.card)
            .accessibilityHidden(true)
    }
}

// MARK: - Previews

#Preview("Welcome") {
    NavigationStack {
        A1WelcomeView()
    }
}

#Preview("Welcome content only") {
    A1WelcomeContent()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.background)
}
