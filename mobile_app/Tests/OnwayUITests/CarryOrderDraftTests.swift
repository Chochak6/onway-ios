import XCTest
@testable import OnwayUI
import OnwayDomain
import OnwayUIKit

/// T830 · Carrier 下单流程（Sender 同款三步）共享类型骨架的单元测试。
///
/// 覆盖 interaction-spec §3（主按钮可点条件 / 置灰说明句）、§4（必填校验与行内错误）、
/// §6（发布前置）以及设计帧文案（zh-Hans 逐条对字面）。
final class CarryOrderDraftTests: XCTestCase {

    // MARK: - 夹具

    private func point(_ latitude: Double = 3.1579, _ longitude: Double = 101.7123) -> GeoPoint {
        GeoPoint(latitude: latitude, longitude: longitude)!
    }

    /// 固定时刻（不依赖当前时间）。
    private func date(hour: Int) -> Date {
        var c = DateComponents()
        c.year = 2026
        c.month = 12
        c.day = 19
        c.hour = hour
        c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    /// 四步全过的一份草稿（设计帧选中态：中型 / 四轮 / 20 kg、1 件、出发预约 15:00；
    /// T864 起另有联系信息：蒙祖泽 / +60 12-345 6789 / WA 1234 A）。
    private func readyDraft() -> CarryOrderDraft {
        CarryOrderDraft(
            origin: "Pavilion Kuala Lumpur",
            originPoint: point(3.1579, 101.7123),
            destination: "Mid Valley Megamall",
            destinationPoint: point(3.1184, 101.6767),
            dispatchMode: .pooled,
            vehicleSize: .medium,
            vehicleType: .fourWheel,
            capacity: .kg20,
            parcelCount: 1,
            note: "",
            timeMode: .exact,
            exact: date(hour: 15),
            earliest: nil,
            latest: nil,
            contactName: "蒙祖泽",
            contactPhone: "+60 12-345 6789",
            plateNumber: "WA 1234 A",
            restrictions: CarryRestrictionsDraft(selected: [.noLimit]),
            offeredPriceRM: 20
        )
    }

    // MARK: - 默认值

    func testDefaultDraftMatchesDesignInitialState() {
        let draft = CarryOrderDraft()
        XCTAssertEqual(draft.origin, "")
        XCTAssertNil(draft.originPoint)
        XCTAssertEqual(draft.destination, "")
        XCTAssertNil(draft.destinationPoint)
        XCTAssertEqual(draft.dispatchMode, .pooled, "主页发车方式默认拼车（设计帧）")
        XCTAssertNil(draft.vehicleSize)
        XCTAssertNil(draft.vehicleType)
        XCTAssertNil(draft.capacity)
        XCTAssertEqual(draft.parcelCount, 1, "件数默认 1")
        XCTAssertEqual(draft.note, "")
        XCTAssertEqual(draft.timeMode, .exact, "Step 2 默认出发预约时间")
        XCTAssertNil(draft.exact, "未选就是 nil，不用默认时刻冒充已选")
        XCTAssertNil(draft.earliest)
        XCTAssertNil(draft.latest)
        XCTAssertEqual(draft.contactName, "", "T864 联系信息默认空")
        XCTAssertEqual(draft.contactPhone, "")
        XCTAssertEqual(draft.plateNumber, "")
        XCTAssertTrue(draft.restrictions.isUnlimited, "可带限制默认「不限制」（与 T824 页面一致）")
        XCTAssertEqual(draft.offeredPriceRM, 20)
        XCTAssertEqual(draft.offeredPriceRM, CarryOrderDraft.recommendedOfferedPriceRM)
        XCTAssertEqual(CarryOrderDraft.noteMaxLength, 500)
        XCTAssertEqual(CarryOrderDraft.minimumParcelCount, 1)
    }

    func testDefaultDraftBlocksEveryStepWithDesignedHintKeys() {
        let draft = CarryOrderDraft()

        XCTAssertNil(draft.capacityFieldError)
        XCTAssertNil(draft.noteFieldError)
        XCTAssertNil(draft.timeFieldError)

        XCTAssertFalse(draft.isHomeValid)
        XCTAssertEqual(draft.homeBlocker, .homeRouteIncomplete)
        XCTAssertEqual(draft.homeBlocker?.messageKey, "carry.order.home.hint")

        XCTAssertFalse(draft.isCapacityStepValid)
        XCTAssertEqual(draft.capacityBlocker, .capacityIncomplete)
        XCTAssertEqual(draft.capacityBlocker?.messageKey, "carry.order.capacity.hint")

        XCTAssertFalse(draft.isTimeStepValid)
        XCTAssertEqual(draft.timeBlocker, .timeIncomplete)
        XCTAssertEqual(draft.timeBlocker?.messageKey, "carry.order.time.hint")

        // T864：Step 3 联系信息默认三项全空 → 置灰 + 说明句；发布前置含联系信息。
        XCTAssertFalse(draft.isContactStepValid)
        XCTAssertEqual(draft.contactBlocker, .contactIncomplete)
        XCTAssertEqual(draft.contactBlocker?.messageKey, "carry.order.contact.incompleteHint")
        XCTAssertEqual(draft.contactFieldError, .contactNameRequired)

        XCTAssertFalse(draft.isReadyToPublish)
        XCTAssertEqual(draft.publishBlocker, .prerequisitesIncomplete)
        XCTAssertEqual(draft.publishBlocker?.messageKey, "carry.order.review.hint")
    }

    // MARK: - 主页

    func testHomeRequiresBothEndpointsPinnedNotJustTypedText() {
        var draft = CarryOrderDraft()
        draft.origin = "Pavilion Kuala Lumpur"
        draft.destination = "Mid Valley Megamall"
        XCTAssertFalse(draft.isHomeValid, "只有手打文字、没有落点 → 不可继续")
        XCTAssertEqual(draft.homeBlocker, .homeRouteIncomplete)

        draft.originPoint = point()
        XCTAssertTrue(draft.hasOriginPin)
        XCTAssertFalse(draft.hasDestinationPin)
        XCTAssertFalse(draft.isHomeValid, "只落了起点 → 仍不可继续")
        XCTAssertEqual(draft.homeBlocker, .homeRouteIncomplete)

        draft.destinationPoint = point(3.1184, 101.6767)
        XCTAssertTrue(draft.isHomeValid)
        XCTAssertNil(draft.homeBlocker)

        draft.originPoint = nil
        XCTAssertFalse(draft.isHomeValid, "缺任一端落点都拦")
        XCTAssertEqual(draft.homeBlocker, .homeRouteIncomplete)
    }

    // MARK: - Step 1 运力

    func testCapacityStepNeedsVehicleSizeVehicleTypeAndCapacity() {
        var draft = CarryOrderDraft()
        XCTAssertFalse(draft.isCapacitySelectionComplete)

        draft.vehicleSize = .medium
        XCTAssertFalse(draft.isCapacityStepValid, "缺车辆类型与容量")
        XCTAssertEqual(draft.capacityBlocker, .capacityIncomplete)

        draft.vehicleType = .fourWheel
        XCTAssertFalse(draft.isCapacityStepValid, "缺可载容量")

        draft.capacity = .kg20
        XCTAssertTrue(draft.isCapacitySelectionComplete)
        XCTAssertTrue(draft.isCapacityStepValid)
        XCTAssertNil(draft.capacityBlocker)

        draft.vehicleSize = nil
        XCTAssertFalse(draft.isCapacityStepValid, "缺车型")
        XCTAssertEqual(draft.capacityBlocker, .capacityIncomplete)
        draft.vehicleSize = .small
        XCTAssertTrue(draft.isCapacityStepValid)

        draft.vehicleType = nil
        XCTAssertFalse(draft.isCapacityStepValid, "缺车辆类型")
        draft.vehicleType = .motorcycle
        XCTAssertTrue(draft.isCapacityStepValid)

        draft.capacity = nil
        XCTAssertFalse(draft.isCapacityStepValid, "缺可载容量")
        XCTAssertNil(draft.capacityFieldError, "没选容量不报自定义行内错误")
        XCTAssertEqual(draft.capacityBlocker, .capacityIncomplete)
    }

    func testPresetCapacityOptionsAreAllValidAndPresetsOrdered() {
        XCTAssertEqual(
            CarryOrderCapacityOption.presets,
            [.under1kg, .kg5, .kg20],
            "预设三档（设计帧顺序 <1 kg / 5 kg / 20 kg），自定义另追加"
        )
        for preset in CarryOrderCapacityOption.presets {
            XCTAssertTrue(preset.isValid, "\(preset) 预设恒合法")
            XCTAssertNil(preset.customKilograms, "预设没有自定义数值")
            XCTAssertNil(preset.customInput)
            var draft = readyDraft()
            draft.capacity = preset
            XCTAssertNil(draft.capacityFieldError)
            XCTAssertTrue(draft.isCapacityStepValid)
            XCTAssertEqual(preset.summaryText, preset.title)
        }
        XCTAssertEqual(CarryOrderCapacityOption.under1kg.titleKey, "carry.order.capacity.under1kg")
        XCTAssertEqual(CarryOrderCapacityOption.kg5.titleKey, "carry.order.capacity.kg5")
        XCTAssertEqual(CarryOrderCapacityOption.kg20.titleKey, "carry.order.capacity.kg20")
        XCTAssertEqual(CarryOrderCapacityOption.custom("8").titleKey, "carry.order.capacity.custom")
    }

    func testCustomCapacityAcceptsOnlyFinitePositiveNumbers() {
        XCTAssertEqual(CarryOrderCapacityOption.custom("12").customKilograms, 12)
        XCTAssertEqual(CarryOrderCapacityOption.custom(" 7.5 ").customKilograms, 7.5)
        XCTAssertEqual(CarryOrderCapacityOption.custom("12").customInput, "12", "原文保留，回填输入框不 trim")
        XCTAssertEqual(CarryOrderCapacityOption.custom(" 7.5 ").customInput, " 7.5 ")
        XCTAssertTrue(CarryOrderCapacityOption.custom("0.1").isValid)
        XCTAssertEqual(CarryOrderCapacityOption.custom(" 12 ").summaryText, "12", "合法自定义回显用户输入（trim 后）")

        for raw in ["", "   ", "0", "0.0", "-1", "-0.5", "abc", "12kg", "12,5", "nan", "NaN", "inf", "1e999"] {
            let option = CarryOrderCapacityOption.custom(raw)
            XCTAssertNil(option.customKilograms, "「\(raw)」不是有限正数，不该解析出数值")
            XCTAssertFalse(option.isValid, "「\(raw)」应判非法")
            XCTAssertEqual(option.summaryText, option.title, "非法自定义只回显「自定义」档位名")
        }
    }

    func testInvalidCustomCapacityReportsInlineErrorAndBlocksStep1WithoutLosingInput() {
        var draft = readyDraft()
        draft.capacity = .custom("0")

        XCTAssertEqual(draft.capacityFieldError, .capacityMustBePositive)
        XCTAssertEqual(draft.capacityFieldError?.messageKey, "carry.order.capacity.mustBePositive")
        XCTAssertFalse(draft.isCapacityStepValid)
        XCTAssertEqual(draft.capacityBlocker, .capacityIncomplete)

        // 已填内容保留（行内错误不弹窗、不清输入）
        XCTAssertEqual(draft.vehicleSize, .medium)
        XCTAssertEqual(draft.vehicleType, .fourWheel)
        XCTAssertEqual(draft.capacity, .custom("0"))
        XCTAssertEqual(draft.capacity?.customInput, "0")

        draft.capacity = .custom("15")
        XCTAssertNil(draft.capacityFieldError)
        XCTAssertTrue(draft.isCapacityStepValid)
        XCTAssertNil(draft.capacityBlocker)
        XCTAssertEqual(draft.capacity?.customKilograms, 15)
    }

    func testNoteBoundaryUsesTrimmedCharacterCountLikeNoteSheet() {
        var draft = readyDraft()
        draft.note = String(repeating: "好", count: 500)
        XCTAssertNil(draft.noteFieldError, "恰好 500 字合法（边界）")
        XCTAssertTrue(draft.isCapacityStepValid)

        draft.note = String(repeating: "好", count: 501)
        XCTAssertEqual(draft.noteFieldError, .noteTooLong)
        XCTAssertEqual(draft.noteFieldError?.messageKey, "carry.order.note.tooLong")
        XCTAssertFalse(draft.isCapacityStepValid)
        XCTAssertEqual(draft.capacityBlocker, .capacityIncomplete)
        XCTAssertEqual(draft.note.count, 501, "已填内容保留，由用户自己删减")

        draft.note = "\n  " + String(repeating: "a", count: 500) + "  \n"
        XCTAssertNil(draft.noteFieldError, "trim 后 500：与 AppNoteSheet 同口径")
        XCTAssertTrue(draft.isCapacityStepValid)

        draft.note = String(repeating: "a", count: 500) + "b"
        XCTAssertEqual(draft.noteFieldError, .noteTooLong)
    }

    func testParcelCountMinimumIsOne() {
        var draft = readyDraft()
        draft.parcelCount = 0
        XCTAssertFalse(draft.isParcelCountValid)
        XCTAssertFalse(draft.isCapacityStepValid)
        XCTAssertEqual(draft.capacityBlocker, .capacityIncomplete)

        draft.parcelCount = -3
        XCTAssertFalse(draft.isParcelCountValid)
        XCTAssertFalse(draft.isCapacityStepValid)

        draft.parcelCount = 1
        XCTAssertTrue(draft.isParcelCountValid)
        XCTAssertTrue(draft.isCapacityStepValid)

        draft.parcelCount = 12
        XCTAssertTrue(draft.isCapacityStepValid)
    }

    // MARK: - Step 2 时间

    func testExactModeUsesOnlyExactTimestampAndIgnoresWindowFields() {
        var draft = readyDraft()
        draft.timeMode = .exact
        draft.exact = date(hour: 15)
        // 非当前模式字段是脏数据（顺序颠倒）也不参与 .exact 校验（T826 字段互斥）
        draft.earliest = date(hour: 12)
        draft.latest = date(hour: 9)
        XCTAssertTrue(draft.isTimeFilled)
        XCTAssertNil(draft.timeFieldError)
        XCTAssertTrue(draft.isTimeStepValid)
        XCTAssertNil(draft.timeBlocker)

        draft.exact = nil
        XCTAssertFalse(draft.isTimeFilled)
        XCTAssertFalse(draft.isTimeStepValid, ".exact 只看 exact；earliest/latest 填了也不算")
        XCTAssertEqual(draft.timeBlocker, .timeIncomplete)
        XCTAssertNil(draft.timeFieldError, "缺选不报「最晚早于最早」")
    }

    func testWindowModeRequiresBothEndsAndLatestStrictlyAfterEarliest() {
        var draft = readyDraft()
        draft.timeMode = .window
        draft.exact = date(hour: 15) // 旧模式残留：.window 不看 exact
        XCTAssertFalse(draft.isTimeFilled)
        XCTAssertFalse(draft.isTimeStepValid)
        XCTAssertEqual(draft.timeBlocker, .timeIncomplete)
        XCTAssertNil(draft.timeFieldError)

        draft.earliest = date(hour: 9)
        XCTAssertFalse(draft.isTimeFilled, "只选了最早 → 未齐")
        XCTAssertFalse(draft.isTimeStepValid)
        XCTAssertNil(draft.timeFieldError)

        draft.latest = date(hour: 12)
        XCTAssertTrue(draft.isTimeFilled)
        XCTAssertNil(draft.timeFieldError)
        XCTAssertTrue(draft.isTimeStepValid)
        XCTAssertNil(draft.timeBlocker)

        draft.latest = draft.earliest
        XCTAssertEqual(draft.timeFieldError, .latestBeforeEarliest, "最晚 == 最早 也不行（必须 latest > earliest）")
        XCTAssertEqual(draft.timeFieldError?.messageKey, "carry.order.time.latestBeforeEarliest")
        XCTAssertFalse(draft.isTimeStepValid)
        XCTAssertEqual(draft.timeBlocker, .timeIncomplete)

        draft.latest = date(hour: 8)
        XCTAssertEqual(draft.timeFieldError, .latestBeforeEarliest)
        XCTAssertFalse(draft.isTimeStepValid)
        XCTAssertEqual(draft.timeBlocker, .timeIncomplete)
    }

    func testWindowModeWithoutEarliestDoesNotReportOrderError() {
        var draft = readyDraft()
        draft.timeMode = .window
        draft.earliest = nil
        draft.latest = date(hour: 12)
        XCTAssertNil(draft.timeFieldError, "缺选只报「未填」，不报顺序错误")
        XCTAssertFalse(draft.isTimeStepValid)
        XCTAssertEqual(draft.timeBlocker, .timeIncomplete)
    }

    // MARK: - Step 3 核对 / 发布

    func testReadyDraftCanPublish() {
        var draft = readyDraft()
        XCTAssertTrue(draft.isHomeValid)
        XCTAssertTrue(draft.isCapacityStepValid)
        XCTAssertTrue(draft.isTimeStepValid)
        XCTAssertTrue(draft.isContactStepValid, "T864：联系信息齐全 → Step 3 可继续")
        XCTAssertNil(draft.contactBlocker)
        XCTAssertTrue(draft.isReadyToPublish)
        XCTAssertNil(draft.publishBlocker)

        // 推荐收益是可调值，不影响「能不能发」；限制选择同理（默认不限制）。
        draft.offeredPriceRM = 35
        XCTAssertTrue(draft.isReadyToPublish)
        draft.restrictions.toggle(.noLimit)
        draft.restrictions.toggle(.coldChain)
        XCTAssertFalse(draft.restrictions.isUnlimited)
        XCTAssertTrue(draft.isReadyToPublish)
    }

    func testPublishIsBlockedWhenAnyPriorStepFails() {
        // 每个变异只破坏一个前置，断言 publishBlocker 变回「请返回检查未填的信息」。
        let breakers: [(String, (inout CarryOrderDraft) -> Void)] = [
            ("起点未落点", { $0.originPoint = nil }),
            ("终点未落点", { $0.destinationPoint = nil }),
            ("车型未选", { $0.vehicleSize = nil }),
            ("车辆类型未选", { $0.vehicleType = nil }),
            ("可载容量未选", { $0.capacity = nil }),
            ("自定义容量 ≤0", { $0.capacity = .custom("0") }),
            ("备注超 500", { $0.note = String(repeating: "x", count: 501) }),
            ("件数非法", { $0.parcelCount = 0 }),
            (".exact 时刻未选", { $0.exact = nil }),
            (".window 顺序颠倒", {
                $0.timeMode = .window
                $0.earliest = self.date(hour: 12)
                $0.latest = self.date(hour: 9)
            }),
            (".window 缺最晚", {
                $0.timeMode = .window
                $0.earliest = self.date(hour: 9)
                $0.latest = nil
            }),
            ("T864 姓名未填", { $0.contactName = "   " }),
            ("T864 手机号未填", { $0.contactPhone = "" }),
            ("T864 手机号格式不合法", { $0.contactPhone = "12345" }),
            ("T864 非步行车牌未填", { $0.plateNumber = "" }),
        ]

        for (name, mutate) in breakers {
            var draft = readyDraft()
            mutate(&draft)
            XCTAssertFalse(draft.isReadyToPublish, "\(name)：前置不全不得发布")
            XCTAssertEqual(draft.publishBlocker, .prerequisitesIncomplete, "\(name)：发布按钮应置灰")
        }
    }

    func testPublishIgnoresInactiveTimeModeFields() {
        var draft = readyDraft()
        draft.timeMode = .exact
        draft.exact = date(hour: 15)
        draft.earliest = date(hour: 12)
        draft.latest = date(hour: 9)
        XCTAssertTrue(draft.isReadyToPublish, ".exact 生效时，脏的 window 字段不拦发布")
        XCTAssertNil(draft.publishBlocker)

        draft.timeMode = .window
        draft.earliest = date(hour: 9)
        draft.latest = date(hour: 12)
        draft.exact = nil
        XCTAssertTrue(draft.isReadyToPublish, ".window 生效时，exact 缺失不拦发布")
        XCTAssertNil(draft.publishBlocker)
    }

    // MARK: - 枚举 / 文案

    func testEnumCasesMatchDesignOptions() {
        XCTAssertEqual(CarryOrderDispatchMode.allCases, [.pooled, .charter])
        XCTAssertEqual(CarryOrderVehicleSize.allCases, [.small, .medium, .large, .van])
        XCTAssertEqual(
            CarryOrderVehicleType.allCases,
            [.sedan, .fourWheel, .cargoVan, .miniCargoVan, .motorcycle,
             .walking, .cycling, .van, .iveco],
            "T864：恢复步行/骑行，补面包车/依维柯"
        )
    }

    // MARK: - T864：车型 → 车辆类型联动

    func testVehicleTypeOptionsFollowSizeMapping() {
        XCTAssertEqual(CarryOrderVehicleType.options(for: .small), [.walking, .cycling, .motorcycle])
        XCTAssertEqual(CarryOrderVehicleType.options(for: .medium), [.sedan, .fourWheel])
        XCTAssertEqual(CarryOrderVehicleType.options(for: .large), [.van, .miniCargoVan])
        XCTAssertEqual(CarryOrderVehicleType.options(for: .van), [.cargoVan, .iveco])
        // 每个车辆类型至少在一个车型档的可选集里（否则永远选不到）。
        for type in CarryOrderVehicleType.allCases {
            XCTAssertTrue(
                CarryOrderVehicleSize.allCases.contains { CarryOrderVehicleType.options(for: $0).contains(type) },
                "\(type) 不在任何车型档的可选集中"
            )
        }
    }

    func testSelectVehicleSizeClearsTypeWhenNoLongerOffered() {
        var draft = readyDraft() // 中 · 四轮
        draft.selectVehicleSize(.large)
        XCTAssertEqual(draft.vehicleSize, .large)
        XCTAssertNil(draft.vehicleType, "四轮不在 大 的可选集（面包车/小厢货）→ 清空为 nil，不替用户偷选")

        draft.vehicleType = .miniCargoVan
        draft.selectVehicleSize(.large)
        XCTAssertEqual(draft.vehicleType, .miniCargoVan, "仍在新可选中 → 保留")

        draft.selectVehicleSize(.small)
        XCTAssertNil(draft.vehicleType, "小厢货不在 小 的可选集（步行/骑行/摩托车）→ 清空")

        draft.vehicleType = .motorcycle
        draft.selectVehicleSize(.small)
        XCTAssertEqual(draft.vehicleType, .motorcycle)
    }

    // MARK: - T864：联系信息校验（姓名 / 手机号 / 车牌 / 步行免车牌）

    func testContactStepRequiresNamePhoneAndPlateForDriving() {
        var draft = readyDraft()
        XCTAssertTrue(draft.isContactStepValid)
        XCTAssertNil(draft.contactFieldError)

        draft.contactName = "  "
        XCTAssertEqual(draft.contactFieldError, .contactNameRequired)
        XCTAssertEqual(draft.contactFieldError?.messageKey, "carry.order.contact.nameRequired")
        XCTAssertFalse(draft.isContactStepValid)
        XCTAssertEqual(draft.contactBlocker, .contactIncomplete)

        draft.contactName = "  蒙祖泽  "
        XCTAssertNil(draft.contactFieldError, "姓名 trim 后非空即过（不要求改原值）")

        draft.contactPhone = "   "
        XCTAssertEqual(draft.contactFieldError, .contactPhoneRequired)
        draft.contactPhone = "+60 12-345 6789"
        XCTAssertNil(draft.contactFieldError)

        draft.plateNumber = "   "
        XCTAssertEqual(draft.contactFieldError, .plateNumberRequired)
        XCTAssertEqual(draft.plateNumberError, .plateNumberRequired)
        draft.plateNumber = "WA 1234 A"
        XCTAssertTrue(draft.isContactStepValid)
        XCTAssertNil(draft.contactBlocker)
    }

    func testContactStepPhoneFormat() {
        // 合法样例：带国家码 / 空格 / 短横 / 括号 / 纯数字（8–15 位数字）。
        for phone in ["+60 12-345 6789", "0123456789", "+60 (12) 345-6789", "12345678", "123456789012345"] {
            XCTAssertTrue(CarryOrderDraft.isValidPhone(phone), "\(phone) 应判合法")
        }
        // 非法：太短、太长、含字母、非 ASCII 数字、多个 +、空。
        for phone in ["1234567", "1234567890123456", "+60 12-ABC-6789", "＋60 12-345 6789", "++60 12345678", "", "   "] {
            XCTAssertFalse(CarryOrderDraft.isValidPhone(phone), "\(phone) 应判非法")
        }
        var draft = readyDraft()
        draft.contactPhone = "12-abc"
        XCTAssertEqual(draft.contactFieldError, .contactPhoneInvalid)
        XCTAssertEqual(draft.contactFieldError?.messageKey, "carry.order.contact.phoneInvalid")
        XCTAssertFalse(draft.isContactStepValid)
    }

    /// T864：步行配送 → 不显示/不校验车牌；非步行 → 车牌必填。
    func testWalkingSkipsPlateNumberRequirement() {
        var draft = readyDraft()
        draft.vehicleSize = .small
        draft.vehicleType = .walking
        draft.plateNumber = ""
        XCTAssertFalse(draft.requiresPlateNumber)
        XCTAssertNil(draft.plateNumberError, "步行免车牌")
        XCTAssertTrue(draft.isContactStepValid, "步行 + 姓名/手机齐全 → 联系信息通过")
        XCTAssertTrue(draft.isReadyToPublish)

        draft.vehicleType = .motorcycle
        XCTAssertTrue(draft.requiresPlateNumber)
        XCTAssertEqual(draft.plateNumberError, .plateNumberRequired)
        XCTAssertFalse(draft.isContactStepValid)
        XCTAssertFalse(draft.isReadyToPublish)

        draft.vehicleType = .cycling
        XCTAssertTrue(draft.requiresPlateNumber, "只有步行免车牌；骑行仍要车牌")
        XCTAssertEqual(draft.plateNumberError, .plateNumberRequired)
    }

    func testEnumTitlesResolveThroughL10n() {
        for mode in CarryOrderDispatchMode.allCases {
            XCTAssertEqual(mode.title, L10n.text(mode.titleKey))
            XCTAssertNotEqual(mode.title, mode.titleKey, "\(mode) 未解析到译文")
        }
        for size in CarryOrderVehicleSize.allCases {
            XCTAssertEqual(size.title, L10n.text(size.titleKey))
            XCTAssertEqual(size.shortTitle, L10n.text(size.shortTitleKey))
            XCTAssertNotEqual(size.title, size.titleKey)
            XCTAssertNotEqual(size.shortTitle, size.shortTitleKey)
        }
        for type in CarryOrderVehicleType.allCases {
            XCTAssertEqual(type.title, L10n.text(type.titleKey))
            XCTAssertNotEqual(type.title, type.titleKey)
        }
        for option in CarryOrderCapacityOption.presets + [.custom("8")] {
            XCTAssertEqual(option.title, L10n.text(option.titleKey))
            XCTAssertNotEqual(option.title, option.titleKey)
        }
    }

    func testBlockerAndFieldErrorMessageKeysMapToDesignCopy() {
        XCTAssertEqual(CarryOrderBlocker.allCases.map(\.messageKey), [
            "carry.order.home.hint",
            "carry.order.capacity.hint",
            "carry.order.time.hint",
            "carry.order.contact.incompleteHint",
            "carry.order.review.hint",
        ])
        let errors: [CarryOrderFieldError] = [
            .capacityMustBePositive, .noteTooLong, .latestBeforeEarliest,
            .contactNameRequired, .contactPhoneRequired, .contactPhoneInvalid, .plateNumberRequired,
        ]
        XCTAssertEqual(errors.map(\.messageKey), [
            "carry.order.capacity.mustBePositive",
            "carry.order.note.tooLong",
            "carry.order.time.latestBeforeEarliest",
            "carry.order.contact.nameRequired",
            "carry.order.contact.phoneRequired",
            "carry.order.contact.phoneInvalid",
            "carry.order.contact.plateRequired",
        ])
    }

    func testCopyAccessorsReadTheirLocalizedKeys() {
        let entries: [(String, String)] = [
            (CarryOrderCopy.step1Title, "carry.order.step1.title"),
            (CarryOrderCopy.step1Subtitle, "carry.order.step1.subtitle"),
            (CarryOrderCopy.step1Caption, "carry.order.step1.caption"),
            (CarryOrderCopy.step2Title, "carry.order.step2.title"),
            (CarryOrderCopy.step2Subtitle, "carry.order.step2.subtitle"),
            (CarryOrderCopy.step3Title, "carry.order.step3.title"),
            (CarryOrderCopy.step3Subtitle, "carry.order.step3.subtitle"),
            (CarryOrderCopy.dispatchLabel, "carry.order.dispatch.label"),
            (CarryOrderCopy.homeHint, "carry.order.home.hint"),
            (CarryOrderCopy.next, "carry.order.next"),
            (CarryOrderCopy.continue, "carry.order.continue"),
            (CarryOrderCopy.publish, "carry.order.publish"),
            (CarryOrderCopy.publishing, "carry.order.publishing"),
            (CarryOrderCopy.publishFailed, "carry.order.publishFailed"),
            (CarryOrderCopy.vehicleSizeLabel, "carry.order.field.vehicleSize"),
            (CarryOrderCopy.vehicleTypeLabel, "carry.order.field.vehicleType"),
            (CarryOrderCopy.capacityLabel, "carry.order.field.capacity"),
            (CarryOrderCopy.parcelCountLabel, "carry.order.field.parcelCount"),
            (CarryOrderCopy.noteLabel, "carry.order.field.note"),
            (CarryOrderCopy.notePlaceholder, "carry.order.note.placeholder"),
            (CarryOrderCopy.noteTooLong, "carry.order.note.tooLong"),
            (CarryOrderCopy.capacityMustBePositive, "carry.order.capacity.mustBePositive"),
            (CarryOrderCopy.capacityHint, "carry.order.capacity.hint"),
            (CarryOrderCopy.countDecrease, "carry.order.count.decrease"),
            (CarryOrderCopy.countIncrease, "carry.order.count.increase"),
            (CarryOrderCopy.timeHint, "carry.order.time.hint"),
            (CarryOrderCopy.latestBeforeEarliest, "carry.order.time.latestBeforeEarliest"),
            (CarryOrderCopy.routeDetailsSection, "carry.order.review.routeDetails"),
            (CarryOrderCopy.restrictionsLabel, "carry.order.field.restrictions"),
            (CarryOrderCopy.departureTimeLabel, "carry.order.field.departureTime"),
            (CarryOrderCopy.offeredPriceLabel, "carry.order.field.offeredPrice"),
            (CarryOrderCopy.reviewHint, "carry.order.review.hint"),
            (CarryOrderCopy.matchingTitle, "carry.order.matching.title"),
            // 复用既有共享时间文案键
            (CarryOrderCopy.exactMode, "carry.time.mode.exact"),
            (CarryOrderCopy.windowMode, "carry.time.mode.window"),
            (CarryOrderCopy.dateLabel, "send.time.date"),
            (CarryOrderCopy.earliestLabel, "send.time.earliest"),
            (CarryOrderCopy.latestLabel, "send.time.latest"),
            // T864 · 4 步流程 / 联系信息 / 玻璃快捷区
            (CarryOrderCopy.step4Title, "carry.order.step4.title"),
            (CarryOrderCopy.step4Subtitle, "carry.order.step4.subtitle"),
            (CarryOrderCopy.contactTitle, "carry.order.contact.title"),
            (CarryOrderCopy.contactSubtitle, "carry.order.contact.subtitle"),
            (CarryOrderCopy.back, "carry.order.back"),
            (CarryOrderCopy.threadContact, "carry.order.thread.contact"),
            (CarryOrderCopy.timeWindowHint, "carry.order.time.windowHint"),
            (CarryOrderCopy.vehicleTypeLinkedHint, "carry.order.vehicleType.linkedHint"),
            (CarryOrderCopy.vehicleKindCar, "carry.order.vehicleKind.car"),
            (CarryOrderCopy.contactHint, "carry.order.contact.hint"),
            (CarryOrderCopy.contactWalkHint, "carry.order.contact.walkHint"),
            (CarryOrderCopy.contactWalkNotice, "carry.order.contact.walkNotice"),
            (CarryOrderCopy.contactPlateHint, "carry.order.contact.plateHint"),
            (CarryOrderCopy.contactNameLabel, "carry.order.field.contactName"),
            (CarryOrderCopy.contactPhoneLabel, "carry.order.field.contactPhone"),
            (CarryOrderCopy.plateNumberLabel, "carry.order.field.plateNumber"),
            (CarryOrderCopy.contactPersonLabel, "carry.order.field.contactPerson"),
            (CarryOrderCopy.plateShortLabel, "carry.order.field.plateShort"),
            (CarryOrderCopy.contactNamePlaceholder, "carry.order.contact.namePlaceholder"),
            (CarryOrderCopy.contactPhonePlaceholder, "carry.order.contact.phonePlaceholder"),
            (CarryOrderCopy.plateNumberPlaceholder, "carry.order.contact.platePlaceholder"),
            (CarryOrderCopy.contactIncompleteHint, "carry.order.contact.incompleteHint"),
            (CarryOrderCopy.shortcutSwitchToSend, "home.quick.repeatCarry"),
            (CarryOrderCopy.shortcutNoHistory, "home.quick.repeatUnavailable"),
            (CarryOrderCopy.shortcutSavedRoutes, "home.quick.savedRoutes"),
            (CarryOrderCopy.shortcutHistory, "home.quick.history"),
            (CarryOrderCopy.originMark, "carry.order.home.originMark"),
            (CarryOrderCopy.destinationMark, "carry.order.home.destinationMark"),
        ]
        for (value, key) in entries {
            XCTAssertFalse(value.isEmpty, "\(key) 取到空串")
            XCTAssertNotEqual(value, key, "\(key) 未解析，界面会显示 key 原文")
            XCTAssertEqual(value, L10n.text(key))
        }
    }

    /// 设计帧文案逐条对字面（从合并后的 catalog 读 zh-Hans；不依赖测试进程当前语言）。
    func testChineseCopyMatchesDesignFrames() throws {
        let expected: [String: String] = [
            "carry.order.step1.title": "运力",
            "carry.order.step1.subtitle": "第 1 步，共 4 步",
            "carry.order.step1.caption": "这些信息有助于匹配顺路的寄件请求。",
            "carry.order.step2.title": "时间",
            "carry.order.step2.subtitle": "第 2 步，共 4 步",
            "carry.order.step3.title": "核对",
            "carry.order.step3.subtitle": "第 3 步，共 3 步",
            "carry.order.dispatch.label": "发车方式",
            "carry.order.dispatch.pooled": "拼车",
            "carry.order.dispatch.charter": "专车",
            "carry.order.home.hint": "设置好路线与运力后即可发布",
            "carry.order.next": "下一步",
            "carry.order.continue": "继续",
            "carry.order.publish": "发布路线",
            "carry.order.publishing": "发布中…",
            "carry.order.publishFailed": "路线没发出去，请重试",
            "carry.order.field.vehicleSize": "车型",
            "carry.order.field.vehicleType": "车辆类型",
            "carry.order.field.capacity": "可载容量",
            "carry.order.field.parcelCount": "件数",
            "carry.order.field.note": "备注",
            "carry.order.note.placeholder": "添加备注（可选）",
            "carry.order.note.tooLong": "备注太长（最多 500 字）",
            "carry.order.vehicleSize.small": "小型",
            "carry.order.vehicleSize.small.short": "小",
            "carry.order.vehicleSize.medium": "中型",
            "carry.order.vehicleSize.medium.short": "中",
            "carry.order.vehicleSize.large": "大型",
            "carry.order.vehicleSize.large.short": "大",
            "carry.order.vehicleSize.van": "厢货",
            "carry.order.vehicleSize.van.short": "厢",
            "carry.order.vehicleType.sedan": "轿车",
            "carry.order.vehicleType.fourWheel": "四轮",
            "carry.order.vehicleType.cargoVan": "厢货",
            "carry.order.vehicleType.miniCargoVan": "小厢货",
            "carry.order.vehicleType.motorcycle": "摩托车",
            "carry.order.capacity.under1kg": "<1 kg",
            "carry.order.capacity.kg5": "5 kg",
            "carry.order.capacity.kg20": "20 kg",
            "carry.order.capacity.custom": "自定义",
            "carry.order.capacity.mustBePositive": "容量必须大于 0",
            "carry.order.capacity.hint": "请填写车型与可载容量后继续",
            "carry.order.count.decrease": "减少件数",
            "carry.order.count.increase": "增加件数",
            "carry.order.time.hint": "请选择出发时间后继续",
            "carry.order.time.latestBeforeEarliest": "最晚时间不能早于最早时间",
            "carry.order.review.hint": "请返回检查未填的信息",
            "carry.order.review.routeDetails": "路线详情",
            "carry.order.field.restrictions": "可带限制",
            "carry.order.field.departureTime": "出发时间",
            "carry.order.field.offeredPrice": "推荐收益",
            "carry.order.matching.title": "正在匹配订单",
            // ── T864 新增：4 步流程 / 联系信息 / 玻璃页新文案 ──
            "carry.order.step4.title": "核对",
            "carry.order.step4.subtitle": "第 4 步，共 4 步",
            "carry.order.contact.title": "联系信息",
            "carry.order.contact.subtitle": "第 3 步，共 4 步",
            "carry.order.contact.hint": "取件时对方会联系你",
            "carry.order.contact.walkHint": "步行配送无需车牌",
            "carry.order.contact.walkNotice": "选择「步行」时不显示车牌号码字段。",
            "carry.order.contact.plateHint": "仅驾驶车辆时需要填写。",
            "carry.order.contact.namePlaceholder": "请输入姓名",
            "carry.order.contact.phonePlaceholder": "+60 12-345 6789",
            "carry.order.contact.platePlaceholder": "WA 1234 A",
            "carry.order.contact.nameRequired": "请填写姓名",
            "carry.order.contact.phoneRequired": "请填写手机号",
            "carry.order.contact.phoneInvalid": "请输入有效的手机号",
            "carry.order.contact.plateRequired": "请填写车牌号码",
            "carry.order.contact.incompleteHint": "请填写联系信息后继续",
            "carry.order.field.contactName": "姓名",
            "carry.order.field.contactPhone": "手机号",
            "carry.order.field.plateNumber": "车牌号码",
            "carry.order.field.contactPerson": "联系人",
            "carry.order.field.plateShort": "车牌",
            "carry.order.thread.contact": "联系",
            "carry.order.time.windowHint": "选「出发时间段」可填最早 / 最晚时间。",
            "carry.order.vehicleKind.car": "汽车",
            "carry.order.vehicleType.walking": "步行",
            "carry.order.vehicleType.cycling": "骑行",
            "carry.order.vehicleType.van": "面包车",
            "carry.order.vehicleType.iveco": "依维柯",
            "carry.order.vehicleType.linkedHint": "车辆类型随「车型」联动：%1$@可选%2$@。",
            "carry.order.vehicleType.pickSizeFirst": "先选车型，再选车辆类型。",
            "carry.order.back": "返回",
            "carry.order.home.originMark": "P",
            "carry.order.home.destinationMark": "D",
        ]
        XCTAssertEqual(expected.count, 85, "T864 后本表覆盖 carry.order.* 设计帧文案 85 条")
        for (key, zh) in expected {
            XCTAssertEqual(try catalogValue(forKey: key, locale: "zh-Hans"), zh, "\(key) 中文文案与设计帧不符")
            XCTAssertFalse(try catalogValue(forKey: key, locale: "en").isEmpty, "\(key) 缺英文译文")
        }
        // 设计帧必须字面一致的几条重点：悬浮卡标题、三句置灰说明、三条行内错误
        XCTAssertEqual(try catalogValue(forKey: "carry.order.matching.title", locale: "zh-Hans"), "正在匹配订单")
        XCTAssertEqual(try catalogValue(forKey: "carry.order.capacity.mustBePositive", locale: "zh-Hans"), "容量必须大于 0")
        XCTAssertEqual(try catalogValue(forKey: "carry.order.note.tooLong", locale: "zh-Hans"), "备注太长（最多 500 字）")
        XCTAssertEqual(try catalogValue(forKey: "carry.order.time.latestBeforeEarliest", locale: "zh-Hans"), "最晚时间不能早于最早时间")
        // 复用的三条 Carrier 时间模式名（旧 4/5 步副标 `carry.time.subtitle` 不得被本流程误用）
        XCTAssertEqual(try catalogValue(forKey: "carry.time.mode.exact", locale: "zh-Hans"), "出发预约时间")
        XCTAssertEqual(try catalogValue(forKey: "carry.time.mode.window", locale: "zh-Hans"), "出发时间段")
        XCTAssertNotEqual(
            CarryOrderCopy.step2Subtitle,
            L10n.text("carry.time.subtitle"),
            "Step 2 副标必须是「第 2 步，共 4 步」，不能是旧多步流程的「第 4 步，共 5 步」"
        )
    }

    func testDraftFileIsPureTypesWithoutSwiftUIViews() throws {
        let source = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/Carry/CarryOrderDraft.swift"),
            encoding: .utf8
        )
        let code = source
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { line in
                let t = line.trimmingCharacters(in: .whitespaces)
                return !t.hasPrefix("//") && !t.hasPrefix("/*") && !t.hasPrefix("*")
            }
            .joined(separator: "\n")
        XCTAssertFalse(code.contains("import SwiftUI"), "T830 只做类型骨架，不引入 SwiftUI / 不写渲染")
        XCTAssertFalse(code.contains(": View"), "不定义任何 View")
        XCTAssertFalse(code.contains("onTapGesture"), "不写手势")
        XCTAssertTrue(code.contains("public struct CarryOrderDraft"), "public struct CarryOrderDraft 必须在")
        XCTAssertTrue(code.contains("public enum CarryOrderVehicleSize"), "enum CarryOrderVehicleSize 必须在")
    }

    // MARK: - Catalog 读取

    /// `mobile_app/` 根目录，从本文件位置反推（不依赖当前工作目录）。
    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    private func catalogValue(forKey key: String, locale: String) throws -> String {
        let url = packageRoot.appendingPathComponent("localization/Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = root["strings"] as? [String: Any],
              let entry = strings[key] as? [String: Any],
              let localizations = entry["localizations"] as? [String: Any],
              let loc = localizations[locale] as? [String: Any],
              let unit = loc["stringUnit"] as? [String: Any],
              let value = unit["value"] as? String
        else {
            XCTFail("catalog 里找不到 \(key) 的 \(locale) 译文")
            return ""
        }
        return value
    }
}
