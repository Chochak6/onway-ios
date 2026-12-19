import SwiftUI
import OnwayUIKit

// MARK: - 文案（单一来源）

/// 六个子页的全部可见文案。
enum AccountSubpageCopy {

    // MARK: 支付方式

    static var paymentTitle: String { L10n.text("me.page.payment.title") }
    static var paymentNoCard: String { L10n.text("me.page.payment.noCard") }
    /// 现金口径全站只有一句，复用首页的 `home.note.cashOnly`， 不在这里另写一份（两份迟早漂移成两种说法）。
    static var paymentCashNote: String { HomeCopy.paymentNote }

    // MARK: 通知

    static var notificationsTitle: String { L10n.text("me.page.notifications.title") }
    static var notificationsIntro: String { L10n.text("me.page.notifications.intro") }
    static var notificationsOrderUpdates: String { L10n.text("me.page.notifications.orderUpdates") }
    static var notificationsOrderUpdatesDetail: String { L10n.text("me.page.notifications.orderUpdates.detail") }
    static var notificationsMatchResults: String { L10n.text("me.page.notifications.matchResults") }
    static var notificationsMatchResultsDetail: String { L10n.text("me.page.notifications.matchResults.detail") }
    static var notificationsSystemNotices: String { L10n.text("me.page.notifications.systemNotices") }
    static var notificationsSystemNoticesDetail: String { L10n.text("me.page.notifications.systemNotices.detail") }

    // MARK: 帮助（FAQ）

    static var helpTitle: String { L10n.text("me.page.help.title") }

    /// 四组问答。`q` 是行标题，`a` 是展开后的答案。
    static let helpFaqs: [(question: String, answer: String)] = [
        (L10n.text("me.page.help.faq1.q"), L10n.text("me.page.help.faq1.a")),
        (L10n.text("me.page.help.faq2.q"), L10n.text("me.page.help.faq2.a")),
        (L10n.text("me.page.help.faq3.q"), L10n.text("me.page.help.faq3.a")),
        (L10n.text("me.page.help.faq4.q"), L10n.text("me.page.help.faq4.a")),
    ]

    // MARK: 隐私

    static var privacyTitle: String { L10n.text("me.page.privacy.title") }
    static var privacyCollectedTitle: String { L10n.text("me.page.privacy.collected.title") }
    static var privacyCollectedBody: String { L10n.text("me.page.privacy.collected.body") }
    static var privacyNotCollectedTitle: String { L10n.text("me.page.privacy.notCollected.title") }
    static var privacyNotCollectedBody: String { L10n.text("me.page.privacy.notCollected.body") }

    // MARK: 关于

    static var aboutTitle: String { L10n.text("me.page.about.title") }
    static var aboutNameLabel: String { L10n.text("me.page.about.name") }
    static var aboutPhoneLabel: String { L10n.text("me.page.about.phone") }
    static var aboutEmailLabel: String { L10n.text("me.page.about.email") }
    /// 版本号与现金说明复用「我的」页头既有口径，不另造。
    static var aboutVersion: String { MeCopy.version }
    static var aboutCashNote: String { MeCopy.noteCashOnly }
}

// MARK: - 账号只读资料（骨架展示数据，接真接口时替换）

/// 关于页要展示的账号只读三行 + 版本信息。
public struct AccountProfileSummary: Equatable, Sendable {

    public init(name: String, phoneNumber: String, email: String) {
        self.name = name
        self.phoneNumber = phoneNumber
        self.email = email
    }

    /// 姓名（只读）。无编辑入口 —— 契约里没有改资料接口（M-02 §2）。
    public let name: String
    /// 电话号码（只读），E.164 或本地格式均可。
    public let phoneNumber: String
    /// 邮箱（只读）。头像旁那行邮箱与身份卡共用同一来源。
    public let email: String

    /// 样例数据。与个人页身份卡同源（`Meng`/`meng@example.com`）， 接真接口时整组替换，不散改单行。
    public static let sample = AccountProfileSummary(
        name: "Meng",
        phoneNumber: "+60123456789",
        email: "meng@example.com"
    )
}

// MARK: - 1. 订单历史（复用现列表）

/// 「我的」→ 订单历史。
public struct OrderHistoryPage: View {

    @State private var section: OrdersListSection = .active

    public init() {}

    public var body: some View {
        AppScreen(
            title: MeCopy.rowOrderHistory,
            subtitle: OrdersListCopy.countSubtitle(
                OrdersListSampleData.orders(in: section).count
            )
        ) {
            OrdersListContent(
                section: section,
                orders: OrdersListSampleData.orders(in: section),
                onSelectSection: { section = $0 },
                onSelectOrder: { _ in }
            )
        }
    }
}

// MARK: - 2. 支付方式（只做现金说明）

/// 「我的」→ 支付方式。
public struct PaymentMethodPage: View {

    public init() {}

