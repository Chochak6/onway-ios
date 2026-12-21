// 首页寄件/承运段内容层：品牌画布上的标题、P/D 玻璃地址卡、寄送方式、（T1028）原生分段 Picker。
import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（唯一来源）

/// 首页的全部可见文案与样例数据文案。
public enum HomeCopy {

    // MARK: Sender v3 首页 Send 段（T733）

    /// 地址卡正下方主按钮（定稿 01/08/13 帧）：`Next`（T731 落库键）。
    public static var nextTitle: String { L10n.text("home.send.next") }
    /// T860：玻璃重设计页面大标题（`home.title.send` = `Send`，与设计板 `04-send-home` 的 大号页题同位）。复用既有键，不新增文案。
    public static var pageTitle: String { L10n.text("home.title.send") }

    /// T922：大标题下一行副标（设计 04「把包裹托付给顺路的人」）。
    public static var pageSubtitle: String { L10n.text("home.title.send.subtitle") }
    /// D 行未填联系人时的动作行：`Add recipient details`（定稿 01 帧的 `+ Add recipient details *`； `+` 图标与 `*` 必填标由视图排出）。
    public static var addRecipient: String { L10n.text("home.send.recipient.add") }
    /// `Send as` 行标签（T731 落库键 `send.mode.label`）。
    public static var sendAsLabel: String { L10n.text("send.mode.label") }

    // MARK: T787 空态（设计稿 `01-home-empty-light.png`）

    /// P 行空态占位主行：`Pickup location`。
    public static var pickupPlaceholder: String { L10n.text("home.send.pickup.placeholder") }
    /// P 行空态引导副行：`Search for a place, or pick it on the map`。
    public static var pickupHint: String { L10n.text("home.send.pickup.hint") }
    /// D 行空态占位主行：`Drop-off location`。
    public static var dropoffPlaceholder: String { L10n.text("home.send.dropoff.placeholder") }
    /// D 行空态引导副行：`Where should this parcel be delivered?`。
    public static var dropoffHint: String { L10n.text("home.send.dropoff.hint") }
    /// 空态 Next 下方提示（两侧都空）：`Add a pickup and a drop-off to continue.`。
    public static var emptyHint: String { L10n.text("home.send.empty.hint") }
    /// T789：只缺取件地时的提示：`Add a pickup location to continue.`。
    public static var emptyHintPickup: String { L10n.text("home.send.empty.hint.pickup") }
    /// T789：只缺送达地时的提示：`Add a drop-off location to continue.`。
    public static var emptyHintDropoff: String { L10n.text("home.send.empty.hint.dropoff") }


    public static var senderSheetTitle: String { L10n.text("send.contact.sender.title") }
    public static var senderSheetSubtitle: String { L10n.text("send.contact.sender.subtitle") }
    public static var recipientSheetTitle: String { L10n.text("send.contact.recipient.title") }
    public static var recipientSheetSubtitle: String { L10n.text("send.contact.recipient.subtitle") }
    public static var fullNameLabel: String { L10n.text("send.contact.fullName") }
    public static var phoneLabel: String { L10n.text("send.contact.phoneNumber") }
    public static var phonePlaceholder: String { L10n.text("send.contact.phonePlaceholder") }
    public static var recipientNamePlaceholder: String { L10n.text("send.contact.recipient.namePlaceholder") }
    public static var contactSave: String { L10n.text("send.contact.save") }

    // MARK: 复用组件（CarryHomeView / HomeQuickEntries）仍在使用

    public static var repeatTitle: String { L10n.text("home.quick.repeat") }
    public static var repeatSubtitle: String { L10n.text("home.quick.repeatSample") }
    public static var repeatUnavailable: String { L10n.text("home.quick.repeatUnavailable") }
    public static var repeatCarryTitle: String { L10n.text("home.quick.repeatCarry") }
    public static var savedRoutesTitle: String { L10n.text("home.quick.savedRoutes") }
    public static var historyTitle: String { L10n.text("home.quick.history") }
    public static var comingSoon: String { L10n.text("me.settings.comingSoon") }

    /// 底部边界说明（账户子页 `AccountSubpages` 仍引用 `paymentNote`）。
    public static var paymentNote: String { L10n.text("home.note.cashOnly") }

    // MARK: 悬浮小卡（HomeView 在用）

