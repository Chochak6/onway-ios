import XCTest
import SwiftUI
@testable import OnwayUI
import OnwayDomain
import OnwayUIKit

/// T832 · Carrier 三步下单流程：展示拼装 / 发布适配（`makeCarryOrderRouteDraft`）/ 接线结构 单测。
final class CarryOrderFlowTests: XCTestCase {

    // MARK: - 夹具

    private func point(_ latitude: Double = 3.1579, _ longitude: Double = 101.7123) -> GeoPoint {
        GeoPoint(latitude: latitude, longitude: longitude)!
    }

    private func fixedDate(hour: Int) -> Date {
        var c = DateComponents()
        c.year = 2026
        c.month = 12
        c.day = 12
        c.hour = hour
        c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    /// 四步全过的设计态：中型 / 四轮 / 20 kg、1 件、出发预约 15:00、默认「不限制」、RM 20；
    /// T864 起另有联系信息（蒙祖泽 / +60 12-345 6789 / WA 1234 A）。
    private func readyDraft() -> CarryOrderDraft {
        CarryOrderDraft(
            origin: "Pavilion Kuala Lumpur",
            originPoint: point(),
            destination: "Mid Valley Megamall",
            destinationPoint: point(3.1184, 101.6767),
            dispatchMode: .pooled,
            vehicleSize: .medium,
            vehicleType: .fourWheel,
            capacity: .kg20,
            parcelCount: 1,
            note: "",
            timeMode: .exact,
            exact: fixedDate(hour: 15),
            earliest: nil,
            latest: nil,
            contactName: "蒙祖泽",
            contactPhone: "+60 12-345 6789",
            plateNumber: "WA 1234 A",
            restrictions: CarryRestrictionsDraft(selected: [.noLimit]),
            offeredPriceRM: 20
        )
    }

    private func packageRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ relative: String) throws -> String {
        try String(contentsOf: packageRoot().appendingPathComponent(relative), encoding: .utf8)
    }

    // MARK: - 展示拼装（CarryOrderDisplay）

    func testCapacityDisplayTextPresetsAndCustom() {
        XCTAssertEqual(CarryOrderDisplay.capacityText(nil), "—")
        XCTAssertEqual(CarryOrderDisplay.capacityText(.under1kg), "<1 kg")
        XCTAssertEqual(CarryOrderDisplay.capacityText(.kg5), "5 kg")
        XCTAssertEqual(CarryOrderDisplay.capacityText(.kg20), "20 kg")
        XCTAssertEqual(CarryOrderDisplay.capacityText(.custom("12")), "12 kg", "合法自定义回显输入 + kg")
        XCTAssertEqual(CarryOrderDisplay.capacityText(.custom(" 7.5 ")), "7.5 kg")
        XCTAssertEqual(CarryOrderDisplay.capacityText(.custom("0")), L10n.text("carry.order.capacity.custom"), "非法自定义只回档位名")
        XCTAssertEqual(CarryOrderDisplay.capacityText(.custom("")), L10n.text("carry.order.capacity.custom"))
    }

    func testVehicleTypeDisplayText() {
        XCTAssertEqual(CarryOrderDisplay.vehicleTypeText(nil), "—")
        XCTAssertEqual(CarryOrderDisplay.vehicleTypeText(.fourWheel), L10n.text("carry.order.vehicleType.fourWheel"))
        XCTAssertEqual(CarryOrderDisplay.vehicleTypeText(.motorcycle), L10n.text("carry.order.vehicleType.motorcycle"))
    }

    func testRestrictionsDisplayText() {
        let noLimit = L10n.text("carry.restrictions.noLimit")
        XCTAssertEqual(CarryOrderDisplay.restrictionsText(CarryRestrictionsDraft(selected: [.noLimit])), noLimit)
        XCTAssertEqual(CarryOrderDisplay.restrictionsText(CarryRestrictionsDraft()), noLimit, "空集合同样表示不限制")
        let two = CarryRestrictionsDraft(selected: [.coldChain, .noFragile])
        let text = CarryOrderDisplay.restrictionsText(two)
        XCTAssertTrue(text.contains(L10n.text("carry.restrictions.coldChain")))
        XCTAssertTrue(text.contains(L10n.text("carry.restrictions.noFragile")))
        XCTAssertTrue(text.contains(" · "))
        XCTAssertNotEqual(text, noLimit)
    }

