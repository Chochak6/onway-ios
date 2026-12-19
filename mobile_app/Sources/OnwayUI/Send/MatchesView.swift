// OnwayUI —— B5 匹配候选列表（M-08-07 / 08 / 09 / 10）
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页解决什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 寄件方发布请求后，系统算出「谁顺路能带」。这一页把候选列出来，让他逐个发起请求。
//
// ⚠️ 一条不能写错的语义（设计稿首句注释、IA §5.2 / B6）：
//   **点候选只是「发请求」，不改变订单归属。** 候选不是「已接单」。
//   所以每张卡上是 `Request`，页底还有一句显式声明。
//   绝不能出现 `Confirm carrier` / `Select` 这类「选了就定了」的措辞 ——
//   分配权不在寄件方手里。
//
// ─────────────────────────────────────────────────────────────────
// 四态：这一页最容易做错的地方（M-08-09 / M-08-10）
// ─────────────────────────────────────────────────────────────────
//
// 输入直接是 `OnwayDomain` 的 `MatchResult` 四态，本文件**不另造状态枚举**：
//
//   · `.candidates`           有候选，卡片列表
//   · `.noEligibleCandidate`  硬过滤后一个都不剩 —— **正常业务结果**，
//                             说「没有顺路的承运方」，**不给重试**
//   · `.routeServiceFailed`   路线服务挂了 —— **故障**，给重试
//   · `.invalidInput`         入参非法，逐字段指出
//
// 为什么「无候选」与「失败」必须严格分开（M-08-09 / M-08-10 原文）：
//
//   用户看到「没有顺路的车」→ 放弃这个需求，或改时间再来。
//   用户看到「加载失败，重试」→ 点重试，问题可能就解决了。
//
// 把两者混成一个空列表，等于**把可恢复的故障说成业务结论** ——
// 用户会以为这个平台根本没车，而不是「刚才网断了」。
//
// 对应到 `EmptyStateView` 两个不同变体：
//   `.noEligibleCandidate` → `.noMatch`     （算过了，确实没有；无重试）
//   `.routeServiceFailed`  → `.routeFailure`（没算出来；带重试）
//
// ─────────────────────────────────────────────────────────────────
// 为什么分两层（MatchesContent / MatchesView）
// ─────────────────────────────────────────────────────────────────
// 与 CarryAvailableView 同一拆法：`AppScreen` 的 body 是 `ScrollView`，
// `ImageRenderer` 渲染不了 scroll content，整页基线只剩背景。
// 所以快照拍**内容层**（MatchesContent），整页交真机截图看守。
//
// ─────────────────────────────────────────────────────────────────
// 候选展示字段从哪来、为什么在 UI 层兜底
// ─────────────────────────────────────────────────────────────────
// `MatchCandidate` 现在自带 displayName / vehicleModel / plateNumber /
// matchPercent / price / etaMinutes，但**全部可选**（后端可能还没补齐 §7.6）。
//
// 兜底放在这里而不是 Domain：Domain 不该假装知道「没有车牌时该显示什么」，
// 那是产品决定。所以 `MatchCandidate → CandidateSummary` 的映射写成
// **本文件里的 extension**（不是新模型），缺字段时按下面的口径退化。
//
// 唯一不给兜底的是**报价**：`CandidateSummary.priceRM` 非可选，而编一个
// `RM 0` 会让用户以为这单免费。没有报价的候选直接不进列表
// （见 `MatchCandidate.cardSummary()` 的注释）。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案

/// B5 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
///
/// key 由 Lead 预置在主干（en / zh-Hans / xcstrings 三处同步），
/// 本卡**不修改** L10n 文件。
public enum MatchesCopy {
    /// 导航标题。
    public static var title: String { L10n.text("matches.title") }

    /// 副标题（无候选 / 失败 / 非法时用）：`Carriers along your route`。
    ///
    /// 不带数量 —— 那三态下写 `0 matches` 等于把「没算出来」说成「没有」。
    public static var subtitle: String { L10n.text("matches.subtitle") }

