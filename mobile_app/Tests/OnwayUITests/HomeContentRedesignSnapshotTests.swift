import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwaySnapshotSupport
import OnwayDomain

/// 首页 Send 段（Sender v3 定稿 01/08/13 帧，T733）的像素基线、文本边界与接线结构断言。
///
/// T733 起首页 Send 段只留：`Send / Carry` 分段 → 地址卡（P/D 行含联系人圆标/地名/区域/
/// 联系人行、右侧地图圆钮、竖向点线 + 居中互换圆钮、卡底内嵌 `Send as [Pooled | Charter]`）
/// → 地址卡正下方约 16pt 的全宽深底 `Next`。旧入口卡 / 问候语 / 进行中列表 / 四态样例数据
/// 全部移除（类型一并删除）；`Carry` 段与底部悬浮卡逻辑未动。
///
/// 像素基线名：
///   · `HomeContent_redesign_default(_dark)`：重录（定稿 01 帧默认态：P 预填账号本人联系人，
///     D 未填 → `+ Add recipient details *`）
///   · `HomeContent_recipientFilled`：定稿 13 帧态（D 已填 Amir Rahman · +60 12-987 6543）
///   · `HomeContent_charter`：Send as 选 Charter
///   · `HomeContent_longText` / `HomeContent_longText_ax1`：§4 文本边界（长地名/区域/联系人）
final class HomeContentRedesignSnapshotTests: XCTestCase {

    /// 内容层画布（AppScreen 内容槽宽 393；高 720 足以容纳分段 + 地址卡 + Next + 余量）。
    private let canvasSize = CGSize(width: 393, height: 720)

    // MARK: - 像素基线

