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

    // MARK: 尺寸

    /// 图标托边长 96pt（设计图实测）。
    ///
    /// 用 `@ScaledMetric` 而不是裸数值：用户开大字模式时，托与图标必须一起放大，
    /// 否则 34pt 的品牌字会撑破 96pt 的托。DESIGN-SYSTEM §7.4 对空状态插图
    /// 用的是同一套做法。
    @ScaledMetric(relativeTo: .largeTitle) private var tileSide: CGFloat = 96

    /// 图标托圆角 28pt（设计图实测）。跟着托一起缩放，否则大字号下会变成直角。
    @ScaledMetric(relativeTo: .largeTitle) private var tileRadius: CGFloat = 28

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
        VStack(spacing: 0) {
            // 上留白由 Spacer 承担：设计图里品牌区在视觉中心偏上，
            // 不是「距顶固定 N 点」。用固定 padding 会在不同屏高上漂。
            Spacer(minLength: AppSpacing.xl)

            brandBlock

            Spacer(minLength: AppSpacing.xl)

            actionBlock
        }
    }

    // MARK: - 品牌区

    private var brandBlock: some View {
        VStack(spacing: AppSpacing.lg) {
            iconTile

            VStack(spacing: AppSpacing.sm) {
                Text(A1WelcomeCopy.brand)
                    .font(AppFont.display)
                    .fontWeight(.bold)
                    .foregroundStyle(AppColor.textPrimary)
                    // 品牌字是这一屏唯一的信息焦点，必须作为标题被读屏播报。
                    .accessibilityAddTraits(.isHeader)

                Text(A1WelcomeCopy.tagline)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 96×96 圆角托 + 图标。
    ///
    /// 托用 `primaryContainer`（单色相极淡填充），不用品牌色块 ——
    /// 设计图这里是一块「几乎看不出颜色」的底，颜色一旦实了，
    /// 它就会跟下面那个黑色主按钮抢注意力。
    private var iconTile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: tileRadius, style: .continuous)
                .fill(AppColor.primaryContainer)
                .frame(width: tileSide, height: tileSide)

            Image(systemName: AppIcon.Cargo.box)
                // 字号取 `AppFont.display`（largeTitle 34pt）+ `.imageScale(.large)`：
                // 设计图是 42pt，但 DESIGN-SYSTEM §2 是「零自定义字号」，
                // 禁止 `Font.system(size:)`，AppFont 最高档就是 34pt。
                // `imageScale(.large)` 把符号按语义档放大一档，实测字形高约 35pt，
                // 落进设计图的 42.7pt 附近（略小，已在汇报里写明差量），
                // 且仍然跟随 Dynamic Type 缩放 —— 这是不写死尺寸前提下最接近的写法。
                .font(AppFont.display)
                .imageScale(.large)
                .fontWeight(AppIcon.weightLarge)
                .foregroundStyle(AppColor.primary)
        }
        // 装饰性图标：语义已由下方的品牌字承担，读屏不该把它单独念一遍
        // （DESIGN-SYSTEM §7.3：纯装饰图标标 accessibilityHidden）。
        .accessibilityHidden(true)
    }

    // MARK: - 操作区

    private var actionBlock: some View {
        VStack(spacing: AppSpacing.md) {
            AppButton(A1WelcomeCopy.createAccount, style: .primary) {
                onCreateAccount()
            }

            AppButton(A1WelcomeCopy.signIn, style: .secondary) {
                onSignIn()
            }

            privacyNoteRow
        }
        .padding(.bottom, AppSpacing.xxl)
    }

    /// 「No payment goes through the app」+ 锁图标。
    ///
    /// 这行不是装饰文案：它是这个产品最容易被误解的一点（用户会以为 App 代收货款），
    /// 所以放在两个按钮正下方、按钮与它之间留 `AppSpacing.md` 的距离，
    /// 让它在视觉上属于「操作区」而不是「页面页脚」。
    private var privacyNoteRow: some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: AppIcon.Field.lock)
                .font(AppFont.caption)
                .accessibilityHidden(true)

            Text(A1WelcomeCopy.privacyNote)
                .font(AppFont.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(AppColor.textSecondary)
        .frame(maxWidth: .infinity)
        .padding(.top, AppSpacing.md)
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
        AppScreen(title: "") {
            A1WelcomeContent(
                onCreateAccount: onCreateAccount,
                onSignIn: onSignIn
            )
            .containerRelativeFrame(.vertical)
        }
        // 整条导航栏隐藏。
        //
        // 为什么不是「传个空标题就完了」：`title: ""` 在 iOS 上**仍然占大标题区的高度** ——
        // 空串不是「没有标题」，是「标题是空的那几个字」。设计稿 `01-welcome.png`
        // 顶部没有任何标题区，所以那一段高度必须真的消失。
        //
        // 为什么不改成「不套 AppScreen」：`AppScreen` 不只提供导航栏，它还提供
        //   · `AppBackdrop()` —— 玻璃材质的采样底，少了它整页的 Liquid Glass 退化成白卡
        //   · 统一页边距与底部留白
        //   · `ScrollView` + `.scrollDismissesKeyboard`
        // 欢迎页没有输入框，但前两条是必须的。为了去掉一段导航栏高度而把这三样
        // 在页面层重新写一遍，等于复制 `AppScreen` 的实现 —— 那正是门禁 G-13
        // 要挡的「每页自己组一套 UI」，而且 `AppScreen` 一改这里就会悄悄漂。
        //
        // `.toolbar(.hidden, for:)` 是平台提供的「整条栏隐藏」语义，不是把标题变空，
        // 所以那一段高度真的归零。iOS 16+ 的 API，本机目标版本满足。
        // `#if os(iOS)`：`ToolbarPlacement.navigationBar` 在 macOS 上**不存在**，
        // 不加条件编译整个 OnwayUI 在快照宿主（macOS）上编不过 ——
        // 与 `AppScreen` 里 `navigationBarTitleDisplayMode` / `.toolbar` 的处理同一取舍。
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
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
