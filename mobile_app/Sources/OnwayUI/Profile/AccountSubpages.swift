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

// MARK: - 「我的」子页共用玻璃外壳（T867）

/// 「我的」六个子页的玻璃壳：`AppGlassCanvas` 画布 + `ScrollView` + `AppGlassPageHeader`（返回圆钮 → `dismiss()`）。…
struct AccountGlassScreen<Content: View>: View {

    private let title: String
    private let subtitle: String?
    private let content: Content

    @Environment(\.dismiss) private var dismiss

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: title,
                        subtitle: subtitle,
                        backLabel: L10n.text("map.picker.back"),
                    )
                    content
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
        }
        // T1011（用户指令）：不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，不自绘圆钮。
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        // T918：推入页收起 MainTabView 的悬浮玻璃 TabBar（AppTabBarHiddenKey 偏好；T747 口径）。
        // 返回根页后本页出栈 → 偏好消失，根页浮条自动恢复（根页 ProfileView 不挂这个）。
        .modifier(HidesTabBarOnPush())
    }
}

// MARK: - 1. 订单历史（复用现列表）

/// 「我的」→ 订单历史。
public struct OrderHistoryPage: View {

    @State private var section: OrdersListSection = .active
    /// T918：点订单卡 → 进该单详情（push 到「我的」栈；返回后 `section` 状态仍在 → 留在原分段）。
    @State private var selectedOrderId: String?

    public init() {}

    public var body: some View {
        AccountGlassScreen(
            title: MeCopy.rowOrderHistory,
            subtitle: OrdersListCopy.countSubtitle(
                OrdersListSampleData.orders(in: section).count
            ),
            content: {
                OrdersListContent(
                    section: section,
                    orders: OrdersListSampleData.orders(in: section),
                    onSelectSection: { section = $0 },
                    // T918：原为空实现导致订单卡是死按钮 → 现在 push 该订单详情。
                    onSelectOrder: { selectedOrderId = $0 }
                )
            }
        )
        .navigationDestination(item: $selectedOrderId) { orderId in
            // 复用订单详情页（自带玻璃页头/返回圆钮 → dismiss 回到本子页）。
            // HidesTabBarOnPush：详情页也继续收起浮条；返回本子页仍收起（本子页自己也有偏好）。
            OrderDetailView(detail: OrderDetailSampleData.detail(for: orderId))
                .modifier(HidesTabBarOnPush())
        }
    }
}

// MARK: - 2. 支付方式（只做现金说明）

/// 「我的」→ 支付方式。
public struct PaymentMethodPage: View {

    public init() {}

    public var body: some View {
        AccountGlassScreen(title: AccountSubpageCopy.paymentTitle, content: { PaymentMethodContent() })
    }
}

/// 支付方式内容层（玻璃卡 + 现金口径）。
struct PaymentMethodContent: View {

    var body: some View {
        CardContainer(glass: .glass) {
            HStack(spacing: AppSpacing.md) {
                AppGlyphView(.money, size: 20, weight: .medium)
                    .foregroundStyle(AppGlassColor.teal)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(AccountSubpageCopy.paymentCashNote)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(AccountSubpageCopy.paymentNoCard)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 3. 通知（开关本地存）

/// 「我的」→ 通知。
public struct NotificationsPage: View {

    public init() {}

    public var body: some View {
        AccountGlassScreen(title: AccountSubpageCopy.notificationsTitle, content: { NotificationsContent() })
    }
}

/// 通知设置内容层：玻璃卡里的三个玻璃开关（`AppToggle(glass: true)`）。
struct NotificationsContent: View {

    @AppStorage("prefs.notifications.orderUpdates") private var orderUpdates = true
    @AppStorage("prefs.notifications.matchResults") private var matchResults = true
    @AppStorage("prefs.notifications.systemNotices") private var systemNotices = true

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            Text(AccountSubpageCopy.notificationsIntro)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)

            CardContainer(glass: .glass) {
                VStack(alignment: .leading, spacing: 0) {
                    notificationRow(
                        label: AccountSubpageCopy.notificationsOrderUpdates,
                        detail: AccountSubpageCopy.notificationsOrderUpdatesDetail,
                        isOn: $orderUpdates
                    )
                    AppFormDivider(glass: true)
                    notificationRow(
                        label: AccountSubpageCopy.notificationsMatchResults,
                        detail: AccountSubpageCopy.notificationsMatchResultsDetail,
                        isOn: $matchResults
                    )
                    AppFormDivider(glass: true)
                    notificationRow(
                        label: AccountSubpageCopy.notificationsSystemNotices,
                        detail: AccountSubpageCopy.notificationsSystemNoticesDetail,
                        isOn: $systemNotices
                    )
                }
            }
        }
    }

    private func notificationRow(label: String, detail: String, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            AppToggle(label: label, isOn: isOn, glass: true)
            Text(detail)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label + ". " + detail)
    }
}

