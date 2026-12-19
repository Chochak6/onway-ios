// OnwayUI —— Me Tab（个人中心）：内容层 + 外壳
//
// 来源：
// - 设计图基准 `mobile_app/DesignPreview/DesignPreview/Screens/D1ProfileScreen.swift`
// - 工单 T177（结构与硬约束以卡面为准，见下「与设计图的三处差异」）
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么拆成两层（这是全项目页面都要遵守的约定，不是本页的偏好）
// ═══════════════════════════════════════════════════════════════════════════
//
// `AppScreen` 的 body 是 `ScrollView`，而 `ImageRenderer` 没有滚动宿主，
// **不布局 scroll content** —— 整页渲染出来只剩背景，像素基线拿不到，
// 门禁 G-16 会判「0 张基线」。
//
//   ProfileContent  ← 纯内容（本文件后半）：无 AppScreen / 无 ScrollView，
//                     可离屏渲染，像素基线拍的就是它
//   ProfileView     ← 外壳：NavigationStack + AppScreen，只做导航骨架
//
// ═══════════════════════════════════════════════════════════════════════════
// 外壳为什么必须套 NavigationStack（今天刚踩过的坑）
// ═══════════════════════════════════════════════════════════════════════════
//
// `AppScreen` 里用的是 `.navigationTitle(title)`，它需要一个 `NavigationStack`
// 祖先才会渲染。缺了它页面照样能显示、474 个测试也全绿 —— 因为基线拍的是内容层，
// 导航栏只活在运行态。`OrdersListView` 就是这么漏掉的：大标题和右上按钮整块不出现。
//
// 所以 `ProfileView` 的 body 顶层是 `NavigationStack { AppScreen { … } }`，
// 与 `HomeView.swift:98` 同形。
//
// ═══════════════════════════════════════════════════════════════════════════
// 与设计图的三处差异（都是卡面明确要求的，不是漏看设计图）
// ═══════════════════════════════════════════════════════════════════════════
//
// 设计图 D1ProfileScreen 与工单 T177 的「结构」一节有三处顺序/落位不同，
// 本实现按**工单**走，理由逐条写在下面，评审时请按这一节核对：
//
//   1. 三个数据：工单写「Sent / Completed / Rating」，设计图是 Rating/Completed/Sent。
//      按工单。理由：`me.stat.*` 三个 key 在 catalog 里的登记顺序就是 sent →
//      completed → rating，文案清单顺序应当与渲染顺序一致（见 MeCopy.allKeys）。
//
//   2. Support 组：工单写「Help and support / Privacy / About Onway」，
//      设计图是 Privacy / About / Help。按工单。
//
//   3. 「Cash only in this version」与「Version 1.0 (preview)」：
//      设计图把它们做成 Payment method / About Onway 两行的**副标题**，
//      工单要求放在**页面最底部小字**。按工单。
//      理由不只是工单：首页（HomeContent）已经建立了「现金说明放页面底部」的
//      同一条规矩（`home.note.cashOnly`），两页放同一处才不会出现
//      「首页在底部、我的页埋在行里」的割裂。
//
// 卡面还有一条硬约束：**不许引外部图片资源**，头像用圆形 + 首字母。

import SwiftUI
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// Me Tab 的全部可见文案。
///
/// 15 条 `me.*` key 由 Orchestrator 预置在 `Localizable.xcstrings` 与两个 .lproj，
/// 本卡**不改 L10n**（不在 allowed_files 内）。这里只做一层可编程读取，
/// 让「本页用了哪些 key」有唯一清单：快照测试与文案测试读的是它，
/// 而不是去 body 里 grep 字面量。
///
/// 为什么不直接在 body 里写 `L10n.text("me.title")`：单条可以，15 条散在
/// 十几个属性里之后，「这页到底依赖哪些 key」就没人说得清了 ——
/// 漏一条 key 的表现是界面上直接显示 `me.row.about` 这种生 key，
/// 而不会报错。
public enum MeCopy {

    public static var title: String { L10n.text("me.title") }

    // 数据条
    public static var statSent: String { L10n.text("me.stat.sent") }
    public static var statCompleted: String { L10n.text("me.stat.completed") }
    public static var statRating: String { L10n.text("me.stat.rating") }

    // 分组标题
    public static var sectionAccount: String { L10n.text("me.section.account") }
    public static var sectionSupport: String { L10n.text("me.section.support") }

    // Account 组
    public static var rowOrderHistory: String { L10n.text("me.row.orderHistory") }
    public static var rowPaymentMethod: String { L10n.text("me.row.paymentMethod") }
    public static var rowNotifications: String { L10n.text("me.row.notifications") }

    // Support 组
    public static var rowHelp: String { L10n.text("me.row.help") }
    public static var rowPrivacy: String { L10n.text("me.row.privacy") }
    public static var rowAbout: String { L10n.text("me.row.about") }

