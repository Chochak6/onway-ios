import XCTest
import Foundation
@testable import OnwayUI
@testable import OnwayUIKit
@testable import OnwayDomain
@testable import OnwayData

/// T739：新建链 Review 提交接真实建单链路（`POST /delivery-requests`）。
///
/// 分三层：
///   1. `HomeView.makeRequestDraft` 的**字段映射**（纯函数，逐字段断言）
///   2. `HomeView.expectedPickupWindow` 的**时间窗换算**（exact / window / 相等边界）
///   3. 端到端语义：Mock 成功 → 用服务端单号；失败 → 不写单号（用 Mock/Stub 仓储驱动）
final class SendSubmitTests: XCTestCase {

    // MARK: - 夹具

    private func address(
        name: String,
        region: String = "",
        coordinate: GeoPoint?
    ) -> HomeSendAddress {
        HomeSendAddress(
            name: name,
            region: region,
            contactName: "Meng Gzuze",
            contactPhone: "+60 12-345 6789",
            coordinate: coordinate
        )
    }

    private let pickupPoint = GeoPoint(latitude: 3.1491, longitude: 101.7135)
    private let dropoffPoint = GeoPoint(latitude: 3.1186, longitude: 101.6761)

    private var filledParcel: SendParcelDraft {
        SendParcelDraft(
            kind: .parcel,
            dimensions: ParcelDimensions(length: "40", width: "30", height: "20"),
            weightText: "3",
            quantity: 2,
            note: "Handle with care"
        )
    }

    // MARK: - 1. 字段映射

    /// 全字段映射：parcelName / parcelType / weightKg / dimensions / 坐标 / 时间窗 / 自报价。
    func testMakeRequestDraftMapsEveryField() throws {
        let draft = try HomeView.makeRequestDraft(
            parcel: filledParcel,
            pickup: address(name: "Pavilion Kuala Lumpur", coordinate: pickupPoint),
            dropoff: address(name: "Mid Valley Megamall", coordinate: dropoffPoint),
            time: SendTimeDraft(mode: .exact, exact: SendTimeDraft.defaultDate(hour: 15)),
            offeredPrice: Money(cents: 2000)
        ).get()

        XCTAssertEqual(draft.parcelName, "Parcel")
        XCTAssertEqual(draft.parcelType, "GENERAL", "`.parcel` 映射到 spec 的 GENERAL（T743 显式映射表）")
        XCTAssertNil(draft.otherNote, "非「其他」不带 otherNote（整字段不出现）")
        XCTAssertEqual(draft.weightKg.value, 3)
        XCTAssertEqual(draft.dimensions.length, 40)
        XCTAssertEqual(draft.dimensions.width, 30)
        XCTAssertEqual(draft.dimensions.height, 20)
        XCTAssertEqual(draft.pickup, pickupPoint, "取件坐标来自 T737 的 HomeSendAddress.coordinate")
        XCTAssertEqual(draft.destination, dropoffPoint)
        XCTAssertEqual(draft.userOfferedPrice, Money(cents: 2000))
    }

    /// 未调金额 → `userOfferedPrice == nil`（不发该字段，服务端不参与建议价计算）。
    func testMakeRequestDraftKeepsOfferedPriceNilWhenUntouched() throws {
        let draft = try HomeView.makeRequestDraft(
            parcel: filledParcel,
            pickup: address(name: "A", coordinate: pickupPoint),
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: nil
        ).get()
        XCTAssertNil(draft.userOfferedPrice, "用户没动过金额就不该带自报价")
    }

    /// 「其他」类型：parcelName 取手输品名，parcelType 仍是 `other`。
    func testMakeRequestDraftUsesCustomNameForOtherKind() throws {
        let parcel = SendParcelDraft(
            kind: .other,
            parcelName: "Wooden crate",
            dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
            weightText: "1"
        )
        let draft = try HomeView.makeRequestDraft(
            parcel: parcel,
            pickup: address(name: "A", coordinate: pickupPoint),
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: nil
        ).get()
        // 方案 A（T743 返修）：`parcelName` 是包裹名称（1–80），取本地化品类标签；
        // 用户手输的说明进 `otherNote`（≤500）。两个字段各守各的约束。
        XCTAssertEqual(draft.parcelName, L10n.text(ParcelKind.other.titleKey), "parcelName 取品类标签，不塞手输长文本")
        XCTAssertEqual(draft.parcelType, "GENERAL", "「其他」不新增 OTHER 枚举，落 GENERAL")
        XCTAssertEqual(draft.otherNote, "Wooden crate", "「其他」的手输品名进 otherNote")
    }

    // MARK: - 1b. parcelType 映射表（T743，spec 五枚举封闭）