    func testDepartureMomentFollowsTimeMode() {
        var draft = readyDraft()
        draft.exact = fixedDate(hour: 15)
        draft.earliest = fixedDate(hour: 9)
        draft.latest = fixedDate(hour: 12)
        draft.timeMode = .exact
        XCTAssertEqual(CarryOrderDisplay.departureMoment(draft), draft.exact)
        draft.timeMode = .window
        XCTAssertEqual(CarryOrderDisplay.departureMoment(draft), draft.earliest, "window 取最早出发时刻")
        draft.earliest = nil
        XCTAssertNil(CarryOrderDisplay.departureMoment(draft))
    }

    func testDateTextIsLocalizedAndDeterministic() {
        let date = fixedDate(hour: 15)
        let dateTime = CarryOrderDisplay.dateTimeText(date)
        XCTAssertFalse(dateTime.isEmpty)
        XCTAssertTrue(dateTime.contains("12"), "应含日期数字 12：\(dateTime)")

        // 时刻来自传入日期，断言必须跨 locale：24 小时制是 15:00，12 小时制是 3:00 PM
        //（GitHub runner 是 12h locale，本机是 24h locale；不能只认 "15"）。
        let time = CarryOrderDisplay.timeText(date)
        XCTAssertTrue(time.contains("15") || time.contains("3"), "时刻应来自传入日期：\(time)")
        XCTAssertTrue(
            dateTime.contains("15") || dateTime.contains("3"),
            "24h 地区应含 15；12h 地区应含 3（如 Dec 12 at 3:00 PM）：\(dateTime)"
        )
        XCTAssertTrue(
            dateTime.contains(time),
            "日期时间文本应包含同一地区格式的时刻 \(time)：\(dateTime)"
        )

        // 判别力：换一天 / 换一小时，输出必须跟着变并带出新的日期或时刻 —— 抓「日期取错 / 写死输出」。
        var nextDayComponents = DateComponents()
        nextDayComponents.year = 2026
        nextDayComponents.month = 12
        nextDayComponents.day = 13
        nextDayComponents.hour = 15
        nextDayComponents.minute = 0
        let nextDay = Calendar(identifier: .gregorian).date(from: nextDayComponents)!
        let nextDayText = CarryOrderDisplay.dateTimeText(nextDay)
        XCTAssertTrue(nextDayText.contains("13"), "次日应含日期数字 13：\(nextDayText)")
        XCTAssertNotEqual(nextDayText, dateTime, "不同日期不应输出同一文本")

        let evening = CarryOrderDisplay.dateTimeText(fixedDate(hour: 22))
        XCTAssertTrue(
            evening.contains("22") || evening.contains("10"),
            "22 时在 24h 地区应含 22、12h 地区应含 10：\(evening)"
        )
        XCTAssertNotEqual(evening, dateTime, "不同时刻不应输出同一日期时间文本")

        XCTAssertEqual(CarryOrderDisplay.dateTimeText(date), dateTime, "同一输入必须确定性输出")
        XCTAssertEqual(CarryOrderDisplay.dateTimeText(nil), "—")
    }

    func testRouteLineAndTrim() {
        XCTAssertEqual(CarryOrderDisplay.routeLine(origin: "Pavilion KL", destination: "Mid Valley"), "Pavilion KL → Mid Valley")
        let originPlaceholder = L10n.text("carry.order.home.originPlaceholder")
        let destinationPlaceholder = L10n.text("carry.order.home.destinationPlaceholder")
        XCTAssertEqual(CarryOrderDisplay.routeLine(origin: "  ", destination: ""), "\(originPlaceholder) → \(destinationPlaceholder)")
        XCTAssertEqual(CarryOrderDisplay.routeLine(origin: " A ", destination: " B "), "A → B")
    }

