// OnwayApp —— 依赖容器
//
// ═══════════════════════════════════════════════════════════════════════════
// 这个文件是「Mock → 真接口」切换的唯一落点
// ═══════════════════════════════════════════════════════════════════════════
//
// 业务代码只依赖 `OnwayDomain` 的协议，从不认识 `*Mock` / `*Live` 具体类型。
// 要换实现，改 `AppEnvironment.mode` 一行，这个文件里的分支自动生效。
//
// ─────────────────────────────────────────────────────────────────
// 怎么加第五个、第六个仓储
// ─────────────────────────────────────────────────────────────────
//
//   1. 在 `Sources/OnwayDomain/Repositories.swift` 加协议
//   2. 在这个文件加一个 `let`，在两个工厂方法里各加一行
//   3. 在 `AppEnvironment.Mixed` 加一个字段
//
//   不要在别处 new 具体类型 —— 那样切换就会漏掉那一处，而且漏在没人测的地方。
//
//   ⚠️ 唯一入口收口（T435）：五仓储只能在本文件 new；live/mixed 的真接口栈
//   只能经 `LiveStack` 工厂构造（同一 tokenStore、同一 HTTPClient）。
//   别处 new `*Live` 仓储或自建 `HTTPClient`/`AuthenticatedHTTPClient`/
//   `InMemoryAuthTokenStore` 都算第二入口，gate G-31 会红。
//   替代三段式：① `AppEnvironment.mode` 切 `.live(.local/.lan/.prod)`（URL
//   只改 `BackendConfig` 预置）；② 只接一部分用 `.mixed` 逐项指定；
//   ③ 页面要拿依赖一律经 `AppDependencies` 的公开属性，不自建。
//
// ─────────────────────────────────────────────────────────────────
// 为什么用 class 而不是 struct
// ─────────────────────────────────────────────────────────────────
//
//   仓储实现里有可变状态（Mock 的内存数据），需要引用语义。
//   容器本身无状态，但装的东西有，所以容器跟着用 class 更直观。

import Foundation
import OnwayData
import OnwayDomain
import OnwayUI

/// 全 App 的依赖集合。**在 App 启动时构造一次，之后只读。**
@MainActor
final class AppDependencies {

    // MARK: - 仓储

    let auth: any AuthRepository
    let orders: any OrderRepository
    let requests: any RequestRepository
    let routes: any RouteRepository
    let carry: any CarryRepository

    /// 认证 token 的存储。**全 App 唯一一份。**
    ///
    /// T557：此前 mock 分支没有 tokenStore，认证流程在 `AuthFlowRoot` 里
    /// 自建了一份（G-31 的既有豁免），于是「登录写入的那份」与「仓储读取的
    /// 那份」是两个实例。mock 下没人读所以没出过事，但这正是 G-31 要防的
    /// 登录态分裂。现在收进容器：mock 一份内存实现，live/mixed 复用
    /// `LiveStack` 里那份，认证流程与冷启动恢复共用同一实例。
    let tokenStore: any AuthTokenStore

    /// 定位能力（M-03-02：定位是地图选点的主功能）。
    ///
    /// 单独一项而不是塞进某个仓储：它不是「业务数据读写」，
    /// 而是设备能力，页面直接消费（`MapPickerView(locationProvider:)`）。
    ///
    /// ## 为什么定位不跟 `AppEnvironment.mode` 走
    ///
    /// 其余五项（auth / orders / requests / routes / carry）都取决于**后端在哪**，
    /// 所以 mode 决定它们走 Mock 还是 Live 是对的。
    ///
    /// 但定位不是后端能力，是**设备能力**：CoreLocation 在任何模式下都在，
    /// 与有没有后端毫无关系。此前 `.mock` / `.mixed` 一律给 Mock 桩，
    /// 后果是 App 里的「用我的当前位置」永远返回固定坐标 `(3.1390, 101.6869)`，
    /// 权限弹框从不出现、`TCC.db` 里没有记录 —— 也就是说
    /// `Info.plist` 的 `NSLocationWhenInUseUsageDescription` 从未被触发过。
    ///
    /// 那是 T279 报的问题：T226 / T232 / T244 三张卡都只到代码层，
    /// 真机上定位其实一直没通。所以这里改成**所有模式都走真实实现**。
    ///
    /// 需要假定位的场景（`#Preview`、快照测试）由调用处显式传
    /// `PreviewLocationProvider`，而不是靠 mode 暗中替换 —— 显式传参不会骗过人。
    let location: any LocationProviding

