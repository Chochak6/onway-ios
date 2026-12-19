// OnwayUI —— B6 候选人详情（M-08 的展开视图，`/send/requests/:id/matches/:candidateId`）
//
// 来源：
// - docs/design/glass-shots-v2/10-candidate.png（渲染效果，肉眼验收基准）
// - mobile_app/DesignPreview/DesignPreview/Screens/B6CandidateDetailScreen.swift（基准源码）
// - docs/product/MODULES/M-08-*.md / MatchResult.swift（类型）
//
// ─────────────────────────────────────────────────────────────────────────
// 这一页回答什么
// ─────────────────────────────────────────────────────────────────────────
//
// B5 列表里写着「96% match」，用户会问「凭什么 96%」。本页把匹配分拆开给他看，
// 让他判断值不值得点 Request —— 不是让他确认订单（分配权不在寄件方，IA §5.2）。
// 所以底部只有一个 `Request this carrier`，没有 Confirm / Pay。
//
// ─────────────────────────────────────────────────────────────────────────
// ⚠ 本页最容易做错的一件事：把「恒为 0 的分项」画成真实分数
// ─────────────────────────────────────────────────────────────────────────
//
// `MatchScoreBreakdown` 的三个加权项（routeSimilarity / capacityMatch /
// timeCompatibility）当前**恒为 0** —— 服务端还没按 §7.6 返回，等后端补齐。
//
// 如果把它们当真实分数画出来，用户看到的是「路线 0 分 / 容量 0 分 / 时间 0 分」，
// 会得出「这位承运方完全不匹配」的结论 —— 而真实情况是「我们还没拿到这几个数」。
// 把「数据缺失」显示成「业务结论为零」，是本项目反复强调要避免的那类错误
// （与 EmptyStateView 里 noMatch / routeFailure 必须分开是同一条）。
//
// 所以：三项全为 0 时判为**数据缺失**，三条分项百分比一律不显示，
// 只保留头部那个服务端给的总分（`matchPercent`）。判定收在
// `CandidateDetailContent.isBreakdownMissing(_:)` 里，是可以单独断言的纯函数。
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么有些行不渲染：缺的是文案 key，不是刻意的简化
// ─────────────────────────────────────────────────────────────────────────
//
// 设计图还有 To / Length / Load / Volume / 评分与行程数 / 两处绿字结论。
// 这些行对应的数据**既不在 `MatchCandidate` 里，也没有预置 L10n key**
// （本卡边界不含 L10n 文件，不允许新增文案）。
//
// 硬要求「可选字段缺失时隐藏该行，不要显示占位或 0」在这里正好适用：
// 拿不到就整行不画，而不是画一个空值或 `--` 让人以为「值是空的」。
// 已按团队规矩上报缺 key，不在本文件里硬编码替代文案。
//
// 本文件**不得**出现：裸 Button / TextField、Color(...) / Font.system(size:)、
// 裸数值间距、写死的用户可见文案。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// B6 全部可见文案。全部走 L10n 真源，本文件不写字面量。
///
/// 为什么集中一处：与 `SendParcelCopy` / `CarryRouteCopy` 同一取舍 ——
/// 测试可以对着这张清单断言「一条都没漏」，不用渲染。
public enum CandidateDetailCopy {

    // MARK: 卡片标题

    /// `Route`
    public static var routeTitle: String { L10n.text("matches.detail.title") }
    /// `Time window`
    public static var timeWindowTitle: String { L10n.text("matches.detail.timeWindow") }
    /// `Vehicle capacity`
    public static var capacityTitle: String { L10n.text("matches.detail.capacity") }

    // MARK: 行标签

    /// `From`
    public static var fromLabel: String { L10n.text("matches.detail.from") }
    /// `Trip distance`
    public static var tripDistanceLabel: String { L10n.text("matches.detail.tripDistance") }
    /// `Extra detour`
    public static var extraDetourLabel: String { L10n.text("matches.detail.extraDetour") }
    /// `Your window`
    public static var yourWindowLabel: String { L10n.text("matches.detail.yourWindow") }
    /// `Carrier's run`
    public static var carrierRunLabel: String { L10n.text("matches.detail.carrierRun") }
    /// `Vehicle`
    public static var vehicleLabel: String { L10n.text("matches.detail.vehicle") }

