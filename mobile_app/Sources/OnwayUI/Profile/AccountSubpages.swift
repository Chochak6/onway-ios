// OnwayUI —— 「我的」页六个子页（订单历史 / 支付方式 / 通知 / 帮助 / 隐私 / 关于）
//
// ═══════════════════════════════════════════════════════════════════════════
// 本文件做什么
// ═══════════════════════════════════════════════════════════════════════════
// 「我的」页六行原来是「即将上线」的死行（点了没反应）。本页把六行全部接成
// 真的可进可退的子页，且每一页的落点都复用既有组件/既有口径，不新造列表：
//
//   1. 订单历史   —— 复用 `OrdersListContent`（含双视角分段），不另造列表
//   2. 支付方式   —— 只做现金说明（线下现金到付，无卡、无钱包、无入口）
//   3. 通知       —— 开关列表（`AppToggle`），只存本地，本期无推送通道
//   4. 帮助       —— FAQ 行列表，点行展开问答，无新接口
//   5. 隐私       —— 只读文本（收集什么 / 不收集什么，按 M-02 契约）
//   6. 关于       —— 版本号 + 现金说明 + 账号只读三行（姓名/电话/邮箱，无编辑入口）
//
// ─────────────────────────────────────────────────────────────────
// 为什么在 `ProfileView` 外单独一个文件
// ─────────────────────────────────────────────────────────────────
// 六页加起来近 500 行，塞进已 460 行的 `ProfileView.swift` 会让它超千行、
// 且每次改六页里的任何一页都要打开整文件。本文件只放子页，
// `ProfileView` 只负责六行的导航接线（`NavigationLink`）。
//
// ─────────────────────────────────────────────────────────────────
// 导航形态：只用内容层，不自带栈
// ─────────────────────────────────────────────────────────────────
// 六页是被「我的」Tab 的 `NavigationStack` push 进来的子页。
// T867 玻璃重设计：本文件所有页面都用 `AccountGlassScreen`（AppGlassCanvas +
// ScrollView + AppGlassPageHeader）套内容层，**不自带 `NavigationStack`** ——
// 再套一层内层栈就是两个返回键（与 T180 / #132 同一类缺陷，本项目踩过两次）。
//
// ─────────────────────────────────────────────────────────────────
// 文案：全部走 L10n，集中在 `AccountSubpageCopy`
// ─────────────────────────────────────────────────────────────────
// 六页正文全部经 `L10n.text("me.page.<页>.<名>")`，与 `MeCopy` 同一取舍：
// 视图里只引用枚举成员，改词只改一处。现金说明复用首页口径
// `home.note.cashOnly`（「全站现金口径只有一句」），不在此另造第二句。

// T453 运行验收证据见 PR 正文（Privacy 真机截图已存 evidence/T453）。
import SwiftUI
import OnwayUIKit

// MARK: - 文案（单一来源）

/// 六个子页的全部可见文案。
///
/// 与 `MeCopy` 同一取舍：集中一处，视图只引用成员。
/// 全部走 `L10n.text(...)`，不留英文字面量（门禁会拦）。
enum AccountSubpageCopy {

    // MARK: 支付方式

    static var paymentTitle: String { L10n.text("me.page.payment.title") }
    static var paymentNoCard: String { L10n.text("me.page.payment.noCard") }
    /// 现金口径全站只有一句，复用首页的 `home.note.cashOnly`，
    /// 不在这里另写一份（两份迟早漂移成两种说法）。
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
///
/// **这是骨架阶段的展示数据**，与 `MeCopy` 里的样例账号（Meng 等）同一批来源，
/// 接真接口（`GET /me` 之类）时由 ViewModel 注入。本卡不发网络请求
/// （后端未接，与订单历史样例数据的取舍一致）。
///
/// 为什么不在这里放默认真值以外的占位：关于页的职责是「让用户核对自己是谁」
/// （M-02-02）。空值会让这一页看起来像坏了；样例值则如实标明「这是样例」。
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

    /// 样例数据。与个人页身份卡同源（`Meng`/`meng@example.com`），
    /// 接真接口时整组替换，不散改单行。
    public static let sample = AccountProfileSummary(
        name: "Meng",
        phoneNumber: "+60123456789",
        email: "meng@example.com"
    )
}

// MARK: - 「我的」子页共用玻璃外壳（T867）

