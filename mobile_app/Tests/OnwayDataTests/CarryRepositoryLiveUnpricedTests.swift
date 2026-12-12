import XCTest
@testable import OnwayData
import OnwayDomain

/// `CarryRepositoryLive.monthlyEarnings` 对「未定价」与「真的读不到」的区分（T307）。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么这套测试必须存在
/// ─────────────────────────────────────────────────────────────────────────
///
/// T302 把 `totalAmount` 的口径改成了**派生值**：
///
///   `totalAmount` 非空 ⟺ `carrier_user_id IS NOT NULL` 且 `suggested_price_cents IS NOT NULL`
///
/// 而 `suggested_price_cents` 在**路线服务失败时就是 NULL**（BACKEND-SPEC §3.1）。
/// 所以「已送达 + 未定价」是**合法数据**，`totalAmount` 合法地为 `null`。
///
/// 旧代码用同一个 `guard` 把两种 null 一起当违约抛错 —— 后果是
/// **只要本月有一单路线失败，整月收益直接抛错、一单都看不到**。
///
/// 这两条用例分别钉住两个分支：
///   ① `totalAmount: null, suggestedPrice: null`      → 合法未定价，**不抛错**
///   ② `totalAmount: null, suggestedPrice: {cents:…}`  → 真异常，**抛 createdButUnreadable**
///
/// 断言的是**具体 `AppError` case**，不是「有没有抛错」——
/// 后者在区分逻辑写反时照样是绿的。
final class CarryRepositoryLiveUnpricedTests: XCTestCase {

    private static let stubBaseURL = URL(string: "https://stub.onway.test")!

    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    /// 造一个走 `URLProtocol` 拦截的 Live 实例（不依赖外网）。
    private func makeRepository() -> CarryRepositoryLive {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [StubURLProtocol.self]
        let http = HTTPClient(
            baseURL: Self.stubBaseURL,
            session: URLSession(configuration: session),
            timeoutSeconds: 5
        )
        return CarryRepositoryLive(
            client: AuthenticatedHTTPClient(client: http, tokenStore: StubTokenStore())
        )
    }

    /// 2026-11 整月，UTC。`deliveredAt` 落在这个区间内才会被计入。
    private var november: DateInterval {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let end = calendar.date(byAdding: .month, value: 1, to: start)!
        return DateInterval(start: start, end: end)
    }

    /// 造一页响应。`items` 由用例决定。
    private func page(_ items: String, total: Int) -> (HTTPURLResponse, Data) {
        let body = """
        {
          "items": [\(items)],
          "page": 1,
          "pageSize": 20,
          "total": \(total)
        }
        """
        let response = HTTPURLResponse(
            url: Self.stubBaseURL.appendingPathComponent("orders/mine"),
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        return (response, Data(body.utf8))
    }

    /// 已送达、总额可读的一单（用于构造「有一单正常 + 一单未定价」的混合场景）。
    private func pricedItem(orderId: String, cents: Int) -> String {
        """
        {
          "orderId": "\(orderId)",
          "status": "DELIVERED",
          "deliveredAt": "2026-11-15T08:00:00Z",
          "suggestedPrice": { "cents": \(cents), "currencyCode": "MYR" },
          "totalAmount": { "cents": \(cents), "currencyCode": "MYR" }
        }
        """
    }

    /// 已送达但**未定价**（路线服务失败）的一单：两个金额字段都是 null。
    private func unpricedItem(orderId: String) -> String {
        """
        {
          "orderId": "\(orderId)",
          "status": "DELIVERED",
          "deliveredAt": "2026-11-20T08:00:00Z",
          "suggestedPrice": null,
          "totalAmount": null
        }
        """
    }

    /// 已送达、有建议价但**没有总额** —— 该定价却没定价，属于真异常。
    private func anomalyItem(orderId: String) -> String {
        """
        {
          "orderId": "\(orderId)",
          "status": "DELIVERED",
          "deliveredAt": "2026-11-21T08:00:00Z",
          "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
          "totalAmount": null
        }
        """
    }

    // MARK: - 分支 ①：合法未定价 → 不抛错

    /// `totalAmount: null` + `suggestedPrice: null` → **不抛错**。
    ///
    /// 单独一单未定价时，本月没有任何可加的金额 —— 结果应是 0，
    /// 而不是抛错。这正是修之前会炸的场景。
    func testUnpricedOnlyDoesNotThrow() async throws {
        StubURLProtocol.handler = { [self] _ in page(unpricedItem(orderId: "U-1"), total: 1) }

        let money = try await makeRepository().monthlyEarnings(in: november)

        XCTAssertEqual(money.cents, 0, "一单都没定价时，收益应为 0，而不是抛错")
    }

    /// 混合场景：一单正常 + 一单未定价 → **只累加正常那单**，不抛错。
    ///
    /// 这条比上一条更强：它同时证明「未定价被跳过」和「正常单没被连带丢掉」。
    func testUnpricedIsSkippedAndPricedIsSummed() async throws {
        let items = [
            pricedItem(orderId: "P-1", cents: 1850),
            unpricedItem(orderId: "U-1"),
            pricedItem(orderId: "P-2", cents: 1200),
        ].joined(separator: ",")
        StubURLProtocol.handler = { [self] _ in page(items, total: 3) }

        let money = try await makeRepository().monthlyEarnings(in: november)

        XCTAssertEqual(
            money.cents, 3050,
            "未定价那单应被跳过；两单正常金额 1850 + 1200 = 3050"
        )
        XCTAssertEqual(money.currencyCode, "MYR")
    }

    // MARK: - 分支 ②：该定价却没定价 → 抛错

    /// `totalAmount: null` 但 `suggestedPrice != nil` → **抛 `createdButUnreadable`**。
    ///
    /// 这条守住「区分逻辑没有把真异常也一起放过」。
    /// 如果实现写成「只要 totalAmount 为 null 就跳过」，本用例会变绿 —— 那是错的。
    func testAnomalyStillThrows() async throws {
        StubURLProtocol.handler = { [self] _ in page(anomalyItem(orderId: "A-1"), total: 1) }

        do {
            _ = try await makeRepository().monthlyEarnings(in: november)
            XCTFail("有建议价却没有总额，属于服务端违约，必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(
                error, .createdButUnreadable,
                "应抛 createdButUnreadable，实际抛了别的 case"
            )
        }
    }

    /// 混合场景里夹一单异常 → 整体仍抛错（不能因为它前后有正常单就静默吞掉）。
    func testAnomalyAmongPricedItemsStillThrows() async throws {
        let items = [
            pricedItem(orderId: "P-1", cents: 1850),
            anomalyItem(orderId: "A-1"),
        ].joined(separator: ",")
        StubURLProtocol.handler = { [self] _ in page(items, total: 2) }

        do {
            _ = try await makeRepository().monthlyEarnings(in: november)
            XCTFail("夹在正常单里的异常单也必须抛错，不能被跳过逻辑吞掉")
        } catch let error as AppError {
            XCTAssertEqual(error, .createdButUnreadable)
        }
    }
}

/// 最小 token 桩。
///
/// 为什么不复用 `InMemoryAuthTokenStore`：它定义在 **OnwayUI**，
/// 而本文件属于 OnwayData 的测试 —— 让数据层测试反向依赖 UI 层会颠倒分层。
/// 协议只有三个方法，本地实现比引入一条错误依赖更干净。
private final class StubTokenStore: AuthTokenStore, @unchecked Sendable {
    private var token: String? = "stub-token"
    func read() throws -> String? { token }
    func write(_ token: String) throws { self.token = token }
    func clear() throws { token = nil }
}