    // MARK: 头部徽章

    /// `96% match`。
    ///
    /// 用 catalog 里既有的 `matches.label.match`（`%@%% match` / `匹配度 %@%%`），
    /// 不自己拼百分号：百分号在中文与英文里的位置不同，拼在代码里等于替产品
    /// 决定了一种语言的写法。
    ///
    /// ⚠️ 参数必须传 `String` 而不是 `Int`：这两个 key 的格式串是 `%@`（对象），
    /// `String(format:)` 收到 `Int` 会按对象指针解释，**直接崩溃**。
    /// 不是「显示成乱码」而是 `signal 11` —— 本卡第一次跑测试就是这么崩的。
    public static func matchBadge(percent: Int) -> String {
        L10n.text("matches.label.match", [String(percent)])
    }

    /// `18 min away`。同样是既有 key，不自己拼；参数同样是 `String`。
    public static func awayBadge(minutes: Int) -> String {
        L10n.text("matches.label.away", [String(minutes)])
    }

    // MARK: 底部

    /// `Request this carrier`
    public static var requestTitle: String { L10n.text("matches.detail.request") }

    /// 只读详情底部等待说明（T661，`showsRequestButton:false` 时显示）：
    /// 接单由承运方在任务详情中完成，寄件方等候通知。不显示假按钮。
    public static var waiting: String { L10n.text("matches.detail.waiting") }

    /// 全部文案，供测试断言「一条都没漏」。
    public static var allStrings: [String] {
        [
            routeTitle,
            timeWindowTitle,
            capacityTitle,
            fromLabel,
            tripDistanceLabel,
            extraDetourLabel,
            yourWindowLabel,
            carrierRunLabel,
            vehicleLabel,
            requestTitle,
            waiting,
            matchBadge(percent: 96),
            awayBadge(minutes: 18),
        ]
    }
}

// MARK: - 上下文（本页自己拿不到、由调用方带来的信息）

/// B6 需要的、但**不在 `MatchCandidate` 里**的上下文。
///
/// 为什么另开一个类型而不是往 `MatchResult.swift` 加字段：
/// 那是共享领域模型，改它得改协议、改后端契约，属别的卡。
/// 这些都是**纯展示**字段，由上一页（B5）或订单草稿带过来即可。
///
/// 每一个都是可选：拿不到就整行不渲染（硬要求），不显示占位或 0。
public struct CandidateDetailContext: Equatable, Sendable {

    /// 取件地名称，对应 `From` 行。
    public let pickupName: String?
    /// 本单全程距离文案，如 `9.4 km`，对应 `Trip distance` 行。
    public let tripDistance: String?
    /// 寄件方的时间窗文案，对应 `Your window` 行。
    public let yourWindow: String?
    /// 承运方这一趟的出发文案，对应 `Carrier's run` 行。
    public let carrierRun: String?

    public init(
        pickupName: String? = nil,
        tripDistance: String? = nil,
        yourWindow: String? = nil,
        carrierRun: String? = nil
    ) {
        self.pickupName = pickupName
        self.tripDistance = tripDistance
        self.yourWindow = yourWindow
        self.carrierRun = carrierRun
    }

    /// 空上下文。三个卡片里只剩「额外绕行」与「车辆」这类来自候选本身的字段。
    public static let empty = CandidateDetailContext()
}

// MARK: - 内容层

/// B6 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
///
/// 为什么拆：`AppScreen` 内部是 ScrollView 家族，`ImageRenderer` 没有滚动宿主，
/// 整页渲染只剩背景 → 拿不到像素基线（G-16 判 0 张）。内容层是普通 VStack，
/// 可以离屏渲染。
public struct CandidateDetailContent: View {

    // MARK: 依赖

    private let candidate: MatchCandidate
    private let context: CandidateDetailContext
    private let onRequest: () -> Void

    /// 是否显示底部 `Request this carrier` 按钮。
    ///
    /// 默认 `true`：既有调用方（快照、Preview、订单链入口）零改动，语义不变。
    /// T424 起的匹配下钻传 `false` —— 本期 Request 不实现（M-08:32,95,113,277），
    /// 详情只读，不给一个点了没反应的按钮。
    private let showsRequestButton: Bool

