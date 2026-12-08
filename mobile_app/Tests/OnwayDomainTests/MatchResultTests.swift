import XCTest
@testable import OnwayDomain

/// 匹配结果四态测试。
/// 来源：W6 §4.1 四条铁律
final class MatchResultTests: XCTestCase {

    // MARK: - 铁律 1：无候选与路线失败是不同类型

    func testNoEligibleCandidateIsNotAnError() {
        let result = MatchResult.noEligibleCandidate
        XCTAssertFalse(result.isError, "无匹配是正常业务结果，不是错误")
        XCTAssertFalse(result.isRetryable, "无匹配不可重试")
    }

    func testRouteServiceFailureIsErrorAndRetryable() {
        let result = MatchResult.routeServiceFailed(.timeout)
        XCTAssertTrue(result.isError, "路线服务失败是错误")
        XCTAssertTrue(result.isRetryable, "路线服务失败必须可重试")
    }

    func testTheTwoAreNotEqual() {
        XCTAssertNotEqual(
            MatchResult.noEligibleCandidate,
            MatchResult.routeServiceFailed(.timeout),
            "无匹配与路线失败绝不能是同一个值"
        )
    }

    // MARK: - 铁律 2/3：不得互相映射

    func testNoEligibleCandidateCarriesNoErrorCode() {
        // 无匹配没有任何错误载荷可附着 —— 类型上就不存在。
        if case .noEligibleCandidate = MatchResult.noEligibleCandidate {
            // 正确
        } else {
            XCTFail("noEligibleCandidate 必须是无载荷的 case")
        }
    }

    // MARK: - 铁律 4：路线失败不得退化为空列表

    func testRouteFailureNeverBecomesEmptyList() {
        for reason in [FailureReason.timeout, .malformedResponse, .providerUnavailable, .network] {
            let result = MatchResult.routeServiceFailed(reason)
            if case .candidates = result {
                XCTFail("路线失败绝不能表示成 candidates，即使是空列表")
            }
        }
    }

    // MARK: - 候选列表 vs 无候选

    func testEmptyCandidatesArrayIsDistinctFromNoEligible() {
        let emptyList = MatchResult.candidates([])
        let noMatch = MatchResult.noEligibleCandidate
        XCTAssertNotEqual(emptyList, noMatch,
            "空候选数组与无候选是两个不同值——生产代码不应产出空数组，但类型上必须能区分")
    }

    // MARK: - 可重试性

    func testInvalidInputIsNotRetryable() {
        let result = MatchResult.invalidInput([FieldError(field: "weight", message: "must be positive")])
        XCTAssertTrue(result.isError)
        XCTAssertFalse(result.isRetryable, "入参非法重试无用，要先改输入")
    }
}

/// 硬过滤与打分的测试。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 这个文件修的是一个「形式测试」
/// ─────────────────────────────────────────────────────────────────────────
/// 修之前：测试名 `testHardFilterMustRunBeforeScoring`，注释写「容量、货物限制、
/// 时间窗」，实现只有 `filter { $0.score >= minimumScore }`——只按分数过滤。
/// 断言只验证分数阈值，所以它一直是绿的。**任何人翻报告都会以为容量过滤测过了。**
///
/// 修之后的覆盖，逐条对齐 M-08 §6.4 的六条淘汰条件：
///   1-3 容量三维（长 / 重 / 体积）
///   4   温度（冷链）
///   5   货物限制标签
///   6   时间窗
///
/// 另外顺手改掉一处同类问题：`MatchScorer` 之前在客户端自己加权求和，
/// 违反 AC-NFR-08-1（权重不得硬编码在客户端）与 DOMAIN-SKELETON §4.3
/// （客户端只展示服务端算出的分数）。现在客户端只排序 + 按阈值筛。
final class HardFilterTests: XCTestCase {

    // MARK: - 夹具

    private func demand(
        length: Double = 1.0,
        load: Double = 0.5,
        volume: Double = 2.0,
        requires: Set<CargoRestriction> = [],
        needsTemp: TemperatureClass = .ambient,
        windowStart: Date = Date(timeIntervalSince1970: 1_000_000),
        windowSeconds: TimeInterval = 4 * 3600
    ) -> DeliveryDemand {
        DeliveryDemand(
            requestId: "REQ-1",
            lengthMeters: length,
            loadTonnes: load,
            volumeCubicMeters: volume,
            requires: requires,
            needsTemperature: needsTemp,
            pickupWindow: DateInterval(start: windowStart, duration: windowSeconds)
        )!
    }

