import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport
import OnwayDomain

/// CandidateCard / OrderCard / VehicleSpecCard 的单元测试与快照测试。
///
/// 分工：
/// - `*Tests` 类：纯逻辑断言（展示文案映射、五态语义、边界与异常路径）。
///   这些不启动渲染，毫秒级，异常路径必须覆盖——用户明确要求「异常路径必须写测试」。
/// - `*SnapshotTests` 类：每态一张基线，走 `SnapshotHarness`。
///   深色另拍、AX3 至少一张（COMPONENTS.md §5.2）。
///
/// 逻辑测试刻意不依赖 `SnapshotHarness`：即使快照基础设施暂时编译不过，
/// 这部分断言仍然应该能独立存在并被人读到。
final class CandidateCardLogicTests: XCTestCase {

    // MARK: - 构造辅助

    private func money(_ cents: Int) -> Money {
        guard let value = Money(cents: cents) else {
            preconditionFailure("test data must be constructible: \(cents)")
        }
        return value
    }

    private func candidate(
        matchPercent: Int = 96,
        priceCents: Int = 18_900,
        etaMinutes: Int = 18,
        isRequesting: Bool = false,
        disabledReason: String? = nil,
        requestErrorMessage: String? = nil,
        initials: String = "AR"
    ) -> CandidateSummary {
        CandidateSummary(
            userId: "u-test",
            displayName: "Arif Rahman",
            initials: initials,
            vehicleModel: "Cold Van",
            plateNumber: "WQK 8184",
            matchPercent: matchPercent,
            priceRM: money(priceCents),
            etaMinutes: etaMinutes,
            isRequesting: isRequesting,
            disabledReason: disabledReason,
            requestErrorMessage: requestErrorMessage
        )
    }

    // MARK: - 价格文案
    //
    // 候选卡是比价场景，整数金额省掉 `.00`（p119 实拍就是 `RM 189`）；
    // 订单卡是账目，必须两位小数。两处口径不同，所以分开测。

    func testPriceTextDropsTrailingZeroForWholeAmount() {
        XCTAssertEqual(candidate(priceCents: 18_900).priceText, "RM 189")
    }

    func testPriceTextKeepsTwoDecimalsForFractionalAmount() {
        XCTAssertEqual(candidate(priceCents: 18_990).priceText, "RM 189.90")
    }

    func testPriceTextHandlesZero() {
        // 0 是合法的 Money（构造器只拒绝负数），不能崩、不能出 `RM 0.00` 之外的东西
        XCTAssertEqual(candidate(priceCents: 0).priceText, "RM 0")
    }

    func testPriceTextHandlesSingleCent() {
        // 分位补零：0.01 必须显示成 `RM 0.01`，不能变成 `RM 0.1`
        XCTAssertEqual(candidate(priceCents: 1).priceText, "RM 0.01")
    }

    // MARK: - ETA 文案（异常路径）

    func testEtaTextFormatsPositiveMinutes() {
        XCTAssertEqual(candidate(etaMinutes: 18).etaText, "18 min away")
    }

    func testEtaTextDoesNotFabricateTimeWhenZero() {
        // eta 为 0 时不能显示 `0 min away`——那是编造出来的确定时间。
        XCTAssertEqual(candidate(etaMinutes: 0).etaText, "ETA unavailable")
    }

    func testEtaTextDoesNotFabricateTimeWhenNegative() {
        // 脏数据进了负数也要兜住，不能出 `-5 min away`
        XCTAssertEqual(candidate(etaMinutes: -5).etaText, "ETA unavailable")
    }

    // MARK: - match 百分比边界（异常路径）

    func testMatchPercentClampsAboveHundred() {
        // 服务端万一给出 9600，不能上屏成 `9600% match`
        XCTAssertEqual(candidate(matchPercent: 9600).matchPercent, 100)
        XCTAssertEqual(candidate(matchPercent: 9600).matchText, "100% match")
    }

    func testMatchPercentClampsBelowZero() {
        XCTAssertEqual(candidate(matchPercent: -5).matchPercent, 0)
        XCTAssertEqual(candidate(matchPercent: -5).matchText, "0% match")
    }