    /// 副标题（有候选时用）：`3 matches`。
    ///
    /// key 是 `%@ matches`（`%@` 而非 `%d`）：数字要按当前语言的数字格式走，
    /// 传 `Int` 给 `%@` 会得到乱码，所以这里显式转成 `String`。
    public static func count(_ value: Int) -> String {
        String(format: L10n.text("matches.count"), String(value))
    }

    // 页底声明口径（T661 收敛）：
    // `matches.disclaimer` 键已在 catalog（「提交请求并不意味着已完成派单」），
    // 但有候选页底只用新增的 `matches.waiting` 一句（等承运方接单 · 列表自动刷新），
    // 不把两句同义文案并列叠着（读屏噪音）。disclaimer 键保留不删，别处如需
    // 「不派单」语义再取用。
    //
    // 为什么宁可不显示也不临时写英文：本页其余文案全部走 catalog，
    // 只这一句硬编码英文会让「中文界面里冒出一句英文」变成新的缺陷。

    // MARK: 无候选（正常业务结果，不给重试）

    public static var emptyTitle: String { L10n.text("matches.empty.title") }
    public static var emptyMessage: String { L10n.text("matches.empty.message") }

    /// 无候选出口提示（T661）：换时段 / 扩大范围再试，不编造催单类出口。
    public static var emptyHint: String { L10n.text("matches.empty.hint") }

    /// 有候选页底等待状态（T661）：等承运方接单、列表自动刷新。
    /// 只用这一句，不再并列 `matches.disclaimer`（键保留，见 Copy 头注）。
    public static var waiting: String { L10n.text("matches.waiting") }

    // MARK: 路线服务失败（故障，可重试）

    public static var failedTitle: String { L10n.text("matches.failed.title") }
    public static var failedMessage: String { L10n.text("matches.failed.message") }
    public static var retry: String { L10n.text("matches.retry") }

    /// 本页所有可见文案。供测试断言「不含身份语义 / 不出现 Confirm 类措辞」。
    public static var allStrings: [String] {
        [
            title,
            subtitle,
            count(2),
            emptyTitle, emptyMessage, emptyHint, waiting,
            failedTitle, failedMessage, retry,
        ]
    }
}

// MARK: - Domain → 展示模型（UI 层的兜底，不是新模型）

extension MatchCandidate {

    /// 把 Domain 候选转成卡片要的 `CandidateSummary`。
    ///
    /// 返回**可选**，只有一种情况是 nil：**没有报价**。
    ///
    /// 为什么报价不兜底：`CandidateSummary.priceRM` 非可选，而任何「占位金额」
    /// 都会被 `CandidateCard` 渲染成一个具体的数字 —— `RM 0` 会让用户以为这单免费。
    /// 这一页的全部意义是「比价 + 比匹配度」，编一个价格比不显示更糟。
    /// 所以缺报价的候选不进列表（调用方按 `compactMap` 过滤）。
    ///
    /// 其余字段的兜底口径（都是「看得出来缺了」而不是「看起来像真数据」）：
    ///   · displayName 缺 → `Carrier #<id>`，一眼能看出是占位，不是伪造人名
    ///   · vehicleModel / plateNumber 缺 → `—`
    ///   · matchPercent 缺 → 由 `score` 换算（服务端没给百分比时的唯一可用值）
    ///   · etaMinutes 缺 → 0，`CandidateSummary.etaText` 会显示 `ETA unavailable`
    func cardSummary() -> CandidateSummary? {
        guard let price else { return nil }

        // 姓名。`Carrier #<id>` 目前是英文字面量 —— 没有对应 L10n key
        // （见 PR 正文「需要 Lead 补的 key」），后端口径补齐后这条分支不会再走到。
        let name = displayName ?? "Carrier #\(carrierId)"

        return CandidateSummary(
            userId: carrierId,
            displayName: name,
            initials: Self.initials(of: name),
            vehicleModel: vehicleModel ?? "—",
            plateNumber: plateNumber ?? "—",
            matchPercent: matchPercent ?? Int((score.value * 100).rounded()),
            priceRM: price,
            etaMinutes: etaMinutes ?? 0
        )
    }