    private func offer(
        carrierId: String = "C1",
        length: ClosedRange<Double> = 3.8...4.3,
        load: ClosedRange<Double> = 1.5...2.0,
        volume: ClosedRange<Double> = 12.3...19.8,
        accepts: Set<CargoRestriction> = [],
        temperature: TemperatureClass = .ambient,
        arrivalOffset: TimeInterval = 2 * 3600
    ) -> CarrierOffer {
        CarrierOffer(
            carrierId: carrierId,
            capacity: CapacityRange(
                lengthMeters: length, loadTonnes: load, volumeCubicMeters: volume
            )!,
            accepts: accepts,
            temperature: temperature,
            pickupArrival: Date(timeIntervalSince1970: 1_000_000 + arrivalOffset),
            detour: .mockMeters(1200)
        )
    }

    // MARK: - 条件 1-3：容量三维

    func testRejectsWhenCargoLongerThanCapacity() {
        let d = demand(length: 5.0)
        let o = offer(length: 3.8...4.3)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .capacityExceeded)
        XCTAssertTrue(HardFilter.evaluate(demand: d, offers: [o]).isEmpty,
                      "超出长度的货必须被淘汰，且不能进入打分")
    }

    func testRejectsWhenCargoHeavierThanCapacity() {
        let d = demand(load: 2.5)
        let o = offer(load: 1.5...2.0)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .capacityExceeded)
    }

    func testRejectsWhenCargoBulkierThanCapacity() {
        let d = demand(volume: 25.0)
        let o = offer(volume: 12.3...19.8)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .capacityExceeded)
    }

    func testAcceptsExactlyAtCapacityUpperBound() {
        // 边界：承运方说能带 2.0 t，2.0 t 的货就是能带。
        // 用 `<` 而不是 `<=` 会让边界货永远匹配不上，而且极少有人发现。
        let d = demand(length: 4.3, load: 2.0, volume: 19.8)
        let o = offer(length: 3.8...4.3, load: 1.5...2.0, volume: 12.3...19.8)
        XCTAssertNil(HardFilter.rejectReason(demand: d, offer: o), "刚好等于上界必须通过")
        XCTAssertEqual(HardFilter.evaluate(demand: d, offers: [o]).count, 1)
    }

    func testRejectsJustOverCapacityUpperBound() {
        let d = demand(load: 2.001)
        let o = offer(load: 1.5...2.0)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .capacityExceeded)
    }

    // MARK: - 条件 4：温度

    func testRejectsFrozenCargoWhenVehicleIsOnlyCold() {
        // M-08 M-08-03：需冷链但车不支持 → 淘汰。
        // 冷藏车运不了冷冻货，这是这一条最容易写错的地方（用「相等」就错了）。
        let d = demand(needsTemp: .frozen)
        let o = offer(temperature: .cold)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .temperatureUnsupported)
    }

    func testRejectsColdCargoWhenVehicleIsAmbient() {
        let d = demand(needsTemp: .cold)
        let o = offer(temperature: .ambient)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .temperatureUnsupported)
    }

    func testAcceptsColdCargoInFrozenVehicle() {
        // 冷冻车能运冷藏货。用「等级相等」判定会把这种正常业务判成不匹配。
        let d = demand(needsTemp: .cold)
        let o = offer(temperature: .frozen)
        XCTAssertNil(HardFilter.rejectReason(demand: d, offer: o))
    }

    func testAcceptsAmbientCargoInAnyVehicle() {
        // 常温货任何车都能运，包括冷冻车。
        for temp in TemperatureClass.allCases {
            let d = demand(needsTemp: .ambient)
            let o = offer(temperature: temp)
            XCTAssertNil(HardFilter.rejectReason(demand: d, offer: o),
                         "常温货在 \(temp.rawValue) 车上必须通过")
        }
    }

    // MARK: - 条件 5：货物限制

    func testRejectsWhenCarrierDoesNotAcceptRequiredRestriction() {
        let d = demand(requires: [.fragile])
        let o = offer(accepts: [])
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .restrictionNotAccepted,
                       "承运方没勾易碎品，就不能把易碎品推给他")
    }

    func testRejectsWhenOnlySomeRequiredRestrictionsAccepted() {
        // 需要两样，只接受一样 → 仍然淘汰。子集判定必须用 isSubset，不能用「有交集」。
        let d = demand(requires: [.fragile, .chilled])
        let o = offer(accepts: [.fragile])
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .restrictionNotAccepted,
                       "需要多品类时，只满足其中一部分不算通过")
    }

    func testAcceptsWhenAllRequiredRestrictionsAccepted() {
        let d = demand(requires: [.fragile, .chilled])
        let o = offer(accepts: [.fragile, .chilled, .liquid])
        XCTAssertNil(HardFilter.rejectReason(demand: d, offer: o))
    }

    func testPlainCargoNeedsNoRestriction() {
        let d = demand(requires: [])
        let o = offer(accepts: [])
        XCTAssertNil(HardFilter.rejectReason(demand: d, offer: o))
    }

    // MARK: - 条件 6：时间窗

    func testRejectsWhenArrivalBeforeWindow() {
        let d = demand(windowStart: Date(timeIntervalSince1970: 1_000_000), windowSeconds: 4 * 3600)
        let o = offer(arrivalOffset: -3600)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .timeWindowMissed)
    }

    func testRejectsWhenArrivalAfterWindow() {
        let d = demand(windowStart: Date(timeIntervalSince1970: 1_000_000), windowSeconds: 4 * 3600)
        let o = offer(arrivalOffset: 5 * 3600)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .timeWindowMissed)
    }

    func testAcceptsArrivalAtWindowStart() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let d = demand(windowStart: start, windowSeconds: 4 * 3600)
        XCTAssertNil(HardFilter.rejectReason(demand: d, offer: offer(arrivalOffset: 0)),
                     "刚好在窗口起点必须通过")
    }

    // MARK: - 淘汰原因的顺序稳定

    func testRejectReasonIsDeterministicWhenSeveralRulesFail() {
        // 四条全不满足时，返回的必须是固定的那一个，
        // 否则同一条数据两次请求给出不同原因，UI 与测试都会飘。
        let d = demand(length: 99, requires: [.fragile], needsTemp: .frozen,
                       windowStart: Date(timeIntervalSince1970: 1_000_000))
        let o = offer(accepts: [], temperature: .ambient, arrivalOffset: -99999)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .capacityExceeded)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .capacityExceeded,
                       "同一输入必须给出同一原因")
    }

    func testRejectReasonOrderMatchesSpec() {
        // M-08 §6.4 的顺序：容量 → 温度 → 品类 → 时间窗。
        // 容量过了但温度不过 → 必须报温度，不能报品类。
        let d = demand(requires: [.fragile], needsTemp: .frozen)
        let o = offer(accepts: [], temperature: .ambient)
        XCTAssertEqual(HardFilter.rejectReason(demand: d, offer: o), .temperatureUnsupported)
    }

    // MARK: - 过滤后的集合

    func testEvaluateKeepsOnlyPassingOffers() {
        let d = demand(load: 1.0, requires: [.food], needsTemp: .cold)
        let good = offer(carrierId: "GOOD", load: 0.5...2.0, accepts: [.food], temperature: .cold)
        let tooSmall = offer(carrierId: "SMALL", load: 0.1...0.4, accepts: [.food], temperature: .cold)
        let noFridge = offer(carrierId: "WARM", load: 0.5...2.0, accepts: [.food], temperature: .ambient)
        let refuses = offer(carrierId: "REFUSE", load: 0.5...2.0, accepts: [], temperature: .cold)

        let passed = HardFilter.evaluate(demand: d, offers: [good, tooSmall, noFridge, refuses])
        XCTAssertEqual(passed.map(\.carrierId), ["GOOD"],
                       "只有同时满足四条规则的才留下")
    }
}