    func testMatchPercentKeepsBoundaryValues() {
        XCTAssertEqual(candidate(matchPercent: 0).matchPercent, 0)
        XCTAssertEqual(candidate(matchPercent: 100).matchPercent, 100)
    }

    // MARK: - 五态语义
    //
    // 这是本组件最关键的一组断言：loading 与 disabled 必须是两件事。

    func testDefaultStateIsNeitherLoadingNorDisabled() {
        let value = candidate()
        XCTAssertFalse(value.isRequesting)
        XCTAssertFalse(value.isDisabled)
    }

    func testRequestingStateIsLoadingButNotDisabled() {
        // 硬约束：loading 只锁按钮，卡片其余仍可读。
        // 若把 isRequesting 也算成 disabled，整卡会被降饱和 —— 用户就没法比价了。
        let value = candidate(isRequesting: true)
        XCTAssertTrue(value.isRequesting)
        XCTAssertFalse(value.isDisabled, "requesting 不能同时算 disabled，否则整卡会被降饱和")
    }

    func testDisabledRequiresReason() {
        XCTAssertTrue(candidate(disabledReason: "Time window does not match").isDisabled)
        XCTAssertFalse(candidate(disabledReason: nil).isDisabled)
        XCTAssertFalse(candidate(disabledReason: "").isDisabled, "空字符串不是有效理由")
    }

    func testErrorMessageIsSeparateFromDisabled() {
        // error 是「这次请求失败了」，不是「这个候选不能选」。
        // 两者同时出现会把卡片降饱和 + 显示错误，语义冲突。
        let failed = candidate(requestErrorMessage: "Could not send request.")
        XCTAssertFalse(failed.isDisabled, "请求失败不代表候选不可选")
        XCTAssertEqual(failed.requestErrorMessage, "Could not send request.")
    }

    // MARK: - 头像与车牌

    func testAvatarTextUppercasesInitials() {
        XCTAssertEqual(candidate(initials: "ar").avatarText, "AR")
    }

    func testAvatarTextTruncatesToTwoCharacters() {
        // 3 个字符会把圆撑破
        XCTAssertEqual(candidate(initials: "ABCD").avatarText, "AB")
    }

    func testAvatarTextHandlesEmptyInitials() {
        // 空 initials 不能崩，也不能显示 nil
        XCTAssertEqual(candidate(initials: "").avatarText, "")
    }

    func testVehicleLineCombinesModelAndPlate() {
        XCTAssertEqual(candidate().vehicleLineText, "Cold Van · WQK 8184")
    }
}

// MARK: - OrderCard

final class OrderCardLogicTests: XCTestCase {

    private func money(_ cents: Int) -> Money {
        guard let value = Money(cents: cents) else {
            preconditionFailure("test data must be constructible: \(cents)")
        }
        return value
    }

    private func model(
        status: OrderStatus = .delivered,
        addressTitle: String? = "SS2, Petaling Jaya",
        addressDetail: String? = "Selangor",
        amountCents: Int? = 19_490
    ) -> OrderCardModel {
        OrderCardModel(
            orderId: "o-test",
            cargoType: "Small Cargo",
            serviceType: .express,
            status: status,
            subtitle: "Delivered on Jun 27, 2026 16:22",
            addressTitle: addressTitle,
            addressDetail: addressDetail,
            amountRM: amountCents.map(money)
        )
    }

    // MARK: - 视角映射

    func testSenderLooksAtDropoffAddress() {
        // 寄件方关心货送到哪
        XCTAssertEqual(OrderRole.sender.addressKind, .dropoff)
    }

    func testCarrierLooksAtPickupAddress() {
        // 承运方关心货在哪取
        XCTAssertEqual(OrderRole.carrier.addressKind, .pickup)
    }

    // MARK: - 金额

    func testSenderAmountHasNoPrefix() {
        XCTAssertEqual(model().amountText(for: .sender), "RM 194.90")
    }

    func testCarrierAmountHasPlusPrefix() {
        // p133 实拍：承运方视角金额带 `+`，表示这是收入而不是支出
        XCTAssertEqual(model().amountText(for: .carrier), "+ RM 194.90")
    }

    func testMissingAmountShowsPlaceholderForBothRoles() {
        // §3.4.4 error 态：数据缺失显示占位，不显示 `RM 0.00` 这种假值
        XCTAssertEqual(model(amountCents: nil).amountText(for: .sender), "--")
        XCTAssertEqual(model(amountCents: nil).amountText(for: .carrier), "--")
    }