    // MARK: - 发布适配：makeCarryOrderRouteDraft

    @MainActor
    func testExactMappingUsesExactTimeAndOneHourArrivalWindow() throws {
        let view = HomeView()
        let draft = readyDraft()
        let route = try XCTUnwrap(view.makeCarryOrderRouteDraft(from: draft))

        XCTAssertEqual(route.origin, draft.originPoint)
        XCTAssertEqual(route.destination, draft.destinationPoint)
        XCTAssertEqual(route.departureTime, fixedDate(hour: 15))
        XCTAssertEqual(route.arrivalWindow, DateInterval(start: fixedDate(hour: 15), duration: 3600),
                       "同 Sender expectedPickupWindow：exact → [t, t+1h]")
        XCTAssertTrue(route.isArrivalWindowValid)
        XCTAssertEqual(route.transportMode, .van, "四轮 → 既有五项里最接近的载货档")
        XCTAssertEqual(route.capacityLiters.value, 20, "20 kg 档 → 20 L（名义换算）")
        XCTAssertEqual(route.restrictions, [], "默认不限制 → 不提交任何 restriction tag")
        XCTAssertEqual(draft.dispatchMode, .pooled)
    }

    @MainActor
    func testWindowMappingUsesEarliestAsDepartureAndFullWindow() throws {
        var draft = readyDraft()
        draft.timeMode = .window
        draft.exact = nil
        draft.earliest = fixedDate(hour: 9)
        draft.latest = fixedDate(hour: 12)
        let route = try XCTUnwrap(HomeView().makeCarryOrderRouteDraft(from: draft))
        XCTAssertEqual(route.departureTime, fixedDate(hour: 9))
        XCTAssertEqual(route.arrivalWindow, DateInterval(start: fixedDate(hour: 9), end: fixedDate(hour: 12)))
        XCTAssertTrue(route.isArrivalWindowValid)
    }

    @MainActor
    func testWindowIgnoresStaleExactAndExactIgnoresStaleWindow() throws {
        var exactMode = readyDraft()
        exactMode.exact = fixedDate(hour: 15)
        exactMode.earliest = fixedDate(hour: 12)
        exactMode.latest = fixedDate(hour: 9) // 脏且非法：.exact 不参与
        let exactRoute = try XCTUnwrap(HomeView().makeCarryOrderRouteDraft(from: exactMode))
        XCTAssertEqual(exactRoute.departureTime, fixedDate(hour: 15))

        var windowMode = readyDraft()
        windowMode.timeMode = .window
        windowMode.exact = nil // .window 不看 exact
        windowMode.earliest = fixedDate(hour: 9)
        windowMode.latest = fixedDate(hour: 11)
        let windowRoute = try XCTUnwrap(HomeView().makeCarryOrderRouteDraft(from: windowMode))
        XCTAssertEqual(windowRoute.departureTime, fixedDate(hour: 9))
    }

    @MainActor
    func testTransportModeAndCapacityLitersMapping() throws {
        let view = HomeView()
        let modes: [(CarryOrderVehicleType, TransportMode)] = [
            (.sedan, .car), (.motorcycle, .motorcycle),
            (.fourWheel, .van), (.cargoVan, .van), (.miniCargoVan, .van),
            // T865：新增/恢复的车辆类型 → 既有 TransportMode 五档（不再落 default .van）
            (.walking, .walking), (.cycling, .bicycle), (.van, .van), (.iveco, .van),
        ]
        for (type, expected) in modes {
            var draft = readyDraft()
            draft.vehicleType = type
            let route = try XCTUnwrap(view.makeCarryOrderRouteDraft(from: draft))
            XCTAssertEqual(route.transportMode, expected, "\(type) → \(expected)")
        }

        let capacities: [(CarryOrderCapacityOption, Int)] = [
            (.under1kg, 1), (.kg5, 5), (.kg20, 20), (.custom("7.2"), 8), (.custom("0.2"), 1),
        ]
        for (capacity, expected) in capacities {
            var draft = readyDraft()
            draft.capacity = capacity
            let route = try XCTUnwrap(view.makeCarryOrderRouteDraft(from: draft))
            XCTAssertEqual(route.capacityLiters.value, expected, "\(capacity) → \(expected) L")
        }
    }