    @MainActor
    func testHomeSendDefault() throws {
        try SnapshotHarness.assert(
            stage(HomeContent()),
            name: "HomeContent_redesign_default",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    /// T789：**任一侧**缺地址 → Next 必须禁用（原先 `&&` 导致只填 P、D 空时仍可点，
    /// 用户一路填到 Review 提交才被 `sendNeedMapPin` 拦，白填一遍）。
    @MainActor
    func testHomeSendPartialPickupOnlyDisablesNext() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(pickup: .samplePickup, dropoff: HomeSendAddress(name: ""))),
            name: "HomeContent_partialPickupOnly",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    /// T789：源码层铁律 —— 判空必须是 `||`（任一侧缺即拦），不是 `&&`。
    func testEmptyAddressCardUsesOrNotAnd() throws {
        let body = try codeLines(of: "Sources/OnwayUI/Home/HomeContent.swift").joined(separator: "\n")
        XCTAssertTrue(body.contains("isEmpty(pickup) || isEmpty(dropoff)"),
                      "T789：任一侧缺地址就要拦（||），不能是 &&")
        XCTAssertFalse(body.contains("isEmpty(pickup) && isEmpty(dropoff)"),
                       "T789：旧的 && 判空必须消失")
        // 提示行分三种情况（两侧空 / 只缺 P / 只缺 D）
        XCTAssertTrue(body.contains("case (true, true): return HomeCopy.emptyHint"))
        XCTAssertTrue(body.contains("case (true, false): return HomeCopy.emptyHintPickup"))
        XCTAssertTrue(body.contains("case (false, true): return HomeCopy.emptyHintDropoff"))
    }

    /// T787：空态（设计稿 `01-home-empty-light.png`）——P/D 两侧 `name` 为空触发。
    /// 占位主行 ink3/500 + 引导副行 + 虚线 thread + Next 禁用 + 提示行。
    @MainActor
    func testHomeSendEmpty() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(pickup: HomeSendAddress(name: ""), dropoff: HomeSendAddress(name: ""))),
            name: "HomeContent_empty",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeSendEmptyDark() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(pickup: HomeSendAddress(name: ""), dropoff: HomeSendAddress(name: ""))),
            name: "HomeContent_empty_dark",
            size: canvasSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeSendDefaultDark() throws {
        try SnapshotHarness.assert(
            stage(HomeContent()),
            name: "HomeContent_redesign_default_dark",
            size: canvasSize,
            scheme: .dark,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeSendRecipientFilled() throws {
        let dropoff = HomeSendAddress(
            name: "Mid Valley Megamall",
            region: "Lingkaran Syed Putra, Kuala Lumpur",
            contactName: "Amir Rahman",
            contactPhone: "+60 12-987 6543"
        )
        try SnapshotHarness.assert(
            stage(HomeContent(dropoff: dropoff)),
            name: "HomeContent_recipientFilled",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeSendCharterSelected() throws {
        try SnapshotHarness.assert(
            stage(HomeContent(serviceMode: .charter)),
            name: "HomeContent_charter",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeSendLongText() throws {
        let pickup = HomeSendAddress(
            name: "Kuala Lumpur International Airport, Sepang",
            region: "Sepang District, Selangor Darul Ehsan",
            contactName: "Muhammad Amirul Firdaus",
            contactPhone: "+60 12-345 6789"
        )
        let dropoff = HomeSendAddress(
            name: "Mid Valley Megamall, Lingkaran Syed Putra",
            region: "Kuala Lumpur, Wilayah Persekutuan",
            contactName: "Nurul Izzati binti Abdul Rahman",
            contactPhone: "+60 19-876 5432"
        )
        try SnapshotHarness.assert(
            stage(HomeContent(pickup: pickup, dropoff: dropoff)),
            name: "HomeContent_longText",
            size: canvasSize,
            tolerance: 0.02
        )
    }

    @MainActor
    func testHomeSendLongTextAX1() throws {
        let pickup = HomeSendAddress(
            name: "Kuala Lumpur International Airport, Sepang",
            region: "Sepang District, Selangor Darul Ehsan",
            contactName: "Muhammad Amirul Firdaus",
            contactPhone: "+60 12-345 6789"
        )
        let dropoff = HomeSendAddress(
            name: "Mid Valley Megamall, Lingkaran Syed Putra",
            region: "Kuala Lumpur, Wilayah Persekutuan",
            contactName: "Nurul Izzati binti Abdul Rahman",
            contactPhone: "+60 19-876 5432"
        )
        try SnapshotHarness.assert(
            stage(HomeContent(pickup: pickup, dropoff: dropoff)),
            name: "HomeContent_longText_ax1",
            size: canvasSize,
            dynamicTypeSize: .accessibility1,
            tolerance: 0.02
        )
    }

    /// 内容层加页面底色与页边距，与 `AppScreen` 里的实际排布一致。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // T860：玻璃化后的内容层要看在玻璃画布上（旧纯色 background 已不是本页的底）。
            .background(AppGlassCanvas())
    }

    // MARK: - 草稿数据 / 文案单元

    /// `HomeSendAddress.contactLine`：姓名 + 电话都非空才拼 `姓名 · 电话`；缺任一 → nil（不造假行）。
    func testHomeSendAddressContactLine() {
        XCTAssertEqual(HomeSendAddress.samplePickup.contactLine, "Meng Gzuze · +60 12-345 6789")
        XCTAssertNil(HomeSendAddress.sampleDropoff.contactLine, "D 默认未填联系人 → nil（卡面显示 Add recipient details）")
        XCTAssertNil(HomeSendAddress(name: "A", contactName: "Only Name").contactLine)
        XCTAssertNil(HomeSendAddress(name: "A", contactPhone: "+60 1").contactLine)
        XCTAssertNil(HomeSendAddress(name: "A", contactName: "  ", contactPhone: "  ").contactLine)
        XCTAssertEqual(
            HomeSendAddress(name: "A", contactName: " Amir Rahman ", contactPhone: " +60 12-987 6543 ").contactLine,
            "Amir Rahman · +60 12-987 6543",
            "两侧空白在拼接前去掉"
        )
        XCTAssertEqual(HomeSendAddress.samplePickup.name, "Pavilion Kuala Lumpur")
        XCTAssertEqual(HomeSendAddress.samplePickup.region, "Bukit Bintang, Kuala Lumpur")
        XCTAssertEqual(HomeSendAddress.sampleDropoff.name, "Mid Valley Megamall")
        XCTAssertEqual(HomeSendAddress.sampleDropoff.region, "Lingkaran Syed Putra, Kuala Lumpur")
    }

    /// 首页 Send 段文案：T731 落库键的真实译文（非键名），且无身份禁词（sheet 标题为设计指定术语，另注）。
    func testHomeSendCopyResolvesAndAvoidsForbiddenIdentityWording() {
        let visible = [
            HomeCopy.nextTitle,
            HomeCopy.addRecipient,
            HomeCopy.sendAsLabel,
            SendServiceMode.pooled.title,
            SendServiceMode.charter.title,
        ]
        for text in visible {
            XCTAssertFalse(text.isEmpty)
            XCTAssertFalse(text.contains("."), "未解析的 L10n key：\(text)")
            XCTAssertFalse(text.contains("\n"))
        }
        let joined = visible.joined(separator: " | ").lowercased()
        for phrase in HomeCopy.forbiddenIdentityPhrases {
            XCTAssertFalse(joined.contains(phrase.lowercased()), "首页 Send 段可见文案含禁词 \(phrase)：\(joined)")
        }
        XCTAssertEqual(HomeCopy.nextTitle, "Next")
        XCTAssertEqual(HomeCopy.sendAsLabel, "Send as")
        XCTAssertEqual(SendServiceMode.pooled.title, "Pooled")
        XCTAssertEqual(SendServiceMode.charter.title, "Charter")
        XCTAssertTrue(HomeCopy.addRecipient.contains("Add recipient details"))
        // Sheet 文案（T731 落库）：Sender/Recipient details + 副标题 + 字段/按钮
        XCTAssertEqual(HomeCopy.senderSheetTitle, "Sender details")
        XCTAssertEqual(HomeCopy.recipientSheetTitle, "Recipient details")
        XCTAssertFalse(HomeCopy.senderSheetSubtitle.isEmpty)
        XCTAssertFalse(HomeCopy.recipientSheetSubtitle.isEmpty)
        XCTAssertEqual(HomeCopy.fullNameLabel, "Full name")
        XCTAssertEqual(HomeCopy.phoneLabel, "Phone number")
        XCTAssertEqual(HomeCopy.contactSave, "Save")
        XCTAssertFalse(HomeCopy.phonePlaceholder.isEmpty)
        XCTAssertFalse(HomeCopy.recipientNamePlaceholder.isEmpty)
    }

    /// `HomeSendAddress.coordinate` 是**可选**参数（默认 nil）——
    /// 旧 init 调用零改。
    ///
    /// T746 口径变更：样例地址**不再是 nil**。T737 当时的取舍是「样例不编造坐标」，
    /// 但样例地名（Pavilion Kuala Lumpur / Mid Valley Megamall）本身是**真实地点**，
    /// 给它补真实坐标不属编造；而 T739 起 `makeRequestDraft` 要求两端都有坐标才建单，
    /// 样例恒为 nil 会让默认态永远提交不了（真机缺陷）。故改为断言「非 nil 且等于真实坐标」。
    func testHomeSendAddressCoordinateIsOptional() {
        let legacy = HomeSendAddress(name: "Pavilion Kuala Lumpur")
        XCTAssertNil(legacy.coordinate, "不传 coordinate 时仍必须为 nil（默认值语义不变）")

        // T746：样例地址带真实坐标（口径变更，见上）。
        XCTAssertEqual(
            HomeSendAddress.samplePickup.coordinate,
            GeoPoint(latitude: 3.1491, longitude: 101.7135),
            "Pavilion Kuala Lumpur 的真实坐标"
        )
        XCTAssertEqual(
            HomeSendAddress.sampleDropoff.coordinate,
            GeoPoint(latitude: 3.1186, longitude: 101.6761),
            "Mid Valley Megamall 的真实坐标"
        )

        let point = GeoPoint(latitude: 3.1491, longitude: 101.7135)
        let picked = HomeSendAddress(
            name: "Pavilion Kuala Lumpur",
            region: "",
            contactName: "Meng Gzuze",
            contactPhone: "+60 12-345 6789",
            coordinate: point
        )
        XCTAssertEqual(picked.coordinate, point)
        XCTAssertEqual(picked.contactLine, "Meng Gzuze · +60 12-345 6789")
    }

    /// T746（真机缺陷回归）：**默认样例地址**（不做任何地图选点）就能走通
    /// `makeRequestDraft` → `.success`，且 `pickup`/`destination` 等于样例坐标。
    ///
    /// 守的是什么：T739 起装配层要求两端都有坐标才建单（无坐标 → 本地拦
    /// 「Pick the pickup and drop-off on the map first.」）。样例此前恒为 nil，
    /// 用户不动地图就永远提交不了。这条用例把「默认态可提交」钉死 ——
    /// 若有人再把样例坐标删掉，它会红。
    func testDefaultSamplesCanBuildRequestWithoutMapPicking() throws {
        let parcel = SendParcelDraft(
            kind: .parcel,
            dimensions: ParcelDimensions(length: "40", width: "30", height: "20"),
            weightText: "3"
        )
        let result = HomeView.makeRequestDraft(
            parcel: parcel,
            pickup: .samplePickup,
            dropoff: .sampleDropoff,
            time: SendTimeDraft(),
            offeredPrice: nil
        )
        switch result {
        case .failure(let error):
            XCTFail("默认样例必须能建单（否则用户不动地图永远提交不了）：\(error.message)")
        case .success(let draft):
            XCTAssertEqual(draft.pickup, GeoPoint(latitude: 3.1491, longitude: 101.7135))
            XCTAssertEqual(draft.destination, GeoPoint(latitude: 3.1186, longitude: 101.6761))
        }
    }

    /// T746 反向守护：**没有坐标**的自定义地址仍然被拦（不能因为样例补了坐标
    /// 就把「不编造位置」的校验放开）。
    func testAddressWithoutCoordinateIsStillRejected() {
        let result = HomeView.makeRequestDraft(
            parcel: SendParcelDraft(
                kind: .parcel,
                dimensions: ParcelDimensions(length: "40", width: "30", height: "20"),
                weightText: "3"
            ),
            pickup: HomeSendAddress(name: "Somewhere without pin"),
            dropoff: .sampleDropoff,
            time: SendTimeDraft(),
            offeredPrice: nil
        )
        switch result {
        case .success:
            XCTFail("没有取件坐标必须拦下，不能编造位置")
        case .failure(let error):
            XCTAssertEqual(error.message, L10n.text("send.review.submitNeedMapPin"))
        }
    }

    /// T737：互换钮整组对调——坐标必须跟着地址一起走，不能留在地名那侧。
    @MainActor
    func testHomeSwapSwapsCoordinatesWithAddresses() throws {
        let lines = try codeLines(of: "Sources/OnwayUI/Home/HomeView.swift")
        let block = try slice(lines, from: "onSwap: {", to: "onSelectServiceMode: { mode in")
        let text = block.joined(separator: "\n")
        XCTAssertTrue(text.contains("let previousPickup = pickupAddress"), "互换要整组暂存")
        XCTAssertTrue(text.contains("pickupAddress = dropoffAddress"))
        XCTAssertTrue(text.contains("dropoffAddress = previousPickup"))
        // 整组赋值（而不是逐字段搬 name/region/contact），坐标才不会掉
        XCTAssertFalse(text.contains("pickupAddress.coordinate ="), "逐字段搬运会漏掉坐标，必须整组换")
    }

    /// T737：地图钮确认后存坐标；重开该字段时把已有坐标作为 `initialPoint` 传回去。
    @MainActor
    func testHomeMapPickerStoresAndRestoresCoordinate() throws {
        let lines = try codeLines(of: "Sources/OnwayUI/Home/HomeView.swift")
        let body = lines.joined(separator: "\n")
        XCTAssertTrue(body.contains("pickupAddress.coordinate = point.coordinate"))
        XCTAssertTrue(body.contains("dropoffAddress.coordinate = point.coordinate"))
        XCTAssertTrue(body.contains("initialPoint: address.coordinate.map {"))
        XCTAssertTrue(body.contains("MapPickerPoint(coordinate: $0, address: address.name)"))
        // displayText 回填 + 清 region 口径不变
        XCTAssertTrue(body.contains("let name = point.displayText"))
        XCTAssertTrue(body.contains("pickupAddress.region = \"\""))
        XCTAssertTrue(body.contains("dropoffAddress.region = \"\""))
        // T758：`boxStyle` 已删，白底描边改由系统 `.textFieldStyle(.roundedBorder)` 表达。
        // T802：两个输入框随 HomeContactSheet 下沉到 AppContactSheet（OnwayUIKit），
        // 所以样式断言改在原语里数（仍是 2 处：姓名 + 电话），HomeView 只留接线。
        XCTAssertEqual(
            body.components(separatedBy: ".textFieldStyle(.roundedBorder)").count - 1,
            0,
            "T802：HomeView 不再自带输入框（已下沉 AppContactSheet）"
        )
        let contactSheet = try codeLines(of: "Sources/OnwayUIKit/Primitives/AppContactSheet.swift").joined(separator: "\n")
        XCTAssertEqual(
            contactSheet.components(separatedBy: ".textFieldStyle(.roundedBorder)").count - 1,
            2,
            "Sender/Recipient 两个输入框都要用系统 roundedBorder 样式（AppContactSheet 内）"
        )
    }

    // MARK: - T995：底栏改回系统原生 TabView → 不再自绘浮条、不再自让 94pt

    /// 原生 TabView 的底栏高度由系统计入 safe area；页面里若还留着旧自绘浮条的 94pt
    /// 避让，就会在原生栏上方多出一大截空白（T940 的 `glassTabBarClearance` 已删）。
    @MainActor
    func testHomeViewFooterDoesNotSelfPadForGlassTabBar() throws {
        let body = try codeLines(of: "Sources/OnwayUI/Home/HomeView.swift").joined(separator: "\n")
        XCTAssertTrue(body.contains("AppFooterBar { homeFooter }"), "底部悬浮内容仍是 AppFooterBar 承载")
        XCTAssertFalse(body.contains("glassTabBarClearance"), "旧自绘浮条的避让常量必须删掉（T995）")
        XCTAssertFalse(body.contains("AppGlassTabBar<Int>"), "页面不应再引用自绘浮条常量")
        XCTAssertFalse(body.contains(".padding(.bottom, 86)"))
        XCTAssertFalse(body.contains(".padding(.bottom, 94)"))
    }

    // MARK: - T922：Send 段底部固定条（HomeSendFooter）基线

    private func footerStage(
        pickup: HomeSendAddress = .samplePickup,
        dropoff: HomeSendAddress = .sampleDropoff
    ) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            HomeSendFooter(pickup: pickup, dropoff: dropoff, onNext: {})
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppGlassCanvas())
    }

    @MainActor
    func testHomeSendFooterDefault() throws {
        try SnapshotHarness.assert(
            footerStage(),
            name: "HomeSendFooter_default",
            size: canvasSize
        )
    }

    @MainActor
    func testHomeSendFooterDefaultDark() throws {
        try SnapshotHarness.assert(
            footerStage(),
            name: "HomeSendFooter_default_dark",
            size: canvasSize,
            scheme: .dark
        )
    }

    @MainActor
    func testHomeSendFooterEmptyShowsHint() throws {
        try SnapshotHarness.assert(
            footerStage(pickup: HomeSendAddress(name: ""), dropoff: HomeSendAddress(name: "")),
            name: "HomeSendFooter_empty",
            size: canvasSize
        )
    }

    // MARK: - HomeContent 源码结构（只留地址卡 + Next，无旧 Send 段内容）

    @MainActor
    func testHomeContentKeepsOnlyAddressCardAndNext() throws {
        let lines = try codeLines(of: "Sources/OnwayUI/Home/HomeContent.swift")
        let body = lines.joined(separator: "\n")
        for expected in [
            "private var sendContent: some View",
            // T784（并入 #277）：地址块按设计稿 T767 改成「两块独立灰 tile + 中间点线 + 浮层互换钮」，
            // 不再是 inset-grouped 三行（互换钮必须绝对居中压在点线上，List 行做不到）。
            "private var addressSection: some View",
            "private var addressTileGroup: some View",
            "private func addressTile(",
            "private var swapThread: some View",
            "private var swapButton: some View",
            "private var verticalThread: some View",
            "private func addressRowContent(",
            "glassSurface(.glass, radius: AppGlassRadius.card)",
            "private func addressBadge(",
            "private func contactRow(",
            "private func mapButton(",
            "private var sendAsRow: some View",
            // T922（设计 04/05）：Next 移到固定底栏 HomeSendFooter（HomeView 的 safeAreaInset）；
            // 标题下加副标；分段改纯文字（设计无图标）。
            "public struct HomeSendFooter: View",
            "AppButton(HomeCopy.nextTitle, style: .primary, glass: true)",
            "Text(HomeCopy.pageSubtitle)",
            ".pickerStyle(.segmented)",
            // T860 玻璃化：页面大标题 + 分段玻璃档 + 图标走 AppGlyphView
            "private var titleBlock: some View",
            "glass: true",
            "AppGlyphView(.swap",
            "AppGlyphView(.map",
        ] {
            XCTAssertTrue(body.contains(expected), "HomeContent.swift 缺 \(expected)")
        }
        // T760：旧地址卡死代码簇不得回来（互引闭环、零调用；Swap 已改为分组内一行）。
        // T784：`swapButton` 现在是**真的**浮层互换钮（overlay + zIndex，36pt 白圆），
        // 不再是 T760 删掉的死代码 —— 从「必须不存在」名单里移出。
        for removed in [
            "private var addressCard",
            "private var connector",
        ] {
            XCTAssertFalse(body.contains(removed), "T760 已删除的旧地址卡成员又出现了：\(removed)")
        }
        // 旧 Send 段（问候/入口卡/三行入口/进行中列表/四态样例）不得残留
        for removed in [
            "mainActionCard", "sendEntryHeader", "entryRows",
            "inProgressSection", "groupedCards", "orderRow(",
            "loadingCards", "emptyState", "failedState",
            "HomePhase", "HomePhaseSample", "HomeSampleData", "HomeSampleOrder",
            "allStrings", "public static var sendEntryTitle", "public static var inProgressTitle",
        ] {
            XCTAssertFalse(body.contains(removed), "T733 已删除的旧 Send 段成员仍在 HomeContent.swift：\(removed)")
        }
        // 分段控件仍在：Send/Carry（沿用 T731 之前的 HomeSegment）+ Send as 走 SendServiceMode。
        // T1028（Hybrid 预览 A）：两处都改成**原生** `Picker(.segmented)`（不再用 AppSegmentedControl）。
        XCTAssertTrue(body.contains("ForEach(HomeSegment.allCases"))
        XCTAssertTrue(body.contains("ForEach(SendServiceMode.allCases"))
        XCTAssertEqual(body.components(separatedBy: ".pickerStyle(.segmented)").count - 1, 2,
                       "寄件/承运 与 拼单/独享 都应是原生分段 Picker")
        XCTAssertFalse(body.contains("AppSegmentedControl("), "T1028：首页分段改原生，不再用自绘分段")
        // T922（设计 04/05 对照）：设计的分段是纯文字 → 段选项不再带 icon（无箱/卡车图标）。
        XCTAssertFalse(body.contains("icon: $0 == .send ? AppIcon.Cargo.box : AppIcon.Vehicle.van"))
        XCTAssertFalse(body.contains("icon: $0 == .pooled ? AppIcon.Cargo.box : AppIcon.Vehicle.van"))
        // 幂等：sendContent 只有地址卡 + Next 两个子视图（无第三个块）
        // T760：Send 段从「addressCard + nextButton」改成「addressSection + nextButton」，
        // addressSection 内部是 inset-grouped 分组（P/互换/D/Send as 四行）。
        let sendSlice = try slice(lines, from: "private var sendContent: some View", to: "private var addressSection: some View")
        let sendText = sendSlice.joined(separator: "\n")
        XCTAssertTrue(sendText.contains("addressSection"))
        // T922：Next 已移出 sendContent（固定底栏 HomeSendFooter），不再紧跟寄送方式。
        XCTAssertFalse(sendText.contains("nextButton"))
        XCTAssertFalse(sendText.contains("carousel"))
        XCTAssertFalse(sendText.contains("Spacer()"))
    }

    /// §4 文本边界：地名/区域 `lineLimit(2)` + 纵向 `fixedSize`；联系人行 `lineLimit(1)` +
    /// `.truncationMode(.tail)` + `layoutPriority(1)`；圆标/地图钮固定 `fixedSize` + `layoutPriority(0)`。
    @MainActor
    func testHomeTextBoundariesEncodedInSource() throws {
        let lines = try codeLines(of: "Sources/OnwayUI/Home/HomeContent.swift")
        let body = lines.joined(separator: "\n")
        for expected in [
            ".lineLimit(2)",
            ".lineLimit(1)",
            ".truncationMode(.tail)",
            ".layoutPriority(1)",
            ".layoutPriority(0)",
            ".fixedSize(horizontal: false, vertical: true)",
            ".fixedSize()",
            ".frame(width: AddressTileSpec.markSize, height: AddressTileSpec.markSize)",
            // T784 ①：地图钮视觉 40pt，热区用 contentShape 外扩到 44pt（不再套 44 的 frame）。
            ".contentShape(Rectangle().inset(by: -(AppTouchTarget.minimum - AddressTileSpec.mapSize) / 2))",
        ] {
            XCTAssertTrue(body.contains(expected), "文本边界修饰缺失：\(expected)")
        }
        // 联系人行 tail 截断的 `layoutPriority(1)` 与圆标/地图钮的 `layoutPriority(0)` 成对出现
        XCTAssertGreaterThanOrEqual(body.components(separatedBy: ".layoutPriority(0)").count - 1, 2)
        // 地名/区域 fixedSize 至少出现 3 处（pickup name/region 与 dropoff name/region 共用同一函数两次出现）
        XCTAssertGreaterThanOrEqual(body.components(separatedBy: ".fixedSize(horizontal: false, vertical: true)").count - 1, 3)
        // 主按钮不做压缩/截断
        let nextSlice = try slice(lines, from: "public struct HomeSendFooter: View", to: "extension HomeContent where CarryContent == EmptyView")
        XCTAssertFalse(nextSlice.joined(separator: "\n").contains(".lineLimit("), "Next 按钮文案不截断")
        XCTAssertFalse(nextSlice.joined(separator: "\n").contains(".minimumScaleFactor("), "Next 按钮不缩字")
    }

    // MARK: - HomeView 接线（源码结构）

    @MainActor
    func testHomeViewWiresAddressCardContactsMapSwapAndNext() throws {
        let lines = try codeLines(of: "Sources/OnwayUI/Home/HomeView.swift")
        let body = lines.joined(separator: "\n")
        for expected in [
            "pickup: pickupAddress",
            "dropoff: dropoffAddress",
            "serviceMode: sendServiceMode",
            // T842：点 P/D 地址行 → 地址详情弹窗（方案 B），不再是旧的 Name/Phone 联系人抽屉。
            "onTapPickup: { openAddressEdit(.pickup) }",
            "onTapDropoff: { openAddressEdit(.dropoff) }",
            "onPickupMap: { mapPickerTarget = .pickup }",
            "onDropoffMap: { mapPickerTarget = .dropoff }",
            "onSwap: {",
            "previousPickup = pickupAddress",
            "pickupAddress = dropoffAddress",
            "dropoffAddress = previousPickup",
            "onSelectServiceMode: { mode in",
            "sendServiceMode = mode",
            "onNext: {",
            "onSendEntry()",
            "path.append(.sendParcel)",
            // T842 Sheets：地址详情 `.sheet` → Address 行再叠纯搜索抽屉（原生 sheet + 既有原语）
            ".sheet(item: $addressEditTarget)",
            "HomeAddressEditSheet(",
            ".appSheet(",
            "HomeAddressSearchSheet(",
            "MapPickerView(",
            "lockedRole: target == .pickup ? .pickup : .dropoff",
            "onConfirmSingle: { point in",
            "mapPickerTarget = nil",
            ".sheet(item: $mapPickerTarget)",
            // 问候语 / 旧状态清理
            // T860：AppScreen 玻璃页壳 → AppGlassCanvas + ScrollView + AppFooterBar
            "AppGlassCanvas()",
            "AppFooterBar { homeFooter }",
            "scrollBounceBehavior(.basedOnSize)",
            "if submittedOrderId != nil",
            // T1045：旧可展开 inProgressCard → 统一四步四态卡（寄件 S1–S4）。
            "HomeProgressCard(model: senderProgressModel, onTap: senderProgressTap)",
            // T922（设计 04/05）：寄件段「下一步」固定底栏（TabBar 上方）。
            "HomeSendFooter(",
            "if segmentState == .send {",
        ] {
            XCTAssertTrue(body.contains(expected), "HomeView.swift 缺 \(expected)")
        }
        for removed in [
            "greetingSubtitle", "homePhase", "HomeSampleData.activeOrders",
            "onSeeAllOrders:", "onSelectServiceMode: nil",
            // T842：旧联系人抽屉链路已换为地址详情弹窗（`.appSheet(` 现由 T893 的玻璃搜索抽屉使用，不再列为已删）
            "contactSheetTarget", "HomeContactTarget", "AppContactSheet(",
            "HomeContactSheetCopy", "contactSheetConfig",
        ] {
            XCTAssertFalse(body.contains(removed), "T733 已删的旧状态/旧 call site 仍在 HomeView.swift：\(removed)")
        }
        XCTAssertFalse(body.contains("case .sendPlace"), "新建链已移除 .sendPlace")
        XCTAssertFalse(body.contains("path.append(.sendPlace)"), "不得再压 .sendPlace")
        XCTAssertTrue(body.contains("case .editPlace(let orderId):"), "编辑链 editPlace 保留")
        XCTAssertTrue(body.contains("SendPlaceView("), "编辑链 B2 仍用 SendPlaceView")
        XCTAssertTrue(body.contains("path.append(.editTime(orderId: orderId))"))
    }

    /// B1 的 Next 改跳 `.sendTime`（去掉 B2），不再 append `.sendPlace`。
    @MainActor
    func testParcelNextJumpsToTimeStep() throws {
        let lines = try codeLines(of: "Sources/OnwayUI/Home/HomeView.swift")
        let block = try slice(lines, from: "case .sendParcel:", to: "case .sendTime:")
        let text = block.joined(separator: "\n")
        XCTAssertTrue(text.contains("SendParcelView("))
        XCTAssertTrue(text.contains("path.append(.sendTime)"), "B1 Next 必须直接进 B3")
        XCTAssertTrue(text.contains("path.append(.sendTime)") && text.contains("sendParcel = draft"))
        XCTAssertFalse(text.contains(".sendPlace"), "B1 后不得去 B2 sendPlace")

        let routeLines = try codeLines(of: "Sources/OnwayUI/Home/HomeRoute.swift")
        let routeBody = routeLines.joined(separator: "\n")
        XCTAssertFalse(routeBody.contains("case sendPlace"), "HomeRoute 新建链 .sendPlace case 已删")
        XCTAssertTrue(routeBody.contains("case sendParcel"))
        XCTAssertTrue(routeBody.contains("case sendTime"))
        XCTAssertTrue(routeBody.contains("case editPlace(orderId: String)"), "编辑链 editPlace 保留")
    }

    /// Review 数据装配：Address（含区域 detail + 两端联系人）/ Order details（品类型别·尺寸档·重量 /
    /// Note / Send as / Pickup 时间）/ 推荐金额 RM 20，且 `onAmountChange` 写入 `userOfferedPrice`。
    @MainActor
    func testReviewDraftAssemblyAndAmountCallback() throws {
        let lines = try codeLines(of: "Sources/OnwayUI/Home/HomeView.swift")
        let body = lines.joined(separator: "\n")
        for expected in [
            "private func reviewDraft() -> SendReviewDraft",
            "private func editReviewDraft() -> SendReviewDraft",
            "private static let sampleRecommendedAmountRM = 20",
            "detail: nonEmpty(pickupAddress.region)",
            "detail: nonEmpty(dropoffAddress.region)",
            "senderContact: pickupAddress.contactLine",
            "recipientContact: dropoffAddress.contactLine",
            "serviceMode: sendServiceMode",
            "quantity: sendParcel.quantity",
            "note: sendParcel.note",
            "recommendedAmount: Self.sampleRecommendedAmountRM",
            "SendReviewView(",
            "draft: reviewDraft(),",
            "onAmountChange: { amountRM in",
            "userOfferedPrice = SendReviewAmount.offeredPriceMoney(amountRM)",
            "private func parcelCargoItems() -> [SendReviewItem]",
            "ParcelSizePreset.allCases",
            "private func pickupTimeItem() -> SendReviewItem",
            "draft: editReviewDraft(),",
            "mode: .edit",
        ] {
            XCTAssertTrue(body.contains(expected), "HomeView.swift 缺 \(expected)")
        }
        XCTAssertFalse(body.contains("suggestedPrice: suggestedPrice"), "旧占位 suggestedPrice 调用已随 T732 重写移除")
        XCTAssertFalse(body.contains("private var suggestedPrice"), "suggestedPrice 死属性已删")
        XCTAssertFalse(body.contains("private var greetingSubtitle"), "greetingSubtitle 死属性已删")
        // 悬浮卡 meta 与 matches 摘要改用地址卡草稿
        // T1045：旧浮卡的 routeParts 拼装已随 inProgressCard 删除；统一卡的路线行改由
        // CarryOrderDisplay.routeLine 生成（见 senderProgressModel）。
        XCTAssertTrue(body.contains("CarryOrderDisplay.routeLine(origin: pickupAddress.name, destination: dropoffAddress.name)"))
        XCTAssertTrue(body.contains("pickupName: nonEmpty(pickupAddress.name)"))
        XCTAssertTrue(body.contains("dropoffName: nonEmpty(dropoffAddress.name)"))
        let matchSlice = try slice(lines, from: "case .matches:", to: "case .orderMatches")
        XCTAssertFalse(
            matchSlice.joined(separator: "\n").contains("sendPlace"),
            "matches 摘要不得再读旧 sendPlace（编辑链 editReviewDraft 保留 sendPlace 不在此段）"
        )
    }

    // MARK: - 辅助

    /// 从 `start` 标记行切到 `end` 标记行（不含 end），均按去缩进后的前缀匹配。
    private func slice(_ lines: [String], from start: String, to end: String) throws -> [String] {
        guard let a = lines.firstIndex(where: { $0.contains(start) }) else {
            XCTFail("找不到起始标记：\(start)")
            return []
        }
        guard let b = lines[a...].firstIndex(where: { $0.contains(end) }), b > a else {
            XCTFail("找不到结束标记：\(end)")
            return []
        }
        return Array(lines[a..<b])
    }

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    private func codeLines(of relativePath: String) throws -> [String] {
        try String(
            contentsOf: packageRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
        .split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }
}