    public static var activeSubmitted: String { L10n.text("home.active.submitted") }
    public static var activeWaiting: String { L10n.text("home.active.waiting") }
    /// `%@` = 候选数，必须传 String。
    public static func activeCandidates(count: Int) -> String {
        L10n.text("home.active.candidates", [String(count)])
    }
    /// `%@ · %@` = 单号 · 路线。
    public static func activeMeta(orderId: String, route: String) -> String {
        L10n.text("home.active.meta", [orderId, route])
    }

    // MARK: 失败态（SavedRoutesLoader / HomeView 在用）

    public static var errorTitle: String { L10n.text("home.error.title") }
    public static var errorMessage: String { L10n.text("home.error.message") }
    public static var errorRetry: String { L10n.text("home.error.retry") }

    /// 出现即违规的身份语义片段（大小写不敏感）。
    public static let forbiddenIdentityPhrases: [String] = [
        "sender", "carrier",
        "切换身份", "切换模式", "当前身份", "当前模式",
        "你好承运方", "你好，承运方", "承运方",
    ]
}

// MARK: - 分段

/// 首页顶部的两个视图。
public enum HomeSegment: Hashable, Sendable, CaseIterable {
    /// 寄件：我要发一个寄送请求
    case send
    /// 承运：我要发布一条顺路带货路线
    case carry

    /// 分段标签的本地化 key。key 在 catalog 里已存在，值就是动词 Send / Carry。
    public var labelKey: String {
        switch self {
        case .send:  return "home.segment.send"
        case .carry: return "home.segment.carry"
        }
    }
}

// MARK: - 首页 Send 段地址数据（T733）

/// 首页 Send 段地址卡一侧（P / D）的数据（Sender v3 定稿 01/08/13 帧）。
public struct HomeSendAddress: Equatable, Sendable {

    /// 地名（大号主行，如 `Pavilion Kuala Lumpur`）。
    public var name: String
    /// 区域小字（如 `Bukit Bintang, Kuala Lumpur`）；空串 = 不渲染该行。
    public var region: String
    /// 联系人姓名（Full name）；nil / 空 = 未填。
    public var contactName: String?
    /// 联系人电话（Phone number）；nil / 空 = 未填。
    public var contactPhone: String?
    /// 地图选点得到的坐标（T737）；nil = 还没在地图上选过点。
    public var coordinate: GeoPoint?
    /// 楼层 / 单元号（选填，T842 地址详情弹窗新增）。
    public var floorUnit: String

    public init(
        name: String,
        region: String = "",
        contactName: String? = nil,
        contactPhone: String? = nil,
        coordinate: GeoPoint? = nil,
        floorUnit: String = ""
    ) {
        self.name = name
        self.region = region
        self.contactName = contactName
        self.contactPhone = contactPhone
        self.coordinate = coordinate
        self.floorUnit = floorUnit
    }

    /// 地址卡联系人行（`姓名 · 电话`）。姓名或电话任一为空 → nil（不造假行）。
    public var contactLine: String? {
        let name = contactName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let phone = contactPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty, !phone.isEmpty else { return nil }
        return "\(name) · \(phone)"
    }

    /// 定稿 01 帧默认样例：P = Pavilion Kuala Lumpur + 账号本人联系人预填； D = Mid Valley Megamall，联系人未填（D 行显示 `+ Add recipient details *`）。
    public static let samplePickup = HomeSendAddress(
        name: "Pavilion Kuala Lumpur",
        region: "Bukit Bintang, Kuala Lumpur",
        contactName: "Meng Gzuze",
        contactPhone: "+60 12-345 6789",
        coordinate: GeoPoint(latitude: 3.1491, longitude: 101.7135)
    )
    public static let sampleDropoff = HomeSendAddress(
        name: "Mid Valley Megamall",
        region: "Lingkaran Syed Putra, Kuala Lumpur",
        coordinate: GeoPoint(latitude: 3.1186, longitude: 101.6761)
    )
}

// MARK: - 首页底部条共享度量（T1008）

/// 寄件 `HomeSendFooter` 与承运 `HomeCarryFooter` 共用的底部条度量。
///
/// 用户实机反馈：两页「下一步」按钮与提示行的上下间距不一样（承运按钮整体低 4pt、
/// 按钮到提示的间距少 4pt）。根因是两个 footer 各写各的提示上间距（寄件 10、承运 6）。
/// 这里收成**唯一常量**，两页都引用它，改一处两页同步。
public enum HomeFooterMetrics {
    /// 主按钮 → 提示文字的上间距（设计 `.hintline{margin-top:10px}`）。
    public static let hintTopGap: CGFloat = 10
}