/// 「我的」六个子页的玻璃壳：`AppGlassCanvas` 画布 + `ScrollView` +
/// `AppGlassPageHeader`（返回圆钮 → `dismiss()`）。**不自带 `NavigationStack`**：
/// 六页都被「我的」Tab 的栈 push 进来（栈在 `ProfileView`）。
///
/// 系统导航栏由 `GlassNavBarHiddenModifier`（T862，见 Send/MatchesView.swift）隐藏，
/// 避免系统返回键/大标题与自绘玻璃页头叠成两份。
///
/// 类型名以 `GlassScreen` 结尾：G-16 的 `is_glass_shell_view`（T889）按结构认
/// 「页面 body 只包一个 `*GlassScreen` 壳 + 委托真实 Content」为外壳（免像素基线）；
/// 视觉由各自 `*Content` 与真机/模拟器截图看守。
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
                        onBack: { dismiss() }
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
        .modifier(GlassNavBarHiddenModifier())
    }
}

// MARK: - 1. 订单历史（复用现列表）

/// 「我的」→ 订单历史。
///
/// **复用 `OrdersListContent`**（含 Active/Completed 分段），不另造列表：
/// 两处列表同源才能保证「首页 See all」与「订单历史」看到的是同一批订单、
/// 同一种卡片。数据走 `OrdersListSampleData`（接真接口时换
/// `GET /orders/mine` 的结果，本页结构不动）。
///
/// 分段状态留在本页（`@State`），切分段只换数据、不换页。
public struct OrderHistoryPage: View {

    @State private var section: OrdersListSection = .active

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
                    // 本期无订单详情页：空回调比假提示诚实（与 B2/C2 一致）。
                    onSelectOrder: { _ in }
                )
            }
        )
    }
}

// MARK: - 2. 支付方式（只做现金说明）

/// 「我的」→ 支付方式。
///
/// **只做现金说明，没有在线支付**（PRODUCT §5.1 硬边界：无钱包、无银行卡、
/// 不接支付网关，全程线下现金）。本页不放任何卡号输入、不放付款按钮——
/// 出现任何「付款」语义都会让用户以为 App 会代收货款。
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
///
/// **本期无推送通道**：开关只存本地（`@AppStorage`），不发网络请求、
/// 不注册远程通知。这一页头就把这句话写明（`notificationsIntro`）——
/// 否则用户会以为拨了开关就能收到推送。
///
/// 开关状态用 `@AppStorage` 而不是 `@State`：关页再进、杀 App 重启，
/// 用户的偏好必须还在。存的只是布尔值，无敏感数据，不需要进 Keychain。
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
                    // T698：三行各加副标题（T696 第二稿定版）。页内 VStack 组合
                    // AppToggle + 副标题小字，不动 AppToggle 签名；开关关时
                    // 副标题仍显（说明它关了什么），不靠颜色区分开关状态。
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

    /// 一行通知开关 + 副标题（T698）：副标题在开关行下方，整行无障碍读整句。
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
///
/// FAQ 行列表，点行展开答案（手风琴）。内容按产品问答（下单/接单/付款/取消），
/// 无新接口。展开状态用单个 `expandedIndex` 管理：同时只展开一行，
/// 避免四行全开把这一屏撑出首屏。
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

    /// 一行 FAQ：问题行可点展开，答案在下方就地展开（不跳页）。
    private func faqRow(question: String, answer: String, index: Int) -> some View {
        let isExpanded = expandedIndex == index

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            // T867：裸 Button → `AppPlainButton`（UIKit 原语，G-14 页面层不再有裸控件）。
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
                        // 箭头随展开状态转 90°，与订单行/地址行的展开约定一致。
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
///
/// 只读文本，分两块：**收集什么**与**不收集什么**（按 M-02 契约）。
/// 不收集那块与 PRODUCTS §5.1 的四条硬边界对齐（无在线支付→不收集卡信息；
/// 无实时追踪→不收集实时位置流）。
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

    /// 一个「标题 + 正文」区块，与个人页分组同一形态。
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
///
/// 按 M-02-02：姓名 / 电话 / 邮箱三行**只读展示，无编辑入口、无右侧箭头**
/// （契约里没有改资料接口，画箭头会变成点不动的假入口）。
/// 底部带版本号与现金说明，与「我的」页页脚同一口径。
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

    /// 只读资料行：标签在左、值靠左紧跟其后（无箭头、无动作）。
    ///
    /// 与 B4 复核页 / 地址只读行同一形态（图标省略，只留标签与值）——
    /// 但这里**不加图标**：三行同类信息，图标无区分价值，
    /// 清单式排版与 M-02 的「三行只读」描述一致。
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
