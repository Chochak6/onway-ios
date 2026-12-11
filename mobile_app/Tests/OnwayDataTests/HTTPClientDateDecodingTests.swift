import XCTest
@testable import OnwayData
@testable import OnwayDomain

/// `HTTPClient` 的日期解码测试。
///
/// ## 为什么这个测试必须存在
///
/// `JSONDecoder` 的默认 `dateDecodingStrategy` 是 `.deferredToDate`，
/// 它期待**数字秒数**（`754700480.0` 这种）。而我们服务端给的是
/// ISO 8601 字符串。
///
/// 不设策略的后果不是「报个清楚的错」，而是每个解成 `Date` 的字段
/// 都抛 `typeMismatch`，且报错指向字段而非根因。这个坑由 T198 报出来时，
/// 已经有人在自己的仓储里绕开过一次了 —— 每次新增 Live 仓储都要再绕一次。
///
/// 这条测试锁住「策略已设」这个事实本身。
final class HTTPClientDateDecodingTests: XCTestCase {

    // MARK: - 夹具

    private struct Payload: Decodable, Equatable {
        let createdAt: Date
    }

    /// 用一个把固定 JSON 塞回去的 URLProtocol。
    private final class StubProtocol: URLProtocol {
        static var body: Data = Data()
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Self.body)
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    private func decode(_ json: String) async throws -> Date {
        StubProtocol.body = Data(json.utf8)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = HTTPClient(
            baseURL: URL(string: "http://localhost:8080")!,
            session: URLSession(configuration: config)
        )
        let payload: Payload = try await client.get("probe", token: nil)
        return payload.createdAt
    }

    // MARK: - 用例

    /// 标准 ISO 8601 带时区偏移 —— 这是我们 spec 规定的格式。
    func testDecodesISO8601WithOffset() async throws {
        let date = try await decode(#"{"createdAt":"2026-12-12T10:30:00+08:00"}"#)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")!
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        XCTAssertEqual(parts.year, 2026)
        XCTAssertEqual(parts.month, 12)
        XCTAssertEqual(parts.day, 12)
        XCTAssertEqual(parts.hour, 10)
        XCTAssertEqual(parts.minute, 30)
    }

    /// 带小数秒的形态。`ISO8601DateFormatter` 的默认 options 不接受它，
    /// 所以要两条 formatter 都试。很多后端会带毫秒。
    func testDecodesISO8601WithFractionalSeconds() async throws {
        let date = try await decode(#"{"createdAt":"2026-12-12T10:30:00.250+08:00"}"#)
        XCTAssertNotNil(date)
    }

    /// UTC 的 `Z` 结尾形态。
    func testDecodesUTCZulu() async throws {
        let date = try await decode(#"{"createdAt":"2026-12-12T02:30:00Z"}"#)
        // +08:00 的 10:30 与 Z 的 02:30 是同一个时刻
        let expected = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2026-12-12T02:30:00Z")
        )
        XCTAssertEqual(date.timeIntervalSince1970, expected.timeIntervalSince1970, accuracy: 0.001)
    }

    /// 数字时间戳**不该**被接受 —— 我们 spec 规定是字符串。
    ///
    /// 万一后端给了数字，让它明确失败，而不是悄悄解出一个 1970 年的日期。
    func testRejectsNumericTimestamp() async {
        do {
            _ = try await decode(#"{"createdAt":754700480.0}"#)
            XCTFail("数字时间戳应当解码失败")
        } catch {
            // 预期：抛错，而不是解出错误日期
        }
    }
}
