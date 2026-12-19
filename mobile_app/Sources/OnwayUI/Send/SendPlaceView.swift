// OnwayUI —— B2 寄件：取件地与送达地
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页做什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 寄件流程第二步：告诉平台「从哪取、送到哪」。
//
// ─────────────────────────────────────────────────────────────────
// 2026-12-13 重做：从「两个自由文本输入框」改成「选地址」
// ─────────────────────────────────────────────────────────────────
//
// 用户原话：「下单选择地址的地方输入框…也不好，不符合真实商用 app 的交互效果」。
//
// 旧版是两个 `AppTextField`，用户凭记忆手打完整地址。问题不是「不好看」，是**不可用**：
//   · 手打的地址无法验证是否存在，拼错一个字母就送错地方
//   · 用户不知道该写到什么详细度（"Subang Jaya" 够不够？要写门牌吗？）
//
// Lalamove / Grab / Uber 没有一个是让用户手打完整地址的。所以改成：
//
//   ① 未选 → 一行可点的「选择地点」提示（不是空白输入框）
//   ② 点开 → 搜索面板，边打边出**真实建议**（`MKLocalSearchCompleter`）
//   ③ 选一条 → `MKLocalSearch` 解析出坐标与规范地址（可信，不是手打的）
//   ④ 已选 → 卡片式（标签 + 地名 + 详细地址 + 箭头），与设计稿 06 一致
//   ⑤ 地图选点仍保留（行旁地图键，逐字段单选，T410）
//
// ⚠️ 搜索能力是**实测过的**，不是假设（2026-12-13，本机 + 模拟器）：
//     `MKLocalSearchCompleter` 查 "Mid Valley" 返回 9 条真实建议，
//     首条 `Mid Valley Megamall | Lingkaran Syed Putra, 59200 Kuala Lumpur`；
//     `MKLocalSearch` 把它解析到 `3.1176552, 101.6773741`。
//     所以**没有**退回「只能地图选点」那条路 —— 能做真搜索就做真搜索。
//
// ─────────────────────────────────────────────────────────────────
// 为什么还留一条「手打也能提交」的口子（规格要求，不是妥协）
// ─────────────────────────────────────────────────────────────────
// STATE-MATRIX B2 明写：
//   · 地图服务不可用 → 「地图暂不可用，可手动输入地址」，**输入框保持可用**
//   · 定位权限被拒   → 「未获得定位权限，请手动输入」（是权限提示，不是 403）
//
// 也就是说「手打」在这条产品里是**故障兜底**，不是主路径。
// 所以：搜索正常时建议列表是主路径；**只有搜索失败时**才露出「照你写的用」这一行。
// 搜索正常但确实没有匹配时，**不**露出 —— 那会把「查无此地」变成「你说啥都行」，
// 正是本次要修的毛病。
//
// ─────────────────────────────────────────────────────────────────
// 三个交互点
// ─────────────────────────────────────────────────────────────────
//   1. 取件地 —— 必填
//   2. 送达地 —— 必填；未填时**红框高亮**（SCREENS B2 的 S3 落格）
//   3. 对调按钮 —— 两个都有值时才可用
//
// ─────────────────────────────────────────────────────────────────
// 本文件只做四件事
// ─────────────────────────────────────────────────────────────────
//   1. 定义 `SendPlaceDraft`（两个地址，值语义）
//   2. 校验函数 `validate()`（纯函数，可单测）
//   3. 地址搜索（面板已抽到 `Map/AddressSearchPanel.swift`，与地图页共用，
//      T338；本页只保留一层把文案喂进去、把结果转回 `SendPlaceSelection` 的适配）
//   4. 渲染 `SendPlaceContent` + 外壳 `SendPlaceView`
//
// 视觉细节一律走 token；本文件不写裸数值与裸字符串。

import SwiftUI
import MapKit
import OnwayDomain
import OnwayUIKit

// MARK: - 草稿

/// B2 的输入状态。值语义，可整体传给下一页。
///
/// 两个字段是**字符串**而不是坐标或地点对象：下一站（B3 时间窗）与复核页（B4）
/// 只显示文本，不需要坐标；真要坐标时由数据层按 id 再取，
/// 让本页的类型保持「文案载体」这个最小职责。
public struct SendPlaceDraft: Equatable, Sendable {

    public var pickup: String
    public var dropoff: String