    @MainActor
    func testRestrictionTagsFollowLegacyPublishMapping() throws {
        var draft = readyDraft()
        draft.restrictions = CarryRestrictionsDraft(selected: [.smallCargo, .coldChain, .noFragile])
        let route = try XCTUnwrap(HomeView().makeCarryOrderRouteDraft(from: draft))
        XCTAssertEqual(Set(route.restrictions), ["SMALL_CARGO", "COLD_CHAIN", "NO_FRAGILE"])

        draft.restrictions = CarryRestrictionsDraft(selected: [.noLimit, .other])
        XCTAssertEqual(routeFor(draft).restrictions, [], "NO_LIMIT / 其他 不映射成 tag")
    }

    @MainActor
    private func routeFor(_ draft: CarryOrderDraft) -> RouteDraft {
        // 用 XCTAssertNoThrow 包裹避免强制解包掩盖失败；失败直接 XCTFail。
        guard let route = HomeView().makeCarryOrderRouteDraft(from: draft) else {
            XCTFail("应可组装 RouteDraft")
            return RouteDraft(
                origin: point(), destination: point(), departureTime: fixedDate(hour: 15),
                arrivalWindow: DateInterval(start: fixedDate(hour: 15), duration: 3600),
                transportMode: .van, capacityLiters: PositiveInt(1)!, restrictions: []
            )
        }
        return route
    }

    @MainActor
    func testIncompleteDraftsReturnNilWithoutFabricating() {
        let view = HomeView()
        let breakers: [(String, (inout CarryOrderDraft) -> Void)] = [
            ("缺起点落点", { $0.originPoint = nil }),
            ("缺终点落点", { $0.destinationPoint = nil }),
            ("exact 模式无时刻", { $0.exact = nil }),
            ("window 缺最早", { $0.timeMode = .window; $0.earliest = nil; $0.latest = self.fixedDate(hour: 12) }),
            ("window 缺最晚", { $0.timeMode = .window; $0.earliest = self.fixedDate(hour: 9); $0.latest = nil }),
            ("window 最晚早于最早", { $0.timeMode = .window; $0.earliest = self.fixedDate(hour: 12); $0.latest = self.fixedDate(hour: 9) }),
            ("window 最晚等于最早", { $0.timeMode = .window; $0.earliest = self.fixedDate(hour: 9); $0.latest = self.fixedDate(hour: 9) }),
            ("车型未选", { $0.vehicleSize = nil }),
            ("车辆类型未选", { $0.vehicleType = nil }),
            ("容量未选", { $0.capacity = nil }),
            ("自定义容量非法", { $0.capacity = .custom("0") }),
            ("自定义容量非数字", { $0.capacity = .custom("abc") }),
            ("备注超长", { $0.note = String(repeating: "a", count: 501) }),
        ]
        for (name, mutate) in breakers {
            var draft = readyDraft()
            mutate(&draft)
            XCTAssertNil(view.makeCarryOrderRouteDraft(from: draft), "\(name)：不得组装 RouteDraft、不伪造值")
        }
    }

    // MARK: - 接线结构（源码锚点，防被回退）

