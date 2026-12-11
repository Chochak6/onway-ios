import XCTest
@testable import OnwayDomain

/// 定位契约的测试。
///
/// ## 为什么这些判断要有测试
///
/// 定位是主功能，而它的四个状态里**三个是「没拿到位置」**。
/// 用户能做的动作在每个状态下不同，页面据此决定显示「去设置」还是「重试」。
///
/// 如果这些属性写错，页面会给错按钮：
/// · 给 `.denied` 用户一个「重试」→ 点一百次也不会有权限（系统不再弹框）
/// · 给 `.restricted` 用户一个「去设置」→ 去了也改不了，白跑一趟
/// · 把 `.servicesDisabled` 当权限问题 → 用户去 App 设置里找，那里没有这个开关
///
/// 这些都不是崩溃，只是让用户找不到地方 —— 所以只能靠测试守。
final class LocationProviderTests: XCTestCase {

    // MARK: - 权限状态

    func testOnlyDeniedOffersSettingsShortcut() {
        // 只有真拒绝才给「去设置」——那正是用户唯一能改的地方。
        XCTAssertTrue(LocationAuthorization.denied.shouldOfferSettingsShortcut)

        // 还没问过：该直接请求权限，不该让用户去设置。
        XCTAssertFalse(
            LocationAuthorization.notDetermined.shouldOfferSettingsShortcut,
            "未决定时应弹系统权限框，给「去设置」会让用户绕过自己的选择"
        )

        // 受限：家长控制 / MDM，用户自己去设置也改不了，说了只会白跑。
        XCTAssertFalse(
            LocationAuthorization.restricted.shouldOfferSettingsShortcut,
            "受限状态下去设置也没用，给了入口反而误导"
        )

        // 已授权：不需要入口。
        XCTAssertFalse(LocationAuthorization.authorized.shouldOfferSettingsShortcut)
    }

    // MARK: - 精度

    func testPrecisionThresholdIsOneHundredMeters() throws {
        let point = try XCTUnwrap(GeoPoint(latitude: 3.139, longitude: 101.6869))

        let exact = LocationFix(point: point, horizontalAccuracyMeters: 5)
        XCTAssertTrue(exact.isPreciseEnoughToUse)

        // 边界：恰好 100m 算够用（判据是 <=，不是 <）。
        let boundary = LocationFix(point: point, horizontalAccuracyMeters: 100)
        XCTAssertTrue(boundary.isPreciseEnoughToUse, "100m 是阈值本身，应算够用")

        // 刚超过就不够 —— 城市里差 100m 以上基本是相邻街区。
        let coarse = LocationFix(point: point, horizontalAccuracyMeters: 101)
        XCTAssertFalse(coarse.isPreciseEnoughToUse)

        // 负值是 CoreLocation 表示「无效精度」的约定，必须判为不够用。
        let invalid = LocationFix(point: point, horizontalAccuracyMeters: -1)
        XCTAssertFalse(invalid.isPreciseEnoughToUse, "负精度是无效值，不能当成精确")
    }

    // MARK: - 失败可恢复性

    func testRetryableFailuresAreOnlyTheTransientOnes() {
        XCTAssertTrue(LocationFailure.timedOut.isRetryable, "超时该能重试")
        XCTAssertTrue(LocationFailure.temporarilyUnavailable.isRetryable, "暂时拿不到该能重试")

        // 整机定位服务关掉：重试一万次也没用，用户要去开系统开关。
        XCTAssertFalse(
            LocationFailure.servicesDisabled.isRetryable,
            "系统定位服务关闭时，重试不会成功——该引导去设置"
        )

        // 未知错误不承诺可恢复。
        XCTAssertFalse(LocationFailure.other("boom").isRetryable)
    }

    // MARK: - 状态取值

    func testFixIsOnlyAvailableWhenLocated() throws {
        let point = try XCTUnwrap(GeoPoint(latitude: 3.139, longitude: 101.6869))
        let fix = LocationFix(point: point, horizontalAccuracyMeters: 10)

        XCTAssertEqual(LocationState.located(fix).fix, fix)
        XCTAssertNil(LocationState.idle.fix)
        XCTAssertNil(LocationState.locating.fix, "正在定位时不该已经有位置")
        XCTAssertNil(LocationState.unauthorized(.denied).fix)
        XCTAssertNil(LocationState.failed(.timedOut).fix)
    }

    func testCanRetryOnlyForRecoverableStates() {
        XCTAssertTrue(LocationState.failed(.timeout).canRetry)
        XCTAssertTrue(
            LocationState.unauthorized(.notDetermined).canRetry,
            "未决定时可以再问一次权限"
        )

        // 已拒绝：重试不会弹框，只能去设置。
        XCTAssertFalse(
            LocationState.unauthorized(.denied).canRetry,
            "已拒绝时给「重试」是骗人——系统不会再弹框"
        )
        XCTAssertFalse(LocationState.unauthorized(.restricted).canRetry)
        XCTAssertFalse(LocationState.failed(.servicesDisabled).canRetry)

        // 没有失败就不该有重试按钮。
        XCTAssertFalse(LocationState.idle.canRetry)
        XCTAssertFalse(LocationState.locating.canRetry)
    }
}

// `LocationFailure.timeout` 在骨架里叫 `timedOut`，这里用别名避免拼写歧义。
private extension LocationFailure {
    static var timeout: LocationFailure { .timedOut }
}
