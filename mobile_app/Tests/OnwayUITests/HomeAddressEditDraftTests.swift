import XCTest
import OnwayDomain
@testable import OnwayUI

/// T796（方案 B）状态层单测。
///
/// 这一层要守住的唯一硬规则：**改地址不许碰楼层 / 姓名 / 电话**。
/// 方案 B 靠「底层弹窗不销毁」在运行时保住了这一点，但运行时保住的是**视图**，
/// 不是**代码路径** —— 只要有人哪天在回填时顺手写一句
/// `draft = HomeAddressDetailDraft(...)`，字段照样会没。
/// 所以规则落在 `HomeAddressDetailDraft.applyAddressSelection` 这个纯函数上，
/// 由这里的断言逐字看守。
final class HomeAddressEditDraftTests: XCTestCase {

    // MARK: - 夹具

    /// 已填态：四个字段都有值（对应 T793 的 `R1-returned` 起点）。
    private func filledDraft() -> HomeAddressDetailDraft {
        HomeAddressDetailDraft(
            addressName: "Bangsar South",
            addressRegion: "Jalan Kerinchi, Kuala Lumpur",
            coordinate: GeoPoint(latitude: 3.1186, longitude: 101.6761),
            floorUnit: "12-08, Tower B",
            contactName: "Amir Rahman",
            contactPhone: "+60 12-987 6543"
        )
    }

    // MARK: - 1. 回填只改地址三字段

    func testApplyAddressSelectionKeepsFloorAndContactVerbatim() {
        var draft = filledDraft()
        let newCoordinate = GeoPoint(latitude: 3.1491, longitude: 101.7135)

        draft.applyAddressSelection(
            name: "Pavilion Kuala Lumpur",
            region: "Bukit Bintang, Kuala Lumpur",
            coordinate: newCoordinate
        )

        // 地址三字段被更新
        XCTAssertEqual(draft.addressName, "Pavilion Kuala Lumpur")
        XCTAssertEqual(draft.addressRegion, "Bukit Bintang, Kuala Lumpur")
        XCTAssertEqual(draft.coordinate, newCoordinate)

        // 其余三个字段逐字不变（这是本卡最重要的一条）
        XCTAssertEqual(draft.floorUnit, "12-08, Tower B", "改地址不得清空楼层")
        XCTAssertEqual(draft.contactName, "Amir Rahman", "改地址不得清空联系人姓名")
        XCTAssertEqual(draft.contactPhone, "+60 12-987 6543", "改地址不得清空联系人电话")
    }

    // MARK: - 2. coordinate 为 nil 时同样保留

    func testApplyAddressSelectionWithNilCoordinateKeepsFloorAndContact() {
        var draft = filledDraft()

        // 解析失败时搜索仍返回可信地名，但没有坐标（见 AddressSearchResult 注释）。
        draft.applyAddressSelection(name: "Mid Valley Megamall", region: "", coordinate: nil)

        XCTAssertEqual(draft.addressName, "Mid Valley Megamall")
        XCTAssertEqual(draft.addressRegion, "")
        XCTAssertNil(draft.coordinate, "无坐标时坐标就该是 nil，不能沿用旧点假装已定位")
        XCTAssertEqual(draft.floorUnit, "12-08, Tower B")
        XCTAssertEqual(draft.contactName, "Amir Rahman")
        XCTAssertEqual(draft.contactPhone, "+60 12-987 6543")
    }

    // MARK: - 3. 楼层 120 字截断

    func testUpdateFloorUnitTruncatesToMaxLength() {
        var draft = HomeAddressDetailDraft()
        let overlong = String(repeating: "A", count: HomeAddressDetailDraft.floorMaxLength + 30)

        draft.updateFloorUnit(overlong)

        XCTAssertEqual(draft.floorUnit.count, HomeAddressDetailDraft.floorMaxLength)
        XCTAssertEqual(draft.floorUnit, String(overlong.prefix(HomeAddressDetailDraft.floorMaxLength)))

        // 正好等于上限时不截断
        let exact = String(repeating: "B", count: HomeAddressDetailDraft.floorMaxLength)
        draft.updateFloorUnit(exact)
        XCTAssertEqual(draft.floorUnit, exact)

        // 上限常量本身是 120（与设计稿 `n/120` 计数一致）
        XCTAssertEqual(HomeAddressDetailDraft.floorMaxLength, 120)
    }