    func testHomeViewWiresCarrierThreeStepFlowAndMatchingCard() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(home.contains("CarryOrderHomeContent("), "承运段内容层必须换成 CarryOrderHomeContent")
        XCTAssertFalse(home.contains("CarryHomeContent("), "旧承运首页不再作为承运段内容渲染")
        XCTAssertTrue(home.contains("path.append(.carryOrderCapacity)"))
        XCTAssertTrue(home.contains("path.append(.carryOrderTime)"))
        XCTAssertTrue(home.contains("path.append(.carryOrderContact)"), "T865：4 步链路 时间 → 联系")
        XCTAssertTrue(home.contains("path.append(.carryOrderReview)"))
        XCTAssertTrue(home.contains("CarryOrderContactView(initial: carryOrderDraft)"), "T865：联系信息页接线并写回共享草稿")
        // T1000（用户指令）：承运主页不再有底部快捷区（改为发件 / 已保存路线 / 历史），
        // 与寄件主页同一套版式；Saved routes / History 页面与路由保留（只是没有入口）。
        XCTAssertFalse(home.contains("onSwitchToSend:"), "承运主页不得再传快捷区回调")
        XCTAssertFalse(home.contains("onSavedRoutes:"), "承运主页不得再传已保存路线回调")
        XCTAssertFalse(home.contains("onHistory:"), "承运主页不得再传历史回调")
        XCTAssertTrue(home.contains("HomeCarryFooter(draft: carryOrderDraft, onNext: advanceToCarryOrderCapacity)"),
                      "「下一步」+ 提示固定贴底（与寄件 HomeSendFooter 同款位置）")
        XCTAssertFalse(home.contains("total: 3"), "T865：不再有 3 步步骤条")
        XCTAssertTrue(home.contains("CarryOrderStep1View(initial: carryOrderDraft)"))
        XCTAssertTrue(home.contains("CarryOrderStep2View(initial: carryOrderDraft)"))
        XCTAssertTrue(home.contains("CarryOrderStep3View("))
        XCTAssertTrue(home.contains("makeCarryOrderRouteDraft(from:"))
        XCTAssertTrue(home.contains("routes.publishRoute(routeDraft)"), "发布必须复用既有 RouteRepository.publishRoute")
        XCTAssertTrue(home.contains("carryOrderPublished = true"))
        XCTAssertTrue(home.contains("carryMatchingCardVisible = true"))
        XCTAssertTrue(
            home.contains("CarryMatchingCard(draft: carryOrderDraft, onTap: { path.append(.carryAvailable) })"),
            "T843：发布成功回首页显示悬浮卡，整卡可点进匹配列表"
        )
        XCTAssertTrue(home.contains("mapPickerTarget = .carryOrigin"))
        XCTAssertTrue(home.contains("mapPickerTarget = .carryDestination"))
        XCTAssertTrue(home.contains("carry.order.publishFailed"), "失败文案走 L10n key")
    }

    func testHomeRouteHasTheFourNewCases() throws {
        let route = try source("Sources/OnwayUI/Home/HomeRoute.swift")
        for token in ["case carryOrderCapacity", "case carryOrderTime", "case carryOrderContact", "case carryOrderReview"] {
            XCTAssertTrue(route.contains(token), "HomeRoute 缺 \(token)")
        }
    }

    func testCarrierFlowFilesUseExistingPrimitivesOnly() throws {
        let files = [
            "Sources/OnwayUI/Carry/CarryOrderHomeContent.swift",
            "Sources/OnwayUI/Carry/CarryOrderStep1View.swift",
            "Sources/OnwayUI/Carry/CarryOrderStep2View.swift",
            "Sources/OnwayUI/Carry/CarryOrderStep3View.swift",
            "Sources/OnwayUI/Carry/CarryMatchingCard.swift",
            "Sources/OnwayUI/Carry/CarryOrderContactView.swift",
        ]
        for file in files {
            let text = try source(file)
            let code = text.split(separator: "\n", omittingEmptySubsequences: false)
                .map(String.init)
                .filter { line in
                    let t = line.trimmingCharacters(in: .whitespaces)
                    return !t.hasPrefix("//") && !t.hasPrefix("/*") && !t.hasPrefix("*")
                }
                .joined(separator: "\n")
            XCTAssertFalse(code.contains("onTapGesture"), "\(file) 不许 onTapGesture")
            XCTAssertFalse(code.contains("\nButton("), "\(file) 不许裸 Button(（用 AppPlainButton/AppButton/AppIconButton）")
            XCTAssertFalse(code.contains("\nToggle("), "\(file) 不许裸 Toggle(")
            XCTAssertFalse(code.contains("Color("), "\(file) 不许直接 Color(...)")
            XCTAssertFalse(code.contains("Font.system(size:"), "\(file) 不许 Font.system(size:)")
        }
    }

    /// T865：Step 2 / Step 3（→Step 4 核对）/ 新 Step 3 联系信息 全部走 `SendGlassScreen`
    /// 玻璃外壳（T861 下沉的通用壳：AppGlassCanvas + ScrollView + AppGlassPageHeader/自绘 inline 页头），
    /// 不再用 `AppScreen`；推入页隐藏 TabBar 的约定不变。
    func testStepViewsAreGlassShellsHidingTabBar() throws {
        for (file, content) in [
            ("Sources/OnwayUI/Carry/CarryOrderStep2View.swift", "CarryOrderStep2Content"),
            ("Sources/OnwayUI/Carry/CarryOrderStep3View.swift", "CarryOrderStep3Content"),
            ("Sources/OnwayUI/Carry/CarryOrderContactView.swift", "CarryOrderContactContent"),
        ] {
            let text = try source(file)
            XCTAssertTrue(text.contains("SendGlassScreen("), "\(file) 页面外壳应套 SendGlassScreen 玻璃壳")
            XCTAssertTrue(text.contains(".modifier(HidesTabBarOnPush())"), "\(file) 推入页隐藏 TabBar")
            XCTAssertTrue(text.contains(content), "\(file) 应包含内容层 \(content)")
            XCTAssertFalse(text.contains("AppScreen("), "\(file) 不应再回到 AppScreen")
            XCTAssertFalse(text.contains("total: 3"), "\(file) 不得再有 3 步步骤条")
        }
        let step2 = try source("Sources/OnwayUI/Carry/CarryOrderStep2View.swift")
        XCTAssertTrue(step2.contains("AppGlassPageStep(current: 2, total: 4)"), "Step 2 玻璃页头第 2 步 / 共 4 步")
        let step3 = try source("Sources/OnwayUI/Carry/CarryOrderStep3View.swift")
        XCTAssertTrue(step3.contains("CarryOrderReviewInlineHeader"), "Step 4：inline 页头（返回圆钮 + 居中「核对」）")
        XCTAssertTrue(step3.contains("CarryOrderCopy.step4Title"), "Step 4：标题走 step4Title（核对）")
        XCTAssertTrue(step3.contains("CarryOrderStep3Footer"), "Step 4：底栏独立子视图")
        let contact = try source("Sources/OnwayUI/Carry/CarryOrderContactView.swift")
        XCTAssertTrue(contact.contains("AppGlassPageStep(current: 3, total: 4)"), "联系信息页：第 3 步 / 共 4 步")
        XCTAssertTrue(contact.contains("CarryOrderCopy.contactTitle"), "联系信息页标题 contactTitle")
    }

    /// T864：Step 1 改成玻璃页外壳（`AppGlassCanvas` + `AppGlassPageHeader`，不再是 `AppScreen`）；
    /// Step 2 / Step 3（→Step 4 联系 / 核对）在 T865 切玻璃外壳。这里锁住 Step 1 的玻璃契约。
    func testStep1IsGlassPageShellHidingTabBar() throws {
        let text = try source("Sources/OnwayUI/Carry/CarryOrderStep1View.swift")
        XCTAssertTrue(text.contains("AppGlassCanvas()"), "Step 1 玻璃页必须铺 AppGlassCanvas")
        XCTAssertTrue(text.contains("AppGlassPageHeader("), "Step 1 玻璃页头（返回圆钮 + t34 标题 + 4 段步骤条）")
        XCTAssertTrue(text.contains("AppGlassPageStep(current: 1, total: 4)"), "T864：4 步流程，第 1 步")
        XCTAssertTrue(text.contains("CarryOrderStep1Content"), "Step 1 应包含内容层 CarryOrderStep1Content")
        XCTAssertTrue(text.contains(".modifier(HidesTabBarOnPush())"), "推入页隐藏 TabBar")
        XCTAssertFalse(text.contains("total: 3"), "T864：不得再有 3 步步骤条")
    }

    // MARK: - 新增文案 key 可解析

    func testNewT832CopyKeysResolve() {
        let keys = [
            "carry.order.home.originBadge",
            "carry.order.home.destinationBadge",
            "carry.order.home.originPlaceholder",
            "carry.order.home.destinationPlaceholder",
            "carry.order.home.swap",
            "carry.order.home.pickOnMap",
            "carry.order.capacity.customLabel",
            "carry.order.capacity.customPlaceholder",
            "carry.order.note.sheetTitle",
            "carry.order.note.sheetSubtitle",
            "carry.order.matching.departingToday",
            "carry.order.matching.departingAt",
        ]
        for key in keys {
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty, "\(key) 取到空串")
            XCTAssertNotEqual(text, key, "\(key) 未解析，界面会显示 key 原文")
        }
        XCTAssertEqual(L10n.text("carry.order.matching.departingToday", ["15:00"]).contains("15:00"), true)
    }

    // MARK: - T843 悬浮卡整卡可点 → 匹配列表

    /// 整卡用 `AppPlainButton`（原生 `Button`）包住，不手写手势；默认参数保快照不变。
    func testCarryMatchingCardIsNativePlainButton() throws {
        let card = try source("Sources/OnwayUI/Carry/CarryMatchingCard.swift")
        XCTAssertTrue(
            card.contains("AppPlainButton(action: onTap)"),
            "T843：整卡必须用 AppPlainButton（原生 Button）包住"
        )
        XCTAssertTrue(
            card.contains("onTap: @escaping () -> Void = {}"),
            "T843：onTap 参数默认空闭包（既有快照/预览调用不需改）"
        )
        XCTAssertTrue(card.contains(".accessibilityLabel("), "T843：保留读屏 label")
        XCTAssertTrue(
            card.contains("CarryOrderCopy.matchingTitle"),
            "T843：读屏 label 仍念出标题"
        )
        XCTAssertFalse(card.contains("onTapGesture"), "T843：不得用 onTapGesture 伪装按钮")
        XCTAssertFalse(card.contains("\nButton("), "T843：不得裸 Button(（用 AppPlainButton）")
    }

    /// 行为：卡确实持有并转发 `onTap`（默认空闭包；传入闭包可被触发一次）。
    func testCarryMatchingCardForwardsOnTap() {
        var taps = 0
        let card = CarryMatchingCard(draft: readyDraft(), onTap: { taps += 1 })
        let storedAction = Mirror(reflecting: card).children
            .first { $0.label == "onTap" }?.value as? () -> Void
        XCTAssertNotNil(storedAction, "T843：CarryMatchingCard 必须持有 onTap 回调")
        storedAction?()
        XCTAssertEqual(taps, 1, "T843：onTap 必须可触发且只触发一次")

        let defaultCard = CarryMatchingCard(draft: readyDraft())
        XCTAssertNotNil(
            Mirror(reflecting: defaultCard).children.first { $0.label == "onTap" }?.value as? () -> Void,
            "T843：不传 onTap 时也必须有默认空闭包（快照/预览安全）"
        )
    }

    /// 接线：HomeView 浮卡 `onTap` 推 `.carryAvailable`；匹配列表的返回/更换路线仍走既有路由。
    func testHomeViewMatchingCardTapOpensCarryAvailable() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(
            home.contains("CarryMatchingCard(draft: carryOrderDraft, onTap: { path.append(.carryAvailable) })"),
            "T843：点浮卡 → 进匹配列表（.carryAvailable）"
        )
        XCTAssertTrue(home.contains("case .carryAvailable:"), "既有匹配列表路由/页面仍在")
        let afterChangeRoute = home.components(separatedBy: "onChangeRoute: {").last ?? ""
        XCTAssertTrue(afterChangeRoute.contains("segmentState = .carry"), "T837：更换路线仍回承运段")
        XCTAssertTrue(afterChangeRoute.contains("path.removeAll()"), "T837：更换路线仍清栈回首页")
    }
}
