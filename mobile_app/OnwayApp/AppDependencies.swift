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
            // 定位**不跟 mode 走**，见 `location` 属性注释。
            self.location = LocationServiceLive()

        case .live(let config):
            // 真接口需要 token。这里用一个共享的 tokenStore，
            // 由 AuthViewModel 在登录后写入。
            //
            // ⚠️ 目前 tokenStore 是内存实现 —— 进程重启就丢 token。
            // 接真后端时要换成 Keychain 实现，否则每次启动都要重新登录。
            let tokenStore = InMemoryAuthTokenStore()
            let client = HTTPClient(
                baseURL: config.baseURL,
                timeoutSeconds: config.timeoutSeconds
            )
            let authed = AuthenticatedHTTPClient(client: client, tokenStore: tokenStore)

            self.auth = AuthRepositoryLive(
                baseURL: config.baseURL,
                timeoutSeconds: config.timeoutSeconds
            )
            self.orders = OrderRepositoryLive(client: authed)
            self.requests = RequestRepositoryLive(http: authed)
            self.routes = RouteRepositoryLive(client: authed)
            self.carry = CarryRepositoryLive(client: authed)
            self.location = LocationServiceLive()

        case .mixed(let mixed):
            self.auth = Self.makeAuth(mixed.auth)
            self.orders = Self.makeOrders(mixed.orders)
            self.requests = Self.makeRequests(mixed.requests)
            self.routes = Self.makeRoutes(mixed.routes)
            self.carry = Self.makeCarry(mixed.carry)
            // 定位**不跟 mode 走**，见 `location` 属性注释。
            self.location = LocationServiceLive()
        }
    }

    // MARK: - 逐项工厂
    //
    // 每个方法都接受一个 `Route`，`.mock` 走内存实现，`.live` 走真接口。
    // 过渡期（后端只做好了一半）用这些逐个切换，不必等全部完成。

    private static func makeAuth(_ route: AppEnvironment.Mixed.Route) -> any AuthRepository {
        switch route {
        case .mock:
            return makeAuthMock()
        case .live(let config):
            return AuthRepositoryLive(
                baseURL: config.baseURL,
                timeoutSeconds: config.timeoutSeconds
            )
        }
    }

    private static func makeAuthMock() -> AuthRepositoryMock {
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

    private static func makeOrders(_ route: AppEnvironment.Mixed.Route) -> any OrderRepository {
        switch route {
        case .mock:
            return OrderRepositoryMock()
        case .live(let config):
            let client = HTTPClient(
                baseURL: config.baseURL,
                timeoutSeconds: config.timeoutSeconds
            )
            let tokenStore = InMemoryAuthTokenStore()
            return OrderRepositoryLive(
                client: AuthenticatedHTTPClient(client: client, tokenStore: tokenStore)
            )
        }
    }

    private static func makeRequests(_ route: AppEnvironment.Mixed.Route) -> any RequestRepository {
        switch route {
        case .mock:
            return RequestRepositoryMock()
        case .live(let config):
            let client = HTTPClient(
                baseURL: config.baseURL,
                timeoutSeconds: config.timeoutSeconds
            )
            let tokenStore = InMemoryAuthTokenStore()
            return RequestRepositoryLive(
                http: AuthenticatedHTTPClient(client: client, tokenStore: tokenStore)
            )
        }
    }

    private static func makeRoutes(_ route: AppEnvironment.Mixed.Route) -> any RouteRepository {
        switch route {
        case .mock:
            return RouteRepositoryMock()
        case .live(let config):
            let client = HTTPClient(
                baseURL: config.baseURL,
                timeoutSeconds: config.timeoutSeconds
            )
            let tokenStore = InMemoryAuthTokenStore()
            return RouteRepositoryLive(
                client: AuthenticatedHTTPClient(client: client, tokenStore: tokenStore)
            )
        }
    }

    private static func makeCarry(_ route: AppEnvironment.Mixed.Route) -> any CarryRepository {
        switch route {
        case .mock:
            return CarryRepositoryMock()
        case .live(let config):
            let client = HTTPClient(
                baseURL: config.baseURL,
                timeoutSeconds: config.timeoutSeconds
            )
            let tokenStore = InMemoryAuthTokenStore()
            return CarryRepositoryLive(
                client: AuthenticatedHTTPClient(client: client, tokenStore: tokenStore)
            )
        }
    }

}