    public init(pickup: String = "", dropoff: String = "") {
        self.pickup = pickup
        self.dropoff = dropoff
    }

    /// 两个地址都有值吗。对调按钮的启用条件。
    public var canSwap: Bool {
        !trimmed(pickup).isEmpty && !trimmed(dropoff).isEmpty
    }

    /// 空串（含全空白）视为未填。
    private func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 提交前的拦截项。返回 nil = 可以往下走。
    ///
    /// 两个字段同时为空时只报一次，不重复刷两条错误 —— 用户看到的第一条
    /// 才是他要处理的；两条并排会让人以为要分别改。
    public func validate() -> String? {
        let p = trimmed(pickup)
        let d = trimmed(dropoff)
        if p.isEmpty { return SendPlaceCopy.errorRequired }
        if d.isEmpty { return SendPlaceCopy.errorRequired }
        return nil
    }
}

// MARK: - 选中的地点

/// 卡面上显示的一处**已选地点**。
///
/// 与 `SendPlaceDraft` 的分工：draft 存「要传给下一页的文案」（只有地名），
/// 这里存「卡面第二行显示什么」（详细地址）。两者分开是因为详细地址
/// 不属于草稿契约 —— 下游页面不需要它，存进去会让草稿多背一个字段。
///
/// `detail` 可为 nil：地图选点回来的点可能没有反查到门牌级地址，
/// 那时只显示地名一行，不留空白第二行。
struct SendPlaceSelection: Equatable {
    /// 主地名，如 `Pavilion KL`。
    var name: String
    /// 详细地址，如 `Bukit Bintang, 55100 Kuala Lumpur`。
    var detail: String?

    /// 从搜索建议解析出来的结果：`title` 是地名，`subtitle` 是详细地址。
    init(name: String, detail: String?) {
        self.name = name
        // 全空白的 subtitle 等同没有 —— 否则会渲染出一行看不见的空白，
        // 视觉上像卡片少了一块。
        let d = detail?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.detail = (d?.isEmpty ?? true) ? nil : d
    }
}

// MARK: - 文案（唯一来源）

/// B2 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
///
/// ⚠️ 本卡边界不含 L10n 文件，所以**没有新增任何 key**，全部复用既有文案。
/// 下方标了「借用」的几条语义不完美，已提 req 请 Lead 补专用 key（见 PR 正文）。
public enum SendPlaceCopy {

    public static var title: String { L10n.text("send.place.title") }
    public static var subtitle: String { L10n.text("send.place.subtitle") }

    public static var pickupLabel: String { L10n.text("send.place.pickup.label") }
    public static var pickupPlaceholder: String { L10n.text("send.place.pickup.placeholder") }
    public static var pickupHint: String { L10n.text("send.place.pickup.hint") }
    public static var pickupEdit: String { L10n.text("send.place.pickup.edit") }

    public static var dropoffLabel: String { L10n.text("send.place.dropoff.label") }
    public static var dropoffPlaceholder: String { L10n.text("send.place.dropoff.placeholder") }
    public static var dropoffHint: String { L10n.text("send.place.dropoff.hint") }
    public static var dropoffPasteHint: String { L10n.text("send.place.dropoff.pasteHint") }

    /// 对调按钮的无障碍标签。图标按钮必须有可读名称 —— 读屏用户看不到箭头。
    public static var swap: String { L10n.text("send.place.swap") }

    /// 「在地图上选点」。M-03：地图是取送点的另一种填法。
    public static var pickOnMap: String { L10n.text("send.place.pickOnMap") }

    public static var next: String { L10n.text("send.place.next") }

    public static var errorRequired: String { L10n.text("send.place.error.required") }

    // MARK: 搜索面板（全部复用，未新增 key）

    /// 关闭搜索面板。借用通用无障碍文案 `a11y.close`（"Close"）。
    public static var closeSearch: String { L10n.text("a11y.close") }

    /// 搜索中。借用 `common.loading`（"Loading…"）。
    public static var searching: String { L10n.text("common.loading") }

    /// 查无结果。借用 `common.noOptions`（"No options available"）。
    ///
    /// 语义不完美（"No options" 更像筛选器文案），但在「地址查不到」时
    /// 说的是同一件事：这里没有可选的东西。已提 req 求 `send.place.search.noResult`。
    public static var noResult: String { L10n.text("common.noOptions") }

    /// 搜索服务失败。借用 `common.loadFailed`（"Couldn't load"）。
    public static var searchFailed: String { L10n.text("common.loadFailed") }

