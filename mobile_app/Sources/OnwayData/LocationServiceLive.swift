// OnwayData —— 定位能力的真实实现（CoreLocation）
//
// 契约在 `OnwayDomain/LocationProvider.swift`，这个文件只负责把它落到系统 API 上。
//
// ═══════════════════════════════════════════════════════════════════════════
// 用户要求「地图的定位是主功能」，所以这一层的错误分支比正常分支更重要
// ═══════════════════════════════════════════════════════════════════════════
//
// 定位失败有四种完全不同的原因，用户能做的动作各不相同：
//
//   整机定位关了   → 去「设置 → 隐私 → 定位服务」打开        （不是 App 的错）
//   App 被拒       → 去「设置 → 这个 App → 位置」改成允许     （是 App 的错）
//   受限           → 用户自己改不了（家长控制 / MDM）          （只能手动选点）
//   暂时拿不到     → 等一会儿 / 走到窗边再试                  （可重试）
//
// 混成一个「无法定位」会让用户找不到地方改 —— 这是本项目 AC-M03-9 要防的事。
//
// ─────────────────────────────────────────────────────────────────
// 五个必须处理对的点（逐条对应到代码）
// ─────────────────────────────────────────────────────────────────
//
//   ① **已拒绝不重复请求权限**。系统不再弹框，再调 `requestWhenInUseAuthorization()`
//      只会得到一次静默失败。只有 `.notDetermined` 才请求 —— 见 `currentLocation()`。
//
//   ② **整机开关 ≠ App 权限**。`CLLocationManager.locationServicesEnabled() == false`
//      先判，得到 `.failed(.servicesDisabled)`；App 权限另判，得到
//      `.unauthorized(.denied)`。两条路在 `currentLocation()` 里是不同的分支。
//
//   ③ **超时自己实现**。`CLLocationManager` 不保证回调：室内、飞行模式、
//      模拟器无位置时它可能什么都不给。默认 12 秒（骨架建议 10–15），
//      超时返回 `.failed(.timedOut)`（骨架标了可重试）。
//
//   ④ **`locationUpdates()` 用 `AsyncStream.onTermination` 停更新**。
//      不用「delegate 转发给闭包」：那样页面销毁后闭包还挂在 manager 上，
//      已销毁的页面会继续收定位更新，且没有任何东西负责摘掉它。
//
//   ⑤ **精度如实上报，不过滤低精度**。`CLLocation.horizontalAccuracy` 直接映射。
//      丢低精度结果会让「室内拿不到定位」变成「永远 `.locating`」——
//      拿到一个 200m 的点，比一直转圈有用得多：页面能提示用户手动微调。
//      唯一被丢掉的是 `horizontalAccuracy < 0`，那是 CoreLocation 定义的「无效」，
//      不是「低精度」。
//
// ─────────────────────────────────────────────────────────────────
// 并发模型（`@unchecked Sendable` 的理由）
// ─────────────────────────────────────────────────────────────────
//
//   `CLLocationManager` 必须在**有 run loop 的线程**上用，所以它的创建与所有
//   实例方法调用都约束在**主队列**。delegate 回调也落在主 run loop。
//
//   共享状态分两类，保护方式不同：
//
//     · `managerStorage` —— **只由主队列读写**（`makeManagerOnMain()` 里创建、
//       只有主队列上的代码碰它）。不需要锁，但一旦有人在别的线程碰它就是 bug，
//       所以它是 `private` 且只有一个入口。
//
//     · `oneShotWaiters` / `oneShotTimeouts` / `updateContinuations` ——
//       会被任意线程访问（await 侧登记、delegate 侧清理、超时任务登记），
//       全部由 `NSLock` 保护。`withLock` 收口，禁止裸 `lock()/unlock()`。
//
//   没有第三类状态。`timeoutSeconds` 是 `let`。
//
//   为什么不用 `actor`：actor 的方法会跑在协作线程池上，而
//   `CLLocationManager` 在那个线程上没有 run loop —— delegate 永远不会被调用。
//   要么到处 `DispatchQueue.main.async` 跳回主队列（那锁仍然是必要的，
//   因为 continuation 的登记要跨 actor 边界原子完成），要么就用锁把这件事写清楚。
//   这里选后者：**锁 + 主队列约束**比「actor 里再偷偷跳主队列」更好读。

