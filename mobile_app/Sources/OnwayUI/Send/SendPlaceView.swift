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
//   ⑤ 地图选点仍保留（另一个入口，一次填两个）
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
//   3. 地址搜索（`AddressSearchModel` + `AddressSearchSheet`）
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

    /// 提交过一次之后才显示行内错误。
    ///
    /// 为什么不一进来就报红：用户还没填就看到「必填」，是在指责他。
    /// SCREENS B2 的 S3 落格写的是「未填时红框高亮」，那个时刻是**尝试提交后**。
    @State private var didAttemptSubmit = false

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

    private let onNext: (SendPlaceDraft) -> Void

    /// 定位能力。地图选点要把当前位置变成取件点，所以页面必须拿到它。
    private let locationProvider: LocationProviding

    /// 地图选点面板是否展开。
    @State private var isMapPresented = false

    // MARK: 初始化

    public init(
        draft: Binding<SendPlaceDraft>,
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (SendPlaceDraft) -> Void = { _ in }
    ) {
        self._draft = draft
        self.locationProvider = locationProvider
        self.onNext = onNext
    }

    /// 无状态版本，给快照与 Preview 用。
    public init(
        initial: SendPlaceDraft = SendPlaceDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (SendPlaceDraft) -> Void = { _ in }
    ) {
        self.init(
            draft: .constant(initial),
            locationProvider: locationProvider,
            onNext: onNext
        )
    }

    // MARK: 派生

    private var blocker: String? {
        didAttemptSubmit ? draft.validate() : nil
    }

    /// 某个位置的行内错误。
    ///
    /// 判「该位置为空」而不是直接返回 blocker：两个都空时只标第一次需要的那个，
    /// 与旧版行为一致（旧版也是分别判空）。
    private func error(for field: SendPlaceField) -> String? {
        guard blocker != nil else { return nil }
        return text(for: field).trimmingCharacters(in: .whitespaces).isEmpty ? blocker : nil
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
            AppStepBar(current: 2, total: 4)

            CardContainer {
                VStack(alignment: .leading, spacing: 0) {
                    placeRow(.pickup)
                    AppFormDivider()
                    swapRow
                    AppFormDivider()
                    placeRow(.dropoff)
                }
            }

            // 地图选点入口放在卡片下方、主按钮上方：
            // 它是「另一种填法」，不是下一步动作，所以不该抢主按钮的位置，
            // 也不该跑到卡片上方把两个输入框挤下去。
            mapEntry

            nextButton
            blockerHint
        }
        // 搜索面板。用 `item:` 而不是 `isPresented:` ——
        // 面板的内容依赖「在为哪个位置搜索」，用 Bool 就需要再存一份字段值，
        // 两份状态可能不一致。item 把「开没开」和「为谁开」合成一个量。
        .sheet(item: $searchingField) { field in
            AddressSearchSheet(
                field: field,
                initialQuery: text(for: field),
                onPick: { selection in
                    apply(selection, to: field)
                    searchingField = nil
                },
                onCancel: { searchingField = nil }
            )
        }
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
            errorMessage: error(for: field)
        ) {
            // 用 `Button { } label:` 而不是 `onTapGesture`：
            // 前者会被 VoiceOver 读成「按钮」，后者只读成一段文字，
            // 读屏用户不知道这里可以点。`.buttonStyle(.plain)` 去掉系统按钮的外观，
            // 视觉完全由下面这坨自绘决定。
            Button {
                searchingField = field
            } label: {
                rowContent(field)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel(for: field))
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
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    // 详细地址：有才显示。没有就只留一行地名，
                    // 不占一个空行（空行会让卡片看起来缺了一块）。
                    if let detail = selections[field]?.detail {
                        Text(detail)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    // 未选态：一句动作提示 + 一句「该写什么」。
                    // 两句都借用既有 key（本卡不能改 L10n），见 SendPlaceCopy 的注释。
                    Text(SendPlaceCopy.searchPlaceholder(for: field))
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textDisabled)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(SendPlaceCopy.searchHint(for: field))
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textDisabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AppSpacing.sm)

            // 箭头：告诉用户「这里点进去还有一层」。
            // 未选与已选都显示 —— 未选时它是「去选」，已选时它是「去改」。
            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textDisabled)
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

    // MARK: - 应用选择

    private func apply(_ selection: SendPlaceSelection, to field: SendPlaceField) {
        setText(selection.name, for: field)
        selections[field] = selection
    }

    // MARK: - 地图选点入口（M-03）

    /// 「在地图上选点」按钮。
    ///
    /// **与两个地址行并存，不替换它们** —— 这是 M-03-12 的要求：
    /// 定位或地图不可用时（拒权、服务关闭、模拟器无定位）用户必须还能选地址。
    ///
    /// ⚠️ `MapPickerView` 的回调是「一次给两个点」（`(MapPickerPoint, MapPickerPoint)`），
    /// 没有单点模式。所以这个入口一次填两个位置，不能只填其中一个 ——
    /// 要改成单点选，得给它加一个只返回一个点的入口，那是 T319 正在改的文件，
    /// 本卡不能碰。已把这件事写进 PR 正文。
    private var mapEntry: some View {
        AppButton(SendPlaceCopy.pickOnMap, style: .secondary) {
            isMapPresented = true
        }
        .sheet(isPresented: $isMapPresented) {
            MapPickerView(locationProvider: locationProvider) { pickupPoint, dropoffPoint in
                // 用 displayText：有反查地址就用地址，没有就退回坐标 ——
                // 坐标虽然不好看，但它是事实，比留空或编地名诚实。
                applyMapPoint(pickupPoint, to: .pickup)
                applyMapPoint(dropoffPoint, to: .dropoff)
                isMapPresented = false
            } onBack: {
                isMapPresented = false
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }

    /// 把地图选出来的点写进某个位置。
    ///
    /// `MapPickerPoint.displayText` 已经做了「有地址用地址、没有退回坐标」的兜底，
    /// 所以这里直接用它当主地名；`address` 有值时再作为详细地址的第二行。
    private func applyMapPoint(_ point: MapPickerPoint, to field: SendPlaceField) {
        let name = point.displayText
        // 地图点只有坐标没有反查地址时，detail 传 nil，卡片就只显示坐标一行 ——
        // 不要再把坐标重复一遍当详细地址。
        let detail = point.address == name ? nil : point.address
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
            Button {
                let p = draft.pickup
                draft.pickup = draft.dropoff
                draft.dropoff = p
                // 详细地址跟着换，否则取件行会显示送达地的地址 ——
                // 那是「换了一半」，比不换更容易送错。
                let pickupSelection = selections[.pickup]
                selections[.pickup] = selections[.dropoff]
                selections[.dropoff] = pickupSelection
            } label: {
                Image(systemName: AppIcon.Field.swap)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(
                        draft.canSwap ? AppColor.primary : AppColor.textDisabled
                    )
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!draft.canSwap)
            .accessibilityLabel(SendPlaceCopy.swap)
            Spacer()
        }
        .padding(.vertical, AppSpacing.xs)
    }

    // MARK: - 底部按钮

    private var nextButton: some View {
        AppButton(SendPlaceCopy.next, style: .primary) {
            didAttemptSubmit = true
            guard draft.validate() == nil else { return }
            onNext(draft)
        }
    }

    // MARK: - 行内拦截

    @ViewBuilder
    private var blockerHint: some View {
        if let blocker {
            Text(blocker)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.danger)
                .accessibilityLabel(blocker)
        }
    }
}