/// 打分的测试。
///
/// **客户端不算分**，所以这里的用例只验证两件事：
///   1. 排序按服务端总分降序
///   2. 阈值筛掉低分的
/// 不验证任何加权求和——那个公式在客户端不存在。
final class MatchScorerTests: XCTestCase {

    private func candidate(_ id: String, total: Double) -> MatchCandidate {
        let s = Score(total)!
        return MatchCandidate(
            requestId: "REQ-1",
            carrierId: id,
            score: s,
            detour: .mockMeters(1200),
            breakdown: MatchScoreBreakdown(
                routeSimilarity: s,
                capacityMatch: s,
                timeCompatibility: s,
                detourPenalty: Score(0.0)!,
                total: s
            )
        )
    }

    func testRankSortsByServerTotalDescending() {
        let ranked = MatchScorer.rank(scored: [
            candidate("A", total: 0.42),
            candidate("B", total: 0.91),
            candidate("C", total: 0.67),
        ])
        XCTAssertEqual(ranked.map(\.carrierId), ["B", "C", "A"], "必须按总分降序")
    }

    func testRankDropsCandidatesBelowThreshold() {
        let ranked = MatchScorer.rank(
            scored: [candidate("LOW", total: 0.30), candidate("HIGH", total: 0.80)],
            minimumScore: Score(0.5)!
        )
        XCTAssertEqual(ranked.map(\.carrierId), ["HIGH"],
                       "低于阈值的候选不推荐（阈值来自服务端）")
    }