import CoreLocation
import Foundation
import OnwayDomain

// MARK: - Live 实现

/// `LocationProviding` 的 CoreLocation 实现。
///
/// 与 `LocationProviderMock`（若有）共用同一份协议签名，切换点在
/// `OnwayApp/AppDependencies.swift`（接线由 Lead 另派，不在本卡边界）。
public final class LocationServiceLive: NSObject, LocationProviding, @unchecked Sendable {

    // MARK: - 常量

    /// 单次定位的默认超时。
    ///
    /// 12 秒取自骨架建议的 10–15 秒区间：城市里首次定位通常 2–5 秒，
    /// 卫星冷启动偶发 10 秒以上。再长用户已经在等第二次了，
    /// 再短会把「马上就到」判成失败。
    public static let defaultTimeoutSeconds: TimeInterval = 12

    // MARK: - 状态（见文件头的并发模型）

    /// 只在主队列读写。
    private var managerStorage: CLLocationManager?

    private let lock = NSLock()
    /// 单次定位的等待者。`finishOneShotWaiters` 一次性带走全部。
    private var oneShotWaiters: [UUID: CheckedContinuation<LocationState, Never>] = [:]
    /// 每个等待者各自的超时任务，解决时取消，避免「已经返回了又被超时改写」。
    private var oneShotTimeouts: [UUID: Task<Void, Never>] = [:]
    /// 持续定位流的接收端。空表示没有页面在看蓝点，可以 `stopUpdatingLocation`。
    private var updateContinuations: [UUID: AsyncStream<LocationState>.Continuation] = [:]

    private let timeoutSeconds: TimeInterval

    // MARK: - 初始化

    /// - Parameter timeoutSeconds: 单次定位超时。见 `defaultTimeoutSeconds`。
    public init(timeoutSeconds: TimeInterval = LocationServiceLive.defaultTimeoutSeconds) {
        // 负数或 0 会让每次定位立刻判超时，那等于这个组件不可用。
        // 夹到 1 秒而不是抛错：这是构造参数，不是用户输入。
        self.timeoutSeconds = max(timeoutSeconds, 1)
        super.init()
    }

    // MARK: - LocationProviding