    // MARK: - 4. canConfirm 边界

    func testCanConfirmRequiresAddressNameAndPhoneAndContact() {
        // 三者齐全 → true
        var draft = filledDraft()
        XCTAssertTrue(draft.canConfirm)

        // 空地址
        draft = filledDraft()
        draft.addressName = ""
        XCTAssertFalse(draft.canConfirm, "地址为空不能确认")

        // 纯空白地址（全空格对用户来说就是没填）
        draft = filledDraft()
        draft.addressName = "   \n\t "
        XCTAssertFalse(draft.canConfirm, "纯空白地址不能确认")

        // 纯空白姓名
        draft = filledDraft()
        draft.contactName = "  "
        XCTAssertFalse(draft.canConfirm, "纯空白姓名不能确认")

        // 纯空白电话
        draft = filledDraft()
        draft.contactPhone = "\t"
        XCTAssertFalse(draft.canConfirm, "纯空白电话不能确认")

        // 楼层是选填：空着不影响确认
        draft = filledDraft()
        draft.floorUnit = ""
        XCTAssertTrue(draft.canConfirm, "楼层选填，空着也应可确认")

        // 有坐标但不是必须条件（地址文字够就能确认）
        draft = filledDraft()
        draft.coordinate = nil
        XCTAssertTrue(draft.canConfirm, "有地名文字即可确认，坐标不是必填")
    }

    // MARK: - 5. 路由 id 互不冲突

    func testHomeAddressEditRouteIDsAreDistinct() {
        let routes: [HomeAddressEditRoute] = [
            .search(.pickup),
            .search(.dropoff),
            .map(.pickup),
            .map(.dropoff),
        ]

        let ids = routes.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "四条路由的 id 必须互不相同（否则 sheet 复用会串）")

        // 侧别能被正确带出（回填时要知道写哪一行）
        XCTAssertEqual(HomeAddressEditRoute.search(.pickup).side, .pickup)
        XCTAssertEqual(HomeAddressEditRoute.map(.dropoff).side, .dropoff)

        // 侧别枚举的 id 就是 rawValue（SwiftUI ForEach / sheet(item:) 依赖它稳定）
        XCTAssertEqual(HomeAddressSide.pickup.id, "pickup")
        XCTAssertEqual(HomeAddressSide.dropoff.id, "dropoff")
        XCTAssertNotEqual(HomeAddressSide.pickup.id, HomeAddressSide.dropoff.id)

        // Equatable：同侧同类相等，跨类/跨侧不相等
        XCTAssertEqual(HomeAddressEditRoute.search(.pickup), .search(.pickup))
        XCTAssertNotEqual(HomeAddressEditRoute.search(.pickup), .search(.dropoff))
        XCTAssertNotEqual(HomeAddressEditRoute.search(.pickup), .map(.pickup))
    }
}


// MARK: - T1128：地图反查失败 ≠ 无地址

/// `MapPickerPoint` 的失败标记（审计 P2-5）。
///
/// 反查失败（服务不可用）与「此处确实没有地址」在旧实现里都变成 `address = nil`，
/// 用户只看到坐标，不知道是没地址还是没查成、更不知道可以重试。
final class MapPickerPointResolveStateTests: XCTestCase {

    private let coordinate = GeoPoint(latitude: 3.139, longitude: 101.6869)!

    /// 失败：保留坐标、标记 failed、展示仍退回坐标串。
    func testFailedResolutionKeepsCoordinateAndFlags() {
        let point = MapPickerPoint(coordinate: coordinate, address: nil, resolveFailed: true)
        XCTAssertTrue(point.resolveFailed)
        XCTAssertNil(point.address)
        XCTAssertEqual(point.displayText, point.coordinateText, "失败时仍显示坐标，不编地名")
    }

    /// 正常无地址：不标记失败。
    func testNoAddressIsNotMarkedFailed() {
        let point = MapPickerPoint(coordinate: coordinate, address: nil)
        XCTAssertFalse(point.resolveFailed)
        XCTAssertEqual(point.displayText, point.coordinateText)
    }

    /// 成功：地址优先，不标记失败。
    func testResolvedAddressIsNotMarkedFailed() {
        let point = MapPickerPoint(coordinate: coordinate, address: "Pavilion KL")
        XCTAssertFalse(point.resolveFailed)
        XCTAssertEqual(point.displayText, "Pavilion KL")
    }
}