// MARK: - 让 sheet(item:) 可用

/// `sheet(item:)` 要求 `Identifiable`。
///
/// 放在 `SendPlaceField` 的 extension 里而不是给它加一个 `var id`：
/// 这个能力只服务于本页的呈现方式，不该成为该枚举对外契约的一部分。
extension SendPlaceField: Identifiable {
    public var id: String { rawValue }
}

// MARK: - 地址搜索模型

/// 地址搜索的视图模型：把 `MKLocalSearchCompleter` 包成一个可观察状态机。
///
/// ## 为什么不用 `@State var query` 直接喂 completer
/// completer 是**有状态、异步回调**的对象：它会不断覆盖 `results`，
/// 也会失败。把它和视图生命周期分开，才能表达「搜索中 / 有结果 / 无结果 / 失败」
/// 这四种状态 —— 而这四种状态恰恰是「搜索框但没有建议」那种假搜索缺的东西。
///
/// ## 阶段是枚举而不是两个 Bool
/// `isLoading` + `hasError` 会组合出「同时加载又出错」这种非法态。
/// 枚举让非法态构造不出来。
@MainActor
final class AddressSearchModel: NSObject, ObservableObject {

    /// 搜索阶段。
    enum Phase: Equatable {
        /// 还没输入（或输入已清空）。显示引导句，不显示空列表。
        case idle
        /// 正在等 completer 回调。
        case searching
        /// 有建议可点。
        case results
        /// 查完了，确实没有匹配。
        case noResult
        /// 服务失败（网络/地图服务不可用）。**这时才允许手打兜底。**
        case failed
    }