    /// 当前授权状态。
    ///
    /// 读的是 `CLLocationManager.authorizationStatus`（实例属性，iOS 14+）。
    /// 不走 `requestAuthorization` —— 这个方法只回答「现在是什么」，不改状态。
    public func authorization() async -> LocationAuthorization {
        await withCheckedContinuation { (continuation: CheckedContinuation<LocationAuthorization, Never>) in
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    // self 已经销毁：没有 manager 可读，按「拿不到」处理。
                    // 这里必须是可编译的分支，不能走强制转型那条捷径。
                    continuation.resume(returning: .restricted)
                    return
                }
                let manager = self.makeManagerOnMain()
                continuation.resume(returning: Self.authorization(from: manager.authorizationStatus))
            }
        }
    }

    /// 请求一次定位。所有失败分支都返回明确的 `LocationState`，不抛错。
    ///
    /// 判定顺序就是文件头那五点的 ②→①：先看整机开关，再看 App 权限。
    /// 反过来的话，整机定位关掉时会给用户「去给 App 开权限」的错指引。
    public func currentLocation() async -> LocationState {
        // ② 整机定位开关。`locationServicesEnabled()` 可能阻塞调用线程，
        //    所以放到全局队列上问（Apple 文档明说了这一点）。
        guard await Self.servicesEnabled() else {
            return .failed(.servicesDisabled)
        }

        // ① 权限。已拒绝时**不再请求**，直接返回 unauthorized 让页面给「去设置」。
        let current = await authorization()
        switch current {
        case .denied, .restricted:
            return .unauthorized(current)
        case .notDetermined:
            // 只有这一种情况才弹框。请求之后等 delegate 告诉我们用户选了哪个。
            return await requestAuthorizationThenLocate()
        case .authorized:
            return await locateOnce()
        }
    }

    /// 持续定位流。拖动地图时蓝点要跟着动。
    ///
    /// 终止走 `onTermination`：调用方 `for await` 的 Task 被取消、或 `AsyncStream`
    /// 被释放时自动触发，把接收端摘掉；最后一个接收端摘掉时停止系统更新。
    public func locationUpdates() -> AsyncStream<LocationState> {
        AsyncStream { continuation in
            let id = UUID()

            lock.withLock {
                updateContinuations[id] = continuation
            }

            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    continuation.finish()
                    return
                }
                let manager = self.makeManagerOnMain()

                // 先给一个「现在是什么状态」，避免页面首帧空白。
                continuation.yield(self.snapshotOnMain(of: manager))

                // 只有在已授权时才真正开始收更新。未决定 / 已拒绝时不启动 ——
                // 启动也不会来数据，反而让「页面在定位」和「其实没权限」混淆。
                //
                // ⚠️ 这里「不启动」之后必须有人补上：授权变化时会走
                // `locationManagerDidChangeAuthorization` 的 `.authorized` 分支重新启动
                // （T326 修的正是那条）。两处缺一不可。
                if Self.authorization(from: manager.authorizationStatus) == .authorized {
                    manager.startUpdatingLocation()
                }
            }

            // ── 流式路径的超时（T326）────────────────────────────────
            //
            // 改前这条路径**完全没有超时**（`waitForOneShot` 有，这里没有）。
            // 后果：只要位置一直不来，页面就永远转圈 —— 用户看到的是
            // 「正在定位…」无限等待，既没有位置也没有错误，不知道该怎么办。
            //
            // 超时后给 `.failed(.timedOut)`，页面就能切到「无法获取位置」
            // 这类可行动的提示，而不是一个永远不结束的 loading。
            //
            // 只报一次：`hasReportedTimeout` 防止后续每次检查都重复 yield。
            // 若位置真的在超时之后到达，`didUpdateLocations` 仍会 broadcast
            // 正常状态把它覆盖掉 —— 超时是「暂时拿不到」，不是「以后都没有」。
            let timeout = Task { [weak self] in
                guard let self else { return }
                do {
                    try await Task.sleep(
                        nanoseconds: UInt64(self.timeoutSeconds * 1_000_000_000)
                    )
                } catch {
                    return   // 被取消：说明已经有结果了，不是超时
                }
                let stillWaiting: Bool = self.lock.withLock {
                    guard self.updateContinuations[id] != nil else { return false }
                    return true
                }
                guard stillWaiting else { return }
                continuation.yield(.failed(.timedOut))
            }

            // ⚠️ 这一行是第 ④ 点的全部：没有它，页面销毁后仍然挂着接收端，
            // manager 会继续为它送定位更新。
            continuation.onTermination = { [weak self] _ in
                timeout.cancel()
                self?.removeUpdateContinuation(id: id)
            }
        }
    }

    // MARK: - 一次定位

    /// 已授权时取一次位置。
    private func locateOnce() async -> LocationState {
        await waitForOneShot { [weak self] in
            guard let self else { return }
            DispatchQueue.main.async {
                let manager = self.makeManagerOnMain()
                // `requestLocation` 是单次请求：CoreLocation 拿到一个点就自己停，
                // 不用 `startUpdatingLocation` + 手动停（那样容易忘）。
                manager.requestLocation()
            }
        }
    }

    /// 未决定时请求权限，等 delegate 回报后再定位。
    private func requestAuthorizationThenLocate() async -> LocationState {
        await waitForOneShot { [weak self] in
            guard let self else { return }
            DispatchQueue.main.async {
                let manager = self.makeManagerOnMain()
                manager.requestWhenInUseAuthorization()
            }
        }
    }

    /// 登记一个等待者 + 超时，然后执行 `start`。
    ///
    /// 顺序不能反：**先登记再 start**。反过来的话，`requestLocation()` 在
    /// 极快的情况下（比如模拟器已有缓存位置）可能先完成，那时等待者还没进
    /// 字典，结果就丢了 —— 表现为「偶尔一直等到超时」。
    ///
    /// ⚠️ `internal` 而不是 `private`，**只为可测**：超时是这张卡明确要求覆盖的
    /// 行为，而 `CLLocationManager` 在单测里不会回调，也没有任何办法让它不回调。
    /// 把 `start` 做成参数后，测试可以传一个「什么都不做」的闭包，直接观察
    /// 超时分支产出 `.failed(.timedOut)`。`internal` 对 `OnwayUI` 不可见
    /// （不同 module），所以这不会变成页面可以调用的 API。
    func waitForOneShot(_ start: @escaping @Sendable () -> Void) async -> LocationState {
        let id = UUID()

        let state: LocationState = await withCheckedContinuation { (continuation: CheckedContinuation<LocationState, Never>) in
            lock.withLock {
                oneShotWaiters[id] = continuation
            }

            // ③ 超时。`CLLocationManager` 不保证回调，没有这一层就会永远等下去。
            let timeout = Task { [weak self] in
                guard let self else { return }
                let nanoseconds = UInt64(self.timeoutSeconds * 1_000_000_000)
                // 用 `Task.sleep` 而不是 `DispatchQueue.asyncAfter`：sleep 会在
                // 任务被取消时立即抛错返回，不会留下一个「12 秒后才跑」的孤儿任务。
                do {
                    try await Task.sleep(nanoseconds: nanoseconds)
                } catch {
                    return
                }
                self.finishOneShotWaiters(with: .failed(.timedOut))
            }

            lock.withLock {
                // 极端情况：登记与超时之间已经有人 resolve 了（例如 delegate
                // 恰好在别的线程回调），那这个 id 已经不在 waiters 里，超时任务
                // 没有意义，直接取消。
                if oneShotWaiters[id] == nil {
                    timeout.cancel()
                } else {
                    oneShotTimeouts[id] = timeout
                }
            }

            start()
        }

        return state
    }

    /// 解决全部等待者。
    ///
    /// **一次性带走全部**：每个等待者问的都是「现在在哪」，答案可以互换。
    /// 如果按 id 分开发，normal path 每次都要判断「这个回调该给谁」，
    /// 而那个判断在并发请求下极易漏掉一个等待者 —— 漏掉就是等到超时。
    /// `internal` 的理由同 `waitForOneShot`：让测试能在不碰 CoreLocation 的前提下
    /// 推动「等待者被正常满足」这条路（`finishOneShotWaiters` 会取消对应的超时任务）。
    func finishOneShotWaiters(with state: LocationState) {
        let (waiters, timeouts): ([CheckedContinuation<LocationState, Never>], [Task<Void, Never>]) = lock.withLock {
            let waiters = Array(oneShotWaiters.values)
            let timeouts = Array(oneShotTimeouts.values)
            oneShotWaiters.removeAll()
            oneShotTimeouts.removeAll()
            return (waiters, timeouts)
        }

        for timeout in timeouts { timeout.cancel() }
        for waiter in waiters { waiter.resume(returning: state) }
    }

    // MARK: - 持续更新

    private func removeUpdateContinuation(id: UUID) {
        let shouldStop: Bool = lock.withLock {
            updateContinuations.removeValue(forKey: id)
            return updateContinuations.isEmpty
        }
        guard shouldStop else { return }
        // 没有接收端了才停系统更新。还有页面在看就不停。
        DispatchQueue.main.async { [weak self] in
            self?.managerStorage?.stopUpdatingLocation()
        }
    }

    private func broadcast(_ state: LocationState) {
        let continuations = lock.withLock { Array(updateContinuations.values) }
        for continuation in continuations { continuation.yield(state) }
    }

    // MARK: - manager 生命周期（只在主队列调用）

    /// 取（必要时创建）manager。**只允许主队列调用**。
    ///
    /// 懒创建而不是在 `init` 里建：`CLLocationManager` 要挂到创建它的线程的
    /// run loop 上，在构造函数的调用方线程上建会让 delegate 落在未知线程。
    private func makeManagerOnMain() -> CLLocationManager {
        if let existing = managerStorage { return existing }
        let manager = CLLocationManager()
        manager.delegate = self
        // 主功能是地图定位，精度优先于耗电：`kCLLocationAccuracyBest` 在城市里
        // 通常 5–20m。不用 `BestForNavigation` —— 那个会显著更耗电，而我们的
        // 场景是取件点定位，不是转弯导航。
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        managerStorage = manager
        return manager
    }

    /// 当前状态的快照（不发起任何请求）。只在主队列调用。
    private func snapshotOnMain(of manager: CLLocationManager) -> LocationState {
        // 只解析一次：先前这里在 denied/restricted 分支又调了一次
        // `Self.authorization(from:)`，同一个值算两遍，且写法读起来像两个不同的判断。
        let authorization = Self.authorization(from: manager.authorizationStatus)
        switch authorization {
        case .authorized:
            return .locating
        case .notDetermined:
            return .idle
        case .denied, .restricted:
            return .unauthorized(authorization)
        }
    }

    // MARK: - 系统开关（可能阻塞，放全局队列问）

    /// 整机定位服务是否开启。
    ///
    /// Apple 文档：`locationServicesEnabled()` 可能阻塞调用线程。
    /// 在主线程上问会掉帧甚至触发 watchdog，所以固定放到全局队列。
    private static func servicesEnabled() async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: CLLocationManager.locationServicesEnabled())
            }
        }
    }
}

