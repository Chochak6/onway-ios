import SwiftUI
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 欢迎页全部可见文案。
public enum A1WelcomeCopy {

    /// 品牌字。品牌名不翻译，但**仍然走 L10n** —— 中文 catalog 里同样是 "Onway"，走同一张表才能保证 「哪天要改品牌名」只改一处。
    public static var brand: String { L10n.text("a1.welcome.brand") }

    public static var tagline: String { L10n.text("a1.welcome.tagline") }

    /// 「Create an account」。
    public static var createAccount: String { L10n.text("auth.login.createAccountAction") }

    /// 「I already have one」。
    public static var signIn: String { L10n.text("a1.welcome.signIn") }

    public static var privacyNote: String { L10n.text("a1.welcome.privacyNote") }

    /// 渲染顺序即清单顺序。快照/文案测试按此顺序比对。
    public static var allStrings: [String] {
        [brand, tagline, createAccount, signIn, privacyNote]
    }
}

// MARK: - 欢迎页内容层

/// 欢迎页的全部视觉内容。**不含任何导航或滚动容器。**
public struct A1WelcomeContent: View {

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
        VStack(alignment: .leading, spacing: 0) {
            brandBlock
                .padding(.top, AppSpacing.xxl * 2)

            Spacer(minLength: AppSpacing.xl)

            actionBlock
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 品牌区

    private var brandBlock: some View {
        AuthBrandHeader(tagline: A1WelcomeCopy.tagline)
    }


    // MARK: - 操作区（T859：主按钮玻璃主色胶囊 + 次级入口改 13/600 teal 文字链）

    private var actionBlock: some View {
        VStack(spacing: AppSpacing.sm) {
            AppButton(A1WelcomeCopy.createAccount, style: .primary, glass: true) {
                onCreateAccount()
            }

            AppButton(A1WelcomeCopy.signIn, style: .text, height: AppTouchTarget.minimum, glass: true) {
                onSignIn()
            }

            privacyNoteRow
        }
        .padding(.bottom, AppSpacing.xxl)
        .frame(maxWidth: .infinity)
    }

    private var privacyNoteRow: some View {
        HStack(spacing: AppSpacing.xs) {
            AppGlyphView(.lock, size: 13, weight: .regular)
                .accessibilityHidden(true)

            Text(A1WelcomeCopy.privacyNote)
                .appGlassType(.t13)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(AppGlassColor.ink2)
        .frame(maxWidth: .infinity)
        .padding(.top, AppSpacing.xs)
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