    func testZeroAmountIsNotTreatedAsMissing() {
        // 「确实是 0」与「没拿到」必须分得开
        XCTAssertEqual(model(amountCents: 0).amountText(for: .sender), "RM 0.00")
    }

    // MARK: - 地址缺失（异常路径）

    func testMissingAddressShowsPlaceholder() {
        let value = model(addressTitle: nil)
        XCTAssertTrue(value.isAddressMissing)
        XCTAssertEqual(value.addressTitleText, "--")
        XCTAssertEqual(value.addressRowState, .placeholder)
    }

    func testEmptyAddressCountsAsMissing() {
        // 空字符串与 nil 必须同样处理，否则会出现「有行没字」
        let value = model(addressTitle: "")
        XCTAssertTrue(value.isAddressMissing)
        XCTAssertEqual(value.addressTitleText, "--")
    }

    func testWhitespaceOnlyAddressCountsAsPresent() {
        // 不 trim：这属于数据清洗责任，组件不去猜服务端意图。
        // 这条断言把当前行为固定下来，避免以后有人默默加 trim 改变语义。
        let value = model(addressTitle: " ")
        XCTAssertFalse(value.isAddressMissing)
        XCTAssertEqual(value.addressTitleText, " ")
    }

    func testMissingDetailIsBlankNotEmptyPlaceholder() {
        // 主文案已经显示 `--`，副文案再写 `--` 会让读屏重复念一次
        XCTAssertEqual(model(addressDetail: nil).addressDetailText, "")
        XCTAssertEqual(model(addressDetail: "").addressDetailText, "")
    }

    func testMissingTitleSuppressesDetail() {
        // 主文案缺失时副文案也一并清掉，避免出现「-- / Selangor」这种半截信息
        let value = model(addressTitle: nil, addressDetail: "Selangor")
        XCTAssertEqual(value.addressDetailText, "")
    }

    func testPresentAddressIsFilledState() {
        let value = model()
        XCTAssertFalse(value.isAddressMissing)
        XCTAssertEqual(value.addressRowState, .filled)
    }

    // MARK: - 状态覆盖（6 值全走一遍，异常路径不留空）

    func testAllSixStatusesProduceNonEmptyAccessibilityName() {
        for status in OrderStatus.allCases {
            XCTAssertFalse(
                status.accessibilityName.isEmpty,
                "\(status) 缺读屏名"
            )
        }
    }

    func testAccessibilityNamesAreDistinct() {
        // PICKED_UP 与 IN_TRANSIT 同属琥珀色系，只能靠文字区分（DESIGN-SYSTEM §6.4）。
        // 读屏名重复等于这两态对色觉障碍用户完全不可辨。
        let names = OrderStatus.allCases.map(\.accessibilityName)
        XCTAssertEqual(Set(names).count, names.count)
    }

    func testAccessibilityNameIsNotRawValue() {
        // 读屏要念 `Delivered`，不是 `DELIVERED`
        XCTAssertEqual(OrderStatus.delivered.accessibilityName, "Delivered")
        XCTAssertEqual(OrderStatus.inTransit.accessibilityName, "In transit")
        XCTAssertNotEqual(
            OrderStatus.delivered.accessibilityName,
            OrderStatus.delivered.rawValue
        )
    }

    func testAllFiveServiceTypesProduceNonEmptyAccessibilityName() {
        for type in ServiceType.allCases {
            XCTAssertFalse(type.accessibilityName.isEmpty, "\(type) 缺读屏名")
        }
    }

    func testServiceTypeAccessibilityNamesAreDistinct() {
        let names = ServiceType.allCases.map(\.accessibilityName)
        XCTAssertEqual(Set(names).count, names.count)
    }

    func testNoDeprecatedStatusCanBeConstructed() {
        // 类型层面的防线：`Completed` / `Matched` / `In Service` 在枚举里根本不存在。
        // 这条断言用「合法构造集合的大小」在运行时复验一次。
        XCTAssertEqual(OrderStatus.allCases.count, 6)
        XCTAssertFalse(OrderStatus.allCases.map(\.rawValue).contains("COMPLETED"))
        XCTAssertFalse(OrderStatus.allCases.map(\.rawValue).contains("MATCHED"))
    }
}

