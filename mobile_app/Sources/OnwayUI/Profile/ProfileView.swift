import SwiftUI
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// Me Tab 的全部可见文案。
public enum MeCopy {

    public static var title: String { L10n.text("me.title") }

    public static var statSent: String { L10n.text("me.stat.sent") }
    public static var statCompleted: String { L10n.text("me.stat.completed") }
    public static var statRating: String { L10n.text("me.stat.rating") }

    public static var sectionAccount: String { L10n.text("me.section.account") }
    public static var sectionSupport: String { L10n.text("me.section.support") }

    public static var rowOrderHistory: String { L10n.text("me.row.orderHistory") }
    public static var rowPaymentMethod: String { L10n.text("me.row.paymentMethod") }
    public static var rowNotifications: String { L10n.text("me.row.notifications") }

    public static var rowHelp: String { L10n.text("me.row.help") }
    public static var rowPrivacy: String { L10n.text("me.row.privacy") }
    public static var rowAbout: String { L10n.text("me.row.about") }

    /// 设置项目前的「即将上线」标记。
    public static var settingsComingSoon: String { L10n.text("me.settings.comingSoon") }

    public static var actionSignOut: String { L10n.text("me.action.signOut") }
    public static var noteCashOnly: String { L10n.text("me.note.cashOnly") }
    public static var version: String { L10n.text("me.version") }

    // T919：退出登录的原生确认弹窗文案（title / message / 确认 / 取消）。
    public static var signOutConfirmTitle: String { L10n.text("me.signOut.title") }
    public static var signOutConfirmMessage: String { L10n.text("me.signOut.message") }
    public static var signOutConfirm: String { L10n.text("me.signOut.confirm") }
    public static var signOutCancel: String { L10n.text("me.signOut.cancel") }

    /// 本页依赖的全部 key。顺序即渲染顺序。
    public static let allKeys: [String] = [
        "me.title",
        "me.stat.sent", "me.stat.completed", "me.stat.rating",
        "me.section.account",
        "me.row.orderHistory", "me.row.paymentMethod", "me.row.notifications",
        "me.section.support",
        "me.row.help", "me.row.privacy", "me.row.about",
        "me.settings.comingSoon",
        "me.action.signOut",
        // T919：退出登录确认弹窗（标题 / 说明 / 确认 / 取消）四条。
        "me.signOut.title", "me.signOut.message",
        "me.signOut.confirm", "me.signOut.cancel",
        "me.note.cashOnly", "me.version",
    ]
}

// MARK: - 静态样例数据

/// 个人中心的静态样例。
enum ProfileSampleData {

    /// 显示名。真实来源是登录后的用户资料。
    static let userName = "Meng"

    /// 邮箱。真实来源同上。
    static let userEmail = "meng@example.com"

    /// 已寄出单数。**待接**：`GET /me/stats` 的 sent 字段。
    static let sent = "42"

    /// 已完成单数。**待接**：同上 completed。
    static let completed = "18"

    /// 评分。**待接**：同上 rating。
    static let rating = "4.9"

    /// 头像首字母。
    static var initial: String {
        String(userName.prefix(1)).uppercased()
    }
}

// MARK: - 内容层

/// Me Tab 的全部视觉内容。**不含任何导航或滚动容器。**
public struct ProfileContent: View {

    private let onSignOut: () -> Void