    /// - Parameters:
    ///   - candidate: 候选（匹配分 + 展示字段）
    ///   - context: 本页拿不到、由调用方带来的展示信息
    ///   - onRequest: 点 `Request this carrier`
    ///   - showsRequestButton: 是否显示 Request 按钮。默认 true（既有语义）。
    ///     传 false = 只读详情（T424 匹配下钻）。
    public init(
        candidate: MatchCandidate,
        context: CandidateDetailContext = .empty,
        onRequest: @escaping () -> Void = {},
        showsRequestButton: Bool = true
    ) {
        self.candidate = candidate
        self.context = context
        self.onRequest = onRequest
        self.showsRequestButton = showsRequestButton
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            headerCard

            // 三个卡片各自「有内容才渲染」：一行都没有时整张卡不出现，
            // 避免屏幕上出现三张只剩标题的空卡。
            if !routeRows.isEmpty {
                detailCard(
                    title: CandidateDetailCopy.routeTitle,
                    score: breakdownScore(\.routeSimilarity),
                    rows: routeRows
                )
            }

            if !timeRows.isEmpty {
                detailCard(
                    title: CandidateDetailCopy.timeWindowTitle,
                    score: breakdownScore(\.timeCompatibility),
                    rows: timeRows
                )
            }

            if !capacityRows.isEmpty {
                detailCard(
                    title: CandidateDetailCopy.capacityTitle,
                    score: breakdownScore(\.capacityMatch),
                    rows: capacityRows
                )
            }

            // 只读详情（T424）传 false 时整行不渲染 —— 不给点了没反应的按钮，
            // 也不留一个空着的主按钮位。默认 true 时与改前完全一致。
            if showsRequestButton {
                requestButton
            } else {
                // 只读详情（T424/T661）：不留空白位，补一行只读等待说明。
                Text(CandidateDetailCopy.waiting)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - 头部

    /// 承运人卡：头像 + 姓名 + `96% match` + `18 min away`。
    ///
    /// 与列表卡同源（T422 V10b，用户裁决）：头像中性 tileFill、两徽章同去胶囊底
    /// 改纯文字。不整张复用 CandidateCard（它带价格列与整卡点击语义），但视觉口径
    /// 与之逐项一致，不再“只借”旧薄荷头像/蓝胶囊。
    private var headerCard: some View {
        // T862 玻璃档：AppGlass 毛玻璃卡 + 新字阶/色；头像沿用设计页 11 的 teal 圆。
        CardContainer(glass: .glass) {
            HStack(alignment: .top, spacing: AppSpacing.md) {
                avatar

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(headerName)
                        .appGlassType(.t22)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    // 两徽章同去胶囊（V10b 收紧）：match 纯文字 semibold，
                    // ETA 纯文字 caption，均无底色；不得一蓝一灰或 ETA 留胶囊。
                    // T862 玻璃档只换 token（ink2 / t13），形态与文案不变。
                    HStack(spacing: AppSpacing.xs) {
                        if let percent = candidate.matchPercent {
                            Text(CandidateDetailCopy.matchBadge(percent: percent))
                                .appGlassType(.t13)
                                .fontWeight(.semibold)
                                .foregroundStyle(AppGlassColor.ink2)
                        }
                        if let minutes = candidate.etaMinutes {
                            Text(CandidateDetailCopy.awayBadge(minutes: minutes))
                                .appGlassType(.t13)
                                .foregroundStyle(AppGlassColor.ink2)
                        }
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    /// 姓名。`displayName` 缺失时退化成车型，再缺就退化成空串由调用方决定。
    ///
    /// 不编一个「承运方 #3」这样的兜底文案：那是新文案，本卡边界不含 L10n。
    /// 真拿不到名字时整行留空比编一个假名诚实（车牌仍可能在下一行出现）。
    private var headerName: String {
        candidate.displayName ?? candidate.vehicleModel ?? ""
    }

    /// 圆形头像：中性 tileFill 底 + textPrimary 字，与列表卡同源（V10b）。
    private var avatar: some View {
        Text(initials)
            .appGlassType(.t17)
            .foregroundStyle(AppGlassColor.btnInk)
            .frame(
                width: AppTouchTarget.standard,
                height: AppTouchTarget.standard
            )
            .background(AppGlassColor.teal)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }

    /// 头像里的缩写：取名字首字母，最多 2 个；没有名字时用空串。
    private var initials: String {
        guard let name = candidate.displayName, let first = name.first else { return "" }
        return String(first).uppercased()
    }

    // MARK: - 明细卡

    /// 一张明细卡：标题 + 可选的匹配分百分比 + 若干行。
    ///
    /// `score` 为 `nil` 时不画百分比 —— 这就是「数据缺失时只显示总分」的落点。
    private func detailCard(
        title: String,
        score: Int?,
        rows: [DetailRow]
    ) -> some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.sm) {
                    Text(title)
                        .appGlassType(.t15)
                        .fontWeight(.medium)
                        .foregroundStyle(AppGlassColor.ink2)
                    Spacer(minLength: AppSpacing.xs)
                    if let score {
                        Text("\(score)%")
                            .appGlassType(.t13)
                            .fontWeight(.semibold)
                            .foregroundStyle(AppGlassColor.teal)
                            .monospacedDigit()
                    }
                }

                ForEach(rows) { row in
                    // T862 玻璃档键值行（T869 additive）：t15/ink2 标签 + t17/ink 值。
                    AppKeyValueRow(
                        label: row.label,
                        value: row.value,
                        glass: true
                    )
                }
            }
        }
    }

    /// 一行明细。
    private struct DetailRow: Identifiable {
        let id: String
        let label: String
        let value: String
        let symbol: String
    }

    // MARK: - 各卡的行（拿不到就整行不出现）

    private var routeRows: [DetailRow] {
        var rows: [DetailRow] = []

        if let pickup = context.pickupName, !pickup.isEmpty {
            rows.append(DetailRow(
                id: "from",
                label: CandidateDetailCopy.fromLabel,
                value: pickup,
                symbol: AppIcon.Field.pickup
            ))
        }
        if let trip = context.tripDistance, !trip.isEmpty {
            rows.append(DetailRow(
                id: "tripDistance",
                label: CandidateDetailCopy.tripDistanceLabel,
                value: trip,
                symbol: AppIcon.Field.distance
            ))
        }
        // 绕行距离来自候选本身（`detour`），不依赖 context。
        rows.append(DetailRow(
            id: "extraDetour",
            label: CandidateDetailCopy.extraDetourLabel,
            value: detourText,
            symbol: AppIcon.Field.route
        ))

        return rows
    }

    private var timeRows: [DetailRow] {
        var rows: [DetailRow] = []

        if let window = context.yourWindow, !window.isEmpty {
            rows.append(DetailRow(
                id: "yourWindow",
                label: CandidateDetailCopy.yourWindowLabel,
                value: window,
                symbol: AppIcon.Field.clock
            ))
        }
        if let run = context.carrierRun, !run.isEmpty {
            rows.append(DetailRow(
                id: "carrierRun",
                label: CandidateDetailCopy.carrierRunLabel,
                value: run,
                symbol: AppIcon.Field.clock
            ))
        }

        return rows
    }

    private var capacityRows: [DetailRow] {
        var rows: [DetailRow] = []

        // 车型与车牌拼成一行：车牌是线下交接的识别依据，单独一行却没有对应 key。
        // 拼在一起不丢信息，也不编新标签。
        let vehicleParts = [candidate.vehicleModel, candidate.plateNumber].compactMap { $0 }
        let vehicle = vehicleParts.joined(separator: " · ")
        if !vehicle.isEmpty {
            rows.append(DetailRow(
                id: "vehicle",
                label: CandidateDetailCopy.vehicleLabel,
                value: vehicle,
                symbol: AppIcon.Field.truck
            ))
        }

        return rows
    }

    // MARK: - 匹配分（本页最需要判断对的地方）

    /// 这三个加权项当前**恒为 0**（服务端未返回，等 §7.6）。
    ///
    /// 三者全为 0 时判为**数据缺失**：本页一条分项百分比都不画，只保留头部
    /// 那个服务端下发的总分。理由是「0 分」和「没有数」对用户是两句相反的话 ——
    /// 前者是「这位承运方完全不匹配」，后者是「我们还没算出来」。
    ///
    /// 做成 `public static` 而不是内联 if：这是本页唯一一条**业务判断**，
    /// 必须能脱离渲染单独断言（快照只能证明「画出来是这样」，证明不了「该不该画」）。
    public static func isBreakdownMissing(_ breakdown: MatchScoreBreakdown) -> Bool {
        // 比 `.value` 而不是 `== .zero`：`Score` 没有 `zero` 静态成员，
        // `.zero` 会被推断成 `Duration.zero`（SwiftUI 里同名），编译不过。
        breakdown.routeSimilarity.value == 0
            && breakdown.capacityMatch.value == 0
            && breakdown.timeCompatibility.value == 0
    }

    /// 某一项分项该显示的百分比；数据缺失时返回 `nil`（不画）。
    private func breakdownScore(
        _ keyPath: KeyPath<MatchScoreBreakdown, Score>
    ) -> Int? {
        guard !Self.isBreakdownMissing(candidate.breakdown) else { return nil }
        return Self.percent(candidate.breakdown[keyPath: keyPath])
    }

    /// 0…1 的分数转成 0…100 的整数。只有数据可信时才会被调用。
    static func percent(_ score: Score) -> Int {
        Int((score.value * 100).rounded())
    }

    // MARK: - 绕行文案

    /// `+1.2 km`。
    ///
    /// 单位不取自 catalog：catalog 里没有 `km` / `m` 两个 key，而距离单位
    /// 不该为了一个符号去加一条翻译条目（它在中英文里都一样）。
    private var detourText: String {
        let meters = candidate.detour.meters.value
        if meters < Self.metersPerKilometre {
            return "+\(meters) m"
        }
        let kilometres = Double(meters) / Double(Self.metersPerKilometre)
        return String(format: "+%.1f km", kilometres)
    }

    private static let metersPerKilometre = 1000

    // MARK: - 底部

    /// 唯一的主动作。
    ///
    /// 没有 Confirm / Pay：本页只是「了解这个人」，分配权不在寄件方（IA §5.2 B6）。
    private var requestButton: some View {
        // T862 玻璃档主按钮（T858 additive）—— 深色胶囊（深色反相浅薄荷），文字 17/600。
        AppButton(CandidateDetailCopy.requestTitle, style: .primary, glass: true, action: onRequest)
    }
}

// MARK: - 外壳

/// B6 页面外壳。T862 玻璃档：`AppGlassCanvas` 画布 + 自带 `ScrollView` +
/// `AppGlassPageHeader` 玻璃页头，视觉内容全在 `CandidateDetailContent`。
///
/// **本页不自带 `NavigationStack`** —— 它是 B5 候选列表 push 出来的子页
/// （`/send/requests/:id/matches/:candidateId`），栈祖先前一页已经有了。
/// 再加一层会变成嵌套两个栈，实测整页渲染成空白（T180 / PR #51 的 A/B 结论，
/// 规则是「每个页面必须有栈祖先」，不是「每个外壳都自带栈」）。
public struct CandidateDetailView: View {

    private let candidate: MatchCandidate
    private let context: CandidateDetailContext
    private let onRequest: () -> Void
    /// 只读开关，透传给内容层（见 `CandidateDetailContent.showsRequestButton`）。
    private let showsRequestButton: Bool

    /// T862 玻璃页头的返回圆钮动作：pop 当前页。
    @Environment(\.dismiss) private var dismiss

    public init(
        candidate: MatchCandidate,
        context: CandidateDetailContext = .empty,
        onRequest: @escaping () -> Void = {},
        showsRequestButton: Bool = true
    ) {
        self.candidate = candidate
        self.context = context
        self.onRequest = onRequest
        self.showsRequestButton = showsRequestButton
    }

    public var body: some View {
        // 标题就是承运人名字。名字缺失时退到车型，再缺就是空标题 —— 不编假名。
        //
        // T862 玻璃外壳：`AppGlassCanvas` + 自带 ScrollView + `AppGlassPageHeader`
        // （自绘返回圆钮走 `dismiss()`）。
        //
        // **仍不自带 `NavigationStack`**：`HomeView` →push→ `MatchesView` →push→ 本页，
        // 栈在宿主身上（T180 / T384 的结论不变）。页头自绘返回圆钮后，用
        // `GlassNavBarHiddenModifier` 隐藏系统导航栏 —— 否则系统返回键/大标题
        // 会和自绘页头叠成两份。
        ZStack(alignment: .top) {
            AppGlassCanvas()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: candidate.displayName ?? candidate.vehicleModel ?? "",
                        backLabel: L10n.text("map.picker.back"),
                        onBack: { dismiss() }
                    )
                    CandidateDetailContent(
                        candidate: candidate,
                        context: context,
                        onRequest: onRequest,
                        showsRequestButton: showsRequestButton
                    )
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        // 玻璃页头自绘返回圆钮 → 隐藏系统导航栏（防止双标题 / 双返回键）。
        .modifier(GlassNavBarHiddenModifier())
    }
}

// MARK: - Previews
//
// 只肉眼验；像素基线在 Tests/OnwayUITests/CandidateDetailSnapshotTests.swift。

/// 预览宿主：内容层 + 玻璃页面底色（`AppGlassCanvas`）+ 页边距，与 `CandidateDetailView` 的玻璃外壳一致。
private struct CandidateDetailPreviewStage<Content: View>: View {
    let content: Content
    var colorScheme: ColorScheme = .light

    init(colorScheme: ColorScheme = .light, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.colorScheme = colorScheme
    }

    var body: some View {
        content
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppGlassCanvas())
            .preferredColorScheme(colorScheme)
    }
}

#Preview("B6 · 分项可用") {
    CandidateDetailPreviewStage {
        CandidateDetailContent(
            candidate: CandidateDetailPreviewData.withBreakdown,
            context: CandidateDetailPreviewData.context
        )
    }
}

