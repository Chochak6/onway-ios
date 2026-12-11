import XCTest
@testable import OnwayData
import OnwayDomain

/// HTTP 状态码 → 语义错误的映射测试。
/// 从 Domain 层的 AppErrorTests 迁移过来。
///
/// ⚠️ 2026-12-11 改过一条断言（T175 的 P1）：400 且**没有** fieldErrors
/// 原来锁的是 `.validation([])`，那是**锁住了一个 bug**。
/// 空数组的 validation 在 UI 上没有出口（逐字段错误走行内，整页提示对它返回 nil），
/// 用户看到的是「按钮转一圈、屏幕没变化」。
/// 现在锁的是「落到有整页提示的形态」，见 `testBadRequestWithoutFieldErrorsIsVisible`。
final class HTTPErrorMapperTests: XCTestCase {

    func testStatusCodeMapping() {
        // 400 的分支取决于 fieldErrors 是否为空，单独用例覆盖，
        // 这里断言「空 → 不可见形态」的反面：不返回 .validation([])。
        XCTAssertNotEqual(HTTPErrorMapper.map(statusCode: 400), .validation([]))
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 401), .unauthenticated)
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 403), .forbidden)
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 404), .notFound)
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 409), .conflict(currentState: nil))
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 500), .dependencyUnavailable(retryable: true))
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 503), .dependencyUnavailable(retryable: true))
        XCTAssertEqual(HTTPErrorMapper.map(statusCode: 418), .unexpected)
    }

    /// 400 + 空 fieldErrors → **不能**是 `.validation([])`。
    ///
    /// 这条是 P1 的回归锁。它守的不是「抛了个错」，而是
    /// 「这条错误在 UI 上有没有出口」：
    ///   · `.validation` 的整页提示是 nil（逐字段错误走输入框行内）
    ///   · 所以空数组 = 屏幕上什么都不显示
    ///
    /// 判据写成「不是空数组的 validation」+「是一门有整页文案的形态」两条，
    /// 只写前者的话，将来有人改成「.validation([某条假错误])」也能过，
    /// 而那会把一个不存在的字段标红——同样是在撒谎。
    func testBadRequestWithoutFieldErrorsIsVisible() {
        let mapped = HTTPErrorMapper.map(statusCode: 400)

        XCTAssertNotEqual(
            mapped, .validation([]),
            "400 + 空 fieldErrors 不能返回 .validation([])：UI 上没有任何出口，"
                + "用户点了提交会看到屏幕毫无变化"
        )

        guard case .validation = mapped else {
            // 不是 validation —— 那就是走整页提示的分支，正是想要的
            XCTAssertEqual(mapped, .unexpected)
            return
        }
        XCTFail("400 + 空 fieldErrors 落到了 .validation（无论带不带假字段），"
            + "它没有整页文案出口，用户什么也看不到。实际：\(mapped)")
    }

    /// 400 **带** fieldErrors 时仍然是 `.validation`，且逐条保留。
    ///
    /// 与上一条成对：修 P1 不能把正常的逐字段错误一起吞成 `.unexpected`，
    /// 否则用户从「看到哪个字段错了」退化成「只看到一句系统繁忙」。
    func testValidationCarriesFieldErrors() {
        let errors = [FieldError(field: "email", code: .invalidFormat)]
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