    /// 重试。`common.retry`（"Retry"）。
    public static var retry: String { L10n.text("common.retry") }

    /// 「照你写的这个用」。借用 `carry.route.confirm`（"Confirm"）。
    ///
    /// **只在搜索服务失败时出现**（见文件头「为什么还留一条手打也能提交的口子」）。
    public static var useTypedAddress: String { L10n.text("carry.route.confirm") }

    /// 取件地/送达地各自的搜索框占位。占位沿用两处 `placeholder`。
    public static func searchPlaceholder(for field: SendPlaceField) -> String {
        switch field {
        case .pickup: return pickupPlaceholder
        case .dropoff: return dropoffPlaceholder
        }
    }

    /// 搜索面板为空时的引导句（告诉用户该写什么，而不是留一个空列表）。
    public static func searchHint(for field: SendPlaceField) -> String {
        switch field {
        case .pickup: return pickupHint
        case .dropoff: return dropoffHint
        }
    }

    public static func label(for field: SendPlaceField) -> String {
        switch field {
        case .pickup: return pickupLabel
        case .dropoff: return dropoffLabel
        }
    }
}

// MARK: - 两个地址位

/// B2 的两个地址位。
///
/// 用枚举而不是 `Bool isPickup`：下面每一处分支（图标、标签、占位、无障碍）
/// 都必须同时处理两个位置，枚举让「漏写一个」变成编译错误。
public enum SendPlaceField: String, CaseIterable, Sendable {
    case pickup
    case dropoff

    /// 行首图标。取件是图钉、送达是终点旗 —— 设计稿 06 就是这两个。
    /// **靠图标区分而不只靠标签文字**：视觉上一个「起点」一个「终点」，
    /// 不对称的符号比两行同构的文字更快被认出来。
    var icon: String {
        switch self {
        case .pickup: return AppIcon.Field.pickup
        case .dropoff: return AppIcon.Field.dropoff
        }
    }
}

// MARK: - 内容层

/// B2 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
///
/// 为什么拆：`AppScreen` 内部是 ScrollView 家族，`ImageRenderer` 没有滚动宿主，
/// 整页渲染只剩背景 → 拿不到像素基线（G-16 判 0 张）。内容层是普通 VStack，
/// 可以离屏渲染。
public struct SendPlaceContent: View {

    // MARK: 状态

    @Binding private var draft: SendPlaceDraft

    /// 两个位置各自的「已选地点」（卡面第二行用）。
    ///
    /// 为什么不放进 `SendPlaceDraft`：草稿是给下游的契约，只该有地名；
    /// 详细地址纯属本页展示，塞进去会让草稿多背一个没人用的字段。
    @State private var selections: [SendPlaceField: SendPlaceSelection] = [:]

    /// 正在为哪个位置搜索。nil = 面板关着。
    ///
    /// 用「哪个位置」而不是 `Bool isSearching`：面板的标题、占位、回填目标
    /// 全都依赖它，分开存会出现「面板开着但不知道在选哪个」的非法态。
    @State private var searchingField: SendPlaceField?

    // Next 不在本层（T609）：按钮进了 AppScreen footer 底栏（照 B1 范例
    // #215），校验启用态由外壳读同一份 $draft 算，本层不再持有 onNext。

    /// 定位能力。地图选点要把当前位置变成取件点，所以页面必须拿到它。
    private let locationProvider: LocationProviding

    /// 正在用地图选哪个字段（T410）。同 `searchingField` 的道理用字段值而不是 Bool：
    /// 「开着地图但不知道在选哪个」是非法态，item 把开没开与为谁开合成一个量。
    @State private var mapField: SendPlaceField?

    public init(
        draft: Binding<SendPlaceDraft>,
        locationProvider: LocationProviding = PreviewLocationProvider()
    ) {
        self._draft = draft
        self.locationProvider = locationProvider
    }

    /// 无状态版本，给快照与 Preview 用。
    public init(
        initial: SendPlaceDraft = SendPlaceDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider()
    ) {
        self.init(
            draft: .constant(initial),
            locationProvider: locationProvider
        )
    }

    // MARK: 派生

