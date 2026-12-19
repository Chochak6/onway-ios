// OnwayUI —— F-01 认证：欢迎页（A1）
//
// 来源（唯一基准是设计图，不是文档）：
// - mobile_app/DesignPreview/DesignPreview/Screens/A1WelcomeScreen.swift
// - docs/design/glass-shots-v2/01-welcome.png（渲染出来的样子）
//
// 层次（自上而下）：品牌区居中偏上 → 两个按钮纵向 → 底部隐私说明。
//
// 与 LoginContent / RegisterContent 同一套拆法（全项目 25 个页面都遵守）：
//
//   A1WelcomeContent  ← 纯内容（本文件下半部分）：无 AppScreen、无 ScrollView、无导航，可离屏渲染
//   A1WelcomeView     ← 外壳（本文件下半部分）：只套 AppScreen
//
// 为什么必须拆：`AppScreen` 的 body 是 `ScrollView`，而 `ImageRenderer` 没有滚动宿主、
// 不布局 scroll content，整页渲染只剩背景 → 拿不到像素基线 → 门禁 G-16 判 0 张。
// 抽成普通 VStack 才能离屏渲染。
//
// 本文件的**内容层**不得出现：AppScreen、ScrollView、navigationTitle、toolbar。

import SwiftUI
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 欢迎页全部可见文案。
///
/// 与 `LoginCopy` / `RegisterCopy` 同一做法：文案集中在一处，
/// 快照测试与结构测试比对的就是它。本文件正文不写字面量（有 lint 守着）。
public enum A1WelcomeCopy {

    /// 品牌字。品牌名不翻译，但**仍然走 L10n** ——
    /// 中文 catalog 里同样是 "Onway"，走同一张表才能保证
    /// 「哪天要改品牌名」只改一处。
    public static var brand: String { L10n.text("a1.welcome.brand") }

    public static var tagline: String { L10n.text("a1.welcome.tagline") }

    /// 「Create an account」。
    ///
    /// **复用** `auth.login.createAccountAction` 而不是新增 key：
    /// 同一个动作在三个页面出现（登录页、两步登录页、欢迎页），
    /// 各写一条 key 必然漂移成三种措辞。这正是 L10n 要消灭的东西。
    public static var createAccount: String { L10n.text("auth.login.createAccountAction") }

    /// 「I already have one」。
    ///
    /// 不复用 `auth.register.signInAction`（那是 "Sign in"）：设计图这里是
    /// 一句陈述「我已经有一个（账号）」，不是动词「登录」。措辞不同，语义层级也不同 ——
    /// 欢迎页两个按钮是「二选一」，用陈述句读起来是对等的。
    public static var signIn: String { L10n.text("a1.welcome.signIn") }

    public static var privacyNote: String { L10n.text("a1.welcome.privacyNote") }

    /// 渲染顺序即清单顺序。快照/文案测试按此顺序比对。
    public static var allStrings: [String] {
        [brand, tagline, createAccount, signIn, privacyNote]
    }
}

// MARK: - 欢迎页内容层

/// 欢迎页的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 布局是「两段式」：品牌区在上、操作区在下，中间由两个 `Spacer` 撑开。
/// 因此本视图**需要一个确定的高度**才能正确排布 —— 外壳里由
/// `containerRelativeFrame(.vertical)` 给满一屏；快照里由 `SnapshotHarness` 的
/// 固定画布尺寸给足。两者都满足时，品牌区落在视觉中心偏上、按钮贴底，
/// 与设计图 01-welcome.png 一致。
public struct A1WelcomeContent: View {

    // MARK: 依赖

    private let onCreateAccount: () -> Void
    private let onSignIn: () -> Void

    // MARK: 初始化

    /// - Parameters:
    ///   - onCreateAccount: 「Create an account」→ 注册页
    ///   - onSignIn: 「I already have one」→ 登录页
    public init(
        onCreateAccount: @escaping () -> Void = {},
        onSignIn: @escaping () -> Void = {}
    ) {
        self.onCreateAccount = onCreateAccount
        self.onSignIn = onSignIn
    }

    // MARK: - Body

