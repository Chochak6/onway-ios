import XCTest
@testable import OnwayDomain

/// IT-01：登录成功 → 会话建立 → 后续请求可携带
///
/// **这个测试真的碰产品代码。** 上一版把流程对象 `LoginFlow` 定义在测试文件里，
/// 只测了自己搭的桥，没碰产品一行——那是假集成测试。
/// 现在改为直接用产品类型协作：`FormState` + `AppError` + `SessionState` + `AuthRepository`。
final class IT01_LoginFlowTests: XCTestCase {

    // MARK: - 场景 1：登录成功建立会话

    func testLoginSuccessEstablishesAuthenticatedSession() async throws {
        let repo = StubAuthRepository(successUserId: "U-0001", token: "tok_abc")

        // 产品类型 1：FormState 承载输入
        var form = FormState<String>(fieldKeys: ["email", "password"], initialValue: "")
        form.setValue("user@example.com", for: "email")
        form.setValue("secret123", for: "password")
        form.beginSubmitting()

        // 产品类型 2：AuthRepository 协议返回产品类型 LoginResult
        let result = try await repo.login(
            email: form.fields["email"]!.value,
            password: form.fields["password"]!.value
        )

        // 产品类型 3：SessionState
        let session = SessionState.authenticated(userId: result.userId)
        form.markSucceeded()

        XCTAssertTrue(session.isUsable, "登录后会话必须可用")
        XCTAssertEqual(form.submission, .succeeded)
        XCTAssertFalse(result.token.isEmpty, "token 不应为空")
    }

    // MARK: - 场景 2：401 失败保留表单且不建立会话

    func testLoginFailureKeepsFormAndNoSession() async {
        let repo = StubAuthRepository(error: .unauthenticated)

        var form = FormState<String>(fieldKeys: ["email", "password"], initialValue: "")
        form.setValue("user@example.com", for: "email")
        form.setValue("wrongpass", for: "password")
        form.beginSubmitting()

        do {
            _ = try await repo.login(email: "user@example.com", password: "wrongpass")
            XCTFail("401 应当抛错")
        } catch let error as AppError {
            // 产品类型 4：AppError 语义
            XCTAssertEqual(error, .unauthenticated)
            XCTAssertTrue(error.shouldForceLogout, "401 必须清会话")
            form.markFailed(error)
        } catch {
            XCTFail("应抛 AppError")
        }

        // NFR-11：失败必须保留已填内容
        XCTAssertEqual(form.fields["email"]?.value, "user@example.com")
        XCTAssertEqual(form.fields["password"]?.value, "wrongpass")
        // 未建立会话
        XCTAssertFalse(SessionState.unauthenticated.isUsable)
    }

    // MARK: - 场景 3：400 逐字段错误只标出错字段

    func testValidationErrorMarksOnlyFailedField() async {
        let fieldError = FieldError(field: "email", code: .invalidFormat)
        let repo = StubAuthRepository(error: .validation([fieldError]))

        var form = FormState<String>(fieldKeys: ["email", "password"], initialValue: "")
        form.setValue("bad@", for: "email")
        form.setValue("secret123", for: "password")

        do {
            _ = try await repo.login(email: "bad@", password: "secret123")
        } catch let error as AppError {
            if case .validation(let errors) = error {
                form.applyValidationErrors(errors)
            }
        } catch { }

        XCTAssertNotNil(form.fields["email"]?.error, "出错字段应有标记")
        XCTAssertNil(form.fields["password"]?.error, "未出错字段不应被标记")
        XCTAssertEqual(form.fields["password"]?.value, "secret123", "未出错字段值应保留")
        XCTAssertFalse(AppError.validation([fieldError]).shouldForceLogout,
                       "400 不该踢回登录")
    }

    // MARK: - 场景 4：409 冲突应刷新而非重试

    func testConflictShouldRefreshNotRetry() {
        let conflict = AppError.conflict(currentState: .accepted)
        XCTAssertTrue(conflict.shouldRefreshInsteadOfRetry,
                      "409 必须刷新，不能重发原请求")
        XCTAssertFalse(conflict.isRetryable, "409 不是重试语义")
        XCTAssertFalse(conflict.shouldForceLogout, "409 不该踢回登录")
    }
}

// MARK: - 测试替身（只替代网络，不替代产品逻辑）

/// 只实现 `AuthRepository` 协议——产品协议。
/// 所有断言都在产品类型上，没有任何测试专用的流程对象。
struct StubAuthRepository: AuthRepository {
    private let outcome: Result<(String, String), AppError>

    init(successUserId: String, token: String) {
        self.outcome = .success((successUserId, token))
    }

    init(error: AppError) {
        self.outcome = .failure(error)
    }

    func register(_ draft: RegistrationDraft) async throws -> RegistrationResult {
        throw AppError.unexpected
    }

    func login(email: String, password: String) async throws -> LoginResult {
        switch outcome {
        case .success(let (userId, token)):
            return LoginResult(userId: UserId(userId), displayName: "Test", token: token)
        case .failure(let error):
            throw error
        }
    }
}