// MARK: - 首页内容

private enum AddressTileSpec {

    /// `.hintline{margin-top:10px;text-align:center;font-size:13px;color:var(--ink2)}`
    static let emptyHintTopGap: CGFloat = 10
    /// `.tile{background:var(--tile)}`。
    static let radius: CGFloat = 20
    static let paddingVertical: CGFloat = 12
    static let paddingHorizontal: CGFloat = 13
    static let contentGap: CGFloat = 11
    /// `.mark{width:28px;height:28px;font-size:12px;font-weight:700;margin-top:1px}`
    static let markSize: CGFloat = 28
    static let markTopInset: CGFloat = 1
    /// `.threadwrap{height:30px}` / `.dash{left:27px;border-left:2px dotted}`
    static let threadHeight: CGFloat = 30
    static let threadInset: CGFloat = 27
    static let threadWidth: CGFloat = 2
    /// `.mapbtn{width:40px;height:40px;border-radius:13px}` / `.mapbtn svg{width:22px;height:22px}`
    static let mapSize: CGFloat = 40
    static let mapRadius: CGFloat = 13
    static let mapIconSize: CGFloat = 22
    /// `.swap{width:36px;height:36px;border:1px solid;shadow 0 3px 8px rgba(15,23,42,.09)}`
    static let swapSize: CGFloat = 36
    static let swapShadowRadius: CGFloat = 8
    static let swapShadowY: CGFloat = 3
}

public struct HomeContent<CarryContent: View>: View {

    // MARK: 依赖（全部由 HomeView 装配；默认值＝定稿样例，便于预览与快照）

    private let segment: HomeSegment
    private let onSelectSegment: (HomeSegment) -> Void
    private let carryContent: CarryContent

    private let pickup: HomeSendAddress
    private let dropoff: HomeSendAddress
    private let serviceMode: SendServiceMode

    private let onTapPickup: () -> Void
    private let onTapDropoff: () -> Void
    private let onPickupMap: () -> Void
    private let onDropoffMap: () -> Void
    private let onSwap: () -> Void
    private let onSelectServiceMode: (SendServiceMode) -> Void
    private let onNext: () -> Void

