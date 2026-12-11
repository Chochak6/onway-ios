// OnwayDomain —— 定位能力的契约
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么定位要单独一个协议，而不是页面里直接 new 一个 CLLocationManager
// ═══════════════════════════════════════════════════════════════════════════
//
//   1. **页面层拿不到可测的东西。** `CLLocationManager` 在单测里没有位置可给，
//      而「权限被拒时页面怎么表现」是本项目明确要求的验收项（AC-M03-9）。
//      抽成协议后，注入一个「已拒绝」的桩就能测。
//
//   2. **Domain 不该依赖 CoreLocation。** 这个协议只说「有没有位置、准不准」，
//      用的是 `GeoPoint`。CoreLocation 的类型留在数据层，换平台不用改这里。
//
//   3. **权限状态必须是一等公民。** 用户明确要求定位是主功能 ——
//      那么「被拒绝」就不是「没数据」，而是一个要展示、要能恢复的状态。
//      用一个 `Bool` 表示「有没有位置」会把这件事丢掉。

import Foundation

/// 定位授权状态。
///
/// ## 为什么不是 Bool
///
/// 「有没有拿到位置」用 Bool 就够了，但产品要求区分四种情况，因为
/// **用户能做的动作不同**：
///
/// | 状态 | 用户能做什么 |
/// |---|---|
/// | 未决定 | 系统会弹权限框，直接请求即可 |
/// | 已拒绝 | 系统不再弹框，必须去设置里改 —— 页面要告诉他怎么去 |
/// | 受限 | 家长控制等外部限制，用户自己改不了，只能手动选点 |
/// | 已授权 | 正常拿位置 |
///
/// 用 Bool 的话，这四种会被压成「有 / 没有」，页面只能笼统说
/// 「无法定位」——而用户不知道该去设置还是该等。
public enum LocationAuthorization: Equatable, Sendable {
    /// 还没问过。系统会弹框。
    case notDetermined
    /// 用户拒绝了。**系统不再弹框**，只能去设置里改。
    case denied
    /// 受限（家长控制、MDM 等）。用户自己改不了。
    case restricted
    /// 已授权。
    case authorized

    /// 页面是否该显示「去设置开启定位」。
    ///
    /// `denied` 才显示 —— `notDetermined` 该直接请求，`restricted`
    /// 去设置也没用，说了只会让用户白跑一趟。
    public var shouldOfferSettingsShortcut: Bool {
        self == .denied
    }
}

/// 一次定位的结果。
///
/// 刻意**不**用 `CLLocation?`：那会把 CoreLocation 拖进 Domain，
/// 也让「准不准」这个信息在类型上消失。
public struct LocationFix: Equatable, Sendable {
    /// 位置。
    public let point: GeoPoint
    /// 水平精度（米）。越小越准。
    ///
    /// 做成一等字段而不是丢掉：城市里 GPS 漂移几十米很常见，
    /// 而取件点差 50 米就是差一个街区。页面要能据此提示用户微调。
    public let horizontalAccuracyMeters: Double

    public init(point: GeoPoint, horizontalAccuracyMeters: Double) {
        self.point = point
        self.horizontalAccuracyMeters = horizontalAccuracyMeters
    }

    /// 精度是否足够直接当作取件点。
    ///
    /// 阈值 100m 的依据：城市配送的取件点通常精确到楼栋，
    /// 而 GPS 在楼宇间漂移 30–50m 是常态。100m 以外基本就是
    /// 定位到了相邻街区，不该让用户直接接受。
    ///
    /// ## 为什么必须显式排除负值
    ///
    /// `CLLocation.horizontalAccuracy` 为负表示**这次定位无效**
    /// （CoreLocation 的约定）。而 `-1 <= 100` 是真 ——
    /// 只写 `<= 100` 会把「无效」判成「非常精确」，
    /// 然后拿一个根本没定到位的坐标当取件点。
    ///
    /// 这不是理论问题：我按 `<= 100` 写完，自己那条边界测试立刻报红。
    public var isPreciseEnoughToUse: Bool {
        guard horizontalAccuracyMeters >= 0 else { return false }
        return horizontalAccuracyMeters <= 100
    }
}

/// 定位失败的原因。
///
/// 分开是因为**可恢复性不同**：`temporarilyUnavailable` 值得重试，
/// `servicesDisabled` 重试一百次也没用，用户要去开系统定位服务。
public enum LocationFailure: Equatable, Sendable {
    /// 系统定位服务被关掉（不是 App 的权限，是整机开关）。
    case servicesDisabled
    /// 暂时拿不到（信号、室内）。**可重试**。
    case temporarilyUnavailable
    /// 超时。**可重试**。
    case timedOut
    /// 其它错误，带原始描述便于排查。
    case other(String)

    /// 重试是否有意义。
    ///
    /// 页面据此决定给「重试」还是给「去设置」——
    /// 给错按钮比不给更糟：用户点三次重试都失败，会以为 App 坏了。
    public var isRetryable: Bool {
        switch self {
        case .temporarilyUnavailable, .timedOut:
            return true
        case .servicesDisabled, .other:
            return false
        }
    }
}

/// 定位状态的完整表达。
///
/// ## 为什么是四态而不是「位置 + 错误」两个字段
///
/// 两个字段能表达 4 种组合，其中「既没有位置又有错误」和
/// 「正在定位但已经有旧位置」都是真实存在但**语义不同**的状态。
/// 用枚举后每种状态页面该画什么就是唯一的。
public enum LocationState: Equatable, Sendable {
    /// 还没开始 / 还没问权限。
    case idle
    /// 正在定位。**页面该显示加载，且不该让用户以为自己没定位权限**。
    case locating
    /// 拿到了。
    case located(LocationFix)
    /// 没权限。
    case unauthorized(LocationAuthorization)
    /// 有权限但没拿到。
    case failed(LocationFailure)

    /// 当前可用的位置（如果有）。
    ///
    /// 把「怎么从状态里取位置」收在这里，免得每个页面各写一遍 switch ——
    /// 那必然有人漏掉 `.locating` 分支。
    public var fix: LocationFix? {
        if case .located(let fix) = self { return fix }
        return nil
    }

    /// 是否该给「重试」按钮。
    public var canRetry: Bool {
        if case .failed(let failure) = self { return failure.isRetryable }
        if case .unauthorized(let auth) = self { return auth == .notDetermined }
        return false
    }
}

/// 定位能力。
///
/// 实现放在数据层（`OnwayData`），页面只依赖这个协议。
public protocol LocationProviding: Sendable {
    /// 当前授权状态。**同步可读** —— 页面首帧就要知道该显示蓝点还是提示。
    func authorization() async -> LocationAuthorization

    /// 请求一次定位。
    ///
    /// 未决定时会先弹权限框。已拒绝时**不弹框**，直接返回 `.unauthorized(.denied)` ——
    /// 调用方据此显示「去设置」。
    func currentLocation() async -> LocationState

    /// 持续定位流（拖动地图时蓝点要跟着动）。
    ///
    /// 返回 `AsyncStream` 而不是回调：调用方用 `for await` 消费，
    /// 页面消失时自动随着任务取消而停止 —— 回调式写法漏移除监听
    /// 会让已经销毁的页面继续收定位更新。
    func locationUpdates() -> AsyncStream<LocationState>
}