    public init(onSignOut: @escaping () -> Void = {}) {
        self.onSignOut = onSignOut
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            identityCard
            accountSection
            supportSection
            signOutButton
            footerNotes
        }
    }

    // MARK: 身份 + 数据

    private var identityCard: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(spacing: AppSpacing.md) {
                    avatar

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text(ProfileSampleData.userName)
                            .appGlassType(.t22)
                            .foregroundStyle(AppGlassColor.ink)
                        Text(ProfileSampleData.userEmail)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                    }

                    Spacer(minLength: 0)
                }

                AppFormDivider(glass: true)

                statsRow
            }
        }
    }

    private var avatar: some View {
        Text(ProfileSampleData.initial)
            .font(AppGlassType.t22.font)
            .foregroundStyle(AppGlassColor.btnInk)
            .frame(width: AppTile.size * 2, height: AppTile.size * 2)
            .background(AppGlassColor.teal, in: Circle())
            // 名字就在右边，读屏再念一遍首字母只是噪声。
            .accessibilityHidden(true)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(label: MeCopy.statSent, value: ProfileSampleData.sent)
            statSeparator
            stat(label: MeCopy.statCompleted, value: ProfileSampleData.completed)
            statSeparator
            stat(label: MeCopy.statRating, value: ProfileSampleData.rating)
        }
    }

    private func stat(label: String, value: String) -> some View {
        VStack(spacing: AppSpacing.xs) {
            Text(value)
                .appGlassType(.t22)
                .monospacedDigit()
                .foregroundStyle(AppGlassColor.ink)
            Text(label)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
        }
        .frame(maxWidth: .infinity)
    }

    private var statSeparator: some View {
        Rectangle()
            .fill(AppGlassColor.strip)
            .frame(width: 0.5, height: AppSpacing.xl)
    }

    // MARK: 分组列表

    private var accountSection: some View {
        settingsSection(title: MeCopy.sectionAccount) {
            settingsLink(glyph: .timeline, title: MeCopy.rowOrderHistory) {
                OrderHistoryPage()
            }
            AppFormDivider(glass: true)
            settingsLink(glyph: .money, title: MeCopy.rowPaymentMethod) {
                PaymentMethodPage()
            }
            AppFormDivider(glass: true)
            settingsLink(glyph: .notify, title: MeCopy.rowNotifications) {
                NotificationsPage()
            }
        }
    }

    private var supportSection: some View {
        settingsSection(title: MeCopy.sectionSupport) {
            settingsLink(glyph: .settings, title: MeCopy.rowHelp) {
                HelpPage()
            }
            AppFormDivider(glass: true)
            settingsLink(glyph: .lock, title: MeCopy.rowPrivacy) {
                PrivacyPage()
            }
            AppFormDivider(glass: true)
            settingsLink(glyph: .info, title: MeCopy.rowAbout) {
                AboutPage()
            }
        }
    }

    private func settingsSection<Rows: View>(
        title: String,
        @ViewBuilder rows: () -> Rows
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            SectionHeader(title, glass: true)

            CardContainer(padding: .compact, glass: .glass) {
                VStack(spacing: 0) {
                    rows()
                }
            }
        }
    }

    private func settingsLink<Destination: View>(
        glyph: AppGlyph,
        title: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            AppListRow(
                glyph: glyph,
                title: title,
                showsChevron: true
            )
        }
        .buttonStyle(.plain)
        .padding(.vertical, AppSpacing.sm)
    }

    // MARK: 退出

    private var signOutButton: some View {
        // T919：`onSignOut` 只是「请求登出」——`MainTabView` 收到后弹原生确认弹窗，
        // 确认后才真正清 token / 回认证流程。内容层不直接登出（保持纯内容、可离屏快照）。
        AppButton(MeCopy.actionSignOut, style: .secondary, glass: true) {
            onSignOut()
        }
        .padding(.top, AppSpacing.xs)
    }

    // MARK: 页脚

    private var footerNotes: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(MeCopy.noteCashOnly)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
            Text(MeCopy.version)
                .appGlassType(.t11)
                .foregroundStyle(AppGlassColor.ink3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 外壳

/// Me Tab 的外壳。
///
/// T919（缺陷修复）：「退出登录」不再是死按钮。外壳把 `onSignOut` 一路传给内容层
/// （`ProfileContent` → 玻璃按钮 action）。**确认弹窗与真正的登出在 `MainTabView` /
/// `RootView`**（`OnwayApp.swift`）：那里持有 `isShowingSignOutConfirmation` 状态，
/// 点按钮 → 只开居中系统原义 `.alert`（T939：原 `.confirmationDialog` 在 iOS 26/27 为锚定 popover，
/// 无可见取消按钮且确认命中区与悬浮 TabBar 重叠）；取消留原页；确认才调 `onSignOut()`（清 token + 回认证流程）。
///
/// 为什么弹窗不写在 `ProfileView`：`ProfileView` 是玻璃外壳（G-16 结构判定靠 body 里
/// 无视觉构造器）；原生 `alert`/`confirmationDialog` 的 `Button`/`Text` action 构造会把它从
/// 外壳判成有视觉页面（且触发 G-14 页面层裸 Button）。弹窗挂在 `MainTabView` 的 Me 页
/// 同一实例上，呈现位置/交互不变。
public struct ProfileView: View {

    private let onSignOut: () -> Void

    /// T1117：自绘玻璃底栏（MainTabView 注入）。
    private let customTabBar: AnyView

    public init(onSignOut: @escaping () -> Void = {}, customTabBar: AnyView = AnyView(EmptyView())) {
        self.onSignOut = onSignOut
        self.customTabBar = customTabBar
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                AppGlassCanvas()
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.lg) {
                        AppGlassPageHeader(
                            title: L10n.text("me.title"),
                            backLabel: L10n.text("map.picker.back")
                        )
                        // T919：点击只是请求登出（`MainTabView` 收到后弹确认弹窗），不直接登出。
                        ProfileContent(onSignOut: onSignOut)
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    // T1117：自绘底栏占位（列表滚到底不被它盖住）。
                    .padding(.bottom, AppSpacing.xl + AppSpacing.xxl + AppGlassTabBar<Int>.totalHeight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .modifier(GlassNavBarHiddenModifier())
            // T1117：底栏挂在栈根内容上（子页推入后盖住它）。
            .safeAreaInset(edge: .bottom, spacing: 0) { customTabBar }
        }
    }
}

// MARK: - Previews

#Preview("Me") {
    ProfileView()
}