    /// 五种 UI 品类 → 服务端 `parcelType` 的完整映射：
    /// `.documents → DOCUMENT`；`.parcel/.box/.fragile/.other → GENERAL`。
    ///
    /// 断言的是**每个 kind 的具体值**（不是「非空」）——枚举外值会被真实后端 400，
    /// 所以这里逐值钉死：出现 `PARCEL` / `BOX` / `FRAGILE` / `OTHER` / `DOCUMENTS`
    /// 这类枚举外拼写，或漏了大写，都会红。
    func testMakeRequestDraftMapsEveryKindToSpecParcelType() throws {
        let expected: [(ParcelKind, String)] = [
            (.documents, "DOCUMENT"),
            (.parcel, "GENERAL"),
            (.box, "GENERAL"),
            (.fragile, "GENERAL"),
            (.other, "GENERAL"),
        ]
        // spec 五枚举（BACKEND-SPEC / 02-delivery-create.md），客户端只应产出其中两个。
        let specEnum: Set<String> = ["DOCUMENT", "ELECTRONICS", "FOOD", "APPAREL", "GENERAL"]

        for (kind, expectedType) in expected {
            let parcel = SendParcelDraft(
                kind: kind,
                parcelName: kind == .other ? "Wooden crate" : "",
                dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
                weightText: "1"
            )
            let draft = try HomeView.makeRequestDraft(
                parcel: parcel,
                pickup: address(name: "A", coordinate: pickupPoint),
                dropoff: address(name: "B", coordinate: dropoffPoint),
                time: SendTimeDraft(),
                offeredPrice: nil
            ).get()

            XCTAssertEqual(draft.parcelType, expectedType, "\(kind) 应映射为 \(expectedType)")
            XCTAssertTrue(
                specEnum.contains(draft.parcelType),
                "\(kind) 产出了 spec 枚举外的值 \(draft.parcelType) —— 真实后端会 400"
            )
        }
    }

    /// 非「其他」四类：`otherNote` 必须为 nil（编码层据此整字段不出现）。
    func testMakeRequestDraftHasNoOtherNoteForNonOtherKinds() throws {
        for kind in [ParcelKind.documents, .parcel, .box, .fragile] {
            let parcel = SendParcelDraft(
                kind: kind,
                dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
                weightText: "1"
            )
            let draft = try HomeView.makeRequestDraft(
                parcel: parcel,
                pickup: address(name: "A", coordinate: pickupPoint),
                dropoff: address(name: "B", coordinate: dropoffPoint),
                time: SendTimeDraft(),
                offeredPrice: nil
            ).get()
            XCTAssertNil(draft.otherNote, "\(kind) 不该带 otherNote")
        }
    }

    /// 「其他」但品名为空 → 本地拦（不编造 otherNote、不发请求）。
    func testMakeRequestDraftRejectsEmptyOtherNote() {
        let parcel = SendParcelDraft(
            kind: .other,
            parcelName: "   ",
            dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
            weightText: "1"
        )
        let result = HomeView.makeRequestDraft(
            parcel: parcel,
            pickup: address(name: "A", coordinate: pickupPoint),
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: nil
        )
        switch result {
        case .success:
            XCTFail("「其他」品名为空必须本地拦下，不能发空 otherNote")
        case .failure(let error):
            XCTAssertEqual(error.message, L10n.text("send.review.submitIncomplete"))
        }
    }

    /// 「其他」品名超过 500 字符 → 本地拦（spec §6.1 上限）。
    func testMakeRequestDraftRejectsTooLongOtherNote() {
        let parcel = SendParcelDraft(
            kind: .other,
            parcelName: String(repeating: "a", count: HomeView.maxOtherNoteLength + 1),
            dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
            weightText: "1"
        )
        let result = HomeView.makeRequestDraft(
            parcel: parcel,
            pickup: address(name: "A", coordinate: pickupPoint),
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: nil
        )
        switch result {
        case .success:
            XCTFail("超过 500 字符必须本地拦下")
        case .failure(let error):
            XCTAssertEqual(error.message, L10n.text("send.review.submitIncomplete"))
        }
    }

    /// `otherNote` 的 500 上限确实独立生效（不被 `parcelName` 的 80 上界连带限住）。
    ///
    /// 方案 A 下 `parcelName` 恒取品类标签（"Other"），所以 500 字符的说明能完整进
    /// `otherNote`；这条用例守的正是「两个上限互不干扰」。
    func testMakeRequestDraftAcceptsOtherNoteAtLimit() throws {
        let note = String(repeating: "b", count: HomeView.maxOtherNoteLength)
        let parcel = SendParcelDraft(
            kind: .other,
            parcelName: note,
            dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
            weightText: "1"
        )
        let draft = try HomeView.makeRequestDraft(
            parcel: parcel,
            pickup: address(name: "A", coordinate: pickupPoint),
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: nil
        ).get()
        XCTAssertEqual(draft.otherNote?.count, HomeView.maxOtherNoteLength)
        XCTAssertEqual(draft.parcelName, L10n.text(ParcelKind.other.titleKey))
        XCTAssertLessThanOrEqual(draft.parcelName.count, HomeView.maxParcelNameLength)
        XCTAssertEqual(draft.parcelType, "GENERAL")
    }

