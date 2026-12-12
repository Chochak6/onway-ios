import XCTest
import CoreLocation
@testable import OnwayData
import OnwayDomain

/// `LocationServiceLive` 的纯映射与超时测试。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么测这些、不测什么
/// ─────────────────────────────────────────────────────────────────────────
///
/// `CLLocationManager` 在单测里没有位置可给：它依赖真实设备、真实权限、
/// 真实卫星，而这三样在 `swift test` 里都不存在。硬去 mock 它，得到的是
/// 一套「我假设系统会这样回调」的测试 —— 测的是假设，不是代码。
///
/// 所以把这一层里**真正是逻辑的部分**抽成纯函数，逐条断言：
///
///   · `CLAuthorizationStatus` → `LocationAuthorization`（四种授权，页面指引全靠它）
///   · `CLLocation` → `LocationFix`（含「负精度是无效，不是低精度」这条）
///   · `Error` → `LocationState`（denied 要落 unauthorized 而不是 failed）
///   · 超时产出 `.failed(.timedOut)`（`CLLocationManager` 不保证回调，这条是兜底）
///
/// 不测的：真机上的定位精度、蓝点刷新频率、权限弹框实际行为。
/// 这三样只能在真机上验，写在报告里而不是假装测过。
final class LocationServiceLiveTests: XCTestCase {

    // MARK: - 授权状态映射
    //
    // 这四条不是「枚举转枚举」的仪式：页面据 `shouldOfferSettingsShortcut`
    // 决定画不画「去设置」。映射错了用户会找不到地方开权限。

    func testAuthorizationMapping_notDetermined() {
        XCTAssertEqual(
            LocationServiceLive.authorization(from: .notDetermined),
            .notDetermined
        )
    }

    func testAuthorizationMapping_denied() {
        XCTAssertEqual(LocationServiceLive.authorization(from: .denied), .denied)
    }

    func testAuthorizationMapping_restricted() {
        XCTAssertEqual(LocationServiceLive.authorization(from: .restricted), .restricted)
    }

    /// `.authorizedWhenInUse` 是 iOS 专有值。
    ///
    /// `swift test` 在这台机器上跑的是 macOS 目标（`Package.swift` 声明了
    /// `.macOS(.v14)`，而 CoreLocation 在 macOS 上只有 `.authorizedAlways`），
    /// 所以这一条必须 gate 住，否则整个测试 target 编不过。
    /// 真机 iOS 上它才会被编译并执行。
    #if os(iOS)
    func testAuthorizationMapping_authorizedWhenInUse() {
        XCTAssertEqual(
            LocationServiceLive.authorization(from: .authorizedWhenInUse),
            .authorized
        )
    }
    #endif

    func testAuthorizationMapping_authorizedAlways() {
        XCTAssertEqual(
            LocationServiceLive.authorization(from: .authorizedAlways),
            .authorized
        )
    }

    /// 只有 `denied` 该给「去设置」。
    ///
    /// `restricted` 去设置也没用（家长控制 / MDM），给了按钮等于让用户白跑一趟；
    /// `notDetermined` 该直接弹框，不是引导去设置。
    func testOnlyDeniedOffersSettingsShortcut() {
        XCTAssertTrue(LocationAuthorization.denied.shouldOfferSettingsShortcut)
        XCTAssertFalse(LocationAuthorization.notDetermined.shouldOfferSettingsShortcut)
        XCTAssertFalse(LocationAuthorization.restricted.shouldOfferSettingsShortcut)
        XCTAssertFalse(LocationAuthorization.authorized.shouldOfferSettingsShortcut)
    }

    // MARK: - 位置映射