#Preview("B6 · 分项缺失（全 0，只显示总分）") {
    CandidateDetailPreviewStage {
        CandidateDetailContent(
            candidate: CandidateDetailPreviewData.breakdownMissing,
            context: CandidateDetailPreviewData.context
        )
    }
}

#Preview("B6 · 深色") {
    CandidateDetailPreviewStage(colorScheme: .dark) {
        CandidateDetailContent(
            candidate: CandidateDetailPreviewData.withBreakdown,
            context: CandidateDetailPreviewData.context
        )
    }
}

/// 预览与快照共用的样例数据。**只在 `#Preview` 与测试里用**，不进产品路径。
public enum CandidateDetailPreviewData {

    public static let context = CandidateDetailContext(
        pickupName: "Pavilion KL",
        tripDistance: "9.4 km",
        yourWindow: "Today 14:00–18:00",
        carrierRun: "14:30 departure"
    )

    /// 分项可用（服务端已按 §7.6 返回）。
    public static let withBreakdown: MatchCandidate = make(
        routeSimilarity: 0.92,
        capacityMatch: 0.88,
        timeCompatibility: 0.96,
        detourPenalty: 0.90,
        total: 0.92
    )

    /// 分项缺失（三个加权项全 0，即当前后端真实状态）。
    public static let breakdownMissing: MatchCandidate = make(
        routeSimilarity: 0,
        capacityMatch: 0,
        timeCompatibility: 0,
        detourPenalty: 0,
        total: 0.96
    )