    public init(
        segment: HomeSegment = .send,
        onSelectSegment: @escaping (HomeSegment) -> Void = { _ in },
        @ViewBuilder carryContent: () -> CarryContent,
        pickup: HomeSendAddress = .samplePickup,
        dropoff: HomeSendAddress = .sampleDropoff,
        serviceMode: SendServiceMode = .pooled,
        onTapPickup: @escaping () -> Void = {},
        onTapDropoff: @escaping () -> Void = {},
        onPickupMap: @escaping () -> Void = {},
        onDropoffMap: @escaping () -> Void = {},
        onSwap: @escaping () -> Void = {},
        onSelectServiceMode: @escaping (SendServiceMode) -> Void = { _ in },
        onNext: @escaping () -> Void = {}
    ) {
        self.segment = segment
        self.onSelectSegment = onSelectSegment
        self.carryContent = carryContent()
        self.pickup = pickup
        self.dropoff = dropoff
        self.serviceMode = serviceMode
        self.onTapPickup = onTapPickup
        self.onTapDropoff = onTapDropoff
        self.onPickupMap = onPickupMap
        self.onDropoffMap = onDropoffMap
        self.onSwap = onSwap
        self.onSelectServiceMode = onSelectServiceMode
        self.onNext = onNext
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            segmentControl
            content
        }
    }

    // MARK: - 分段 / 段内容

    // T1028（Hybrid 预览 A）：顶部「寄件 / 承运」与「拼单 / 独享」改用**原生** `Picker(.segmented)`，
    // 其余品牌元素（画布/标题/地址卡/互换/地图钮/主按钮/提示）保持不变。
    private var segmentControl: some View {
        Picker("", selection: Binding(get: { segment }, set: { onSelectSegment($0) })) {
            ForEach(HomeSegment.allCases, id: \.self) { option in
                Text(L10n.text(option.labelKey)).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    @ViewBuilder
    private var content: some View {
        switch segment {
        case .send: sendContent
        case .carry: carryContent
        }
    }

    // MARK: - Send 段（T733）

    private var sendContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            titleBlock
            addressSection
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(HomeCopy.pageTitle)
                .appGlassType(.t40)
                .foregroundStyle(AppGlassColor.ink)
                .accessibilityAddTraits(.isHeader)
            // T922：设计 04 大标题下副标（与 AppGlassPageHeader 副标同档：t15 / ink2）。
            Text(HomeCopy.pageSubtitle)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var addressSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            addressTileGroup
            sendAsRow
        }
    }

    private var addressTileGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            addressTile(
                letter: "P",
                address: pickup,
                isPickup: true,
                onTapRow: onTapPickup,
                onTapMap: onPickupMap
            )
            swapThread
            addressTile(
                letter: "D",
                address: dropoff,
                isPickup: false,
                onTapRow: onTapDropoff,
                onTapMap: onDropoffMap
            )
        }
    }

    private func addressTile(
        letter: String,
        address: HomeSendAddress,
        isPickup: Bool,
        onTapRow: @escaping () -> Void,
        onTapMap: @escaping () -> Void
    ) -> some View {
        addressRowContent(
            letter: letter,
            address: address,
            isPickup: isPickup,
            onTapRow: onTapRow,
            onTapMap: onTapMap
        )
        .padding(.vertical, AddressTileSpec.paddingVertical)
        .padding(.horizontal, AddressTileSpec.paddingHorizontal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    private var swapThread: some View {
        ZStack {
            HStack(spacing: 0) {
                verticalThread
                    .padding(.leading, AddressTileSpec.threadInset - AddressTileSpec.threadWidth / 2)
                Spacer(minLength: 0)
            }
        }
        .frame(height: AddressTileSpec.threadHeight)
        .frame(maxWidth: .infinity)
        .overlay(swapButton)
        .zIndex(1)
    }

    private var swapButton: some View {
        AppPlainButton(action: onSwap) {
            AppGlyphView(.swap, size: 18, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: AddressTileSpec.swapSize, height: AddressTileSpec.swapSize)
                .glassSurface(.glassStrong, radius: AppRadius.capsule)
                .contentShape(Circle())
        }
        .accessibilityLabel(L10n.text("send.place.swap"))
    }

    private var verticalThread: some View {
        let isBlank = isEmptyAddressCard
        return Path { path in
            path.move(to: CGPoint(x: AddressTileSpec.threadWidth / 2, y: 0))
            path.addLine(to: CGPoint(x: AddressTileSpec.threadWidth / 2, y: AddressTileSpec.threadHeight))
        }
        .stroke(
            isBlank ? AppGlassColor.ink3.opacity(0.45) : AppGlassColor.teal,
            style: StrokeStyle(
                lineWidth: AddressTileSpec.threadWidth,
                lineCap: .round,
                dash: isBlank ? [4, 4] : [0.01, 4]
            )
        )
        .frame(width: AddressTileSpec.threadWidth, height: AddressTileSpec.threadHeight)
        .accessibilityHidden(true)
    }

    private func addressRowContent(
        letter: String,
        address: HomeSendAddress,
        isPickup: Bool,
        onTapRow: @escaping () -> Void,
        onTapMap: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: AddressTileSpec.contentGap) {
            AppPlainButton(action: onTapRow) {
                HStack(alignment: .top, spacing: AddressTileSpec.contentGap) {
                    addressBadge(letter: letter, isPickup: isPickup)
                        .fixedSize()
                        .layoutPriority(0)

                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        if isEmpty(address) {
                            Text(isPickup ? HomeCopy.pickupPlaceholder : HomeCopy.dropoffPlaceholder)
                                .appGlassType(.t17)
                                .fontWeight(.medium)
                                .foregroundStyle(AppGlassColor.ink3)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)

                            Text(isPickup ? HomeCopy.pickupHint : HomeCopy.dropoffHint)
                                .appGlassType(.t15)
                                .foregroundStyle(AppGlassColor.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        } else {
                            Text(address.name)
                                .appGlassType(.t17)
                                .fontWeight(.semibold)
                                .foregroundStyle(AppGlassColor.ink)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)

                            if let region = trimmed(address.region) {
                                Text(region)
                                    .appGlassType(.t15)
                                    .foregroundStyle(AppGlassColor.ink2)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }

                            contactRow(for: address, isPickup: isPickup)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                }
                .contentShape(Rectangle())
            }

            mapButton(action: onTapMap)
        }
    }

    private func addressBadge(letter: String, isPickup: Bool) -> some View {
        Text(letter)
            .font(AppGlassType.t13.font.weight(.bold))
            .foregroundStyle(isPickup ? AppGlassColor.teal : AppGlassColor.btnInk)
            .frame(width: AddressTileSpec.markSize, height: AddressTileSpec.markSize)
            .background {
                Circle().fill(isPickup ? AppGlassColor.soft : AppGlassColor.teal)
            }
            .padding(.top, AddressTileSpec.markTopInset)
            .accessibilityHidden(true)
    }

    /// 联系人行（`姓名 · 电话`，1 行 tail 截断、`layoutPriority(1)`、不被地图钮/圆标压缩）； D 行未填时显示 `+ Add recipient details *`（主色动作行，不编姓名）。
    @ViewBuilder
    private func contactRow(for address: HomeSendAddress, isPickup: Bool) -> some View {
        if let line = address.contactLine {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                AppGlyphView(.user, size: 13, weight: .regular)
                    .foregroundStyle(AppGlassColor.ink2)
                    .accessibilityHidden(true)
                Text(line)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
            }
        } else if !isPickup {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                AppGlyphView(.plus, size: 15, weight: .semibold)
                    .foregroundStyle(AppGlassColor.teal)
                    .accessibilityHidden(true)
                Text("\(HomeCopy.addRecipient) *")
                    .appGlassType(.t15)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.teal)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(HomeCopy.addRecipient) *")
        }
    }

    private func mapButton(action: @escaping () -> Void) -> some View {
        AppPlainButton(action: action) {
            AppGlyphView(.map, size: AddressTileSpec.mapIconSize, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: AddressTileSpec.mapSize, height: AddressTileSpec.mapSize)
                .glassSurface(.glassStrong, radius: AppGlassRadius.iconButton)
                .contentShape(Rectangle().inset(by: -(AppTouchTarget.minimum - AddressTileSpec.mapSize) / 2))
        }
        .fixedSize()
        .layoutPriority(0)
        .accessibilityLabel(L10n.text("send.place.pickOnMap"))
    }



    private var sendAsRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(HomeCopy.sendAsLabel)
                .appGlassType(.t17)
                .fontWeight(.semibold)
                .foregroundStyle(AppGlassColor.ink)
                .fixedSize(horizontal: true, vertical: false)

            Picker("", selection: Binding(get: { serviceMode }, set: { onSelectServiceMode($0) })) {
                ForEach(SendServiceMode.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)
        }
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.xs)
    }

    private func isEmpty(_ address: HomeSendAddress) -> Bool {
        trimmed(address.name) == nil
    }

    private var isEmptyAddressCard: Bool {
        isEmpty(pickup) || isEmpty(dropoff)
    }

    private func trimmed(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}


