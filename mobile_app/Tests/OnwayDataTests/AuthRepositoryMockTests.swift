import XCTest
@testable import OnwayData
@testable import OnwayDomain

/// `AuthRepositoryMock` 的契约测试。
///
/// 这个 Mock 的职责是**忠实模拟后端契约**（docs/api/MOCK-CONTRACT.md §4.1），
/// 而不是「能返回点什么」。所以每个用例都对应契约里的某一条硬规则：
/// - 201 不含 token（NFR-13 安全投影）
/// - 409 = EMAIL_ALREADY_REGISTERED
/// - 401 不区分「邮箱不存在」与「密码错误」（防枚举）
/// - 密码原样比较，不 trim
final class AuthRepositoryMockTests: XCTestCase {

    private func draft(
        displayName: String = "Siti Aminah",
        email: String = "siti.aminah@example.com",
        password: String = "secret123"
    ) -> RegistrationDraft {
        RegistrationDraft(displayName: displayName, email: email, password: password)
    }

    // MARK: - register 201

    /// 注册成功返回安全投影：有 userId/displayName/email，**且类型里没有 token**。
    func testRegisterNewAccountReturnsSafeProjection() async throws {
        let mock = AuthRepositoryMock()

        let result = try await mock.register(draft())

        XCTAssertEqual(result.email, "siti.aminah@example.com")
        XCTAssertEqual(result.displayName, "Siti Aminah")
        XCTAssertFalse(result.userId.raw.isEmpty, "userId 必须由服务端生成")
        XCTAssertEqual(mock.accountCount, 1)
    }

    /// 同一邮箱第二次注册必须 409。这是「用户重复注册」的实际后果，
    /// 也是 registeredButLoginFailed 这条文案存在的原因。
    func testRegisterDuplicateEmailThrowsConflict() async {
        let mock = AuthRepositoryMock()

        do {
            _ = try await mock.register(draft())
            _ = try await mock.register(draft())
            XCTFail("重复邮箱必须抛 409")
        } catch let error as AppError {
            XCTAssertEqual(error, .conflict(currentState: nil))
        } catch {
            XCTFail("应抛 AppError.conflict")
        }
    }

    /// 400：邮箱格式非法，逐字段返回。
    func testRegisterInvalidEmailReturnsFieldError() async {
        let mock = AuthRepositoryMock()

        do {
            _ = try await mock.register(draft(email: "abc@"))
            XCTFail("非法邮箱必须抛 400")
        } catch let error as AppError {
            guard case .validation(let errors) = error else {
                return XCTFail("应为 .validation，实际 \(error)")
            }
            XCTAssertEqual(errors.first?.field, "email")
        } catch {
            XCTFail("应抛 AppError.validation")
        }
    }

    /// 400：密码 UTF-8 超过 72 字节 → 必须显式拒绝。
    ///
    /// 依据 decisions.md 决策 2：BCrypt 只处理前 72 字节，超出部分被静默截断，
    /// 用户以为自己设了长密码，实际只有前 72 字节生效。必须由我们挡掉，
    /// 不能指望 BCrypt 库抛错（不同实现行为不一致）。
    func testRegisterPasswordOver72BytesIsRejected() async {
        let mock = AuthRepositoryMock()
        // 30 个中文字符 = 30 字符（在 8–64 内），但 UTF-8 是 90 字节（超 72）
        let longPassword = String(repeating: "密", count: 30)
        XCTAssertLessThanOrEqual(longPassword.count, 64, "字符数在允许区间内")
        XCTAssertGreaterThan(longPassword.utf8.count, 72, "字节数超出 BCrypt 上限")

        do {
            _ = try await mock.register(draft(password: longPassword))
            XCTFail("超过 72 字节的密码必须被拒")
        } catch let error as AppError {
            guard case .validation(let errors) = error else {
                return XCTFail("应为 .validation")
            }
            XCTAssertEqual(errors.first?.field, "password")
            XCTAssertTrue(errors.contains { $0.message.contains("72") },
                          "文案要指出字节上限，不要只说「格式错误」")
        } catch {
            XCTFail("应抛 AppError.validation")
        }
    }

    // MARK: - login 200

    /// 登录成功返回 {userId, displayName, token}，token 是可解析的三段式。
    func testLoginSuccessReturnsToken() async throws {
        let mock = AuthRepositoryMock(
            seededEmail: "siti.aminah@example.com",
            password: "secret123",
            userId: "U-0001"
        )

        let result = try await mock.login(
            email: "siti.aminah@example.com",
            password: "secret123"
        )

        XCTAssertEqual(result.userId.raw, "U-0001")
        XCTAssertFalse(result.token.isEmpty)
        XCTAssertEqual(result.token.split(separator: ".").count, 3, "token 应为三段式 JWT 形状")
    }

    /// 401：密码错。
    func testLoginWrongPasswordThrowsUnauthenticated() async {
        let mock = AuthRepositoryMock(seededEmail: "siti.aminah@example.com", password: "secret123")

        do {
            _ = try await mock.login(email: "siti.aminah@example.com", password: "wrongpass")
            XCTFail("错密码必须 401")
        } catch let error as AppError {
            XCTAssertEqual(error, .unauthenticated)
        } catch {
            XCTFail("应抛 AppError.unauthenticated")
        }
    }