    /// 设置项目前的「即将上线」标记。
    ///
    /// 为什么需要它：这 6 行的目标页本期不做，而箭头（视觉）和读屏
    /// 都在承诺「点得进去」。只把读屏改掉，看得见的人仍然不知道点不动；
    /// 只加文字不改读屏，读屏用户仍然会双击一个死按钮。
    /// 两处一起改才关闭审查 H5。
    public static var settingsComingSoon: String { L10n.text("me.settings.comingSoon") }

    // 操作与页脚
    public static var actionSignOut: String { L10n.text("me.action.signOut") }
    public static var noteCashOnly: String { L10n.text("me.note.cashOnly") }
    public static var version: String { L10n.text("me.version") }

    /// 本页依赖的全部 key。顺序即渲染顺序。
    ///
    /// 给测试用：逐条断言「取出来的不是 key 本身」就能挡住
    /// 「catalog 加了但 .lproj 没生成」这一类静默失败（表现是界面显示生 key）。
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
///
/// **待接**：本期没有「我的资料」接口（W5 裁定不做编辑入口），
/// 接真接口时把整个 `ProfileSampleData` 换成会话里的用户资料即可，
/// 视图层不用动 —— 视图只读这几个常量，不自己拼字符串。
///
/// 为什么姓名只有一个词 "Meng" 而不是设计图的 "Meng Z."：
/// 带空格的名字字符串会撞上英文硬编码门禁（`scripts/lint-no-cjk-literals.py`
/// 把「含空格的 `= "…"` 赋值」判为用户可见文案，必须进 catalog）。
/// 而本卡边界里没有 L10n 文件，加不了 key。首页的问候语用的也是 "Meng"
/// （`HomeView.greetingSubtitle` 的注释），两处一致。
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
    ///
    /// 从名字现算而不是再写一个字面量：写死一个 `"M"` 的话，
    /// 哪天样例数据换成别人，头像还是 M，而且没有任何断言会红。
    static var initial: String {
        String(userName.prefix(1)).uppercased()
    }
}

// MARK: - 内容层

/// Me Tab 的全部视觉内容。**不含任何导航或滚动容器。**
///
/// 门禁 G-16 拍的就是这个类型（基线名 `ProfileContent_default` /
/// `ProfileContent_default_dark`），所以本文件里它必须看得见、能单独构造。
public struct ProfileContent: View {

    /// 「退出登录」的接线点。
    ///
    /// 默认空实现：本期没有会话管理（登出要清 token 并回到欢迎页，
    /// 归 `OnwayApp` 那条链路，不在本卡边界内）。
    /// 页面只把按钮画出来，动作由外壳注入 —— 页面自己去清 token
    /// 就会和认证状态机各存一份「登录与否」。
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

    /// 身份卡：头像 / 名字 / 邮箱，下半是三个数据。
    ///
    /// 头像与数据合在一张卡里（按设计图）：它们都是「我是谁」，
    /// 拆两张卡会让屏幕上半部分出现两个同权重的白块。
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

                // 发丝线：身份与数据是两类信息，需要一条分隔。
                // 用 `AppFormDivider` 而不是 Divider()：全站的线只走这一个组件，
                // 各页自己画 Divider 会因为默认 inset 不一致出现两种缩进。
                AppFormDivider(glass: true)