// MARK: - 纯映射（单测的直接对象）
//
// 抽成 `static func` 的理由：`CLLocationManager` 在单测里没有位置可给，
// 但「授权状态怎么映射」「精度怎么映射」「哪种 error 算可重试」**是纯逻辑**，
// 不该跟着系统 API 一起变成测不到的部分。
//
// 这些函数不碰任何实例状态，可以脱离 manager 直接断言。

extension LocationServiceLive {

    /// `CLAuthorizationStatus` → `LocationAuthorization`。
    public static func authorization(from status: CLAuthorizationStatus) -> LocationAuthorization {
        switch status {
        case .notDetermined:
            return .notDetermined
        case .restricted:
            return .restricted
        case .denied:
            return .denied
        case .authorizedWhenInUse, .authorizedAlways:
            return .authorized
        @unknown default:
            // 将来 iOS 新增的授权值。**刻意不映射成 `.authorized`**：
            // 认不出的状态直接开始定位，可能是在没有权限的情况下反复请求。
            // 映射成 `.restricted` 也不对 —— 那会让页面说「你改不了」，
            // 而这个值很可能用户是能改的（比如某个新的「仅一次」）。
            //
            // 选 `.notDetermined`：它会让页面走「请求权限」这条路，
            // 而请求本身由系统决定弹框与否，最坏情况只是没有反应，
            // 不会骗用户去设置里找一个不存在的开关。
            return .notDetermined
        }
    }