    func testNoThresholdKeepsEverything() {
        let ranked = MatchScorer.rank(scored: [
            candidate("A", total: 0.10), candidate("B", total: 0.20),
        ])
        XCTAssertEqual(ranked.count, 2, "不传阈值表示服务端已筛过，客户端不再筛")
    }

    func testBreakdownPreservesAllFourComponentsForDisplay() {
        // AC-FR-06-6：详情页要展开看到四项数值与总分。任何一个丢了这条 AC 就过不了。
        let c = MatchCandidate(
            requestId: "R", carrierId: "C", score: Score(0.75)!,
            detour: .mockMeters(1200),
            breakdown: MatchScoreBreakdown(
                routeSimilarity: Score(0.82)!,
                capacityMatch: Score(0.90)!,
                timeCompatibility: Score(0.70)!,
                detourPenalty: Score(0.05)!,
                total: Score(0.75)!
            )
        )
        XCTAssertEqual(c.breakdown.routeSimilarity.value, 0.82)
        XCTAssertEqual(c.breakdown.capacityMatch.value, 0.90)
        XCTAssertEqual(c.breakdown.timeCompatibility.value, 0.70)
        XCTAssertEqual(c.breakdown.detourPenalty.value, 0.05)
        XCTAssertEqual(c.breakdown.total.value, 0.75)
        XCTAssertEqual(c.timeWindowFit.value, 0.70,
                       "timeWindowFit 必须读同一个数，不能另存一份")
    }
}

/// 硬过滤输入类型的构造防线。
final class MatchInputFenceTests: XCTestCase {

    func testCapacityRangeRejectsInvertedRange() {
        // 关键：用「松散的上下界」入口（minLength/maxLength）来测，不能用 `4.3...3.8`。
        // 后者在 Swift 里构造 ClosedRange 的那一刻就崩了，根本走不到校验——
        // 这个测试第一版就是那么写的，然后当场把测试进程崩掉了，
        // 正好证明：外部数据不能走 ClosedRange 那条路口。
        XCTAssertNil(CapacityRange(
            minLength: 4.3, maxLength: 3.8,
            minLoad: 1.5, maxLoad: 2.0,
            minVolume: 12.3, maxVolume: 19.8
        ), "上界小于下界必须拒绝，而不是崩溃")
    }

    func testCapacityRangeRejectsNonPositiveLowerBound() {
        XCTAssertNil(CapacityRange(
            minLength: 0, maxLength: 4.3,
            minLoad: 1.5, maxLoad: 2.0,
            minVolume: 12.3, maxVolume: 19.8
        ), "容量下界必须为正")
    }

    func testCapacityRangeRejectsNonFiniteBounds() {
        XCTAssertNil(CapacityRange(
            minLength: 3.8, maxLength: .infinity,
            minLoad: 1.5, maxLoad: 2.0,
            minVolume: 12.3, maxVolume: 19.8
        ), "无穷上界必须拒绝")
        XCTAssertNil(CapacityRange(
            minLength: .nan, maxLength: 4.3,
            minLoad: 1.5, maxLoad: 2.0,
            minVolume: 12.3, maxVolume: 19.8
        ), "NaN 必须拒绝")
    }

    func testCapacityRangeAcceptsValidBounds() {
        let r = CapacityRange(
            minLength: 3.8, maxLength: 4.3,
            minLoad: 1.5, maxLoad: 2.0,
            minVolume: 12.3, maxVolume: 19.8
        )
        XCTAssertEqual(r?.lengthMeters, 3.8...4.3)
        XCTAssertEqual(r?.loadTonnes, 1.5...2.0)
        XCTAssertEqual(r?.volumeCubicMeters, 12.3...19.8)
    }