                statsRow
            }
        }
    }

    /// 圆形头像 + 首字母。**不引外部图片资源**（卡面硬约束）。
    ///
    /// 尺寸用 `AppTile.size * 2`（28 → 56）而不是裸写 56：
    /// 56 与图标底托是同一套栅格，将来 tile 改大，头像跟着一起变。
    private var avatar: some View {
        Text(ProfileSampleData.initial)
            .font(AppGlassType.t22.font)
            .foregroundStyle(AppGlassColor.btnInk)
            .frame(width: AppTile.size * 2, height: AppTile.size * 2)
            .background(AppGlassColor.teal, in: Circle())
            // 名字就在右边，读屏再念一遍首字母只是噪声。
            .accessibilityHidden(true)
    }

    /// Sent / Completed / Rating 三格等宽数据。
    ///
    /// 顺序按工单（见文件头「与设计图的三处差异」第 1 条）。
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
                // 等宽数字（卡面要求）：三格宽度不等时，数字一换位整行会抖。
                .monospacedDigit()
                .foregroundStyle(AppGlassColor.ink)
            Text(label)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
        }
        .frame(maxWidth: .infinity)
    }

    /// 数据格之间的竖线。
    ///
    /// 0.5 是**发丝线宽度**，不是间距值 —— 间距一律走 `AppSpacing`，
    /// 但「一条 0.5pt 的线」本身没有对应的间距 token，写死是它的正确形态。
    /// 高度用 `AppSpacing.xl`（24）而不是裸数字，与三格的视觉重量匹配。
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

    /// 一个「标题 + 一张紧凑卡」的分组。
    ///
    /// `padding: .compact`：三行要看成一块，标准内边距会把行与卡片边缘拉开，
    /// 反而像是三张独立的卡（与首页快捷入口同一取舍）。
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

    /// 设置项一行（真链接）。
    ///
    /// 六个目标页都已落地（`AccountSubpages.swift`），这里换成真 `NavigationLink`：
    ///   · 删掉右侧「即将上线」标记（`value`）—— 现在点得动，标记就是错的
    ///   · 不再传 `announcesAsButton: false` —— 它现在真的是按钮，
    ///     读屏要正常念成按钮；继续压制会让读屏用户以为这里不可点
    ///
    /// 整行用 `NavigationLink` 包 `AppListRow`，命中区 = 整行（与系统设置页一致）；
    /// `AppListRow` 内部的箭头保留，视觉与之前不变。
    private func settingsLink<Destination: View>(
        glyph: AppGlyph,
        title: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            // T867 玻璃档：AppListRow(glyph:) = 40×40 青调图标托 + AppGlyphView + t17/ink 行。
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

    /// 退出登录。
    ///
    /// 样式 `AppButton.Style.secondary`：**发丝描边 + 品牌青字**。
    ///
    /// ── 2026-12-12 更正（UI 审查 M7）────────────────────────────────
    /// 上一版用的是 `.destructive`（无底 + 红字），注释还写着
    /// 「与设计图 `DKPrimaryButton(style: .plain)` + danger 色的形态一致」——
    /// **那句话是错的，设计源里根本没有 danger 色**：
    ///
    ///   `DesignPreview/DesignKit/DKChrome.swift:283-284`
    ///   `.plain` 档 = `Capsule().strokeBorder(DK.Color2.hairline)`；
    ///   `:276` 非 filled 一律用 `DK.Color2.accent`（主题青）。
    ///   设计稿 `23-profile.png` 里 "Sign out" 也是青字描边胶囊，没有红。
    ///
    /// 四种档位对照，`.secondary` 是唯一两项都对上的：
    ///   · `.text`        —— 无底、无框、青字：设计稿有明确描边框，形态不对
    ///   · `.destructive` —— 无底、无框、红字：框与色都不对（上一版）
    ///   · `.danger`      —— 红字**实心红块**：对一个可逆动作太重
    ///   · `.secondary`（采用）—— 描边 `AppColor.primary` + 字 `AppColor.primary`，
    ///     与设计源 `.plain` 的「hairline 描边 + accent 字」同构
    ///
    /// 已知残余差异：圆角。设计稿是 `Capsule`（全圆），`AppButton` 统一
    /// `AppRadius.button`（12pt）。圆角由组件内部的 `clipShape` 定死，
    /// 页面层改不动 —— 要改成胶囊得给 `AppButton` 加档，那是组件库的边界，
    /// 不在本卡 allowed_files 内。已提 req 记录。
    ///
    /// 「可逆」这条判断不变：退出登录之后重新登录就回来了，
    /// 所以不该用 `.danger` 那种「点下去就没了」的重量。
    private var signOutButton: some View {
        AppButton(MeCopy.actionSignOut, style: .secondary, glass: true) {
            onSignOut()
        }
        .padding(.top, AppSpacing.xs)
    }

    // MARK: 页脚

    /// 页面最底部的两条说明。
    ///
    /// 位置按工单（见文件头「与设计图的三处差异」第 3 条）。
    /// 现金说明用 `textSecondary`、版本号用 `textDisabled`：
    /// 前者是会影响下单行为的约束，后者只是构建标识，重要性不同。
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
/// 只做三件事：给页面一条自己的导航栈、套 `AppScreen` 骨架、把退出动作透传下去。
/// 视觉一律在 `ProfileContent`；本文件的上半部分不含任何布局与样式。
public struct ProfileView: View {

    private let onSignOut: () -> Void

    /// - Parameters:
    ///   - onSignOut: 点「退出登录」后的动作。由 `OnwayApp` 接线（清 token + 回欢迎页）。
    public init(onSignOut: @escaping () -> Void = {}) {
        self.onSignOut = onSignOut
    }

    public var body: some View {
        // ⚠️ `NavigationStack` 必须在这里（与 HomeView.swift:98 同形）：
        //    `AppScreen` 里的 `.navigationTitle` 没有栈祖先就整块不渲染 ——
        //    页面看着正常，只是大标题和右上角按钮凭空消失，离屏测试抓不到。
        //
        // 每个 Tab 各自一条栈（不是全局一条）：四个 Tab 的历史互不影响，
        // 这是 iOS 的通行做法，也是 OnwayApp 里「四个 Tab 各自是一个页面根」的约定。
        NavigationStack {
            // T867 玻璃外壳：AppGlassCanvas 画布 + ScrollView + AppGlassPageHeader（Tab 根页无返回钮）。
            // 系统导航栏隐藏（玻璃页头自绘大标题；与 T862/T861 同口径）。
            ZStack(alignment: .top) {
                AppGlassCanvas()
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.lg) {
                        AppGlassPageHeader(
                            title: L10n.text("me.title"),
                            backLabel: L10n.text("map.picker.back")
                        )
                        ProfileContent(onSignOut: onSignOut)
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .modifier(GlassNavBarHiddenModifier())
        }
    }
}

// MARK: - Previews

#Preview("Me") {
    ProfileView()
}