// MARK: - VehicleSpecCard

final class VehicleSpecCardLogicTests: XCTestCase {

    private var catalog: VehicleSpecCatalog {
        VehicleSpecCatalog(
            bodyClasses: ["Motorcycle", "Car", "Small"],
            lengthOptions: ["Light Cargo", "3.8m", "5.2m"],
            lengthRange: "3.8-4.3m",
            loadRange: "1.5-2.0t",
            volumeRange: "12.3-19.8m³",
            modelNames: ["Cold Van 4.2m"]
        )
    }

    // MARK: - 摘要 chip

    func testSummaryTextCombinesModelAndLength() {
        let value = VehicleSelection(
            bodyClass: "Small",
            lengthMeters: "3.8m",
            modelName: "Cold Van"
        )
        XCTAssertEqual(value.summaryText, "Cold Van 3.8m")
    }

    func testSummaryTextFallsBackToLengthWhenModelMissing() {
        // 车型名缺失时不能留一个空 chip
        let value = VehicleSelection(bodyClass: "Small", lengthMeters: "3.8m")
        XCTAssertEqual(value.summaryText, "3.8m")
    }

    func testSelectionDefaults() {
        let value = VehicleSelection(bodyClass: "Small", lengthMeters: "3.8m")
        XCTAssertEqual(value.access, .side)
        XCTAssertEqual(value.temperature, .ambient)
    }

    // MARK: - 枚举标签

    func testAccessLabelsCoverBothCases() {
        XCTAssertEqual(AccessKind.allCases.map(\.label), ["Side", "Tail"])
    }

    func testTemperatureLabelsCoverAllThreeCases() {
        XCTAssertEqual(
            TempKind.allCases.map(\.label),
            ["Cold", "Frozen", "Ambient"]
        )
    }

    func testAccessLabelsAreDistinct() {
        let labels = AccessKind.allCases.map(\.label)
        XCTAssertEqual(Set(labels).count, labels.count)
    }

    func testTemperatureLabelsAreDistinct() {
        let labels = TempKind.allCases.map(\.label)
        XCTAssertEqual(Set(labels).count, labels.count)
    }

    // MARK: - 清单判空

    func testCatalogWithContentIsNotEmpty() {
        XCTAssertFalse(catalog.isEmpty)
    }

    func testFullyEmptyCatalogIsEmpty() {
        let empty = VehicleSpecCatalog(
            bodyClasses: [],
            lengthOptions: [],
            lengthRange: "",
            loadRange: "",
            volumeRange: ""
        )
        XCTAssertTrue(empty.isEmpty)
    }

    func testPartiallyFilledCatalogIsNotEmpty() {
        // 只有车长选项也算「有东西可渲染」，不该被判成空态
        let partial = VehicleSpecCatalog(
            bodyClasses: [],
            lengthOptions: ["3.8m"],
            lengthRange: "",
            loadRange: "",
            volumeRange: ""
        )
        XCTAssertFalse(partial.isEmpty)
    }

    // MARK: - 五态映射
    //
    // 这是唯一五态全用上的业务组件，五条分支都要能区分开。

    func testReadyStateCarriesCatalog() {
        XCTAssertNotNil(VehicleSpecLoadState.ready(catalog).catalog)
        XCTAssertNil(VehicleSpecLoadState.ready(catalog).failureMessage)
    }

    func testLoadingStateHasNoCatalogAndNoFailure() {
        // loading 不是 error：不能显示 Retry
        XCTAssertNil(VehicleSpecLoadState.loading.catalog)
        XCTAssertNil(VehicleSpecLoadState.loading.failureMessage)
    }

    func testFailedStateCarriesMessage() {
        let state = VehicleSpecLoadState.failed("Could not load vehicle options.")
        XCTAssertNil(state.catalog)
        XCTAssertEqual(state.failureMessage, "Could not load vehicle options.")
    }

    func testEmptyStateIsNotFailure() {
        // 空清单是正常业务结果，不给 Retry——没有东西可重试
        XCTAssertNil(VehicleSpecLoadState.empty.catalog)
        XCTAssertNil(
            VehicleSpecLoadState.empty.failureMessage,
            "empty 不能带失败文案，否则会被渲染成可重试的错误"
        )
    }

