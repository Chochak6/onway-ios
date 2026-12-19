import XCTest
import Foundation
import OnwayDomain
import OnwayUIKit
@testable import OnwayUI

/// T842 · 首页地址详情（方案 B）接线：纯状态往返 + HomeView 源码结构。
final class T842HomeAddressFlowTests: XCTestCase {

    private func point(_ latitude: Double = 3.1491, _ longitude: Double = 101.7135) -> GeoPoint {
        GeoPoint(latitude: latitude, longitude: longitude)!
    }

    // MARK: - 草稿载入 / 写回

    func testLoadsHomeSendAddressIntoDetailDraft() {
        let coordinate = point()
        let address = HomeSendAddress(
            name: "Pavilion Kuala Lumpur",
            region: "Bukit Bintang, Kuala Lumpur",
            contactName: "Amir Rahman",
            contactPhone: "+60 12-987 6543",
            coordinate: coordinate,
            floorUnit: "12-08, Tower B"
        )

        let draft = HomeAddressDetailDraft(address: address)

        XCTAssertEqual(draft.addressName, "Pavilion Kuala Lumpur")
        XCTAssertEqual(draft.addressRegion, "Bukit Bintang, Kuala Lumpur")
        XCTAssertEqual(draft.coordinate, coordinate)
        XCTAssertEqual(draft.floorUnit, "12-08, Tower B")
        XCTAssertEqual(draft.contactName, "Amir Rahman")
        XCTAssertEqual(draft.contactPhone, "+60 12-987 6543")
        XCTAssertTrue(draft.canConfirm)
    }

    /// 搜索/地图只改地址三字段；Confirm 写回后楼层与联系人逐字不变。
    func testAddressSelectionThenWriteBackPreservesFloorAndContacts() {
        let original = HomeSendAddress(
            name: "Pavilion Kuala Lumpur",
            region: "Bukit Bintang, Kuala Lumpur",
            contactName: "Amir Rahman",
            contactPhone: "+60 12-987 6543",
            coordinate: point(),
            floorUnit: "12-08, Tower B"
        )
        var draft = HomeAddressDetailDraft(address: original)
        let newCoordinate = point(3.1186, 101.6761)

        draft.applyAddressSelection(
            name: "Mid Valley Megamall",
            region: "Lingkaran Syed Putra, Kuala Lumpur",
            coordinate: newCoordinate
        )
        let writtenBack = draft.applyingToHomeAddress()

        XCTAssertEqual(writtenBack.name, "Mid Valley Megamall")
        XCTAssertEqual(writtenBack.region, "Lingkaran Syed Putra, Kuala Lumpur")
        XCTAssertEqual(writtenBack.coordinate, newCoordinate)
        XCTAssertEqual(writtenBack.floorUnit, "12-08, Tower B", "楼层不得因地址回填丢失")
        XCTAssertEqual(writtenBack.contactName, "Amir Rahman", "姓名不得丢失")
        XCTAssertEqual(writtenBack.contactPhone, "+60 12-987 6543", "电话不得丢失")
    }

    func testWriteBackTrimsAddressAndNormalizesBlankOptionalContacts() {
        let draft = HomeAddressDetailDraft(
            addressName: "  Mid Valley Megamall  ",
            addressRegion: "  Kuala Lumpur ",
            coordinate: nil,
            floorUnit: "  12-08  ",
            contactName: "   ",
            contactPhone: ""
        )

        let writtenBack = draft.applyingToHomeAddress()

        XCTAssertEqual(writtenBack.name, "Mid Valley Megamall")
        XCTAssertEqual(writtenBack.region, "Kuala Lumpur")
        XCTAssertEqual(writtenBack.floorUnit, "12-08")
        XCTAssertNil(writtenBack.contactName, "空白联系人不得写成含空格字符串")
        XCTAssertNil(writtenBack.contactPhone)
        XCTAssertNil(writtenBack.coordinate, "草稿没坐标时不得编造")
    }

    func testHomeSendAddressFloorUnitDefaultsEmptyAndOldInitStillCompiles() {
        let oldStyle = HomeSendAddress(
            name: "Pavilion Kuala Lumpur",
            region: "Bukit Bintang",
            contactName: "Amir Rahman",
            contactPhone: "+60 12-987 6543",
            coordinate: point()
        )
        XCTAssertEqual(oldStyle.floorUnit, "", "旧调用不传 floorUnit 默认空串（既有样例/快照不变）")

        var mutable = oldStyle
        mutable.floorUnit = "12-08, Tower B"
        XCTAssertEqual(mutable.floorUnit, "12-08, Tower B", "floorUnit 是可变保存字段")
    }