    func testDeliveryDemandRejectsNonPositiveDimensions() {
        let window = DateInterval(start: Date(timeIntervalSince1970: 1_000_000), duration: 3600)
        XCTAssertNil(DeliveryDemand(requestId: "R", lengthMeters: 0, loadTonnes: 1,
                                    volumeCubicMeters: 1, requires: [], pickupWindow: window))
        XCTAssertNil(DeliveryDemand(requestId: "R", lengthMeters: 1, loadTonnes: -1,
                                    volumeCubicMeters: 1, requires: [], pickupWindow: window))
        XCTAssertNil(DeliveryDemand(requestId: "R", lengthMeters: 1, loadTonnes: 1,
                                    volumeCubicMeters: .nan, requires: [], pickupWindow: window))
    }

    func testDeliveryDemandRejectsEmptyWindow() {
        // 空窗意味着永远匹配不上。这应该当成非法输入立刻报错，
        // 而不是走到过滤阶段返回「无候选」——那会让用户以为附近真的没有车。
        let empty = DateInterval(start: Date(timeIntervalSince1970: 1_000_000), duration: 0)
        XCTAssertNil(DeliveryDemand(requestId: "R", lengthMeters: 1, loadTonnes: 1,
                                    volumeCubicMeters: 1, requires: [], pickupWindow: empty))
    }

    func testAllFiveCargoRestrictionsAreAddressable() {
        // 与 C3 页面上的五个开关一一对应。少一个意味着某种货无法声明。
        XCTAssertEqual(CargoRestriction.allCases.count, 5)
        XCTAssertEqual(Set(CargoRestriction.allCases.map(\.rawValue)).count, 5,
                       "rawValue 必须互不相同")
    }

    func testTemperatureClassMatchesBackendEnum() {
        // M-06 字段表：COLD / FROZEN / AMBIENT，逐字对齐后端契约。
        XCTAssertEqual(TemperatureClass.ambient.rawValue, "AMBIENT")
        XCTAssertEqual(TemperatureClass.cold.rawValue, "COLD")
        XCTAssertEqual(TemperatureClass.frozen.rawValue, "FROZEN")
        XCTAssertEqual(TemperatureClass.allCases.count, 3)
    }

    func testTemperatureCapabilityIsOrderedNotEqual() {
        // 能力是有序的：frozen ⊃ cold ⊃ ambient。
        XCTAssertTrue(TemperatureClass.frozen.canSatisfy(.cold))
        XCTAssertTrue(TemperatureClass.frozen.canSatisfy(.ambient))
        XCTAssertTrue(TemperatureClass.cold.canSatisfy(.ambient))
        XCTAssertFalse(TemperatureClass.cold.canSatisfy(.frozen))
        XCTAssertFalse(TemperatureClass.ambient.canSatisfy(.cold))
    }
}

/// 基础类型校验测试。
final class PrimitivesTests: XCTestCase {

    func testGeoPointRejectsInvalidCoordinates() {
        XCTAssertNil(GeoPoint(latitude: 91, longitude: 0), "纬度超 90 必须拒绝")
        XCTAssertNil(GeoPoint(latitude: -91, longitude: 0))
        XCTAssertNil(GeoPoint(latitude: 0, longitude: 181), "经度超 180 必须拒绝")
        XCTAssertNil(GeoPoint(latitude: .nan, longitude: 0), "NaN 必须拒绝")
        XCTAssertNil(GeoPoint(latitude: .infinity, longitude: 0), "无穷必须拒绝")
        XCTAssertNotNil(GeoPoint(latitude: 3.1390, longitude: 101.6869), "吉隆坡坐标应通过")
    }

    func testDistanceRejectsZeroAndNegative() {
        XCTAssertNil(Distance(meters: 0), "距离 0 必须拒绝——这是防止「用 0 代表失败」的类型防线")
        XCTAssertNil(Distance(meters: -5))
        XCTAssertNotNil(Distance(meters: 1))
    }

    func testScoreRejectsOutOfRange() {
        XCTAssertNil(Score(-0.1), "分数低于 0 必须拒绝")
        XCTAssertNil(Score(1.1), "分数高于 1 必须拒绝")
        XCTAssertNil(Score(.nan))
        XCTAssertNotNil(Score(0.0))
        XCTAssertNotNil(Score(1.0))
        XCTAssertNotNil(Score(0.4))
    }

    func testPositiveIntRejectsZero() {
        XCTAssertNil(PositiveInt(0))
        XCTAssertNil(PositiveInt(-1))
        XCTAssertNotNil(PositiveInt(1))
    }
}