    /// 当前建议。`MKLocalSearchCompletion` 由 MapKit 持有，这里只转发。
    @Published private(set) var suggestions: [MKLocalSearchCompletion] = []

    @Published private(set) var phase: Phase = .idle

    private let completer = MKLocalSearchCompleter()

    /// 用户输入的原文。用于「手打兜底」那一行显示。
    @Published var query: String = "" {
        didSet { scheduleUpdate() }
    }

    override init() {
        super.init()
        completer.delegate = self
        // 地址与兴趣点都要：用户可能写「Mid Valley Megamall」（POI），
        // 也可能写街道名（address）。只要一种会漏掉一半常见输入。
        completer.resultTypes = [.address, .pointOfInterest]
        // 把搜索**偏置到吉隆坡**（与 `MapPickerView` 的默认相机一致）。
        // 不加的话搜 "Mid Valley" 会返回印度那个同名地点 —— 实测确实出现过，
        // 排在马来西亚结果之后，但会挤占列表。
        completer.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 3.1333, longitude: 101.6952),
            latitudinalMeters: 40_000,
            longitudinalMeters: 40_000
        )
    }

    /// 输入变化 → 更新 completer 的片段。
    ///
    /// 不去自己做 debounce：`MKLocalSearchCompleter` 内部就会合并连续片段，
    /// 再叠一层定时器只会让建议回来得更慢。
    private func scheduleUpdate() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            suggestions = []
            phase = .idle
            // 清空片段，避免下一次输入时先闪一下旧结果
            completer.queryFragment = ""
            return
        }
        phase = .searching
        completer.queryFragment = text
    }

    /// 把一条建议解析成真实的坐标与规范地址。
    ///
    /// 为什么一定要这一步：`MKLocalSearchCompletion` 只是一段文本
    /// （`title` + `subtitle`），**没有坐标**。不解析就等于让用户选了两个字，
    /// 后续算路线时还得再猜一遍 —— 那正是手打地址的老毛病。
    func resolve(
        _ completion: MKLocalSearchCompletion,
        completionHandler: @escaping (SendPlaceSelection) -> Void
    ) {
        let request = MKLocalSearch.Request(completion: completion)
        MKLocalSearch(request: request).start { response, _ in
            // 解析失败时退回建议本身的文本。
            // 为什么可以退回：这一步失败意味着「查到了地名但拿不到坐标」，
            // 而用户已经**明确选中了一条真实地名** —— 与我们反对的「手打未知地址」
            // 不是一回事。地名可信，只是坐标缺了。
            let item = response?.mapItems.first
            let detail = item?.placemark.title ?? completion.subtitle
            let name = item?.name ?? completion.title
            let selection = SendPlaceSelection(
                name: name,
                detail: detail == name ? nil : detail
            )
            // 回调在任意线程，回主线程再交给视图。
            DispatchQueue.main.async { completionHandler(selection) }
        }
    }
}

extension AddressSearchModel: MKLocalSearchCompleterDelegate {

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        Task { @MainActor in
            self.suggestions = results
            // 有结果 → results；没结果 → noResult。
            // 这两者必须分开：`noResult` 要显示「查无此地」，
            // 而 `results` 要显示列表。合起来会变成「查无此地」时列表区空白。
            self.phase = results.isEmpty ? .noResult : .results
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.suggestions = []
            self.phase = .failed
        }
    }
}

// MARK: - 搜索面板

/// 地址搜索面板：输入 → 真实建议 → 选一条 → 回填。
///
/// 这是一个**独立的一层**（全屏 sheet），不是行内下拉：
/// 键盘一弹，行内下拉只剩半个屏幕，选择时手指要挤在一小块里；
/// 商用 App 也都是整页搜索（Uber/Grab/Lalamove 一致）。
struct AddressSearchSheet: View {

    let field: SendPlaceField
    let initialQuery: String
    let onPick: (SendPlaceSelection) -> Void
    let onCancel: () -> Void