    // MARK: - HomeView 接线

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func strippedSource(_ relative: String) throws -> String {
        let text = try String(contentsOf: packageRoot.appendingPathComponent(relative), encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { line in
                let t = line.trimmingCharacters(in: .whitespaces)
                return !t.hasPrefix("//") && !t.hasPrefix("/*") && !t.hasPrefix("*")
            }
            .joined(separator: "\n")
    }

    func testHomeViewWiresAddressDetailSearchAndMapFlow() throws {
        let home = try strippedSource("Sources/OnwayUI/Home/HomeView.swift")

        for expected in [
            // 点地址行 → 详情（草稿从当前地址载入）
            "private func openAddressEdit(_ side: HomeAddressSide)",
            "addressDraft = HomeAddressDetailDraft(",
            "address: side == .pickup ? pickupAddress : dropoffAddress",
            "onTapPickup: { openAddressEdit(.pickup) }",
            "onTapDropoff: { openAddressEdit(.dropoff) }",
            ".sheet(item: $addressEditTarget)",
            "addressEditorSheet(for: side)",
            "HomeAddressEditSheet(",
            "copy: addressDetailCopy(for: side)",
            "draft: $addressDraft",
            // Address 行 → 搜索抽屉（T893：AppSheet(glass:true) 承载，纯内容层）；
            // 地图钮 / Choose on map → MapPickerView（原生 .sheet(item:)）
            "addressSearchSide = side",
            ".appSheet(",
            "isPresented: addressSearchPresented,",
            "config: addressSearchSheetConfig(for: side),",
            "showsCloseButton: true,",
            "glass: true",
            "HomeAddressSearchSheet(",
            "initialQuery: addressDraft.addressName",
            "onChooseOnMap: {",
            ".onDisappear { presentPendingAddressMap() }",
            "addressMapSide = side",
            ".sheet(item: $addressMapSide)",
            "MapPickerView(",
            "name: point.displayText",
            "coordinate: point.coordinate",
            "pendingAddressMapSide = side",
            // 搜索选中 → 只回填地址三字段
            "private func applyAddressSearchResult(_ result: AppSearchResult)",
            "addressDraft.applyAddressSelection(",
            "name: result.name",
            "region: result.detail ?? \"\"",
            "GeoPoint(latitude: $0.latitude, longitude: $0.longitude)",
            // Confirm → 写回首页对应一侧
            "let updated = addressDraft.applyingToHomeAddress()",
            "pickupAddress = updated",
            "dropoffAddress = updated",
            "private func confirmAddressEdit(for side: HomeAddressSide)",
            // 详情标题来自注入文案（原生 toolbar 标题）
            ".navigationTitle(addressDetailCopy(for: side).title)",
        ] {
            XCTAssertTrue(home.contains(expected), "HomeView.swift T842 接线缺：\(expected)")
        }

        // 旧 Name/Phone 联系人抽屉入口必须已被地址详情弹窗取代。
        for removed in [
            "contactSheetTarget", "HomeContactTarget", "AppContactSheet(",
            "HomeContactSheetCopy", "contactSheetConfig",
            // T893：手绘 grabber / 主动隐藏系统抓手 / 手抄关闭钮都不许回来
            "presentationDragIndicator(.hidden)",
        ] {
            XCTAssertFalse(home.contains(removed), "HomeView.swift 仍残留旧接线/手绘 chrome：\(removed)")
        }
        // T893：两张子层都补了圆角 36（AppGlassRadius.sheet = 36）
        XCTAssertTrue(home.contains(".presentationCornerRadius(AppRadius.sheet)"), "子层缺 36 圆角")

        // 快路径：首页地址卡右侧地图圆钮（T737）与 Carrier 地图选点保留。
        XCTAssertTrue(home.contains(".sheet(item: $mapPickerTarget)"), "既有单点地图 sheet 保留")
        XCTAssertTrue(home.contains("onPickupMap: { mapPickerTarget = .pickup }"))
        XCTAssertTrue(home.contains("onDropoffMap: { mapPickerTarget = .dropoff }"))
    }

    func testAddressDetailAndSearchCopyKeysResolve() {
        let keys = [
            "home.address.detail.pickupTitle",
            "home.address.detail.dropoffTitle",
            "home.address.detail.addressLabel",
            "home.address.detail.addressPlaceholder",
            "home.address.detail.floorLabel",
            "home.address.detail.floorPlaceholder",
            "home.address.detail.contactNameLabel",
            "home.address.detail.contactPhoneLabel",
            "home.address.detail.namePlaceholder",
            "home.address.detail.phonePlaceholder",
            "home.address.detail.confirm",
            "home.address.search.pickupTitle",
            "home.address.search.dropoffTitle",
            "home.address.search.placeholder",
            "home.address.search.chooseOnMap",
            "home.address.search.emptyPrompt",
            "home.address.search.loading",
            "home.address.search.noResults",
            "home.address.search.failed",
            "home.address.search.retry",
            "home.address.search.close",
            "home.address.search.clear",
        ]
        for key in keys {
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty, "\(key) 取到空串")
            XCTAssertNotEqual(text, key, "\(key) 未解析，界面会显示 key 原文")
        }
        XCTAssertEqual(L10n.text("home.address.detail.contactNameLabel"), "Contact name")
    }
}
