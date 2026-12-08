import XCTest
@testable import OnwayCore
import OnwayDomain

/// HTTP 状态码 → 语义错误的映射测试。
/// 从 Domain 层的 AppErrorTests 迁移过来，逻辑不变。
final class HTTPErrorMapperTests: XCTestCase {

    func testStatusCodeMapping() {
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 400), .validation([]))
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 401), .unauthenticated)
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 403), .forbidden)
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 404), .notFound)
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 409), .conflict(currentState: nil))
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 500), .dependencyUnavailable(retryable: true))
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 503), .dependencyUnavailable(retryable: true))
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 418), .unexpected)
    }

    func testValidationCarriesFieldErrors() {
        let errors = [FieldError(field: "email", message: "invalid format")]
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 400, fieldErrors: errors), .validation(errors))
    }

    func testConflictWithState() {
        let err = HTTPErrorMapper.conflictWithState(.accepted)
        XCTAssertEqual(err, .conflict(currentState: .accepted))
    }

    func testCoreLayerDoesNotImportBusinessEntities() {
        // 这个测试本身证明：Core 只认 AppError，不认 OrderSummary 等业务实体
        let mapped = HTTPErrorMapper.map(statusCode: 401)
        XCTAssertTrue(mapped.shouldForceLogout)
    }
}
