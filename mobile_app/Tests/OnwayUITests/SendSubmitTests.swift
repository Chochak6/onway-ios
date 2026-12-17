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
        XCTAssertEqual(draft.parcelType, "parcel", "parcelType 取 ParcelKind.rawValue（CreateRequestBody 负责 uppercased）")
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
        XCTAssertEqual(draft.parcelName, "Wooden crate")
        XCTAssertEqual(draft.parcelType, "other")
    }

    /// 缺坐标（样例地址没有 coordinate）→ 本地拦下并给「先去地图选点」的文案，
    /// **不编造坐标、不发请求**。
    func testMakeRequestDraftRejectsMissingCoordinate() {
        let result = HomeView.makeRequestDraft(
            parcel: filledParcel,
            pickup: HomeSendAddress.samplePickup,   // 样例地址 coordinate == nil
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
        XCTAssertEqual(mock.lastCreatedDraft?.parcelType, "parcel")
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