    /// 头像缩写。
    ///
    /// `CandidateSummary` 的注释要求 initials 由服务端或 Domain 派生、
    /// 组件内不拼接 —— 这里在**视图层**派生，是那个分工的落点：
    /// 服务端没给缩写，而卡片必须有个能显示的字符。
    ///
    /// 取前两个**字母**开头的词的首字母；单词名字取首字母；一个字母都没有时退回 `#`。
    ///
    /// 为什么要过滤「字母开头」而不是直接取每个词的首字符：
    /// 兜底名是 `Carrier #carrier-x`，第二个词以 `#` 开头，
    /// 直接取会得到 `C#` —— 头像圆里放一个井号看起来像脏数据。
    private static func initials(of name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace })
        let letters = words
            .compactMap { $0.first }
            .filter { $0.isLetter }
            .prefix(2)
        guard !letters.isEmpty else { return "#" }
        return String(letters).uppercased()
    }
}

// MARK: - 内容层

/// B5 的内容层。**无状态**（状态全在传入的 `MatchResult` 里），可离屏渲染。
///
/// 不含 `AppScreen` / `ScrollView` / 导航 —— 那三样在外壳 `MatchesView`。
public struct MatchesContent: View {

    // MARK: 依赖

    /// 四态结果。直接是 Domain 类型，本文件不另造状态枚举。
    private let result: MatchResult

    /// 这一单的起终点，显示在列表顶部，回答「这是哪一单的候选」。
    /// 任一为空就不渲染那一行 —— 宁可不显示，也不显示半句。
    private let pickupName: String?
    private let dropoffName: String?

    /// 点某张卡的 `Request`。参数是**承运方 id**，不是订单 id：
    /// 这一步只是「向这个承运方发请求」，订单还没归属。
    private let onRequest: (String) -> Void

    /// 路线服务失败时点重试。
    private let onRetry: () -> Void

    /// 是否正在首次加载（T460）。
    ///
    /// 为什么是独立 Bool 而不是给 `MatchResult` 加 `.loading` case：
    /// `MatchResult` 是 `OnwayDomain` 的共享类型（`MatchResult.swift:20`），
    /// 它的四态描述的是**服务端结果**；「还没拿到结果」是客户端的
    /// 请求过程，不是服务端的一种答案。给它加 case 会让
    /// `isRetryable` / `isError` 这类既有语义分支出一种「既非成功也非失败」，
    /// 每个消费方都得跟着改 —— 而本卡边界不含 Domain。
    ///
    /// 所以 loading 是内容层的一个渲染开关：为 true 时用骨架屏替换正文，
    /// `result` 本身不动（加载完它自然带着新结果回来）。
    /// 默认 false，既有调用方与基线与本卡前逐字节一致。
    private let isLoading: Bool

    // MARK: 初始化

    /// - Parameters:
    ///   - result: 四态匹配结果（Domain 类型，本页不重定义）
    ///   - pickupName: 取件地，用于顶部摘要行。nil 时那一行不渲染
    ///   - dropoffName: 送达地，同上
    ///   - isLoading: 首次加载中（T460）。true 时正文换成 3 条骨架卡
    ///   - onRequest: 点某张卡的 Request，参数是承运方 id
    ///   - onRetry: 路线服务失败时点重试
    public init(
        result: MatchResult,
        pickupName: String? = nil,
        dropoffName: String? = nil,
        isLoading: Bool = false,
        onRequest: @escaping (String) -> Void = { _ in },
        onRetry: @escaping () -> Void = {}
    ) {
        self.result = result
        self.pickupName = pickupName
        self.dropoffName = dropoffName
        self.isLoading = isLoading
        self.onRequest = onRequest
        self.onRetry = onRetry
    }