    /// T744 复审缺陷回归：`otherNote` 501 字符 → 本地拦（500 边界之外一律不发）。
    func testMakeRequestDraftRejectsOtherNoteOverLimit() {
        let parcel = SendParcelDraft(
            kind: .other,
            parcelName: String(repeating: "c", count: HomeView.maxOtherNoteLength + 1),
            dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
            weightText: "1"
        )
        let result = HomeView.makeRequestDraft(
            parcel: parcel,
            pickup: address(name: "A", coordinate: pickupPoint),
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: nil
        )
        switch result {
        case .success:
            XCTFail("otherNote 超过 500 必须本地拦下")
        case .failure(let error):
            XCTAssertEqual(error.message, L10n.text("send.review.submitIncomplete"))
        }
    }

    /// `parcelName` 的 1–80 契约（T744 复审缺陷的核心）：
    /// 非 `.other` 四类的名称来自本地化标签，必须都落在 1–80；
    /// 且长度校验本身对 80 放行、81 拒绝。
    func testParcelNameStaysWithinContractForAllKinds() throws {
        XCTAssertEqual(HomeView.maxParcelNameLength, 80)
        XCTAssertTrue(HomeView.isValidParcelName(String(repeating: "a", count: 80)), "80 是合法上界")
        XCTAssertFalse(HomeView.isValidParcelName(String(repeating: "a", count: 81)), "81 必须拒绝")
        XCTAssertFalse(HomeView.isValidParcelName("   "), "空白按缺失处理")

        for kind in ParcelKind.allCases {
            let parcel = SendParcelDraft(
                kind: kind,
                parcelName: kind == .other ? "Wooden crate" : "",
                dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
                weightText: "1"
            )
            let draft = try HomeView.makeRequestDraft(
                parcel: parcel,
                pickup: address(name: "A", coordinate: pickupPoint),
                dropoff: address(name: "B", coordinate: dropoffPoint),
                time: SendTimeDraft(),
                offeredPrice: nil
            ).get()
            XCTAssertTrue(
                HomeView.isValidParcelName(draft.parcelName),
                "\(kind) 产出的 parcelName \"\(draft.parcelName)\" 不在 1–80 —— 真实后端会 400"
            )
        }
    }

    /// 缺坐标 → 本地拦下并给「先去地图选点」的文案，**不编造坐标、不发请求**。
    ///
    /// T746：夹具改用**显式无坐标地址**。原先这里借的是 `HomeSendAddress.samplePickup`
    /// 并假设「样例 coordinate == nil」—— 但样例地名是真实地点，T746 起给它补了真实坐标，
    /// 那个假设不再成立。用「会变的样例」去测「无坐标拦截」本身就脆弱：夹具应当是
    /// 被测语义的显式构造，而不是依赖别处的默认值。
    func testMakeRequestDraftRejectsMissingCoordinate() {
        let result = HomeView.makeRequestDraft(
            parcel: filledParcel,
            pickup: HomeSendAddress(name: "Pavilion Kuala Lumpur"),   // 显式无坐标
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: nil
        )
        switch result {
        case .success:
            XCTFail("没有取件坐标时必须拦下，不能发非法请求")
        case .failure(let error):
            XCTAssertEqual(error.message, L10n.text("send.review.submitNeedMapPin"))
        }
    }

    /// 重量/尺寸缺失或不合法 → 本地拦（不四舍五入、不发请求）。
    func testMakeRequestDraftRejectsInvalidParcelFields() {
        let cases: [SendParcelDraft] = [
            // 重量空
            SendParcelDraft(kind: .parcel,
                            dimensions: ParcelDimensions(length: "40", width: "30", height: "20"),
                            weightText: ""),
            // 重量非整数（spec 要求 integer kg，不四舍五入）
            SendParcelDraft(kind: .parcel,
                            dimensions: ParcelDimensions(length: "40", width: "30", height: "20"),
                            weightText: "1.5"),
            // 尺寸未填齐
            SendParcelDraft(kind: .parcel,
                            dimensions: ParcelDimensions(length: "40", width: "", height: "20"),
                            weightText: "3"),
            // 尺寸超上界 300
            SendParcelDraft(kind: .parcel,
                            dimensions: ParcelDimensions(length: "301", width: "30", height: "20"),
                            weightText: "3"),
        ]
        for parcel in cases {
            let result = HomeView.makeRequestDraft(
                parcel: parcel,
                pickup: address(name: "A", coordinate: pickupPoint),
                dropoff: address(name: "B", coordinate: dropoffPoint),
                time: SendTimeDraft(),
                offeredPrice: nil
            )
            switch result {
            case .success:
                XCTFail("非法包裹字段必须拦下：\(parcel)")
            case .failure(let error):
                XCTAssertEqual(error.message, L10n.text("send.review.submitIncomplete"))
            }
        }
    }