    public var body: some View {
        AppScreen(title: AccountSubpageCopy.paymentTitle) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                CardContainer {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        HStack(spacing: AppSpacing.md) {
                            Image(systemName: AppIcon.Field.money)
                                .font(AppFont.title)
                                .foregroundStyle(AppColor.primary)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                                Text(AccountSubpageCopy.paymentCashNote)
                                    .font(AppFont.body)
                                    .foregroundStyle(AppColor.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(AccountSubpageCopy.paymentNoCard)
                                    .font(AppFont.subheadline)
                                    .foregroundStyle(AppColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 3. 通知（开关本地存）

/// 「我的」→ 通知。
public struct NotificationsPage: View {

    @AppStorage("prefs.notifications.orderUpdates") private var orderUpdates = true
    @AppStorage("prefs.notifications.matchResults") private var matchResults = true
    @AppStorage("prefs.notifications.systemNotices") private var systemNotices = true

    public init() {}

    public var body: some View {
        AppScreen(title: AccountSubpageCopy.notificationsTitle) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                Text(AccountSubpageCopy.notificationsIntro)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                CardContainer {
                    VStack(alignment: .leading, spacing: 0) {
                        notificationRow(
                            label: AccountSubpageCopy.notificationsOrderUpdates,
                            detail: AccountSubpageCopy.notificationsOrderUpdatesDetail,
                            isOn: $orderUpdates
                        )
                        AppFormDivider()
                        notificationRow(
                            label: AccountSubpageCopy.notificationsMatchResults,
                            detail: AccountSubpageCopy.notificationsMatchResultsDetail,
                            isOn: $matchResults
                        )
                        AppFormDivider()
                        notificationRow(
                            label: AccountSubpageCopy.notificationsSystemNotices,
                            detail: AccountSubpageCopy.notificationsSystemNoticesDetail,
                            isOn: $systemNotices
                        )
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func notificationRow(label: String, detail: String, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            AppToggle(label: label, isOn: isOn)
            Text(detail)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label + ". " + detail)
    }
}

// MARK: - 4. 帮助（FAQ 展开）

/// 「我的」→ 帮助与支持。
public struct HelpPage: View {

    @State private var expandedIndex: Int?

    public init() {}

    public var body: some View {
        AppScreen(title: AccountSubpageCopy.helpTitle) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                CardContainer {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(AccountSubpageCopy.helpFaqs.enumerated()), id: \.offset) { index, faq in
                            faqRow(question: faq.question, answer: faq.answer, index: index)

                            if index < AccountSubpageCopy.helpFaqs.count - 1 {
                                AppFormDivider()
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func faqRow(question: String, answer: String, index: Int) -> some View {
        let isExpanded = expandedIndex == index

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    expandedIndex = isExpanded ? nil : index
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
                    Text(question)
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: AppIcon.Nav.forward)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "expanded" : "collapsed")

            if isExpanded {
                Text(answer)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .padding(.vertical, AppSpacing.md)
    }
}

// MARK: - 5. 隐私（只读文本）

/// 「我的」→ 隐私。
public struct PrivacyPage: View {

    public init() {}

    public var body: some View {
        AppScreen(title: AccountSubpageCopy.privacyTitle) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                privacySection(
                    title: AccountSubpageCopy.privacyCollectedTitle,
                    body: AccountSubpageCopy.privacyCollectedBody
                )
                privacySection(
                    title: AccountSubpageCopy.privacyNotCollectedTitle,
                    body: AccountSubpageCopy.privacyNotCollectedBody
                )

                Spacer(minLength: 0)
            }
        }
    }

    private func privacySection(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            SectionHeader(title)

            CardContainer {
                Text(body)
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - 6. 关于（只读三行 + 版本 + 现金说明）

/// 「我的」→ 关于 Onway。
public struct AboutPage: View {

    private let profile: AccountProfileSummary

    public init(profile: AccountProfileSummary = .sample) {
        self.profile = profile
    }

    public var body: some View {
        AppScreen(title: AccountSubpageCopy.aboutTitle) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                CardContainer {
                    VStack(alignment: .leading, spacing: 0) {
                        readOnlyRow(
                            label: AccountSubpageCopy.aboutNameLabel,
                            value: profile.name
                        )
                        AppFormDivider()
                        readOnlyRow(
                            label: AccountSubpageCopy.aboutPhoneLabel,
                            value: profile.phoneNumber
                        )
                        AppFormDivider()
                        readOnlyRow(
                            label: AccountSubpageCopy.aboutEmailLabel,
                            value: profile.email
                        )
                    }
                }

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(AccountSubpageCopy.aboutCashNote)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(AccountSubpageCopy.aboutVersion)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func readOnlyRow(label: String, value: String) -> some View {
        AppFormRow(icon: AppIcon.Field.person, label: label) {
            Text(value)
                .font(AppFont.body)
                .foregroundStyle(AppColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