    func testAllStatesAreMutuallyDistinguishable() {
        let states: [VehicleSpecLoadState] = [
            .ready(catalog), .loading, .failed("x"), .empty
        ]
        // 四种状态两两不等——若两个分支塌到一起，五态就少了一个
        for i in states.indices {
            for j in states.indices where i < j {
                XCTAssertNotEqual(states[i], states[j], "状态 \(i) 与 \(j) 塌成同一个")
            }
        }
    }
}

// MARK: - 快照测试
//
// 基线清单严格对齐 COMPONENTS.md：
// - CandidateCard  §3.3.8（default / lowMatch / loading / disabled / error / dark / ax3）
// - OrderCard      §3.4.8（sender_delivered / sender_pending / carrier_delivered /
//                          sender_inTransit / sender_cancelled / dark / ax3）
// - VehicleSpecCard §3.5.8（default / loading / disabled / error / empty / dark / ax3）
//
// 画布尺寸取 iPhone 15 内容区宽 358（390 减两侧 16pt 页边距），
// 高度按内容给足，避免裁切造成的假差异。

final class CandidateCardSnapshotTests: XCTestCase {

    private func money(_ cents: Int) -> Money {
        guard let value = Money(cents: cents) else {
            preconditionFailure("test data must be constructible")
        }
        return value
    }

    private func candidate(
        displayName: String = "Arif Rahman",
        initials: String = "AR",
        matchPercent: Int = 96,
        priceCents: Int = 18_900,
        etaMinutes: Int = 18,
        isRequesting: Bool = false,
        disabledReason: String? = nil,
        requestErrorMessage: String? = nil
    ) -> CandidateSummary {
        CandidateSummary(
            userId: "u-snapshot",
            displayName: displayName,
            initials: initials,
            vehicleModel: "Cold Van",
            plateNumber: "WQK 8184",
            matchPercent: matchPercent,
            priceRM: money(priceCents),
            etaMinutes: etaMinutes,
            isRequesting: isRequesting,
            disabledReason: disabledReason,
            requestErrorMessage: requestErrorMessage
        )
    }

    private func stage<V: View>(
        _ view: V,
        scheme: ColorScheme = .light,
        typeSize: DynamicTypeSize = .large
    ) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, typeSize)
    }

    private let width: CGFloat = 358

    @MainActor
    func testDefault() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(candidate: candidate()) {}),
            name: "CandidateCard_default",
            size: CGSize(width: width, height: 160)
        )
    }

    @MainActor
    func testLowMatch() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(candidate: candidate(matchPercent: 78)) {}),
            name: "CandidateCard_lowMatch",
            size: CGSize(width: width, height: 160)
        )
    }

    @MainActor
    func testLoading() throws {
        // 关键基线：这张图要证明只有按钮在转，卡片其余内容（价格 / match%）清晰可读
        try SnapshotHarness.assert(
            stage(CandidateCard(candidate: candidate(isRequesting: true)) {}),
            name: "CandidateCard_loading",
            size: CGSize(width: width, height: 160)
        )
    }

    @MainActor
    func testDisabled() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(
                candidate: candidate(disabledReason: "Time window does not match")
            ) {}),
            name: "CandidateCard_disabled",
            // 高度含卡片 + 卡片下方那行禁用理由（§3.3.4 要求 disabled 必须附文字理由）
            size: CGSize(width: width, height: 210)
        )
    }

    @MainActor
    func testError() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(
                candidate: candidate(
                    requestErrorMessage: "Could not send request. Check your connection."
                ),
                onRequest: {},
                onRetry: {}
            )),
            name: "CandidateCard_error",
            size: CGSize(width: width, height: 200)
        )
    }

    @MainActor
    func testDark() throws {
        try SnapshotHarness.assert(
            stage(CandidateCard(candidate: candidate()) {}, scheme: .dark),
            name: "CandidateCard_default_dark",
            size: CGSize(width: width, height: 160),
            scheme: .dark
        )
    }

    @MainActor
    func testAX3() throws {
        // AX3 下价格块下移、按钮撑满一行，高度必须给足否则会裁切出假差异
        try SnapshotHarness.assert(
            stage(
                CandidateCard(candidate: candidate()) {},
                typeSize: .accessibility3
            ),
            name: "CandidateCard_default_ax3",
            size: CGSize(width: width, height: 380),
            dynamicTypeSize: .accessibility3
        )
    }
}

