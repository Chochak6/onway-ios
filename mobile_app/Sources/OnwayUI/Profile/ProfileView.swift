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
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(spacing: AppSpacing.md) {
                    avatar

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text(ProfileSampleData.userName)
                            .font(AppFont.title)
                            .foregroundStyle(AppColor.textPrimary)
                        Text(ProfileSampleData.userEmail)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                    }

                    Spacer(minLength: 0)
                }

                AppFormDivider()

                statsRow
            }
        }
    }

    private var avatar: some View {
        Text(ProfileSampleData.initial)
            .font(AppFont.title)
            .foregroundStyle(AppColor.textSecondary)
            .frame(width: AppTile.size * 2, height: AppTile.size * 2)
            .background(AppColor.tileFill, in: Circle())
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
                .font(AppFont.headline)
                .monospacedDigit()
                .foregroundStyle(AppColor.textPrimary)
            Text(label)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var statSeparator: some View {
        Rectangle()
            .fill(AppColor.border)
            .frame(width: 0.5, height: AppSpacing.xl)
    }

    // MARK: 分组列表

    private var accountSection: some View {
        settingsSection(title: MeCopy.sectionAccount) {
            settingsLink(symbol: AppIcon.Field.timeline, title: MeCopy.rowOrderHistory) {
                OrderHistoryPage()
            }
            AppFormDivider()
            settingsLink(symbol: AppIcon.Field.money, title: MeCopy.rowPaymentMethod) {
                PaymentMethodPage()
            }
            AppFormDivider()
            settingsLink(symbol: AppIcon.Field.notify, title: MeCopy.rowNotifications) {
                NotificationsPage()
            }
        }
    }

    private var supportSection: some View {
        settingsSection(title: MeCopy.sectionSupport) {
            settingsLink(symbol: AppIcon.Field.settings, title: MeCopy.rowHelp) {
                HelpPage()
            }
            AppFormDivider()
            settingsLink(symbol: AppIcon.Field.lock, title: MeCopy.rowPrivacy) {
                PrivacyPage()
            }
            AppFormDivider()
            settingsLink(symbol: AppIcon.Field.info, title: MeCopy.rowAbout) {
                AboutPage()
            }
        }
    }

    private func settingsSection<Rows: View>(
        title: String,
        @ViewBuilder rows: () -> Rows
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            SectionHeader(title)

            CardContainer(padding: .compact) {
                VStack(spacing: 0) {
                    rows()
                }
            }
        }
    }

    private func settingsLink<Destination: View>(
        symbol: String,
        title: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            AppListRow(
                symbol: symbol,
                title: title,
                showsChevron: true
            )
        }
        .buttonStyle(.plain)
        .padding(.vertical, AppSpacing.sm)
    }

    // MARK: 退出

    private var signOutButton: some View {
        AppButton(MeCopy.actionSignOut, style: .secondary) {
            onSignOut()
        }
        .padding(.top, AppSpacing.xs)
    }

    // MARK: 页脚

    private var footerNotes: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(MeCopy.noteCashOnly)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
            Text(MeCopy.version)
                .font(AppFont.captionSmall)
                .foregroundStyle(AppColor.textDisabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 外壳

/// Me Tab 的外壳。
public struct ProfileView: View {

    private let onSignOut: () -> Void

    public init(onSignOut: @escaping () -> Void = {}) {
        self.onSignOut = onSignOut
    }

    public var body: some View {
        NavigationStack {
            AppScreen(title: L10n.text("me.title")) {
                ProfileContent(onSignOut: onSignOut)
            }
        }
    }
}

// MARK: - Previews

#Preview("Me") {
    ProfileView()
}