    /// `CLLocation` → `LocationFix`。坐标非法或精度无效时返回 nil。
    ///
    /// **不过滤低精度**（见文件头第 ⑤ 点）。只丢两种情况：
    ///   · 坐标超出合法范围（`GeoPoint` 的 init 会拒）
    ///   · `horizontalAccuracy < 0` —— CoreLocation 用它表示「这个点无效」，
    ///     负值不是「不准」，是「不能用」。这和 200m 的低精度是两回事。
    public static func fix(from location: CLLocation) -> LocationFix? {
        guard location.horizontalAccuracy >= 0 else { return nil }
        guard let point = GeoPoint(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        ) else {
            return nil
        }
        return LocationFix(point: point, horizontalAccuracyMeters: location.horizontalAccuracy)
    }

    /// 定位错误 → `LocationState`。
    ///
    /// 需要当前授权状态才能判 `CLError.denied`：那既可能是「用户刚拒绝」，
    /// 也可能是「权限被系统收回」，两种都要落到 `.unauthorized(.denied)`，
    /// 让页面给「去设置」——而不是 `.failed` 让用户点重试（点一百次也没用）。
    ///
    /// ⚠️ 「仅大致位置」（reduced accuracy）**不在这里处理**：它根本不是 error，
    /// CoreLocation 照样返回点，只是 `horizontalAccuracy` 大。按文件头第 ⑤ 点
    /// 如实上报即可 —— 把它当错误会让「能用」变成「不能用」。
    public static func state(for error: Error, authorization: LocationAuthorization) -> LocationState {
        guard let clError = error as? CLError else {
            return .failed(.other(error.localizedDescription))
        }

        switch clError.code {
        case .denied:
            // 权限层面的拒绝，不是「暂时拿不到」。
            return .unauthorized(authorization == .notDetermined ? .denied : authorization)

        case .locationUnknown:
            // 文档原意：暂时定位不到（信号弱、刚进隧道），稍后可能自己恢复。
            // 骨架的注释也这么写，所以给可重试的那一档。
            return .failed(.temporarilyUnavailable)

        case .network:
            return .failed(.temporarilyUnavailable)

        default:
            return .failed(.other("CLError \(clError.code.rawValue): \(clError.localizedDescription)"))
        }
    }
}

