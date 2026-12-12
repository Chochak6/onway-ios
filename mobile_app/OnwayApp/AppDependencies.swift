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
    /// ⚠️ `AppEnvironment.Mixed` 目前**没有** `location` 路由字段
    /// （那个类型不在本卡边界内）。所以 `.mixed` 分支一律用 Mock 桩 ——
    /// 否则要切换就只能改 AppEnvironment，那属于类型骨架。
    /// 若将来需要 mixed 下单独切定位，请 Lead 在 `Mixed` 里加 `var location: Route = .mock`，
    /// 然后把下面的 `makeLocationMock()` 换成 `makeLocation(mixed.location)`。
    let location: any LocationProviding

    // MARK: - 初始化

    /// 按 `AppEnvironment.mode` 构造全部仓储。
    init(mode: AppEnvironment.Mode = AppEnvironment.mode) {
        switch mode {
        case .mock:
            let authMock = Self.makeAuthMock()
            self.auth = authMock
            self.orders = OrderRepositoryMock()
            self.requests = RequestRepositoryMock()
            self.routes = RouteRepositoryMock()
            self.carry = CarryRepositoryMock()
            self.location = Self.makeLocationMock()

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
            self.requests = RequestRepositoryLive(client: authed)
            self.routes = RouteRepositoryLive(client: authed)
            self.carry = CarryRepositoryLive(client: authed)
            self.location = LocationServiceLive()

        case .mixed(let mixed):
            self.auth = Self.makeAuth(mixed.auth)
            self.orders = Self.makeOrders(mixed.orders)
            self.requests = Self.makeRequests(mixed.requests)
            self.routes = Self.makeRoutes(mixed.routes)
            self.carry = Self.makeCarry(mixed.carry)
            // Mixed 没有 location 路由字段（见属性注释），先用 Mock 桩。
            self.location = Self.makeLocationMock()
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
                client: AuthenticatedHTTPClient(client: client, tokenStore: tokenStore)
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

    // MARK: - 定位

    /// Mock 定位：固定吉隆坡市中心，让 UI 在没有真定位时也能演示。
    ///
    /// 为什么 Mock 必须**真的返回一个位置**而不是永远 `.idle`：
    /// 「用我的当前位置」是这一页的一等按钮，永远拿不到位置的话
    /// Mock 模式下它永远是禁用态 —— 那样连布局对不对都看不出来。
    private static func makeLocationMock() -> any LocationProviding {
        // 复用 OnwayUI 里那一个（`PreviewLocationProvider`），不再维护第二份。
        // 两份固定位置的桩迟早会漂移 —— 一处改了精度、另一处没改，
        // 于是 Mock 下截图与 Mock 下测试对不上，查起来毫无线索。
        PreviewLocationProvider()
    }
}