// MARK: - Send 段底部「下一步」悬浮条（T922 · 设计 04/05：贴底部 TabBar 上方）

/// 首页 Send 段的底部悬浮条：主按钮 + 空态提示。由 `HomeView` 放进 `safeAreaInset` 固定底部，
/// 不再紧跟「寄送方式」行（设计 04/05 中它贴近底部 TabBar）。
public struct HomeSendFooter: View {

    private let pickup: HomeSendAddress
    private let dropoff: HomeSendAddress
    private let onNext: () -> Void

    public init(
        pickup: HomeSendAddress,
        dropoff: HomeSendAddress,
        onNext: @escaping () -> Void
    ) {
        self.pickup = pickup
        self.dropoff = dropoff
        self.onNext = onNext
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AppButton(HomeCopy.nextTitle, style: .primary, glass: true) {
                onNext()
            }
            .disabled(isEmptyAddressCard)

            if isEmptyAddressCard {
                Text(addressHint)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, HomeFooterMetrics.hintTopGap)
            }
        }
    }

    private func isEmpty(_ address: HomeSendAddress) -> Bool {
        trimmed(address.name) == nil
    }

    private var isEmptyAddressCard: Bool {
        isEmpty(pickup) || isEmpty(dropoff)
    }

    private var addressHint: String {
        switch (isEmpty(pickup), isEmpty(dropoff)) {
        case (true, true): return HomeCopy.emptyHint
        case (true, false): return HomeCopy.emptyHintPickup
        case (false, true): return HomeCopy.emptyHintDropoff
        case (false, false): return ""
        }
    }

    private func trimmed(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

// MARK: - 无承运内容的构造（快照 / Preview / 测试）

extension HomeContent where CarryContent == EmptyView {
    /// 不传承运段（Carry 段渲染空白）；Send 段参数与主构造一致，全部带默认值。
    public init(
        segment: HomeSegment = .send,
        onSelectSegment: @escaping (HomeSegment) -> Void = { _ in },
        pickup: HomeSendAddress = .samplePickup,
        dropoff: HomeSendAddress = .sampleDropoff,
        serviceMode: SendServiceMode = .pooled,
        onTapPickup: @escaping () -> Void = {},
        onTapDropoff: @escaping () -> Void = {},
        onPickupMap: @escaping () -> Void = {},
        onDropoffMap: @escaping () -> Void = {},
        onSwap: @escaping () -> Void = {},
        onSelectServiceMode: @escaping (SendServiceMode) -> Void = { _ in },
        onNext: @escaping () -> Void = {}
    ) {
        self.init(
            segment: segment,
            onSelectSegment: onSelectSegment,
            carryContent: { EmptyView() },
            pickup: pickup,
            dropoff: dropoff,
            serviceMode: serviceMode,
            onTapPickup: onTapPickup,
            onTapDropoff: onTapDropoff,
            onPickupMap: onPickupMap,
            onDropoffMap: onDropoffMap,
            onSwap: onSwap,
            onSelectServiceMode: onSelectServiceMode,
            onNext: onNext
        )
    }
}

/// 三行入口复用组件（T481）：重复上次 / 已保存路线 / 历史。
public struct HomeQuickEntries: View {

    private let onRepeat: () -> Void
    private let onSavedRoutes: (() -> Void)?
    private let onHistory: (() -> Void)?
    private let repeatTitle: String
    private let repeatSubtitle: String?

    public init(
        onRepeat: @escaping () -> Void = {},
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil,
        repeatTitle: String = HomeCopy.repeatTitle,
        repeatSubtitle: String? = HomeCopy.repeatSubtitle
    ) {
        self.onRepeat = onRepeat
        self.onSavedRoutes = onSavedRoutes
        self.onHistory = onHistory
        self.repeatTitle = repeatTitle
        self.repeatSubtitle = repeatSubtitle
    }

    public var body: some View {
        VStack(spacing: 0) {
            AppListRow(
                symbol: AppIcon.Field.retry,
                title: repeatTitle,
                value: HomeCopy.repeatUnavailable,
                announcesAsButton: false
            )
            .padding(.vertical, AppSpacing.sm)

            AppFormDivider()

            if let onSavedRoutes {
                AppPlainButton(action: onSavedRoutes) {
                    AppListRow(
                        symbol: AppIcon.Field.saved,
                        title: HomeCopy.savedRoutesTitle,
                        showsChevron: true,
                        announcesAsButton: false
                    )
                    .padding(.vertical, AppSpacing.sm)
                    .contentShape(Rectangle())
                }
            } else {
                AppListRow(
                    symbol: AppIcon.Field.saved,
                    title: HomeCopy.savedRoutesTitle,
                    value: HomeCopy.comingSoon,
                    announcesAsButton: false
                )
                .padding(.vertical, AppSpacing.sm)
            }

            AppFormDivider()

            if let onHistory {
                AppPlainButton(action: onHistory) {
                    AppListRow(
                        symbol: AppIcon.Field.timeline,
                        title: HomeCopy.historyTitle,
                        showsChevron: true,
                        announcesAsButton: false
                    )
                    .padding(.vertical, AppSpacing.sm)
                    .contentShape(Rectangle())
                }
            } else {
                AppListRow(
                    symbol: AppIcon.Field.timeline,
                    title: HomeCopy.historyTitle,
                    value: HomeCopy.comingSoon,
                    announcesAsButton: false
                )
                .padding(.vertical, AppSpacing.sm)
            }
        }
    }
}

// MARK: - Previews

#Preview("Home · 设计图形态") {
    HomeContent()
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.background)
}

#Preview("Home · 深色") {
    HomeContent()
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.background)
        .preferredColorScheme(.dark)
}