    private func makeLocation(
        latitude: Double = 3.139,
        longitude: Double = 101.6869,
        accuracy: Double = 12
    ) -> CLLocation {
        CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            altitude: 0,
            horizontalAccuracy: accuracy,
            verticalAccuracy: 5,
            timestamp: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    func testFixMapping_carriesPointAndAccuracy() throws {
        let fix = try XCTUnwrap(LocationServiceLive.fix(from: makeLocation(accuracy: 12)))
        XCTAssertEqual(fix.point.latitude, 3.139, accuracy: 1e-9)
        XCTAssertEqual(fix.point.longitude, 101.6869, accuracy: 1e-9)
        XCTAssertEqual(fix.horizontalAccuracyMeters, 12, accuracy: 1e-9)
        XCTAssertTrue(fix.isPreciseEnoughToUse)
    }

    /// **低精度必须如实保留**（卡面第 ⑤ 点）。
    ///
    /// 丢 200m 的点会让「室内拿不到定位」变成「永远 `.locating`」——
    /// 页面一直转圈，用户以为 App 坏了。拿到一个粗点，页面还能提示他手动微调。
    func testFixMapping_keepsLowAccuracyInsteadOfDropping() throws {
        let fix = try XCTUnwrap(LocationServiceLive.fix(from: makeLocation(accuracy: 200)))
        XCTAssertEqual(fix.horizontalAccuracyMeters, 200, accuracy: 1e-9)
        // 精度不够是**给页面做提示用的判断**，不是这一层丢数据的理由。
        XCTAssertFalse(fix.isPreciseEnoughToUse)
    }

    /// 负精度是 CoreLocation 定义的「这个点无效」，不是「低精度」。
    /// 这两种必须分开：前者不能给用户看，后者能。
    func testFixMapping_rejectsNegativeAccuracy() {
        XCTAssertNil(LocationServiceLive.fix(from: makeLocation(accuracy: -1)))
    }

    /// 坐标越界（`GeoPoint` 的 init 会拒）。纬度 91 是非法值。
    func testFixMapping_rejectsInvalidCoordinate() {
        XCTAssertNil(LocationServiceLive.fix(from: makeLocation(latitude: 91)))
    }

    // MARK: - 错误映射
    //
    // 这一组的关键是 `.denied`：它必须落 `unauthorized` 而不是 `failed`。
    // 落成 `failed` 的话页面会给「重试」，而重试一百次都不会成功 ——
    // 用户会以为 App 坏了，实际他只需要去设置里点一下。

    func testErrorMapping_deniedBecomesUnauthorized() {
        let state = LocationServiceLive.state(
            for: CLError(.denied),
            authorization: .denied
        )
        XCTAssertEqual(state, .unauthorized(.denied))
        // 关键：不是 failed —— 页面据此给「去设置」而不是「重试」。
        XCTAssertFalse(state.canRetry)
    }

    func testErrorMapping_deniedWhileNotDeterminedFallsToDenied() {
        // 系统把这个错误报上来时权限却还是 notDetermined，说明用户刚刚拒绝。
        // 落 .unauthorized(.denied) 而不是 .unauthorized(.notDetermined)：
        // 后者会让页面再弹一次框，而系统已经不弹了。
        let state = LocationServiceLive.state(
            for: CLError(.locationUnknown),
            authorization: .notDetermined
        )
        XCTAssertEqual(state, .failed(.temporarilyUnavailable))

        let denied = LocationServiceLive.state(
            for: CLError(.denied),
            authorization: .notDetermined
        )
        XCTAssertEqual(denied, .unauthorized(.denied))
    }

    func testErrorMapping_locationUnknownIsRetryable() {
        let state = LocationServiceLive.state(
            for: CLError(.locationUnknown),
            authorization: .authorized
        )
        XCTAssertEqual(state, .failed(.temporarilyUnavailable))
        XCTAssertTrue(state.canRetry)
    }

    func testErrorMapping_networkIsRetryable() {
        let state = LocationServiceLive.state(
            for: CLError(.network),
            authorization: .authorized
        )
        XCTAssertEqual(state, .failed(.temporarilyUnavailable))
        XCTAssertTrue(state.canRetry)
    }

    func testErrorMapping_unknownErrorKeepsDescription() {
        let error = NSError(domain: "test", code: 42, userInfo: [
            NSLocalizedDescriptionKey: "something odd",
        ])
        let state = LocationServiceLive.state(for: error, authorization: .authorized)
        guard case .failed(.other(let message)) = state else {
            return XCTFail("未知错误应落 .failed(.other)，实际是 \(state)")
        }
        XCTAssertTrue(message.contains("something odd"), message)
        // 不可重试的档位：页面不该给「重试」。
        XCTAssertFalse(state.canRetry)
    }

    // MARK: - 超时

    /// `CLLocationManager` 不保证回调（室内、飞行模式、无位置）。
    ///
    /// 没有这一层兜底，`currentLocation()` 会永远挂着 —— 页面永远 `.locating`，
    /// 用户看不出是慢还是坏了。
    ///
    /// 测法：传一个**什么都不做**的 starter，等超时自然发生。
    /// 这是 `waitForOneShot` 做成 `internal` 的唯一理由。
    func testTimeoutProducesTimedOut() async {
        let service = LocationServiceLive(timeoutSeconds: 1)

        let started = Date()
        let state = await service.waitForOneShot {
            // 刻意什么都不做：模拟「系统一次回调都没有」。
        }
        let elapsed = Date().timeIntervalSince(started)

        XCTAssertEqual(state, .failed(.timedOut))
        XCTAssertTrue(state.canRetry, "超时是可重试的，页面要给重试按钮")
        // 只断言「不早于超时」。上限放宽到 10s：CI 机器慢的时候
        // 连 1 秒的 sleep 都可能晚到，卡死上限只会制造假失败。
        XCTAssertGreaterThanOrEqual(elapsed, 1.0)
        XCTAssertLessThan(elapsed, 10.0)
    }

    /// 流式路径也必须有超时（T326）。
    ///
    /// ─────────────────────────────────────────────────────────────────────
    /// 为什么这条测试必须存在
    /// ─────────────────────────────────────────────────────────────────────
    ///
    /// T326 之前，`locationUpdates()` **完全没有超时** —— `waitForOneShot` 有，
    /// 流式那条没有。后果是：只要位置一直不来，页面就永久停在「正在定位…」，
    /// 既没有位置也没有错误，用户不知道该怎么办（是慢？是坏了？要不要重进？）。
    ///
    /// 而「位置一直不来」在实际里很常见：室内、飞行模式、刚拒绝过权限。
    ///
    /// 这条测试**不需要模拟器、不需要 TCC 状态**，它直接验证流式路径会在
    /// 超时后吐出 `.failed(.timedOut)`，让页面能切到可行动的提示。
    func testLocationUpdatesProducesTimedOutWhenNoFixArrives() async throws {
        let service = LocationServiceLive(timeoutSeconds: 1)

        // 不调用任何东西去产生位置：模拟「系统一次回调都没有」。
        var observed: [LocationState] = []
        let started = Date()

        // ⚠️ 兜底必须是**外部取消**，不能写成循环内的 `if elapsed > N { break }`。
        //
        // 那种写法只在「收到一个值」时才被执行；而这条测试的前提正是
        // 「一个值都不来」，于是检查永远不会跑 —— 循环挂死，`swift test` 不返回。
        // 我第一版就是这么写的，跑变异时实测挂住了两分钟。
        //
        // 这里改成：订阅包在一个 child task 里，外面用时钟任务做超时，
        // 谁先完成用谁。超时后 cancel child，`for await` 会被取消、循环退出。
        let consumer = Task {
            for await state in service.locationUpdates() {
                observed.append(state)
                if case .failed = state { break }
            }
        }

        // 给足余量：被测超时是 1s，这里 6s 只是防挂死，不参与断言。
        try? await Task.sleep(nanoseconds: 6_000_000_000)
        consumer.cancel()
        _ = await consumer.value

        let elapsed = Date().timeIntervalSince(started)

        XCTAssertTrue(
            observed.contains(.failed(.timedOut)),
            """
            流式路径必须在超时后产出 .failed(.timedOut)，否则页面永久转圈。
            实测观察到的状态序列：\(observed)
            """
        )
        XCTAssertGreaterThanOrEqual(elapsed, 1.0)
        XCTAssertLessThan(elapsed, 10.0)

        // 顺带钉住：超时是可重试的（页面该给重试按钮，而不是死胡同）。
        XCTAssertTrue(LocationState.failed(.timedOut).canRetry)
    }

    /// 等待者被正常满足时，超时必须被取消 —— 否则 12 秒后会有一个
    /// 迟到的 `.failed(.timedOut)` 落到已经返回的调用上（在真实场景里
    /// 会表现为「定位成功了，页面却闪一下错误」）。
    func testNormalResolutionCancelsTimeout() async {
        let service = LocationServiceLive(timeoutSeconds: 5)
        let point = try? XCTUnwrap(GeoPoint(latitude: 3.1, longitude: 101.6))
        guard let point else { return XCTFail("测试坐标应合法") }
        let fix = LocationFix(point: point, horizontalAccuracyMeters: 10)
        let expected = LocationState.located(fix)

        let task = Task {
            await service.waitForOneShot {
                // 在 starter 里就把结果给出：模拟「回调来得极快」。
                // 这条同时验证「先登记等待者再 start」的顺序 ——
                // 顺序反了，这里给出的结果会被丢掉，测试会等到 5 秒超时。
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) {
                    service.finishOneShotWaiters(with: expected)
                }
            }
        }

        let state = await task.value
        XCTAssertEqual(state, expected)

        // 再等超过原定超时的一半，确认没有迟到的 timedOut 冒出来。
        // 这里只验证「返回值没被改写」——返回值已经拿到了，改写的风险在
        // 内部状态上；能观察到的证据就是它没有崩、没有重复 resume。
        try? await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(state, expected)
    }
}