    // MARK: - 初始化

    /// 按 `AppEnvironment.mode` 构造全部仓储。
    init(mode: AppEnvironment.Mode = AppEnvironment.mode) {
        switch mode {
        case .mock:
            let authMock = Self.makeAuthMock()
            self.auth = authMock
            // T430 仅种子预置：mock 分支走全状态种子；工厂/URL/mode 分支不在本卡范围（T435 收口）。
            self.orders = OrderRepositoryMock.seeded()
            self.requests = RequestRepositoryMock.seeded()
            self.routes = RouteRepositoryMock.seeded()
            self.carry = CarryRepositoryMock.seeded()
            // mock 没有真后端，token 只在本进程内存里，进程重启即失（与 LiveStack 注释同一取舍）。
            self.tokenStore = InMemoryAuthTokenStore()
            // 定位**不跟 mode 走**，见 `location` 属性注释。
            self.location = LocationServiceLive()

        case .live(let config):
            // 真接口栈只经 LiveStack 工厂：五仓共享同一 tokenStore 与
            // HTTPClient，登录写入一次、四仓都读得到（见 LiveStack 注释）。
            let stack = LiveStack(config: config)
            self.auth = stack.makeAuth()
            self.orders = stack.makeOrders()
            self.requests = stack.makeRequests()
            self.routes = stack.makeRoutes()
            self.carry = stack.makeCarry()
            // 四仓读的就是这一份 tokenStore，认证流程也必须用同一份，
            // 否则登录写入与仓储读取分裂（G-31 的核心原因）。
            self.tokenStore = stack.tokenStore
            self.location = LocationServiceLive()

        case .mixed(let mixed):
            // mixed 同样收口：所有 live 项共用一个 LiveStack 工厂实例，
            // 不再每仓各 new 一份 tokenStore（那会登录态分裂：
            // 一仓登录写了 token，另一仓读到的是另一个空 store）。
            // 没有任何 live 项时工厂不构造（纯 Mock 时零开销）。
            let stack = LiveStack(mixed: mixed)
            self.auth = stack.makeAuth(mixed.auth)
            self.orders = stack.makeOrders(mixed.orders)
            self.requests = stack.makeRequests(mixed.requests)
            self.routes = stack.makeRoutes(mixed.routes)
            self.carry = stack.makeCarry(mixed.carry)
            self.tokenStore = stack.tokenStore
            // 定位**不跟 mode 走**，见 `location` 属性注释。
            self.location = LocationServiceLive()
        }
    }

    // MARK: - 真接口栈工厂（唯一入口）
    //
    // live 与 mixed 的真接口仓储**只能**经这里构造：一个 `LiveStack` 实例
    // 内部持有一份 `InMemoryAuthTokenStore` 和一份 `HTTPClient`，
    // 四个带认证的仓储共用同一份 `AuthenticatedHTTPClient`。
    // 这样登录写入的 token 五仓共享——不再每仓各 new 一份 store
    // （旧写法会让一仓登录、另一仓 401）。
    //
    // ⚠️ auth 仓例外：`AuthRepositoryLive` 自持 `URLSession`、自拼请求，
    // 且登录/注册接口本身不带 token，不吃 `AuthenticatedHTTPClient`。
    // 它仍只在这一处 new（gate G-31 的白名单含本文件），并注明原因。

    /// 一次真接口栈：同一 tokenStore + 同一 HTTPClient 派生四仓。
    struct LiveStack {
        let config: BackendConfig
        let tokenStore: InMemoryAuthTokenStore
        let authedClient: AuthenticatedHTTPClient