    // MARK: - 2. 时间窗换算

    /// `.exact` → `[t, t+1h]`（spec 要求 end 严格晚于 start）。
    func testExpectedPickupWindowExactAddsOneHour() {
        let exact = SendTimeDraft.defaultDate(hour: 15)
        let window = HomeView.expectedPickupWindow(
            from: SendTimeDraft(mode: .exact, exact: exact)
        )
        XCTAssertEqual(window.start, exact)
        XCTAssertEqual(window.duration, 3600)
        XCTAssertGreaterThan(window.end, window.start)
    }

    /// `.window` → `[earliest, latest]` 原样。
    func testExpectedPickupWindowWindowPassesThrough() {
        let early = SendTimeDraft.defaultDate(hour: 9)
        let late = SendTimeDraft.defaultDate(hour: 12)
        let window = HomeView.expectedPickupWindow(
            from: SendTimeDraft(mode: .window, earliest: early, latest: late)
        )
        XCTAssertEqual(window.start, early)
        XCTAssertEqual(window.end, late)
    }

    /// `.window` 两端相同（后端会拒 end == start）→ 补 1 小时，不把非法窗发上去。
    func testExpectedPickupWindowEqualBoundsGetsOneHour() {
        let same = SendTimeDraft.defaultDate(hour: 10)
        let window = HomeView.expectedPickupWindow(
            from: SendTimeDraft(mode: .window, earliest: same, latest: same)
        )
        XCTAssertEqual(window.start, same)
        XCTAssertEqual(window.duration, 3600)
        XCTAssertGreaterThan(window.end, window.start)
    }

    // MARK: - 3. 仓储语义（成功用服务端单号 / 失败不写单号）

    /// Mock 成功：返回的单号是 Mock 生成的 `REQ-0001`（**不是**随机 GP-xxxx），
    /// 且 Mock 记录到了完整草稿。
    func testMockCreateRequestReturnsServerSideOrderId() async throws {
        let mock = RequestRepositoryMock()
        let draft = try HomeView.makeRequestDraft(
            parcel: filledParcel,
            pickup: address(name: "A", coordinate: pickupPoint),
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: Money(cents: 2000)
        ).get()

        let summary = try await mock.createRequest(draft)

        XCTAssertEqual(summary.orderId, "REQ-0001", "Mock 单号来自仓储，不是 UI 随机生成")
        XCTAssertFalse(summary.orderId.hasPrefix("GP-"), "不得再用随机 GP- 占位单号")
        XCTAssertEqual(summary.status, .pending)
        XCTAssertEqual(mock.lastCreatedDraft?.userOfferedPrice, Money(cents: 2000))
        XCTAssertEqual(mock.lastCreatedDraft?.parcelType, "GENERAL", "Mock 收到的也是映射后的 spec 值")
    }

    /// 失败仓储：`createRequest` 抛错 → 调用方拿不到单号，UI 分支不写 `submittedOrderId`。
    func testFailingRepositoryThrowsAndYieldsNoOrderId() async {
        let failing = FailingRequestRepository()
        let draft = try! HomeView.makeRequestDraft(
            parcel: filledParcel,
            pickup: address(name: "A", coordinate: pickupPoint),
            dropoff: address(name: "B", coordinate: dropoffPoint),
            time: SendTimeDraft(),
            offeredPrice: nil
        ).get()

        do {
            _ = try await failing.createRequest(draft)
            XCTFail("失败仓储必须抛错，UI 才能走「不写单号」分支")
        } catch {
            XCTAssertEqual(error as? AppError, .dependencyUnavailable(retryable: true))
        }
        XCTAssertEqual(failing.lastDraft?.parcelName, "Parcel", "失败前确实把草稿发给了仓储")
    }
}

/// 永远失败的仓储（T739 失败分支用）。
private final class FailingRequestRepository: RequestRepository, @unchecked Sendable {
    private(set) var lastDraft: RequestDraft?

    func createRequest(_ draft: RequestDraft) async throws -> OrderSummary {
        lastDraft = draft
        throw AppError.dependencyUnavailable(retryable: true)
    }

    func fetchAvailableRequests(_ query: OrderQuery) async throws -> Page<OrderSummary> {
        throw AppError.dependencyUnavailable(retryable: true)
    }

    func acceptRequest(id: String) async throws -> AcceptedOrder {
        throw AppError.dependencyUnavailable(retryable: true)
    }
}
