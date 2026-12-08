import XCTest
@testable import OnwayDomain

/// 错误映射与可加载状态测试。
/// 来源：W6 §5、§5.1
final class AppErrorTests: XCTestCase {

    // MARK: - 401 与 403 必须分开

    func testUnauthenticatedForcesLogout() {
        XCTAssertTrue(AppError.unauthenticated.shouldForceLogout, "401 必须踢回登录")
    }

    func testForbiddenDoesNotForceLogout() {
        XCTAssertFalse(AppError.forbidden.shouldForceLogout,
            "403 绝不能踢回登录——用户已登录，只是无权限，踢回会造成登录后再被拒的死循环")
    }

    func testForbiddenIsNotRetryable() {
        XCTAssertFalse(AppError.forbidden.isRetryable)
    }

    // MARK: - 409 是刷新不是重试

    func testConflictShouldRefreshInsteadOfRetry() {
        let conflict = AppError.conflict(currentState: .cancelled)
        XCTAssertTrue(conflict.shouldRefreshInsteadOfRetry,
            "409 必须刷新到最新状态，不能重发原请求——否则会重复接受订单")
        XCTAssertFalse(conflict.isRetryable, "409 不是「重试同一个请求」的意思")
    }

    // MARK: - 可重试性

    func testRetryability() {
        XCTAssertTrue(AppError.dependencyUnavailable(retryable: true).isRetryable)
        XCTAssertFalse(AppError.dependencyUnavailable(retryable: false).isRetryable)
        XCTAssertFalse(AppError.validation([]).isRetryable)
        XCTAssertFalse(AppError.notFound.isRetryable)
    }
}

/// 可加载状态四态。
final class LoadableTests: XCTestCase {

    func testEmptyIsNotFailed() {
        let empty = Loadable<[String]>.empty
        let failed = Loadable<[String]>.failed(.unexpected)
        XCTAssertNotEqual(empty, failed, "空数据与请求失败必须是不同状态")
    }

    func testEmptyIsNotRetryable() {
        XCTAssertFalse(Loadable<[String]>.empty.isRetryable,
            "空态不是错误，不该显示重试按钮")
    }

    func testFailedCarriesRetryability() {
        XCTAssertTrue(Loadable<[String]>.failed(.dependencyUnavailable(retryable: true)).isRetryable)
        XCTAssertFalse(Loadable<[String]>.failed(.validation([])).isRetryable)
    }

    func testConflictOnLoadableTriggersRefresh() {
        let state = Loadable<[String]>.failed(.conflict(currentState: .accepted))
        XCTAssertTrue(state.shouldRefreshing)
    }

    func testAllFiveStatesDistinct() {
        let states: [Loadable<[String]>] = [
            .idle, .loading, .empty, .failed(.unexpected), .ready([])
        ]
        XCTAssertEqual(Set(states.map { "\($0)" }).count, 5, "五态必须互不相同")
    }
}

/// 会话状态。
final class SessionStateTests: XCTestCase {

    func testOnlyAuthenticatedIsUsable() {
        XCTAssertTrue(SessionState.authenticated(userId: UserId("U1")).isUsable)
        XCTAssertFalse(SessionState.unauthenticated.isUsable)
        XCTAssertFalse(SessionState.expired.isUsable)
    }

    // MARK: - AuthToken：空 token 必须造不出来

    func testAuthTokenRejectsEmptyString() {
        // 这条规则原本只在类型注释里写着，测试是空的（XCTAssertTrue(true)）。
        // 现在构造器是 internal，@testable 能碰到，规则才真正被验证。
        XCTAssertNil(AuthToken(raw: ""), "空字符串绝不能变成有效 token")
    }

    func testAuthTokenRejectsWhitespaceOnlyString() {
        // 空白串非空但语义上就是没 token。后端返回 `" "` 时必须当成失败，
        // 否则会带着一个空壳 token 发请求，收到 401 再踢回登录——
        // 用户看到的是「莫名其妙被登出」，排查时却找不到原因。
        XCTAssertNil(AuthToken(raw: "   "), "纯空白不是有效 token")
    }

    func testAuthTokenAcceptsRealisticValue() {
        let token = AuthToken(raw: "eyJhbGciOiJIUzI1NiJ9.payload.sig")
        XCTAssertNotNil(token, "正常 JWT 形态的 token 必须能构造")
        XCTAssertEqual(token?.rawValue, "eyJhbGciOiJIUzI1NiJ9.payload.sig")
    }

    // MARK: - AuthToken：打码

    func testRedactedKeepsPrefixAndMasksTheRest() {
        let token = AuthToken(raw: "eyJhbGciOiJIUzI1NiJ9.payload.sig")!
        let masked = token.redacted

        XCTAssertTrue(masked.hasPrefix("eyJh"), "前 4 位保留，便于排查是哪个 token")
        XCTAssertFalse(masked.contains("payload"), "token 正文绝不能出现在打码结果里")
        XCTAssertFalse(masked.contains("sig"), "签名段同样不能泄露")
        XCTAssertEqual(masked.count, token.rawValue.count, "打码不改变长度，日志对齐才看得懂")
    }

    func testRedactedFullyMasksShortTokens() {
        // 短 token 若按「留前 4 位」处理，等于原样输出。
        let token = AuthToken(raw: "ab1")!
        XCTAssertEqual(token.redacted, "***", "不足 4 位的 token 必须全打码，否则就是明文")
    }

    func testRedactedNeverEqualsRawValue() {
        // 兜底断言：任何长度的 token，打码结果都不该等于原文。
        for raw in ["a", "abcd", "abcde", "sk-live-0123456789abcdef"] {
            guard let token = AuthToken(raw: raw) else {
                XCTFail("非空字符串应当能构造 token：\(raw)")
                continue
            }
            XCTAssertNotEqual(token.redacted, raw, "打码后不能还是原文：\(raw)")
        }
    }
}
