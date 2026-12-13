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
// 为什么不用 xcconfig
// ─────────────────────────────────────────────────────────────────
//
//   xcconfig 能做，但它把「用哪套」藏进了构建配置，出问题时第一眼看不出。
//
//   一个文件里的一个 `mode` 常量，改起来最直接，也最好 review。
//
// ─────────────────────────────────────────────────────────────────
// URL 改哪——唯一编辑面（T435）
// ─────────────────────────────────────────────────────────────────
//
//   后端地址只在下面 `BackendConfig` 的三个预置里改：`local` / `lan` / `prod`。
//   **别处不要出现后端 URL 字面量**（gate G-31 会拦第二入口）。
//   DEBUG 下可用环境变量 `ONWAY_API_BASE_URL` 覆盖预置（模拟器可设、
//   真机没有环境变量会自动回落预置），覆盖逻辑在 `resolvedBaseURL`，
//   只在 DEBUG 生效、Release 编译期剔除。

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
    struct Mixed {
        var auth: Route = .mock
        var orders: Route = .mock
        var requests: Route = .mock
        var routes: Route = .mock
        var carry: Route = .mock

        enum Route {
            case mock
            case live(BackendConfig)
        }
    }
}

// MARK: - 后端配置

/// 真接口的连接参数。**改 URL 只改这一处**（三个预置 + 下面的解析），
/// 别在全仓别处写后端地址字面量——gate G-31 防第二入口。
struct BackendConfig: Sendable {

    let baseURL: URL
    /// 单请求超时（秒）。弱网下无限等 = 用户看着转圈不知道发生了什么。
    let timeoutSeconds: TimeInterval

    init(baseURL: URL, timeoutSeconds: TimeInterval = 30) {
        self.baseURL = baseURL
        self.timeoutSeconds = timeoutSeconds
    }

    // MARK: - 三预置（唯一可改的 URL 面）

    /// 本地开发地址。与 `docs/backend/README.md` 的默认端口一致。
    static let local = BackendConfig(
        baseURL: URL(string: "http://localhost:8080") ?? URL(fileURLWithPath: "/")
    )

    /// 局域网真机联调地址。**占位**：填你 Mac 的局域网 IP 后真机直连本机
    /// 后端（模拟器里 localhost 指模拟器自己，连不到 Mac 上的服务）。
    static let lan = BackendConfig(
        baseURL: URL(string: "http://192.168.1.100:8080") ?? URL(fileURLWithPath: "/")
    )

    /// 生产地址。**占位空串 = 未填**：空时 `AppDependencies` 拒绝用它构造
    /// live 栈（见 `isUsable`），必须先把 https 地址填进来才能切 prod，
    /// 防止把占位地址当真地址上线。
    static let prod = BackendConfig(
        baseURL: URL(string: "") ?? URL(fileURLWithPath: "/")
    )

    /// 这个配置能不能拿来建 live 栈：URL 非空且带 http/https scheme。
    /// prod 占位空串在这里被拦下。
    var isUsable: Bool {
        guard let scheme = baseURL.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https")
            && baseURL.host(percentEncoded: false) != nil
    }

    // MARK: - DEBUG 环境变量覆盖

    /// 实际生效的 baseURL：DEBUG 下若设了 `ONWAY_API_BASE_URL` 且能解析成
    /// http/https URL，用它覆盖预置；否则回落预置（真机没有环境变量，
    /// Release 编译期整段剔除）。
    var resolvedBaseURL: URL {
        #if DEBUG
        return Self.resolvedBaseURL(preset: baseURL, environment: ProcessInfo.processInfo.environment)
        #else
        return baseURL
        #endif
    }

    /// 可测的纯函数版：`environment` 由调用方注入，单测直接喂假字典，
    /// 不依赖真实进程环境。规则：键存在且值能解析成 http/https URL → 用它；
    /// 键缺失 / 空串 / 非法 scheme → 回落预置。
    static func resolvedBaseURL(preset: URL, environment: [String: String]) -> URL {
        #if DEBUG
        guard let raw = environment["ONWAY_API_BASE_URL"]?.trimmingCharacters(in: .whitespaces),
              !raw.isEmpty,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host(percentEncoded: false) != nil
        else { return preset }
        return url
        #else
        return preset
        #endif
    }
}