final class OrderCardSnapshotTests: XCTestCase {

    private func money(_ cents: Int) -> Money {
        guard let value = Money(cents: cents) else {
            preconditionFailure("test data must be constructible")
        }
        return value
    }

    private func delivered() -> OrderCardModel {
        OrderCardModel(
            orderId: "o-1",
            cargoType: "Small Cargo",
            serviceType: .express,
            status: .delivered,
            subtitle: "Delivered on Jun 27, 2026 16:22",
            addressTitle: "Pavilion KL, Bukit Bintang",
            addressDetail: "Kuala Lumpur",
            amountRM: money(19_490)
        )
    }

    private func stage<V: View>(
        _ view: V,
        scheme: ColorScheme = .light,
        typeSize: DynamicTypeSize = .large
    ) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, typeSize)
    }

    private let width: CGFloat = 358

    @MainActor
    func testSenderDelivered() throws {
        try SnapshotHarness.assert(
            stage(OrderCard(model: delivered(), role: .sender) {}),
            name: "OrderCard_sender_delivered",
            size: CGSize(width: width, height: 200)
        )
    }

    @MainActor
    func testSenderPendingWithCandidates() throws {
        let model = OrderCardModel(
            orderId: "o-2",
            cargoType: "Mini Van",
            serviceType: .sameDay,
            status: .pending,
            hasCandidates: true,
            subtitle: "Waiting for carrier confirmation",
            addressTitle: "Taman Mount Austin",
            addressDetail: "Johor Bahru",
            amountRM: money(8_640)
        )
        try SnapshotHarness.assert(
            stage(OrderCard(model: model, role: .sender) {}),
            name: "OrderCard_sender_pending",
            size: CGSize(width: width, height: 210)
        )
    }

    @MainActor
    func testCarrierDelivered() throws {
        // 关键基线：金额带 `+` 前缀、地址端点变 P
        try SnapshotHarness.assert(
            stage(OrderCard(model: delivered(), role: .carrier) {}),
            name: "OrderCard_carrier_delivered",
            size: CGSize(width: width, height: 200)
        )
    }

    @MainActor
    func testSenderInTransit() throws {
        let model = OrderCardModel(
            orderId: "o-3",
            cargoType: "Medium Cargo",
            serviceType: .scheduled,
            status: .inTransit,
            subtitle: "Driver en route · ETA 24 min",
            addressTitle: "Setia Alam, Shah Alam",
            addressDetail: "Selangor",
            amountRM: money(13_860)
        )
        try SnapshotHarness.assert(
            stage(OrderCard(model: model, role: .sender) {}),
            name: "OrderCard_sender_inTransit",
            size: CGSize(width: width, height: 200)
        )
    }

    @MainActor
    func testSenderCancelled() throws {
        let model = OrderCardModel(
            orderId: "o-4",
            cargoType: "Cold Van 4.2m",
            serviceType: .express,
            status: .cancelled,
            subtitle: "Cancelled on Jun 07, 2026 19:50",
            addressTitle: "SS2, Petaling Jaya",
            addressDetail: "Selangor",
            amountRM: money(22_218)
        )
        try SnapshotHarness.assert(
            stage(OrderCard(model: model, role: .sender) {}),
            name: "OrderCard_sender_cancelled",
            size: CGSize(width: width, height: 200)
        )
    }

    @MainActor
    func testDark() throws {
        try SnapshotHarness.assert(
            stage(OrderCard(model: delivered(), role: .sender) {}, scheme: .dark),
            name: "OrderCard_sender_delivered_dark",
            size: CGSize(width: width, height: 200),
            scheme: .dark
        )
    }

    @MainActor
    func testAX3() throws {
        try SnapshotHarness.assert(
            stage(
                OrderCard(model: delivered(), role: .sender) {},
                typeSize: .accessibility3
            ),
            name: "OrderCard_sender_delivered_ax3",
            size: CGSize(width: width, height: 420),
            dynamicTypeSize: .accessibility3
        )
    }
}

