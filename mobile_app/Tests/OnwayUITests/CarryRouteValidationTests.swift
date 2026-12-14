import XCTest
import OnwayDomain
@testable import OnwayUI

/// C1（路线起终点与出行时间）的纯逻辑测试。
///
/// ## 为什么这些断言不能靠快照代替
///
/// 快照只能证明「某一帧长什么样」。它证明不了：
///   · 起点为空时「下一步」到底禁用没有（像素里没有 `isEnabled`）
///   · 到达早于出发是不是真的被拦住了（禁用态与可点态在基线里差不出来）
///   · 容量「空着」与「填错」是不是两种不同的处理
///   · 「只报第一个阻塞项」这条顺序约定
/// 这四件事都是**逻辑**，必须用断言钉住。
///
/// ## 本卡的核心验收
///
/// 「起点 / 终点 / 时间任一为空时『下一步』禁用」——
/// 三条空值各一条测试，且每条都同时断言 `isStepValid == false`
/// 与 `firstBlocker` 的具体值（后者说明**为什么**禁用，只断前者会漏掉
/// 「禁用了但原因是错的」）。
final class CarryRouteValidationTests: XCTestCase {

    // MARK: - 固定时刻（避免测试随时间漂移）

    /// 参考时刻。用固定年月日而不是 `Date()`：
    /// 用当前时间构造的用例在跨时区/跨夏令时下会偶发失败。
    private func makeDate(day: Int, hour: Int) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = day
        components.hour = hour
        components.minute = 0
        components.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        // 组件全部写死，`Calendar` 一定构造得出来。
        // 用 `!` 会被门禁 G-01 抓（禁止 as!/try!），所以走一个显式 guard。
        guard let date = Calendar(identifier: .gregorian).date(from: components) else {
            XCTFail("固定时刻构造失败：day=\(day) hour=\(hour)")
            return Date(timeIntervalSince1970: 0)
        }
        return date
    }

    /// 一组合法的完整草稿。各用例在它身上只改一个字段，
    /// 这样「失败原因」只可能是被改的那一项。
    private func validDraft() -> CarryRouteDraft {
        CarryRouteDraft(
            origin: "Subang Jaya",
            destination: "Kuala Lumpur",
            departure: makeDate(day: 12, hour: 9),
            arrival: makeDate(day: 12, hour: 12),
            capacityWeight: "15",
            capacityVolume: "200"
        )
    }

    // MARK: - 起点为空

    /// 起点为空 → 「下一步」禁用，原因是 `originMissing`。
    func testOriginEmptyDisablesNext() {
        var draft = validDraft()
        draft.origin = ""

        XCTAssertFalse(
            CarryRouteValidation.isStepValid(draft),
            "起点为空时「下一步」必须禁用（卡的验收第一条）"
        )
        XCTAssertEqual(
            CarryRouteValidation.firstBlocker(for: draft),
            .originMissing,
            "第一个阻塞项必须是起点缺失"
        )
    }

    /// 只有空白字符也算空。
    ///
    /// 用户敲了几个空格看起来像填了，实际没有内容；
    /// 不加 trim 就会出现「按钮可点、提交时服务端 400」。
    func testOriginWhitespaceOnlyCountsAsEmpty() {
        var draft = validDraft()
        draft.origin = "   \n\t "

        XCTAssertFalse(CarryRouteValidation.isStepValid(draft))
        XCTAssertEqual(CarryRouteValidation.firstBlocker(for: draft), .originMissing)
    }

    // MARK: - 终点为空

    /// 终点为空 → 「下一步」禁用，原因是 `destinationMissing`。
    func testDestinationEmptyDisablesNext() {
        var draft = validDraft()
        draft.destination = ""

        XCTAssertFalse(
            CarryRouteValidation.isStepValid(draft),
            "终点为空时「下一步」必须禁用（卡的验收第一条）"
        )
        XCTAssertEqual(
            CarryRouteValidation.firstBlocker(for: draft),
            .destinationMissing,
            "第一个阻塞项必须是终点缺失"
        )
    }

    // MARK: - 时间为空

    /// 出发未选 → 地址步（②）不被挡；时间缺失由第 3 步承接（T481）。
    /// `firstBlocker` 全量版仍报 departureMissing（兼容回填读取）。
    func testDepartureNilAddressStepStillValid() {
        var draft = validDraft()
        draft.departure = nil

        XCTAssertTrue(
            CarryRouteValidation.isStepValid(draft),
            "T481：时间移到第 3 步，地址步只查两处地址，departure=nil 不挡地址步"
        )
        XCTAssertEqual(
            CarryRouteValidation.firstBlocker(for: draft),
            .departureMissing,
            "第一个阻塞项必须是出发未选（全量版兼容）"
        )
        // 映射到第 3 步草稿后 validate 应放行（exact 默认时刻非空，模式可切换）
        XCTAssertNil(CarryTimeMapping.draft(from: draft).validate())
    }

    /// 到达未选 → 地址步（②）不被挡；arrivalMissing 由全量版报、由第 3 步承接（T481）。
    func testArrivalNilAddressStepStillValid() {
        var draft = validDraft()
        draft.arrival = nil

        XCTAssertTrue(
            CarryRouteValidation.isStepValid(draft),
            "T481：时间移到第 3 步，地址步只查两处地址，arrival=nil 不挡地址步"
        )
        XCTAssertEqual(
            CarryRouteValidation.firstBlocker(for: draft),
            .arrivalMissing,
            "第一个阻塞项必须是到达未选（全量版兼容）"
        )
    }

    // MARK: - 全部齐全

    /// 六项都齐 → 「下一步」可点，且没有阻塞项。
    func testCompleteDraftEnablesNext() {
        let draft = validDraft()

        XCTAssertTrue(
            CarryRouteValidation.isStepValid(draft),
            "起点/终点/两个时间都填了时「下一步」必须可点"
        )
        XCTAssertNil(CarryRouteValidation.firstBlocker(for: draft))
    }

    /// 容量空着**不**挡路。
    ///
    /// 依据 SCREENS C1 的 S3 落格：列举的拦截项只有「未选点」与「到达早于出发」，
    /// 没有容量。C2 才是容量的正式入口。
    func testCapacityMayBeEmpty() {
        var draft = validDraft()
        draft.capacityWeight = ""
        draft.capacityVolume = ""

        XCTAssertTrue(
            CarryRouteValidation.isStepValid(draft),
            "容量是可选字段：空着不该挡住「下一步」（SCREENS C1 的 S3 没列它）"
        )
    }

    // MARK: - 到达早于出发

    /// 到达早于出发 → 拦截。
    ///
    /// SCREENS C1 禁止项原文：「到达早于出发前端即拦」。
    func testArrivalBeforeDepartureIsBlocked() {
        var draft = validDraft()
        draft.departure = makeDate(day: 12, hour: 12)
        draft.arrival = makeDate(day: 12, hour: 9)

        XCTAssertTrue(
            CarryRouteValidation.isArrivalBeforeDeparture(draft),
            "到达早于出发必须被判为顺序错误（全量版兼容断言）"
        )
        // T481：地址步不再因时间顺序拦截（时间在第 3 步由 latest>earliest 接管）
        XCTAssertTrue(
            CarryRouteValidation.isStepValid(draft),
            "T481：时间顺序由第 3 步 SendTimeDraft.validate 接管，地址步可进"
        )
        XCTAssertEqual(
            CarryRouteValidation.firstBlocker(for: draft),
            .arrivalBeforeDeparture
        )
    }

    /// T481 校验转移：时间拦截真转到第 3 步。
    ///
    /// 地址步只管两处地址；「出发/到达顺序」错由第 3 步的
    /// `SendTimeDraft.validate()`（window 模式 latest 必须晚于 earliest）接管。
    /// 这里断言映射后的草稿在非法时间段时确实被拦、合法时放行——
    /// 证明这道门是**转移**了，不是被删了。
    func testTimeValidationTransferredToStep3() {
        // 非法：回填一个 earliest > latest 的窗口（旧 arrival < departure 场景的等价新形态）
        var illegal = validDraft()
        illegal.departure = makeDate(day: 12, hour: 16)
        illegal.arrival = makeDate(day: 12, hour: 9)
        let windowDraft = SendTimeDraft(
            mode: .window,
            exact: illegal.departure ?? Date(),
            earliest: illegal.departure ?? Date(),
            latest: illegal.arrival ?? Date()
        )
        XCTAssertNotNil(windowDraft.validate(), "第 3 步：latest<=earliest 必须被 validate 拦下")
        // 映射路径：有序两点回填成 window 后应通过 validate
        XCTAssertNil(CarryTimeMapping.draft(from: validDraft()).validate(), "有序两点回填为 window 后应放行")
        // exact 模式恒通过（单时刻）。
        let exactDraft = SendTimeDraft(mode: .exact)
        XCTAssertNil(exactDraft.validate())
    }

    /// 到达**等于**出发不算错。
    ///
    /// 同一时刻出发并到达是合法的（极短程）。把相等也拦掉会让
    /// 「同城 0 分钟」这种真实场景永远发不出去。
    func testArrivalEqualToDepartureIsAllowed() {
        var draft = validDraft()
        let sameMoment = makeDate(day: 12, hour: 10)
        draft.departure = sameMoment
        draft.arrival = sameMoment

        XCTAssertFalse(
            CarryRouteValidation.isArrivalBeforeDeparture(draft),
            "到达等于出发是合法的（极短程），不该被拦住"
        )
        XCTAssertTrue(CarryRouteValidation.isStepValid(draft))
    }

    /// 缺一个时间时**不**报顺序错。
    ///
    /// `isArrivalBeforeDeparture` 对缺值返回 false，因为那不是「顺序错」
    /// 而是「还没填」——两件事混在一起，提示文案就会说错话
    /// （用户还没选时间，却被告知「到达早于出发」）。
    func testMissingTimeIsNotReportedAsOrderError() {
        var onlyDeparture = validDraft()
        onlyDeparture.arrival = nil
        XCTAssertFalse(CarryRouteValidation.isArrivalBeforeDeparture(onlyDeparture))

        var onlyArrival = validDraft()
        onlyArrival.departure = nil
        XCTAssertFalse(CarryRouteValidation.isArrivalBeforeDeparture(onlyArrival))
    }

    // MARK: - 阻塞项顺序

    /// 多个字段同时缺失时，只报**第一个**（按字段顺序）。
    ///
    /// 同时列出四条「你还没填完」等于把表单变成一张错误清单，
    /// 用户反而不知道先改哪个。与 `ParcelStepBlocker` 同一取舍。
    func testFirstBlockerFollowsFieldOrder() {
        let empty = CarryRouteDraft()
        XCTAssertEqual(
            CarryRouteValidation.firstBlocker(for: empty),
            .originMissing,
            "全空时第一个报起点——顺序必须是 起点 → 终点 → 出发 → 到达"
        )

        var originOnly = CarryRouteDraft()
        originOnly.origin = "Subang Jaya"
        XCTAssertEqual(CarryRouteValidation.firstBlocker(for: originOnly), .destinationMissing)

        var twoAddresses = CarryRouteDraft()
        twoAddresses.origin = "Subang Jaya"
        twoAddresses.destination = "Kuala Lumpur"
        XCTAssertEqual(CarryRouteValidation.firstBlocker(for: twoAddresses), .departureMissing)

        var threeFilled = CarryRouteDraft()
        threeFilled.origin = "Subang Jaya"
        threeFilled.destination = "Kuala Lumpur"
        threeFilled.departure = makeDate(day: 12, hour: 9)
        XCTAssertEqual(CarryRouteValidation.firstBlocker(for: threeFilled), .arrivalMissing)
    }

    // MARK: - 容量

    /// 容量为空：不是错（返回 nil）。
    ///
    /// 与「填错」必须分开：空是合法状态，填错要立刻行内报错。
    func testEmptyCapacityIsNotAnIssue() {
        XCTAssertNil(CarryRouteValidation.capacityIssue("", isWeight: true))
        XCTAssertNil(CarryRouteValidation.capacityIssue("   ", isWeight: false))
    }

    /// 容量 ≤ 0 或不是数字 → `notPositive`。
    func testCapacityRejectsNonPositive() {
        XCTAssertEqual(
            CarryRouteValidation.capacityIssue("0", isWeight: true),
            .notPositive
        )
        XCTAssertEqual(
            CarryRouteValidation.capacityIssue("-5", isWeight: true),
            .notPositive
        )
        XCTAssertEqual(
            CarryRouteValidation.capacityIssue("abc", isWeight: true),
            .notPositive
        )
        XCTAssertEqual(
            CarryRouteValidation.capacityIssue("15kg", isWeight: true),
            .notPositive,
            "带单位的输入不接受：单位由组件另行显示，输入框里不该混进去"
        )
    }

    /// 超过上限 → `exceedsLimit`，且带上该字段自己的上限。
    ///
    /// 重量与空间是两个不同的上限：拿错一个，用户会被告知一个假的数字。
    func testCapacityRejectsOverLimitWithItsOwnLimit() {
        XCTAssertEqual(
            CarryRouteValidation.capacityIssue(
                "\(CarryRouteValidation.weightMaxKilograms + 1)",
                isWeight: true
            ),
            .exceedsLimit(limit: CarryRouteValidation.weightMaxKilograms)
        )
        XCTAssertEqual(
            CarryRouteValidation.capacityIssue(
                "\(CarryRouteValidation.volumeMaxLitres + 1)",
                isWeight: false
            ),
            .exceedsLimit(limit: CarryRouteValidation.volumeMaxLitres)
        )
    }

    /// 恰好等于上限是合法的（上限是闭区间）。
    func testCapacityAtLimitIsAccepted() {
        XCTAssertNil(
            CarryRouteValidation.capacityIssue(
                "\(CarryRouteValidation.weightMaxKilograms)",
                isWeight: true
            )
        )
        XCTAssertNil(
            CarryRouteValidation.capacityIssue(
                "\(CarryRouteValidation.volumeMaxLitres)",
                isWeight: false
            )
        )
    }

    // MARK: - 文案禁止项

    /// 本页所有可见文案都不得出现身份语义名词。
    ///
    /// 卡面明确「不许出现 sender / carrier 身份名词」，IA-FLOW §3.1 也规定
    /// 「同一个 User 账号的两种工作流，不是账号属性」。
    /// 这条**必须机器断言**：靠 review 时人眼扫 20 条文案一定会漏。
    func testVisibleCopyHasNoIdentityPhrases() {
        let allStrings = CarryRouteCopy.allStrings
        XCTAssertFalse(allStrings.isEmpty, "文案清单不能为空，否则这条断言什么也没测")

        let lowercased = allStrings.map { $0.lowercased() }
        for phrase in CarryRouteCopy.forbiddenIdentityPhrases {
            let needle = phrase.lowercased()
            for text in lowercased {
                XCTAssertFalse(
                    text.contains(needle),
                    "文案「\(text)」含身份语义片段「\(phrase)」——本页禁止把工作流当账号身份称呼"
                )
            }
        }
    }
}
