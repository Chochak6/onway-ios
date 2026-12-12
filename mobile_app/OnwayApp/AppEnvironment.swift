// OnwayApp —— 依赖注入的唯一入口
//
// ═══════════════════════════════════════════════════════════════════════════
// 这个文件解决什么问题
// ═══════════════════════════════════════════════════════════════════════════
//
// 前端现在跑在 Mock 上（没有后端）。但**切换必须是改一行**，不是满仓库找
// `Mock` 再逐个替换 —— 那样一定会漏，而且漏在没人测到的地方。
//
// 所以：
//   · 所有仓储都在这里构造
//   · 由 `AppEnvironment.mode` 决定用哪套实现
//   · 业务代码只依赖 `OnwayDomain` 的协议，**从不认识具体类型**
//
// ─────────────────────────────────────────────────────────────────
// 后端做好了之后怎么切
// ─────────────────────────────────────────────────────────────────
//
//   把 `mode` 从 `.mock` 改成 `.live(BackendConfig(...))`，完事。
//
//   如果只切一部分（比如只有 Auth 接通了），用 `.mixed` —— 它允许
//   每个仓储单独指定，不必等后端全做完。
//
// ─────────────────────────────────────────────────────────────────
// 为什么不用环境变量 / xcconfig
// ─────────────────────────────────────────────────────────────────
//
//   · 环境变量在 iOS 真机上没有；模拟器能设，真机不能，等于只在测试里有效
//   · xcconfig 能做，但它把「用哪套」藏进了构建配置，出问题时第一眼看不出
//
//   一个文件里的一个 `mode` 常量，改起来最直接，也最好 review。

import Foundation
import OnwayData
import OnwayDomain

// MARK: - 环境

/// App 的运行环境。**改这里切换 Mock / 真接口。**
enum AppEnvironment {

    /// 当前模式。
    ///
    /// ⚠️ 切换点只有这一行。
    static let mode: Mode = .mock

    // MARK: 模式

    enum Mode {
        /// 全部走内存 Mock。**没有后端时用这个。**
        case mock
        /// 全部走真接口。
        case live(BackendConfig)
        /// 逐仓储指定。用于「后端只接通了一部分」的过渡期。
        case mixed(Mixed)
    }

    /// 逐仓储指定。
    ///
    /// 每一项为 `nil` 时回落到 `.mock` —— 过渡期不该因为漏配一个仓储
    /// 就让 App 崩掉，回落到 Mock 至少还能跑。
    ///
    /// ─────────────────────────────────────────────────────────────
    /// 为什么 `location` 也是这一组里的一员（T245）
    /// ─────────────────────────────────────────────────────────────
    ///
    /// `.mixed` 的用途是「后端没好的部分用 mock，好了的切 live」。
    /// 而定位是**纯客户端能力**（CoreLocation），不依赖任何后端接口 ——
    /// 它恰恰是最该在 `.mixed` 下单独切到 Live 的一项。
    ///
    /// 缺了它，调试真实定位（蓝点、权限弹框的实际表现）时只能整体切
    /// `.live`，那会把还没接通的后端接口一起带上：于是为了点一个地图，
    /// 得先让所有列表都能请求成功。
    struct Mixed {
        var auth: Route = .mock
        var orders: Route = .mock
        var requests: Route = .mock
        var routes: Route = .mock
        var carry: Route = .mock
        /// 定位。详见本类型文档注释。
        var location: Route = .mock

        enum Route {
            case mock
            case live(BackendConfig)
        }
    }
}

// MARK: - 后端配置

/// 真接口的连接参数。
struct BackendConfig: Sendable {

    let baseURL: URL
    /// 单请求超时（秒）。弱网下无限等 = 用户看着转圈不知道发生了什么。
    let timeoutSeconds: TimeInterval

    init(baseURL: URL, timeoutSeconds: TimeInterval = 30) {
        self.baseURL = baseURL
        self.timeoutSeconds = timeoutSeconds
    }

    /// 本地开发地址。与 `docs/backend/README.md` 的默认端口一致。
    static let local = BackendConfig(
        baseURL: URL(string: "http://localhost:8080") ?? URL(fileURLWithPath: "/")
    )
}