    /// 样例数据的分数一律是字面量常量，落在 `Score` 合法区间 [0, 1] 内，
    /// 所以用 `!` 解包 —— 与 `Tests/OnwayDomainTests/MatchResultTests.swift:342`
    /// 的既有写法一致。门禁 G-01 禁的是绕过类型与错误处理的强制转换/强制 try
    /// （`as` 加叹号、`try` 加叹号那两种写法），不是这种「常量已保证合法」的解包。
    private static func score(_ value: Double) -> Score {
        Score(value)!
    }

    private static func make(
        routeSimilarity: Double,
        capacityMatch: Double,
        timeCompatibility: Double,
        detourPenalty: Double,
        total: Double
    ) -> MatchCandidate {
        MatchCandidate(
            requestId: "REQ-2614",
            carrierId: "CAR-0001",
            score: score(total),
            detour: Distance.mockMeters(1_200),
            breakdown: MatchScoreBreakdown(
                routeSimilarity: score(routeSimilarity),
                capacityMatch: score(capacityMatch),
                timeCompatibility: score(timeCompatibility),
                detourPenalty: score(detourPenalty),
                total: score(total)
            ),
            displayName: "Aiman R.",
            vehicleModel: "Perodua Bezza 1.3",
            plateNumber: "WQK 8184",
            matchPercent: 96,
            price: Money(cents: 1_890),
            etaMinutes: 18
        )
    }
}