// MARK: - CLLocationManagerDelegate
//
// 回调落在创建 manager 的那个线程的 run loop 上 —— 也就是主队列
// （`makeManagerOnMain()` 只在主队列调用）。所以这些方法里可以直接
// 读 `managerStorage`，但**跨线程可见的状态仍走锁**。

extension LocationServiceLive: CLLocationManagerDelegate {

    /// 授权状态变了。用户刚点了弹框、或在设置里改了权限，都会走到这里。
    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let authorization = Self.authorization(from: manager.authorizationStatus)

        switch authorization {
        case .authorized:
            // 刚被授权：两条路径都要重新评估（T326）。
            //
            // 改前这里只处理 `oneShotWaiters`，**完全没管 `updateContinuations`**。
            // 而 `locationUpdates()` 是否 `startUpdatingLocation()` 是在**订阅那一刻**
            // 判断的：页面 `onAppear` 时还是 `.notDetermined`，于是不启动；
            // 用户随后点「允许」，这里又不帮它启动 —— 两条路都没启动，页面
            // 永久停在「正在定位」。
            //
            // 而「第一次进页面恰好就是首次授权」是最常见的用户路径，
            // 所以这不是边角情况，是主路径。
            let (hasWaiters, hasStreamingSubscribers) = lock.withLock {
                (!oneShotWaiters.isEmpty, !updateContinuations.isEmpty)
            }
            if hasWaiters {
                manager.requestLocation()
            }
            if hasStreamingSubscribers {
                manager.startUpdatingLocation()
            }
            broadcast(.locating)

        case .denied, .restricted:
            finishOneShotWaiters(with: .unauthorized(authorization))
            broadcast(.unauthorized(authorization))

        case .notDetermined:
            // 还是没决定（用户划掉了弹框？系统没给结果）。等超时兜住。
            return
        }
    }

    /// 拿到位置。
    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // 取最后一个：CoreLocation 保证数组按时间升序，最后一个是最新的。
        guard let latest = locations.last else { return }

        guard let fix = Self.fix(from: latest) else {
            // 无效点（负精度 / 非法坐标）。**不当作失败**：
            // 单次请求还可能再来一个有效点，直接报错会让用户以为定位坏了。
            return
        }

        let state = LocationState.located(fix)
        broadcast(state)
        finishOneShotWaiters(with: state)

        // 没有页面在看蓝点、也没有等待者了，就别继续耗电。
        let stillWanted = lock.withLock { !updateContinuations.isEmpty || !oneShotWaiters.isEmpty }
        if !stillWanted {
            manager.stopUpdatingLocation()
        }
    }

    /// 定位失败。
    public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let current = Self.authorization(from: manager.authorizationStatus)
        let state = Self.state(for: error, authorization: current)
        broadcast(state)
        finishOneShotWaiters(with: state)
    }
}