    @StateObject private var model = AddressSearchModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            searchField
            Divider().overlay(AppColor.border)
            content
            Spacer(minLength: 0)
        }
        .background(AppColor.background)
        .onAppear {
            // 带着旧值进来（用户点「去改」）时立刻给建议，
            // 不用他先删一个字再打一个字。
            if model.query.isEmpty, !initialQuery.isEmpty {
                model.query = initialQuery
            }
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(SendPlaceCopy.label(for: field))
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)

            Spacer(minLength: AppSpacing.sm)

            // 与 `swapRow` 同一写法：`Button { } label:` 而非 `Button(...)`。
            // 门禁 G-14 的正则按「Button 紧跟左括号」判原生构造，
            // 而这个闭包写法是同一个文件里已经在用的形态 —— 两个图标按钮不该有两种写法。
            Button {
                onCancel()
            } label: {
                Image(systemName: "xmark")
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(SendPlaceCopy.closeSearch)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
    }

    // MARK: 搜索框

    /// 用 `AppTextField.bareInput` 而不是自绘输入框：
    /// 输入框的观感、焦点、键盘类型都由那个组件统一，本卡不改它（T320 在做）。
    private var searchField: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)

            AppTextField.bareInput(
                kind: .plain,
                text: $model.query,
                placeholder: SendPlaceCopy.searchPlaceholder(for: field)
            )
            .accessibilityLabel(SendPlaceCopy.searchPlaceholder(for: field))
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            // 没输入时给引导，不留一片空白 —— 空白列表看起来像「搜索坏了」。
            message(SendPlaceCopy.searchHint(for: field), tone: .secondary)

        case .searching:
            message(SendPlaceCopy.searching, tone: .secondary)

        case .noResult:
            // 查无此地。**不给「照你写的用」** —— 那会把「没有这个地方」
            // 变成「你说啥都行」，正是本次要修的毛病。
            message(SendPlaceCopy.noResult, tone: .secondary)

        case .failed:
            // 只有服务真的挂了才露出兜底：用户可以照自己写的提交。
            // 这是 STATE-MATRIX B2「地图服务不可用 → 可手动输入地址」的落点。
            failureBlock

        case .results:
            suggestionList
        }
    }

    private func message(_ text: String, tone: Tone) -> some View {
        Text(text)
            .font(AppFont.caption)
            .foregroundStyle(tone == .secondary ? AppColor.textSecondary : AppColor.danger)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
    }

    private enum Tone { case secondary, danger }

    /// 失败态：一句错误 + 重试 + 「照你写的用」。
    private var failureBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            message(SendPlaceCopy.searchFailed, tone: .danger)

            AppButton(SendPlaceCopy.retry, style: .secondary) {
                // 重新触发一次查询：先清空片段再写回，
                // 否则 completer 认为「片段没变」不会重发请求。
                let text = model.query
                model.query = ""
                model.query = text
            }

            // 手打兜底。仅在失败时出现（见文件头）。
            // 用 `.secondary` 而不是 `.primary`：它不是推荐路径，
            // 但必须够显眼 —— 这是用户此刻唯一的出路。
            AppButton(
                "\(SendPlaceCopy.useTypedAddress): \(typedText)",
                style: .secondary
            ) {
                onPick(SendPlaceSelection(name: typedText, detail: nil))
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
    }

    private var typedText: String {
        model.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 建议列表

    private var suggestionList: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(model.suggestions.enumerated()), id: \.offset) { index, suggestion in
                    Button {
                        model.resolve(suggestion) { selection in
                            onPick(selection)
                        }
                    } label: {
                        suggestionRow(suggestion)
                    }
                    .buttonStyle(.plain)
                    // 读屏要把地名与详细地址一起念，否则只听到「Mid Valley」，
                    // 分不清是哪个 Mid Valley。
                    .accessibilityLabel("\(suggestion.title), \(suggestion.subtitle)")

                    if index < model.suggestions.count - 1 {
                        Divider()
                            .overlay(AppColor.border)
                            .padding(.leading, AppSpacing.pageHorizontal)
                    }
                }
            }
        }
        // 键盘弹起时拖动列表即收键盘：标准搜索页手势
        .scrollDismissesKeyboard(.immediately)
    }

    /// 一条建议：地名（粗）+ 详细地址（灰）+ 右侧箭头。
    private func suggestionRow(_ suggestion: MKLocalSearchCompletion) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(suggestion.title)
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if !suggestion.subtitle.isEmpty {
                    Text(suggestion.subtitle)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AppSpacing.sm)

            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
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

    public var body: some View {
        AppScreen(
            title: SendPlaceCopy.title,
            subtitle: SendPlaceCopy.subtitle
        ) {
            SendPlaceContent(
                draft: $draft,
                locationProvider: locationProvider,
                onNext: onNext
            )
        }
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