// MARK: - 4. 帮助（FAQ 展开）

/// 「我的」→ 帮助与支持。
public struct HelpPage: View {

    public init() {}

    public var body: some View {
        AccountGlassScreen(title: AccountSubpageCopy.helpTitle, content: { HelpContent() })
    }
}

/// 帮助内容层：玻璃卡里的 FAQ 手风琴（问题行用 `AppPlainButton`，不再用页面层裸 `Button`）。
struct HelpContent: View {

    @State private var expandedIndex: Int?

    var body: some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(AccountSubpageCopy.helpFaqs.enumerated()), id: \.offset) { index, faq in
                    faqRow(question: faq.question, answer: faq.answer, index: index)

                    if index < AccountSubpageCopy.helpFaqs.count - 1 {
                        AppFormDivider(glass: true)
                    }
                }
            }
        }
    }

    private func faqRow(question: String, answer: String, index: Int) -> some View {
        let isExpanded = expandedIndex == index

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            AppPlainButton(action: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    expandedIndex = isExpanded ? nil : index
                }
            }) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
                    Text(question)
                        .appGlassType(.t17)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    AppGlyphView(.forward, size: 13, weight: .semibold)
                        .foregroundStyle(AppGlassColor.ink2)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .accessibilityValue(isExpanded ? "expanded" : "collapsed")

            if isExpanded {
                Text(answer)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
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
        AccountGlassScreen(title: AccountSubpageCopy.privacyTitle, content: { PrivacyContent() })
    }
}

/// 隐私内容层：两个「分组标题 + 玻璃卡正文」区块。
struct PrivacyContent: View {

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            privacySection(
                title: AccountSubpageCopy.privacyCollectedTitle,
                body: AccountSubpageCopy.privacyCollectedBody
            )
            privacySection(
                title: AccountSubpageCopy.privacyNotCollectedTitle,
                body: AccountSubpageCopy.privacyNotCollectedBody
            )
        }
    }

    private func privacySection(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            SectionHeader(title, glass: true)

            CardContainer(glass: .glass) {
                Text(body)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink)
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
        AccountGlassScreen(
            title: AccountSubpageCopy.aboutTitle,
            content: { AboutContent(profile: profile) }
        )
    }
}

/// 关于页内容层：玻璃卡三行只读资料（`AppFormRow(glass: true)`）+ 页脚说明。
struct AboutContent: View {

    let profile: AccountProfileSummary

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            CardContainer(glass: .glass) {
                VStack(alignment: .leading, spacing: 0) {
                    readOnlyRow(
                        label: AccountSubpageCopy.aboutNameLabel,
                        value: profile.name
                    )
                    AppFormDivider(glass: true)
                    readOnlyRow(
                        label: AccountSubpageCopy.aboutPhoneLabel,
                        value: profile.phoneNumber
                    )
                    AppFormDivider(glass: true)
                    readOnlyRow(
                        label: AccountSubpageCopy.aboutEmailLabel,
                        value: profile.email
                    )
                }
            }

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(AccountSubpageCopy.aboutCashNote)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(AccountSubpageCopy.aboutVersion)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
            }
        }
    }

    private func readOnlyRow(label: String, value: String) -> some View {
        AppFormRow(icon: AppIcon.Field.person, label: label, glass: true) {
            Text(value)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
