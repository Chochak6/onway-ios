import XCTest
@testable import OnwayData
import OnwayDomain

/// `RouteRepository.fetchMyRoutes()` 契约断言（T492）。
///
/// 补协议方法的目的是让「Live 漏实现」在**编译期**就红。这里钉的是运行期语义：
/// - Mock（seeded）：返回当前账号的路线（与既有 fetchMyRoutes 语义一致）
/// - Live：后端尚无路线查询接口（BACKEND-SPEC 只有 POST /routes），
///   必须抛 `dependencyUnavailable(retryable: false)`——明确未就绪，
///   绝不返回空数组冒充「没有路线」。接口定稿后本断言随实现一起更新。
final class RouteRepositoryFetchMyRoutesContractTests: XCTestCase {

    func testMockSeededReturnsCurrentUsersRoutes() async throws {
        let mock = RouteRepositoryMock.seeded()
        let routes = try await mock.fetchMyRoutes()
        XCTAssertEqual(routes.count, 2)
        XCTAssertEqual(Set(routes.map(\.routeId)), ["R-SEED-1", "R-SEED-2"])
    }

    func testLiveThrowsDependencyUnavailableNotImplemented() async {
        // B 方案在发任何请求前就抛 dependencyUnavailable（不打网），
        // 构造只用与 Live 测试同一套件（StubTokenStore 已在测试 target 定义）。
        let http = HTTPClient(baseURL: URL(string: "https://stub.onway.test")!)
        let live = RouteRepositoryLive(
            client: AuthenticatedHTTPClient(client: http, tokenStore: ContractStubTokenStore())
        )

        do {
            _ = try await live.fetchMyRoutes()
            XCTFail("Live 在后端接口未定稿前必须抛 dependencyUnavailable，不许返回空数组假成功")
        } catch let error as AppError {
            XCTAssertEqual(error, .dependencyUnavailable(retryable: false))
        } catch {
            XCTFail("期望 AppError.dependencyUnavailable，实际 \(error)")
        }
    }

    func testMockEmptyStoreReturnsEmptyNotThrow() async throws {
        let mock = RouteRepositoryMock(routes: [])
        let routes = try await mock.fetchMyRoutes()
        XCTAssertTrue(routes.isEmpty)
    }
}

/// 本文件私有 token 存储（不共用另一个测试文件的 file-private 定义）。
private final class ContractStubTokenStore: AuthTokenStore, @unchecked Sendable {
    private var token: String? = "stub-token"
    func read() throws -> String? { token }
    func write(_ token: String) throws { self.token = token }
    func clear() throws { token = nil }
}