        init(config: BackendConfig) {
            precondition(config.isUsable, "BackendConfig 未填可用 URL（prod 占位空串不能直接 live）：\(config.baseURL)")
            self.config = config
            // ⚠️ 目前 tokenStore 是内存实现 —— 进程重启就丢 token。
            // 接真后端时要换成 Keychain 实现，否则每次启动都要重新登录。
            self.tokenStore = InMemoryAuthTokenStore()
            self.authedClient = AuthenticatedHTTPClient(
                client: HTTPClient(
                    baseURL: config.resolvedBaseURL,
                    timeoutSeconds: config.timeoutSeconds
                ),
                tokenStore: tokenStore
            )
        }

        /// mixed 入口：用第一个 live 项的 config 建栈；全 mock 时退回 local
        /// 预置占位（栈根本不会被用到，`make*` 都走 mock 分支）。
        init(mixed: AppEnvironment.Mixed) {
            let firstLive: BackendConfig? = [
                mixed.auth, mixed.orders, mixed.requests, mixed.routes, mixed.carry,
            ].compactMap { route in
                if case .live(let config) = route { return config }
                return nil
            }.first
            self.init(config: firstLive ?? .local)
        }

        func makeAuth() -> any AuthRepository {
            AuthRepositoryLive(
                baseURL: config.resolvedBaseURL,
                timeoutSeconds: config.timeoutSeconds
            )
        }

        func makeOrders() -> any OrderRepository {
            OrderRepositoryLive(client: authedClient)
        }

        func makeRequests() -> any RequestRepository {
            RequestRepositoryLive(http: authedClient)
        }

        func makeRoutes() -> any RouteRepository {
            RouteRepositoryLive(client: authedClient)
        }

        func makeCarry() -> any CarryRepository {
            CarryRepositoryLive(client: authedClient)
        }

        // MARK: mixed 逐项

        func makeAuth(_ route: AppEnvironment.Mixed.Route) -> any AuthRepository {
            switch route {
            case .mock: return AppDependencies.makeAuthMock()
            case .live: return makeAuth()
            }
        }

        func makeOrders(_ route: AppEnvironment.Mixed.Route) -> any OrderRepository {
            switch route {
            case .mock: return OrderRepositoryMock()
            case .live: return makeOrders()
            }
        }

        func makeRequests(_ route: AppEnvironment.Mixed.Route) -> any RequestRepository {
            switch route {
            case .mock: return RequestRepositoryMock()
            case .live: return makeRequests()
            }
        }

        func makeRoutes(_ route: AppEnvironment.Mixed.Route) -> any RouteRepository {
            switch route {
            case .mock: return RouteRepositoryMock()
            case .live: return makeRoutes()
            }
        }

        func makeCarry(_ route: AppEnvironment.Mixed.Route) -> any CarryRepository {
            switch route {
            case .mock: return CarryRepositoryMock()
            case .live: return makeCarry()
            }
        }
    }

    // T426（主干既有错误，非本卡引入）：类标 @MainActor 使本方法被主隔离，
    // nonisolated 的 LiveStack.makeAuth 同步调用必红。它只造一个无隔离状态的
    // `AuthRepositoryMock`（`@unchecked Sendable`），标 nonisolated 安全且不传染工厂签名。
    private nonisolated static func makeAuthMock() -> AuthRepositoryMock {
        #if DEBUG
        // Debug 构建预置一个账号，让开发与自动化不必走注册表单
        // （注册页在键盘弹起时按钮会盖住显示名字段，见 AppEnvironment 的注释）。
        return AuthRepositoryMock(
            seededEmail: "dev@onway.local",
            password: "Onway1234",
            userId: "U-DEV",
            displayName: "Meng"
        )
        #else
        return AuthRepositoryMock()
        #endif
    }

}

// MARK: - UI 自动化测试的自动登录（T557）