    public var body: some View {
        // T859 玻璃重设计（pages/01-auth-welcome）：品牌区改为左对齐大标题块贴顶，
        // 操作区留在底部；画布 AppGlassCanvas 由内容层铺满（外扩抵消 AppScreen 的
        // 20pt 页边距），A1WelcomeView 的 AppScreen 整页因此呈现玻璃底。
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

    /// 「No payment goes through the app」+ 锁图标（T859：玻璃 t13 ink2 + `AppGlyphView`）。
    ///
    /// 这行不是装饰文案：它是这个产品最容易被误解的一点（用户会以为 App 代收货款），
    /// 所以放在两个动作正下方，让它在视觉上属于「操作区」而不是「页面页脚」。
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
///
/// 只做一件事：套 `AppScreen` 导航骨架，把内容交给 `A1WelcomeContent`。
/// 视觉细节一律在内容层；本文件不写任何布局与样式。
///
/// 三处与本项目其它页面不同，都是本页的性质决定的：
///
/// 1. **没有导航标题**。A1 是全 App 第一屏，设计图里没有任何标题区 ——
///    品牌字本身就是标题。所以 `title` 传空串，并在 body 上
///    `.toolbar(.hidden, for: .navigationBar)` 把整条栏隐掉（理由见 body 里那段）。
///
///    ⚠️ 这条注释原来写的是「空串在 iOS 上仍会让大标题区占一段高度，
///    真机上品牌区会比设计图略低」。**2026-12-12 实测推翻了它**：
///    真实 App 里本页**没有** `NavigationStack` 祖先（`OnwayApp` 的认证流程是
///    `switch step` 三态切换，不是导航栈），`navigationTitle("")` 与
///    `.toolbar(...)` 在这种位置**都不产生任何布局**。同一台模拟器上改前/改后
///    逐像素比对：唯一差异是状态栏时钟（21:42 → 21:43），内容区 0 像素变化。
///
///    所以：真机上**没有**那个空标题区，UI 审查报告 H6 的这一条不成立。
///    `.toolbar(...)` 保留是因为它修的是**另一个真实场景** ——
///    本文件的 `#Preview` 套了 `NavigationStack`，且将来补「从登录页返回欢迎页」
///    时（`OnwayApp` 里已登记为已知缺口）也必然要套导航栈，那时这一行才起作用。
///
/// 2. **没有底栏**（不传 `footer` 闭包）。两个按钮在设计图里是**页面内容**的一部分
///    （跟着品牌区一起居中），不是固定在键盘上方的操作条。本页也没有输入框，
///    不存在「键盘顶起按钮」那个缺陷，所以不需要 `safeAreaInset`。
///
/// 3. **内容层要满一屏**。`AppScreen` 的 body 是 `ScrollView`，内容层内部的
///    `Spacer` 在滚动容器里拿不到高度会塌掉；`containerRelativeFrame(.vertical)`
///    让它按可视区高度撑满，品牌区才会落在中间、按钮才会贴底。
public struct A1WelcomeView: View {

    // MARK: 依赖

    private let onCreateAccount: () -> Void
    private let onSignIn: () -> Void

    // MARK: 初始化

    /// - Parameters:
    ///   - onCreateAccount: 「Create an account」→ 由 App 外壳切到注册页
    ///   - onSignIn: 「I already have one」→ 由 App 外壳切到登录页
    public init(
        onCreateAccount: @escaping () -> Void = {},
        onSignIn: @escaping () -> Void = {}
    ) {
        self.onCreateAccount = onCreateAccount
        self.onSignIn = onSignIn
    }

    // MARK: - Body

    public var body: some View {
        // T859：玻璃页外壳 `AuthGlassScreen`（Auth 目录内的 GlassScreen 壳）——
        // 背景 `AppGlassCanvas` 铺满整屏（含状态栏与页脚下方，不再被 ScrollView
        // 视口裁掉）、隐藏系统导航栏（旧 AppScreen 的同一语义）、沿用 AppScreen
        // 的滚动口径；欢迎页无输入框、无 footer。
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
///
/// 规格与 A1 欢迎页 iconTile 同源：96pt 托、圆角 28、primaryContainer 淡底、
/// shippingbox 图标、display 品牌字。原先只有 A1 一处；T649 起登录/注册页
/// 头部删「Welcome back」大标题后复用同一组件，避免复制第二份托。
///
/// `tagline` 可选：A1 传标语；登录/注册不传（用户原话不要副标题整块）。
public struct AuthBrandHeader: View {

    private let tagline: String?

    /// 图标托边长（@ScaledMetric：大字号跟随放大；圆角取新玻璃 token `AppGlassRadius.card` 28）。
    @ScaledMetric(relativeTo: .largeTitle) private var tileSide: CGFloat = 96

    public init(tagline: String? = nil) {
        self.tagline = tagline
    }

    public var body: some View {
        // T859：改为新设计 01-auth-welcome 的左对齐品牌块 ——
        // 96pt 玻璃图标托（glassStrong / 28 圆角）+ `t40` 700 ink 品牌字 + `t15` ink2 标语。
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

    /// 玻璃图标托：`AppGlyphView(.box)`（与旧 `AppIcon.Cargo.box` 同一 shippingbox 符号，不换图）。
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