    // MARK: - Body

    public var body: some View {
        // 区块之间 `lg`（16）：这一页内容密度高（若干张候选卡），
        // 用 `xl` 会让「哪几张是一组」变模糊。
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if isLoading {
                // 加载中：3 条骨架卡，条数与真实候选卡的常见数量对齐。
                //
                // 为什么是 3 条而不是 `LoadingIndicator` 默认的 5 条：
                // 用户明确要「3 条、与真实候选卡同构同高」。
                // 5 条会在加载完成、真实结果只有 1–2 条时产生明显的
                // 高度塌陷跳动；3 条是这一页实际最常见的候选数量。
                skeletonLoading
            } else {
                switch result {
                case .candidates(let pool):
                    candidateList(pool)

                case .noEligibleCandidate:
                    // 正常业务结果：说「没有」，**不给重试**。
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        EmptyStateView(
                            variant: .noMatch,
                            title: MatchesCopy.emptyTitle,
                            message: MatchesCopy.emptyMessage,
                            style: .glass
                        )
                        emptyHintLine
                    }

                case .routeServiceFailed:
                    // 故障：可重试，且必须给出口。
                    EmptyStateView(
                        variant: .routeFailure,
                        title: MatchesCopy.failedTitle,
                        message: MatchesCopy.failedMessage,
                        primaryAction: EmptyAction(
                            title: MatchesCopy.retry,
                            handler: onRetry
                        ),
                        style: .glass
                    )

                case .invalidInput(let errors):
                    invalidInputView(errors)
                }
            }
        }
    }

    // MARK: - 加载中（T460）

    /// 骨架态：复用 `LoadingIndicator(style: .skeleton)`，只传条数。
    ///
    /// **不另造骨架**：`LoadingIndicator` 已经有 outline 色块骨架
    /// （`LoadingIndicator.swift` 的 `skeletonRow`），T460 给它加了
    /// 呼吸动画。这里只负责「几条」和把它放进这一页的排版里。
    ///
    /// 与真实候选卡同构同高的做法：`skeletonRow` 的骨架本身就模拟
    /// 「头像圆 + 两条文字 + 右侧块 + 一整行」的卡片形状，正是
    /// `CandidateCard` 的 header + bottomRow 结构；两者都用
    /// `AppSpacing.cardPadding` 内边距与 `AppRadius.card` 圆角，
    /// 所以加载完成时卡片高度基本不跳。
    private var skeletonLoading: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // 顶部路线摘要位（T460 实测：有候选态这里有一行
            // `Pavilion KL › Mid Valley Megamall`，加载态若空着，
            // 加载完成时整块内容会往下挪一行）。
            //
            // 用真摘要行的文字、只是虚化 —— 不用灰条占位：
            // 地址是**已经知道的事实**（用户自己填的起终点），
            // 不是「正在加载的内容」。加载中把已知信息也藏起来，
            // 反而让用户以为连这单是哪一单都还没确定。
            routeSummary
                .opacity(Self.skeletonTextOpacity)
                .accessibilityHidden(true)

            LoadingIndicator(
                style: .skeleton,
                skeletonRows: 3,
                // 与真实候选卡同高（T460 实测）：
                //   · `CandidateCard` 一卡实测 116pt（393 宽、默认字号）
                //   · `LoadingIndicator.skeleton` 一条自然高 67pt
                // 差 49pt。不补齐的话，三张卡加载完成时列表整体拔高约 147pt，
                // 用户会看到内容往下跳 —— 正是本卡要避免的那种「加载完蹦一下」。
                //
                // 直接用实测值 116 而不是「加个大概的 padding」：
                // 这个数字一旦漂，跳动的感觉会立刻回来，而它可复测
                // （渲染单卡量高度，见 T460 的探针记录）。
                skeletonRowHeight: 116,
                // 动画必须显式打开（T460）：组件默认静态，
                // 既有的 3 张骨架基线因此一个像素都不动。
                // 这一页是「加载中」的真实场景，呼吸动画在这里有意义。
                skeletonAnimates: true
            )
            // 骨架自己不带页面级水平内边距，这里补上与候选卡一致的那一份，
            // 否则加载完成的瞬间整块内容会横向跳一下。
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
    }

    /// 加载态里「已知信息」的淡出程度。
    ///
    /// 0.35 而不是 0.2：再淡会让地址读不清，用户连「这是哪一单的候选」
    /// 都认不出来；0.35 足够表达「这条还没定论」，同时保证可读。
    private static let skeletonTextOpacity: Double = 0.35

    // MARK: - 有候选

    /// 候选列表。
    ///
    /// **不排序**：`MatchResult` 的契约是「服务端已按 score 降序排好」。
    /// 客户端重排会让两边顺序不一致（服务端调权重、客户端还按旧顺序），
    /// 而 PRD AC-NFR-08-01 明确要求权重不硬编码在客户端。
    /// 所以这里只按传入顺序 `ForEach`，一行排序代码都不写。
    ///
    /// `compactMap` 掉没有报价的候选（理由见 `cardSummary()`）；
    /// 若因此一条都不剩，退化成「无候选」而不是渲染空白。
    @ViewBuilder
    private func candidateList(_ pool: [MatchCandidate]) -> some View {
        let summaries = pool.compactMap { $0.cardSummary() }

        if summaries.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                EmptyStateView(
                    variant: .noMatch,
                    title: MatchesCopy.emptyTitle,
                    message: MatchesCopy.emptyMessage,
                    style: .glass
                )
                emptyHintLine
            }
        } else {
            routeSummary
            VStack(spacing: AppSpacing.md) {
                ForEach(summaries, id: \.userId) { summary in
                    // T862：玻璃档（additive）—— 旧默认调用方不受影响。
                    CandidateCard(
                        candidate: summary,
                        glass: true,
                        onRequest: { onRequest(summary.userId) }
                    )
                }
            }
            // 页底只加 T661 等待状态一句，不再并列 `matches.disclaimer`
            // （同义两句叠着读是噪音；disclaimer 键保留，见 MatchesCopy 头注）。
            Text(MatchesCopy.waiting)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 无候选出口提示行（T661）：只读小字，给改条件再试的路径，不加按钮。
    private var emptyHintLine: some View {
        Text(MatchesCopy.emptyHint)
            .appGlassType(.t13)
            .foregroundStyle(AppGlassColor.ink2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 顶部摘要行：`Pavilion KL › Mid Valley Megamall`。
    ///
    /// 回答「这是哪一单的候选」。缺任一端就整行不渲染 ——
    /// 只显示半截地址比不显示更容易让人误会成别的单。
    @ViewBuilder
    private var routeSummary: some View {
        if let pickupName, let dropoffName,
           !pickupName.isEmpty, !dropoffName.isEmpty {
            HStack(spacing: AppSpacing.xs) {
                AppGlyphView(.pickup, size: 12, weight: .regular)
                    .foregroundStyle(AppGlassColor.ink3)
                    .accessibilityHidden(true)
                Text(pickupName)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                AppGlyphView(.forward, size: 10, weight: .semibold)
                    .foregroundStyle(AppGlassColor.ink3)
                    .accessibilityHidden(true)
                Text(dropoffName)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppSpacing.xs)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - 入参非法

    /// 逐字段错误。
    ///
    /// 用 `FieldErrorText.text(for:)` 而不是自己拼句子 —— 它是「code → 文案」
    /// 在全项目**唯一的收口点**（见 FieldErrorText.swift 顶部的铁律）。
    /// 自己拼就等于又开一处语言硬编码。
    ///
    /// 这一态**不给重试**：重试同样的非法入参还是非法。出路是回上一页改字段，
    /// 所以这里只把「错在哪」说清楚。
    ///
    /// 没有标题行：`matches.*` 里没有「入参非法」的标题 key，
    /// 而用 `matches.failed.title`（Couldn't load matches）会把
    /// 「你填错了」说成「加载失败」—— 正是本页最要避免的那类混淆。
    /// 字段错误句本身已自带字段名与原因（如「Weight is required.」），
    /// 不需要再套一句笼统标题。已提 req 请 Lead 补 key。
    private func invalidInputView(_ errors: [FieldError]) -> some View {
        CardContainer(glass: .glass) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(errors.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                        AppGlyphView(.warning, size: 13, weight: .regular)
                            .foregroundStyle(AppGlassColor.danger)
                            .accessibilityHidden(true)
                        Text(FieldErrorText.text(for: errors[index]))
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// MARK: - 外壳

/// B5 的外壳：`AppScreen` + 导航标题 + 副标题。
///
/// 副标题随四态变：
///   · 有候选 → `3 matches`
///   · 其余三态 → `Carriers along your route`（不带数量）
///
/// 外壳只负责导航骨架与标题，正文全部交给 `MatchesContent` ——
/// 「要不要显示重试」那类判断只在内容层做一次，不在两层各判一遍。
public struct MatchesView: View {

    private let result: MatchResult
    private let content: MatchesContent

    /// 下拉刷新时要做的事（T460）。
    ///
    /// `nil` = 这一页不接刷新（既有调用方与基线不受影响）。
    /// 传了就在 `AppScreen` 自带的 `ScrollView` 上挂原生 `.refreshable`，
    /// 手感与 `AppList` 一致（系统指示器、跟手下拉、松手加载）。
    private let onRefresh: (() async -> Bool)?

    /// 刷新失败的轻提示开关（T460）。
    ///
    /// 用 `AppToast` 而不是弹窗/红字：刷新失败不是错误状态 —— 用户手上
    /// 还有一份完好的旧列表，只是这次没拿到新的。第 ④ 条要求
    /// 「保留原列表、只轻提示一次、不清空」，这条提示正好对应那个语义。
    /// 自己收起（2 秒），不打断操作。
    @State private var showRefreshFailed = false

    /// T862 玻璃外壳的返回动作：玻璃页头的返回圆钮走 `dismiss()`（pop 当前页）。
    @Environment(\.dismiss) private var dismiss

    /// - Parameters:
    ///   - result: 四态匹配结果
    ///   - pickupName: 取件地（顶部摘要行）
    ///   - dropoffName: 送达地（顶部摘要行）
    ///   - isLoading: 首次加载中（T460），true 时正文换成 3 条骨架卡
    ///   - onRefresh: 下拉刷新动作。返回 `true` 表示刷新成功；`false` 表示
    ///     失败，此时保留下拉前的内容、只弹一次轻提示。传 `nil` 则不支持下拉刷新
    ///   - onRequest: 点某张卡的 Request，参数是承运方 id
    ///   - onRetry: 路线服务失败时点重试
    public init(
        result: MatchResult,
        pickupName: String? = nil,
        dropoffName: String? = nil,
        isLoading: Bool = false,
        onRefresh: (() async -> Bool)? = nil,
        onRequest: @escaping (String) -> Void = { _ in },
        onRetry: @escaping () -> Void = {}
    ) {
        self.result = result
        self.onRefresh = onRefresh
        self.content = MatchesContent(
            result: result,
            pickupName: pickupName,
            dropoffName: dropoffName,
            isLoading: isLoading,
            onRequest: onRequest,
            onRetry: onRetry
        )
    }

    public var body: some View {
        // ⚠️ **本页不自带 `NavigationStack`**（T346 改）。
        //
        // 它要被 `HomeView` / `OrdersListView` 的栈 push，栈在宿主那边。
        // 再套一层 `NavigationStack` 会得到两个返回键、两层标题。
        //
        // T862 玻璃外壳：`AppGlassCanvas` 画布 + `AppGlassPageHeader` 玻璃页头
        // （返回圆钮 / 大标题 / 副标题）+ 自己的 ScrollView。
        // 页头自绘返回圆钮 → 用 `GlassNavBarHiddenModifier` 隐藏系统导航栏，
        // 否则系统大标题 + 返回键会和自绘页头叠成两份。
        ZStack(alignment: .top) {
            AppGlassCanvas()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: MatchesCopy.title,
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
            // 下拉刷新（T460）：挂在 ScrollView 上，系统下拉指示器/松手触发不变。
            .modifier(RefreshModifier(onRefresh: onRefresh, showFailure: $showRefreshFailed))
        }
        .modifier(GlassNavBarHiddenModifier())
        // 刷新失败的一次性轻提示（第 ④ 条）。
        // 用 `.info` 而不是错误色：刷新失败时用户手上仍有一份完好的旧列表，
        // 只是这次没拿到新的 —— 不是错误状态，不该用红。2 秒自动收起，不阻断操作。
        .appToast(
            isPresented: $showRefreshFailed,
            message: L10n.text("common.loadFailed"),
            tone: .info
        )
    }

    /// 副标题。数量只在「有候选」时出现，且按**能上屏的条数**算
    /// （缺报价的候选已被过滤，标题里的数字必须和用户数得到的卡片数一致）。
    private var subtitle: String {
        if case .candidates(let pool) = result {
            let renderable = pool.filter { $0.cardSummary() != nil }.count
            if renderable > 0 {
                return MatchesCopy.count(renderable)
            }
        }
        return MatchesCopy.subtitle
    }
}

// MARK: - 玻璃页面隐藏系统导航栏（T862）

/// 玻璃页面用自绘页头（`AppGlassPageHeader`，含返回圆钮）→ 隐藏系统导航栏，
/// 避免系统大标题 / 返回键与自绘页头叠成两份。
///
/// macOS 宿主（快照）没有 UINavigationBar；只做条件编译空实现，快照不受影响。
struct GlassNavBarHiddenModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbar(.hidden, for: .navigationBar)
        #else
        content
        #endif
    }
}

// MARK: - 下拉刷新（T460）

/// 把「可选的下拉刷新」做成一个修饰符。
///
/// 为什么要单独拆出来，而不是在 body 里写 `if let onRefresh { ... }`：
/// `.refreshable` 是 `View` 的方法，`if` 分支会产出两种不同的视图类型，
/// `@ViewBuilder` 会给它们套一个 `_ConditionalContent` —— 页面在
/// 「支持刷新」与「不支持」之间切换时整块重建，滚动手感会断。
/// 修饰符的形式让 `body` 的视图类型恒定，只在内部决定挂不挂。
///
/// 失败时只置 `showFailure = true`：调用方（`MatchesView`）自己
/// **不清空、不回退 `result`**，所以用户看到的仍是下拉前那份列表 ——
/// 这正是第 ④ 条「保留原列表、轻提示一次、不清空」的实现方式。
private struct RefreshModifier: ViewModifier {

    let onRefresh: (() async -> Bool)?
    @Binding var showFailure: Bool

    func body(content: Content) -> some View {
        if let onRefresh {
            content.refreshable {
                let succeeded = await onRefresh()
                if !succeeded {
                    showFailure = true
                }
            }
        } else {
            content
        }
    }
}

// MARK: - Previews 与样例

#Preview("B5 · 有候选") {
    MatchesContent(
        result: MatchesSample.filled,
        pickupName: "Pavilion KL",
        dropoffName: "Mid Valley Megamall"
    )
    .padding(AppSpacing.pageHorizontal)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(AppGlassCanvas())
}

#Preview("B5 · 无候选") {
    MatchesContent(result: .noEligibleCandidate)
        .padding(AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppGlassCanvas())
}

#Preview("B5 · 路线服务失败") {
    MatchesContent(result: .routeServiceFailed(.timeout))
        .padding(AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppGlassCanvas())
}

/// 预览与快照用的样例数据。
///
/// **不是产品数据源**：本页不接仓储（卡面明确「不接真仓储」）。
/// 这里只给 Preview 与快照测试一份**确定**的输入，让四态都能被拍到。
///
/// 不放进 `#if DEBUG`：快照测试在 Release 配置下也可能跑，
/// 条件编译会让「编译得过但测不了」变成新的坑。
enum MatchesSample {

    /// 三条候选，**已按 score 降序**（与「服务端已排好」的契约一致）。
    static var filled: MatchResult {
        .candidates(candidates)
    }

    /// 候选本体。
    ///
    /// 用 `compactMap` + `guard let` 构造：`Score` / `Distance` / `Money` 的 init
    /// 都是可失败的（越界或负数返回 nil）。**不用 `!`** —— 样例写错时应该少一条候选，
    /// 而不是让预览或快照在加载时就崩。
    static let candidates: [MatchCandidate] = {
        // (id, 总分, 绕行米数, 姓名, 车型, 车牌, 百分比, 报价分, ETA 分钟)
        let rows: [(String, Double, Int, String, String, String, Int, Int, Int)] = [
            ("carrier-1", 0.96, 800, "Amir Rahman", "Cold Van", "WQK 8184", 96, 18900, 18),
            ("carrier-2", 0.88, 1200, "Siti Nurhaliza", "Perodua Bezza", "BKV 2290", 88, 21500, 25),
            ("carrier-3", 0.74, 2100, "Daniel Tan", "Toyota Hilux", "VCT 7701", 74, 24000, 34),
        ]
        return rows.compactMap { row in
            let (carrierId, total, detourMeters, name, model, plate, percent, cents, eta) = row
            guard let totalScore = Score(total),
                  let detour = Distance(meters: detourMeters),
                  let price = Money(cents: cents),
                  let routeSimilarity = Score(0.90),
                  let capacityMatch = Score(0.80),
                  let timeCompatibility = Score(0.85),
                  let detourPenalty = Score(0.95)
            else { return nil }

            return MatchCandidate(
                requestId: "req-1",
                carrierId: carrierId,
                score: totalScore,
                detour: detour,
                breakdown: MatchScoreBreakdown(
                    routeSimilarity: routeSimilarity,
                    capacityMatch: capacityMatch,
                    timeCompatibility: timeCompatibility,
                    detourPenalty: detourPenalty,
                    total: totalScore
                ),
                displayName: name,
                vehicleModel: model,
                plateNumber: plate,
                matchPercent: percent,
                price: price,
                etaMinutes: eta
            )
        }
    }()

    /// 字段全缺的候选：用来证明兜底口径（`Carrier #id` / `—` / 百分比由 score 换算）
    /// 以及「缺报价不进列表」。快照里不出现，由单测断言。
    static func missingDisplayFields() -> MatchCandidate? {
        guard let score = Score(0.5), let detour = Distance(meters: 500),
              let s = Score(0.5), let m = Score(0.5), let t = Score(0.5), let d = Score(0.5),
              let price = Money(cents: 10000)
        else { return nil }
        return MatchCandidate(
            requestId: "req-1",
            carrierId: "carrier-x",
            score: score,
            detour: detour,
            breakdown: MatchScoreBreakdown(
                routeSimilarity: s, capacityMatch: m,
                timeCompatibility: t, detourPenalty: d, total: score
            ),
            price: price
        )
    }

    /// 没有报价的候选：必须被 `cardSummary()` 过滤掉。
    static func missingPrice() -> MatchCandidate? {
        guard let score = Score(0.5), let detour = Distance(meters: 500),
              let s = Score(0.5), let m = Score(0.5), let t = Score(0.5), let d = Score(0.5)
        else { return nil }
        return MatchCandidate(
            requestId: "req-1",
            carrierId: "carrier-y",
            score: score,
            detour: detour,
            breakdown: MatchScoreBreakdown(
                routeSimilarity: s, capacityMatch: m,
                timeCompatibility: t, detourPenalty: d, total: score
            ),
            displayName: "No Price"
        )
    }
}