final class VehicleSpecCardSnapshotTests: XCTestCase {

    private var catalog: VehicleSpecCatalog {
        VehicleSpecCatalog(
            bodyClasses: [
                "Motorcycle", "Car", "Small", "4-Wheel", "Mini Van",
                "Van", "Medium", "Large", "Iveco", "Micro Cargo"
            ],
            lengthOptions: ["Light Cargo", "3.8m", "5.2m", "6.2m", "6.8m"],
            lengthRange: "3.8-4.3m",
            loadRange: "1.5-2.0t",
            volumeRange: "12.3-19.8m³",
            modelNames: ["Cold Van 4.2m", "Cold Van 5.2m"]
        )
    }

    private var selection: VehicleSelection {
        VehicleSelection(
            bodyClass: "Small",
            lengthMeters: "3.8m",
            modelName: "Cold Van",
            access: .side,
            temperature: .cold
        )
    }

    private func stage(
        state: VehicleSpecLoadState,
        disabledReason: String? = nil,
        scheme: ColorScheme = .light,
        typeSize: DynamicTypeSize = .large
    ) -> some View {
        VehicleSpecCardPreviewHost(
            selection: selection,
            state: state,
            disabledReason: disabledReason
        )
        .padding(AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.background)
        .environment(\.colorScheme, scheme)
        .environment(\.dynamicTypeSize, typeSize)
    }

    private let width: CGFloat = 358

    @MainActor
    func testDefault() throws {
        try SnapshotHarness.assert(
            stage(state: .ready(catalog)),
            name: "VehicleSpecCard_default",
            size: CGSize(width: width, height: 470)
        )
    }

    @MainActor
    func testLoading() throws {
        // chips 区骨架屏，其余（车型名 / 三栏指标）照常显示
        try SnapshotHarness.assert(
            stage(state: .loading),
            name: "VehicleSpecCard_loading",
            size: CGSize(width: width, height: 470)
        )
    }

    @MainActor
    func testDisabled() throws {
        try SnapshotHarness.assert(
            stage(
                state: .ready(catalog),
                disabledReason: "Cannot change after the request is submitted"
            ),
            name: "VehicleSpecCard_disabled",
            size: CGSize(width: width, height: 500)
        )
    }

    @MainActor
    func testError() throws {
        try SnapshotHarness.assert(
            stage(state: .failed("Could not load vehicle options.")),
            name: "VehicleSpecCard_error",
            size: CGSize(width: width, height: 470)
        )
    }

    @MainActor
    func testEmpty() throws {
        // 非报错样式：没有 Retry
        try SnapshotHarness.assert(
            stage(state: .empty),
            name: "VehicleSpecCard_empty",
            size: CGSize(width: width, height: 470)
        )
    }

    @MainActor
    func testDark() throws {
        try SnapshotHarness.assert(
            stage(state: .ready(catalog), scheme: .dark),
            name: "VehicleSpecCard_default_dark",
            size: CGSize(width: width, height: 470),
            scheme: .dark
        )
    }

    @MainActor
    func testAX3() throws {
        // AX3 下三栏改三行、水印隐藏，高度要显著放宽
        try SnapshotHarness.assert(
            stage(state: .ready(catalog), typeSize: .accessibility3),
            name: "VehicleSpecCard_default_ax3",
            size: CGSize(width: width, height: 980),
            dynamicTypeSize: .accessibility3
        )
    }
}

// MARK: - 快照宿主
//
// VehicleSpecCard 要 `Binding`，快照测试里需要一个持有可变状态的宿主。
// 放在测试 target 而不是组件库里：这是测试脚手架，不属于交付的组件代码。

private struct VehicleSpecCardPreviewHost: View {

    @State private var selection: VehicleSelection
    private let state: VehicleSpecLoadState
    private let disabledReason: String?

    init(
        selection: VehicleSelection,
        state: VehicleSpecLoadState,
        disabledReason: String?
    ) {
        self._selection = State(initialValue: selection)
        self.state = state
        self.disabledReason = disabledReason
    }

    var body: some View {
        VehicleSpecCard(
            selection: $selection,
            state: state,
            disabledReason: disabledReason
        )
    }
}