    /// 401：邮箱不存在 —— **必须与「密码错」返回完全相同的错误**。
    ///
    /// 如果两者不同，攻击者可以拿它当「邮箱是否已注册」的探测接口，
    /// 直接绕过 function.md §2.2 的防枚举要求。
    func testLoginUnknownEmailReturnsSameErrorAsWrongPassword() async {
        let mock = AuthRepositoryMock(seededEmail: "known@example.com", password: "secret123")

        var unknownEmailError: AppError?
        var wrongPasswordError: AppError?

        do {
            _ = try await mock.login(email: "unknown@example.com", password: "secret123")
        } catch let error as AppError {
            unknownEmailError = error
        } catch { }

        do {
            _ = try await mock.login(email: "known@example.com", password: "wrongpass")
        } catch let error as AppError {
            wrongPasswordError = error
        } catch { }

        XCTAssertNotNil(unknownEmailError)
        XCTAssertEqual(unknownEmailError, wrongPasswordError,
                       "邮箱不存在与密码错误必须返回同一个错误，否则可被用来枚举邮箱")
    }

    /// 密码比较是**原样比较**：首尾空格属于密码本身。
    ///
    /// 这条守的是 AC-F01-18 的另一半——如果有人顺手给 Mock 也加了 trim，
    /// 「密码末尾有空格」的用户在 Mock 环境下会「登录成功」，
    /// 真机上却永远登录不上，而且测试发现不了。
    func testPasswordWithSpacesIsComparedLiterally() async throws {
        let mock = AuthRepositoryMock(
            seededEmail: "siti.aminah@example.com",
            password: " secret123 "
        )

        // 原样输入 → 成功
        let exact = try await mock.login(email: "siti.aminah@example.com", password: " secret123 ")
        XCTAssertFalse(exact.token.isEmpty)

        // 被 trim 掉 → 必须失败
        do {
            _ = try await mock.login(email: "siti.aminah@example.com", password: "secret123")
            XCTFail("去掉首尾空格后不应登录成功——密码里的空格是有效字符")
        } catch let error as AppError {
            XCTAssertEqual(error, .unauthenticated)
        } catch {
            XCTFail("应抛 AppError.unauthenticated")
        }
    }

    // MARK: - 失效注入

    /// `failNextLogin` 只生效一次，用于复现「注册成功但自动登录失败」。
    func testFailNextLoginFiresExactlyOnce() async throws {
        let mock = AuthRepositoryMock(seededEmail: "siti.aminah@example.com", password: "secret123")
        mock.failNextLogin = true

        do {
            _ = try await mock.login(email: "siti.aminah@example.com", password: "secret123")
            XCTFail("第一次登录应被注入失败")
        } catch let error as AppError {
            XCTAssertEqual(error, .unauthenticated)
        } catch {
            XCTFail("应抛 AppError.unauthenticated")
        }

        // 第二次恢复正常——否则测试无法区分「永久坏」与「坏一次」
        let second = try await mock.login(email: "siti.aminah@example.com", password: "secret123")
        XCTAssertFalse(second.token.isEmpty)
    }

    /// 注入的网络故障同样是一次性的。
    func testInjectedNetworkErrorFiresOnce() async throws {
        let mock = AuthRepositoryMock(seededEmail: "siti.aminah@example.com", password: "secret123")
        mock.nextRequestError = .dependencyUnavailable(retryable: true)

        do {
            _ = try await mock.login(email: "siti.aminah@example.com", password: "secret123")
            XCTFail("应抛注入的故障")
        } catch let error as AppError {
            XCTAssertEqual(error, .dependencyUnavailable(retryable: true))
        } catch {
            XCTFail("应抛 AppError")
        }

        let second = try await mock.login(email: "siti.aminah@example.com", password: "secret123")
        XCTAssertFalse(second.token.isEmpty)
    }

    // MARK: - 调用记录（供 ViewModel 测试断言「传了什么」）

    /// Mock **不做归一化**，只记录收到的原始字符串。
    ///
    /// 这是刻意的：归一化是 ViewModel 的职责。如果 Mock 也归一化，
    /// ViewModel 漏掉归一化时测试仍然会绿，那条验收就被架空了。
    func testMockDoesNotNormalizeAndRecordsRawInput() async throws {
        let mock = AuthRepositoryMock()

        _ = try await mock.register(
            draft(email: "  Siti.Aminah@Example.COM  ")
        )

        XCTAssertEqual(mock.registerCalls.count, 1)
        XCTAssertEqual(mock.registerCalls.first?.email, "  Siti.Aminah@Example.COM  ",
                       "Mock 必须原样记录，不替 ViewModel 做归一化")
    }

    /// login 的调用记录保留邮箱与密码的原始形态。
    func testLoginRecordsEmailAndPasswordVerbatim() async throws {
        let mock = AuthRepositoryMock(seededEmail: "siti.aminah@example.com", password: " secret123 ")

        _ = try await mock.login(email: "siti.aminah@example.com", password: " secret123 ")

        XCTAssertEqual(mock.loginCalls.count, 1)
        XCTAssertEqual(mock.loginCalls.first?.email, "siti.aminah@example.com")
        XCTAssertEqual(mock.loginCalls.first?.password, " secret123 ",
                       "密码必须原样记录，证明没被 trim")
    }
}