    /// 校验未通过时的总述文案（按钮上方那一条）。
    ///
    /// T559：从「点过才返回」改成「不合法就返回」——按钮现在是禁用态
    /// （见 `nextButton`），禁用却不说原因等于让用户猜。
    /// 原实现的「点过才提示」开关（`didAttemptSubmit`）已随禁用态一并删除 ——
    /// 按钮点不动了，那个开关永远为假，留着就是死状态。
    private var blocker: String? {
        draft.validate()
    }

    /// 某个位置的行内错误。**全页最多一条**（T559）。
    ///
    /// 三处改动合成现在的形态：
    ///   · 文案按字段分开：原来两个字段共用 `send.place.error.required`
    ///     那句 "Both pickup and drop-off addresses are required."，
    ///     同一句话在 Pick up / Deliver / 按钮下各出现一次（实测 3 条）；
    ///   · 删掉按钮下那条总述（它只会说「两边都要」，不如字段级精确）；
    ///   · 只报**第一个**缺的字段，与 Step1 的 `ParcelStepBlocker.first`
    ///     同一口径：一次只说一个待办，两个字段一起报红等于给用户一张错误清单。
    ///
    /// 返回顺序按视觉顺序（Pick up 在上）取第一个空的那格。
    private func error(for field: SendPlaceField) -> String? {
        guard blocker != nil else { return nil }
        let firstEmpty: SendPlaceField? = SendPlaceField.allCases.first {
            text(for: $0).trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard firstEmpty == field else { return nil }
        switch field {
        case .pickup:  return L10n.text("send.place.error.pickup.required")
        case .dropoff: return L10n.text("send.place.error.dropoff.required")
        }
    }

    private func text(for field: SendPlaceField) -> String {
        switch field {
        case .pickup: return draft.pickup
        case .dropoff: return draft.dropoff
        }
    }

    private func setText(_ value: String, for field: SendPlaceField) {
        switch field {
        case .pickup: draft.pickup = value
        case .dropoff: draft.dropoff = value
        }
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T860（玻璃重设计 ④）：步骤条玻璃档 + 玻璃卡。
            AppStepBar(current: 2, total: 4, glass: true)

            CardContainer(glass: .glassStrong) {
                VStack(alignment: .leading, spacing: 0) {
                    placeRow(.pickup)
                    AppFormDivider()
                    swapRow
                    AppFormDivider()
                    placeRow(.dropoff)
                }
            }
            // Next 在外壳 footer（T609），不在内容流。
        }
        // 搜索面板。用 `item:` 而不是 `isPresented:` ——
        // 面板的内容依赖「在为哪个位置搜索」，用 Bool 就需要再存一份字段值，
        // 两份状态可能不一致。item 把「开没开」和「为谁开」合成一个量。
        //
        // 面板本体已抽到 `AddressSearchPanel`（T338，与地图页共用）。
        // 这里只是一层**薄适配**：把本页的文案与字段喂进去，把通用结果
        // 转回本页的 `SendPlaceSelection`。行为与抽取前逐字一致。
        .sheet(item: $searchingField) { field in
            AddressSearchPanel(
                copy: searchPanelCopy(for: field),
                initialQuery: text(for: field),
                onPick: { result in
                    apply(
                        SendPlaceSelection(name: result.name, detail: result.detail),
                        to: field
                    )
                    searchingField = nil
                },
                onCancel: { searchingField = nil },
                // T860：搜索面板走 T870 的玻璃皮肤。
                style: .glass
            )
        }
        .presentationCornerRadius(AppRadius.sheet)
        // 单字段地图（T410）：行旁地图键点哪个字段就只选哪个字段，
        // 另一字段不出现、不自动切换（审计 P0-1/P1-2：旧底部大按钮一次双填、
        // 且改了另一格用户还以为没改到）。选完只回填该字段然后关页（sheet 的
        // item 置 nil），与搜索路径同一条「选中即回填单字段」契约。
        .sheet(item: $mapField) { field in
            MapPickerView(
                locationProvider: locationProvider,
                lockedRole: field == .pickup ? .pickup : .dropoff,
                onConfirmSingle: { point in
                    applyMapPoint(point, to: field)
                    mapField = nil
                },
                onBack: { mapField = nil }
            )
            .ignoresSafeArea(edges: .bottom)
        }
        .presentationCornerRadius(AppRadius.sheet)
    }

