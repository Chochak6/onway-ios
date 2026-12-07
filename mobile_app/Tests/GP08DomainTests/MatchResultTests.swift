import XCTest
@testable import GP08Domain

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

/// 匹配类型防线的测试。
final class MatchTypeFenceTests: XCTestCase {

    func testCandidateAndAcceptedOrderAreDifferentTypes() {
        // 编译期就已经不同 —— 这里验证语义差异：候选的 carrierId 只是推荐，
        // 已接单的必须是非 PENDING 状态。
        let score = Score(0.8)!
        let candidate = MatchCandidate(
            requestId: "REQ-1", carrierId: "USER-C", score: score,
            detour: .mockMeters(500), timeWindowFit: score
        )
        XCTAssertEqual(candidate.carrierId, "USER-C")

        // 已接单不能是 PENDING
        XCTAssertNil(AcceptedOrder.make(
            orderId: "ORD-1", carrierId: "USER-C", senderId: "USER-S", status: .pending
        ), "已接单的订单状态不能是 PENDING")

        XCTAssertNotNil(AcceptedOrder.make(
            orderId: "ORD-1", carrierId: "USER-C", senderId: "USER-S", status: .accepted
        ))
    }

    func testHardFilterMustRunBeforeScoring() {
        let good = MatchCandidate(
            requestId: "R", carrierId: "C1", score: Score(0.9)!,
            detour: .mockMeters(100), timeWindowFit: Score(0.9)!
        )
        let bad = MatchCandidate(
            requestId: "R", carrierId: "C2", score: Score(0.1)!,
            detour: .mockMeters(100), timeWindowFit: Score(0.1)!
        )
        let passed = HardFilter.evaluate(candidates: [good, bad], minimumScore: Score(0.5)!)
        XCTAssertEqual(passed.count, 1, "低于阈值的候选必须被硬过滤淘汰")

        // 打分只接受已过滤的
        let ranked = MatchScorer.rank(passed: passed)
        XCTAssertEqual(ranked.count, 1)
        XCTAssertEqual(ranked[0].carrierId, "C1")
    }

    func testRankingSortsByScoreDescending() {
        let a = MatchCandidate(requestId: "R", carrierId: "A", score: Score(0.6)!,
                               detour: .mockMeters(100), timeWindowFit: Score(0.6)!)
        let b = MatchCandidate(requestId: "R", carrierId: "B", score: Score(0.9)!,
                               detour: .mockMeters(100), timeWindowFit: Score(0.9)!)
        let passed = HardFilter.evaluate(candidates: [a, b], minimumScore: Score(0.0)!)
        let ranked = MatchScorer.rank(passed: passed)
        XCTAssertEqual(ranked.map(\.carrierId), ["B", "A"], "必须按分数降序")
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