#if DEBUG
/// 启动时若带 `-uitest-autologin 1`，跳过登录页直接进入已认证态。
///
/// ## 为什么需要它
///
/// 模拟器的自动化文本输入会**重复投递**：8 位密码变成 24 个圆点（8×3）、
/// 邮箱变成 `dev@onway.localdev@onway.local`。登录走严格等值比对，重复输入
/// 必然 401。这不是 App 的缺陷，是自动化通道的缺陷，但它把**所有需要登录
/// 才能进的页面**的验证全堵死了（T503/T523/T539/T549/T551/T552 六张卡）。
///
/// ## 为什么不直接 `isAuthenticated = true`
///
/// 那会让自动化看到的状态与真实用户看到的状态不是同一条路径 ——
/// 真正的门禁（`restoreSession()` 里对 token 的 `exp`/`sub` 判定）
/// 就再也不会被任何验证覆盖到。这里走的是**真实的冷启动恢复链路**：
/// 写一枚结构合法的 JWT 进 tokenStore → `AuthViewModel.restoreSession()`
/// 按 `exp`/`sub` 判定 → 只有判定通过才进入已认证态。
/// 与用户关掉 App 再打开时的恢复走的是同一个方法、同一份 tokenStore。
///
/// ## 边界
///
/// - 只在 `#if DEBUG` 编译：Release 包里这段代码不存在，参数无效。
/// - 不带参数完全不做任何事：常量求值一次 `ProcessInfo.arguments`，无副作用。
/// - 不改产品运行时行为：登录页、注册页、真实登录全都不受影响。
enum UITestAutoLogin {

    /// 启动参数名。用法：`simctl launch <udid> <bundle> -uitest-autologin 1`
    static let argument = "-uitest-autologin"

    /// 环境变量名，作为启动参数的等价入口
    /// （`simctl launch` 不方便传参时可用 `SIMCTL_CHILD_ONWAY_UITEST_AUTOLOGIN=1`）。
    static let environmentKey = "ONWAY_UITEST_AUTOLOGIN"

    /// 本次启动是否要求自动登录。
    ///
    /// 接受三种写法，任一成立即可：
    /// - `-uitest-autologin 1`
    /// - `-uitest-autologin`（无值视为开）
    /// - 环境变量 `ONWAY_UITEST_AUTOLOGIN=1`
    ///
    /// 显式传 `0` / `false` 视为**关闭**，方便排查时确认「不带参数的行为」。
    static var isRequested: Bool {
        let environment = ProcessInfo.processInfo.environment
        if let raw = environment[environmentKey], isEnabled(raw) {
            return true
        }

        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument) else { return false }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else {
            // 只写了参数名、后面没有值：视为开。
            return true
        }
        return isEnabled(arguments[valueIndex])
    }

    private static func isEnabled(_ raw: String) -> Bool {
        switch raw.lowercased() {
        case "0", "false", "no", "off": return false
        default: return true
        }
    }

    /// 构造一枚**结构合法**的测试 JWT。
    ///
    /// 只求 `JWTPayloadReader` 能解出 `exp` 与 `sub`：客户端从不校验签名
    /// （`AuthViewModel.restoreSession` 的注释写明了原因——App 里放签名密钥
    /// 等于公开它）。所以第三段是占位串，不是伪造的凭证：
    /// 真后端收到它只会回 401，而 mock 模式根本不验。
    ///
    /// 有效期给 1 小时：足够跑完一轮 UI 自动化，短到不会在开发机上长期留着
    /// 一个「已登录」状态骗人。
    static func sessionToken(userId: String = "U-DEV", now: Date = Date()) -> String {
        let header = #"{"alg":"none","typ":"JWT"}"#
        let expiration = Int(now.addingTimeInterval(3600).timeIntervalSince1970)
        let payload = #"{"sub":"\#(userId)","exp":\#(expiration)}"#
        return "\(base64URL(header)).\(base64URL(payload)).uitest-autologin"
    }

    /// 标准 base64 → base64url（JWT 用 `-` `_`，不带 `=` 填充）。
    private static func base64URL(_ text: String) -> String {
        Data(text.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
#endif