    /// 本页喂给通用搜索面板的文案。
    ///
    /// 面板不认识任何页面专属命名空间，所以文案在这里注入。
    /// 每一项都仍指向本页原有的 `SendPlaceCopy` 属性（它们复用的是同一批
    /// 通用 key），因此**抽取后用户看到的字一个都没变**。
    private func searchPanelCopy(for field: SendPlaceField) -> AddressSearchPanelCopy {
        AddressSearchPanelCopy(
            title: SendPlaceCopy.label(for: field),
            placeholder: SendPlaceCopy.searchPlaceholder(for: field),
            hint: SendPlaceCopy.searchHint(for: field),
            searching: SendPlaceCopy.searching,
            noResult: SendPlaceCopy.noResult,
            failed: SendPlaceCopy.searchFailed,
            retry: SendPlaceCopy.retry,
            useTypedPrefix: SendPlaceCopy.useTypedAddress,
            close: SendPlaceCopy.closeSearch
        )
    }

    // MARK: - 地址行

    /// 一个地址位。整行可点 → 打开搜索。
    ///
    /// ## 为什么未选时不是输入框
    /// 空白输入框在说什么？「你可以打字」——但打出来的地址没人验证。
    /// 商用 App 在这里放的是**动作**：「选择一个地点」。所以未选态显示的是一条
    /// 提示 + 箭头，用手指点它，而不是把光标塞进去。
    ///
    /// ## 为什么已选时是两行
    /// 设计稿 06 的卡片是「地名（粗）+ 详细地址（灰）」两行：
    /// 地名回答「这是哪」，详细地址回答「司机开到哪去找」。只给地名，
    /// 承运方到了商场门口还得打电话问。
    private func placeRow(_ field: SendPlaceField) -> some View {
        AppFormRow(
            icon: field.icon,
            label: SendPlaceCopy.label(for: field),
            errorMessage: error(for: field),
            glass: true
        ) {
            // 用 `Button { } label:` 而不是 `onTapGesture`：
            // 前者会被 VoiceOver 读成「按钮」，后者只读成一段文字，
            // 读屏用户不知道这里可以点。`.buttonStyle(.plain)` 去掉系统按钮的外观，
            // 视觉完全由下面这坨自绘决定。
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                // T860：裸 Button → AppPlainButton（原生 Button + .plain，按钮语义不变）。
                AppPlainButton(action: { searchingField = field }) {
                    rowContent(field)
                }
                .accessibilityLabel(accessibilityLabel(for: field))

                mapKey(for: field)
            }
        }
    }

    /// 行内内容：已选显示两行地点，未选显示「选择地点」提示。
    @ViewBuilder
    private func rowContent(_ field: SendPlaceField) -> some View {
        let value = text(for: field)
        // 逐字符 trim 判空：全空白等同未选 —— 否则会显示一个「已选但看不见」的卡片。
        let isSelected = !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                if isSelected {
                    // 主地名：**绝不截断**（§1.2）。地名被截断等于没说清去哪。
                    Text(value)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    // 详细地址：有才显示。没有就只留一行地名，
                    // 不占一个空行（空行会让卡片看起来缺了一块）。
                    if let detail = selections[field]?.detail {
                        Text(detail)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    // 未选态：一句动作提示 + 一句「该写什么」。
                    // 两句都借用既有 key（本卡不能改 L10n），见 SendPlaceCopy 的注释。
                    Text(SendPlaceCopy.searchPlaceholder(for: field))
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(SendPlaceCopy.searchHint(for: field))
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AppSpacing.sm)

            // 箭头：告诉用户「这里点进去还有一层」。
            // 未选与已选都显示 —— 未选时它是「去选」，已选时它是「去改」。
            AppGlyphView(.forward, size: 13, weight: .regular)
                .foregroundStyle(AppGlassColor.ink3)
                .accessibilityHidden(true)
        }
        // 撑满整行，让点击热区横跨卡片宽度（抠在文字上会让行尾一段点不到）
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// 读屏标签：说清「这是哪个位置、现在是什么、点它能干什么」。
    ///
    /// 不能只读地名 —— 两个地址行都叫「Pavilion KL」时，读屏用户无法分辨
    /// 哪个是取件、哪个是送达。
    private func accessibilityLabel(for field: SendPlaceField) -> String {
        let value = text(for: field).trimmingCharacters(in: .whitespacesAndNewlines)
        let label = SendPlaceCopy.label(for: field)
        if value.isEmpty {
            return "\(label), \(SendPlaceCopy.searchPlaceholder(for: field))"
        }
        if let detail = selections[field]?.detail {
            return "\(label), \(value), \(detail)"
        }
        return "\(label), \(value)"
    }

    /// 行旁地图键（T410，审计 P1-2）：挂在该行右侧，44pt 触控区。
    ///
    /// 与行本身互不冒泡：点行进搜索面板、点键进单字段地图。用真 `Button`
    /// 而不是 `onTapGesture` 是因为它必须能被 VoiceOver 单独朗读/点到
    /// （onTapGesture 在快照与读屏里都是「一段文字」，见 placeRow 注释）。
    private func mapKey(for field: SendPlaceField) -> some View {
        // T860：裸 Button → AppPlainButton + L2 玻璃图标钮 + AppGlyphView(.map)。
        AppPlainButton(action: { mapField = field }) {
            AppGlyphView(.map, size: 20, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                .glassSurface(.glassStrong, radius: AppGlassRadius.iconButton)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(SendPlaceCopy.pickOnMap)
    }

    // MARK: - 应用选择

    private func apply(_ selection: SendPlaceSelection, to field: SendPlaceField) {
        setText(selection.name, for: field)
        selections[field] = selection
    }

    /// 把地图选出来的点写进某个位置。
    ///
    /// `MapPickerPoint.displayText` 已经做了「有地址用地址、没有退回坐标」的兜底，
    /// 所以这里直接用它当主地名；`address` 有值时再作为详细地址的第二行。
    private func applyMapPoint(_ point: MapPickerPoint, to field: SendPlaceField) {
        // T636：主名走回填语义（无地址→占位「Selected location」，不拿坐标当名）；
        // 无地址时 detail 显示坐标串（此前传 nil、行里只剩坐标当主名，
        // 用户真机反馈「有一些地点是数字」即此）。
        let name = point.placeNameText
        let detail: String? = (point.address?.isEmpty == false && point.address != name)
            ? point.address
            : (point.address?.isEmpty == false ? nil : point.coordinateText)
        apply(SendPlaceSelection(name: name, detail: detail), to: field)
    }

    // MARK: - 对调

    /// 两行之间的一枚对调按钮。
    ///
    /// 禁用条件：任一方为空。两边都空时对调是空操作，一边空时对调会把
    /// 已填的那个挪到错误的位置 —— 两种都不该让用户点到。
    private var swapRow: some View {
        HStack {
            Spacer()
            // T860：裸 Button + Font.system(size:) → AppPlainButton + AppGlyphView(.swap)。
            AppPlainButton(action: {
                let p = draft.pickup
                draft.pickup = draft.dropoff
                draft.dropoff = p
                // 详细地址跟着换，否则取件行会显示送达地的地址 ——
                // 那是「换了一半」，比不换更容易送错。
                let pickupSelection = selections[.pickup]
                selections[.pickup] = selections[.dropoff]
                selections[.dropoff] = pickupSelection
            }) {
                AppGlyphView(.swap, size: 16, weight: .medium)
                    .foregroundStyle(
                        draft.canSwap ? AppGlassColor.teal : AppGlassColor.ink3
                    )
                    .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                    .contentShape(Rectangle())
            }
            .disabled(!draft.canSwap)
            .accessibilityLabel(SendPlaceCopy.swap)
            Spacer()
        }
        .padding(.vertical, AppSpacing.xs)
    }

    // 底部按钮（T609）已迁外壳 footer，见 `SendPlaceView.body`。
    //
    // 与 Step1（`SendParcelContent`）同构：校验不过就禁用，
    // 而不是允许点、点完再报错（T559）。两步同一形态，用户不用重新学一次。
    //
    // 为什么选「禁用」而不是「点了才提示」：
    //   · Step1 已经是「禁用 + 一条 blocker 提示」的口径，两步不一致本身
    //     就是这次被报的问题之一；
    //   · 允许点会让空表单走「点后校验」路径，那条路径会把
    //     同一句校验错误同时挂到 Pick up、Deliver、按钮下三处（实测 3 条）；
    //   · 禁用后不再走「点后校验」路径，字段级错误是唯一提示来源
    //     （每格一条、各说各缺的那一格），不会再出现同一句话三次。

    // MARK: - 行内拦截

    // T559：这里原来还有一条 `blockerHint`（按钮上方总述）。
    //
    // 实测装配后「Pick up 下 + Deliver 下 + 按钮下」仍有 3 行红字 —— 即使三句
    // 文字已各不相同，用户看到的仍是三条报错，与修复前观感一致。
    // 按卡面「同一处校验只在一个位置呈现」，选择保留**字段级**（它能精确指出
    // 是哪一格没选，总述只能说「两边都要」），删掉按钮下这条总述。
    //
    // 为什么敢删：非颜色提示的要求由字段级红字满足（每格一条、带图标位），
    // 按钮禁用只是状态，不需要再复述一遍原因。
}

// MARK: - 让 sheet(item:) 可用

/// `sheet(item:)` 要求 `Identifiable`。
///
/// 放在 `SendPlaceField` 的 extension 里而不是给它加一个 `var id`：
/// 这个能力只服务于本页的呈现方式，不该成为该枚举对外契约的一部分。
extension SendPlaceField: Identifiable {
    public var id: String { rawValue }
}


// MARK: - 外壳

/// B2 页面外壳。只套 `AppScreen` 与导航，视觉全在 `SendPlaceContent`。
public struct SendPlaceView: View {

    @State private var draft: SendPlaceDraft
    private let locationProvider: LocationProviding
    private let onNext: (SendPlaceDraft) -> Void

    public init(
        initial: SendPlaceDraft = SendPlaceDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (SendPlaceDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initial)
        self.locationProvider = locationProvider
        self.onNext = onNext
    }

    /// 与按钮启用态同源：校验不过直接禁用（T559 口径，#215 迁移后位置在 footer）。
    private var isNextEnabled: Bool {
        draft.validate() == nil
    }

    /// T860：玻璃化后本页不再用 `AppScreen`（它硬编码纯色 canvas 底），
    /// 改为 `AppGlassCanvas` + `ScrollView` + `AppGlassPageHeader`（带返回圆钮与玻璃步骤条）
    /// + `AppFooterBar`。主按钮仍是固定在底部的 `AppButton`（玻璃档），禁用规则不变。
    @Environment(\.dismiss) private var dismiss

    public var body: some View {
        ZStack {
            AppGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: SendPlaceCopy.title,
                        subtitle: SendPlaceCopy.subtitle,
                        backLabel: L10n.text("map.picker.back"),
                        onBack: { dismiss() }
                    )
                    SendPlaceContent(
                        draft: $draft,
                        locationProvider: locationProvider
                    )
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xxl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AppFooterBar {
                // ── 主按钮固定在底栏（T609，照 B1 #215 范例）──
                AppButton(
                    SendPlaceCopy.next,
                    style: .primary,
                    isEnabled: isNextEnabled,
                    glass: true
                ) {
                    // 双保险：即使有人把按钮的 isEnabled 接错，也不会在非法状态下前进。
                    guard isNextEnabled else { return }
                    onNext(draft)
                }
            }
        }
        #if os(iOS)
        // 与首页一致：玻璃页头替代系统导航栏（返回圆钮已由 AppGlassPageHeader 提供）。
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }
}

// MARK: - Previews

#Preview("B2 Places") {
    SendPlaceView()
}

#Preview("B2 Places · 已填") {
    SendPlaceView(initial: SendPlaceDraft(pickup: "Pavilion KL", dropoff: "Mid Valley Megamall"))
}

// MARK: - 演示用定位桩

/// OnwayUI 层的定位桩：固定吉隆坡市中心。
///
/// 为什么放在 OnwayUI 而不是 App 层：`SendPlaceView` / `CarryRouteView` 的
/// `locationProvider` 参数需要一个默认值，而默认值必须是 **OnwayUI 看得见的类型**。
/// App 层的 `LocationMock` 在另一个模块，这里引用不到。
///
/// 真实场景由 `AppDependencies` 注入（Live 用 `LocationServiceLive`，
/// Mock 用 App 层那个桩），这个只服务于 Preview 与页面的默认参数。
public struct PreviewLocationProvider: LocationProviding {

    /// 吉隆坡市中心，与 `MapPickerView` 默认相机一致。
    private static let center = GeoPoint(latitude: 3.1390, longitude: 101.6869)!

    public init() {}

    public func authorization() async -> LocationAuthorization { .authorized }

    public func currentLocation() async -> LocationState {
        .located(LocationFix(point: Self.center, horizontalAccuracyMeters: 45))
    }

    public func locationUpdates() -> AsyncStream<LocationState> {
        AsyncStream { continuation in
            continuation.yield(.located(LocationFix(
                point: Self.center,
                horizontalAccuracyMeters: 45
            )))
        }
    }
}
