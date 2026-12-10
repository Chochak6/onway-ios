import XCTest
@testable import OnwayData
import OnwayDomain

/// `AuthRepositoryLive` 的错误映射测试。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么这套测试必须存在
/// ─────────────────────────────────────────────────────────────────────────
///
/// 在 Live 之前，工程里只有 Mock，「网络失败怎么办」这条路从来没被跑过 ——
/// VERIFY-20261211 对此的结论就是「无法验」。所以这套测试不是为了凑覆盖率，
/// 它是**唯一**能证明 401 / 409 / 5xx / 超时 / 断网 各自落到哪个语义错误的地方。
///
/// 用 `URLProtocol` 拦截请求，**不依赖外网**（卡面硬要求）：
/// 每条用例自己造状态码与响应体，机器上有没有网都跑得一样快。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 断言方式
/// ─────────────────────────────────────────────────────────────────────────
///
/// 断言的是**抛出的 `AppError` 具体 case**，不是「有没有抛错」。
/// 「抛了个错」这种断言在映射改错时照样是绿的 —— 那正是要防的东西。
final class AuthRepositoryLiveErrorTests: XCTestCase {

    // MARK: - 脚手架

    /// 每个用例结束后恢复默认处理器，避免用例之间互相污染。
    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    /// 造一个走 `URLProtocol` 拦截的 Live 实例。
    private func makeRepository() -> AuthRepositoryLive {
        let session = AuthRepositoryLive.makeSession(
            timeoutSeconds: 5,
            protocolClasses: [StubURLProtocol.self]
        )
        return AuthRepositoryLive(
            baseURL: Self.stubBaseURL,
            session: session
        )
    }

    /// 注入用的根地址。不走 `URL(string:)!` —— 本项目的规矩是不用强制解包，
    /// 测试代码同样适用（否则「只有生产代码守规矩」就没有意义）。
    private static let stubBaseURL: URL = {
        var components = URLComponents()
        components.scheme = "http"
        components.host = "stub.local"
        guard let url = components.url else {
            return URL(fileURLWithPath: "/")
        }
        return url
    }()

    /// 造一个 HTTP 响应。状态码由用例决定，`URLProtocol` 只负责把它递回去。
    ///
    /// `HTTPURLResponse` 的构造器是可失败的。这里把它转成抛错而不是返回一个
    /// 假响应 —— 假响应会让用例以「断言失败」的形式报错，掩盖真实原因。
    static func response(
        for request: URLRequest,
        status: Int,
        body: String
    ) throws -> (HTTPURLResponse, Data) {
        let url = request.url ?? URL(fileURLWithPath: "/")
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        ) else {
            throw URLError(.badServerResponse)
        }
        return (response, Data(body.utf8))
    }

    private func draft(
        displayName: String = "Siti Aminah",
        email: String = "siti.aminah@example.com",
        password: String = "secret123"
    ) -> RegistrationDraft {
        RegistrationDraft(displayName: displayName, email: email, password: password)
    }

    /// 读出被拦下的请求体 JSON（`URLRequest.httpBody` 在 URLProtocol 里可能为空，
    /// 所以从 `httpBodyStream` 读，两条路都覆盖）。
    private func capturedBodyKeys() -> [String] {
        guard let request = StubURLProtocol.lastRequest else { return [] }
        let data: Data?
        if let body = request.httpBody {
            data = body
        } else if let stream = request.httpBodyStream {
            data = Self.readAll(stream)
        } else {
            data = nil
        }
        guard let data,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [] }
        return object.keys.sorted()
    }

    private static func readAll(_ stream: InputStream) -> Data? {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }

    // MARK: - 成功路径

    /// 注册 201：返回安全投影，字段逐个对上。
    func testRegisterSuccessReturnsProjection() async throws {
        StubURLProtocol.handler = { request in
            let body = """
            {"userId":"U-0001","displayName":"Siti Aminah",\
            "email":"siti.aminah@example.com","isAdmin":false}
            """
            return try Self.response(for: request, status: 201, body: body)
        }

        let result = try await makeRepository().register(draft())

        XCTAssertEqual(result.userId, UserId("U-0001"))
        XCTAssertEqual(result.displayName, "Siti Aminah")
        XCTAssertEqual(result.email, "siti.aminah@example.com")
    }

    /// 登录 200：token 必须原样带出（后续要写进 Keychain）。
    func testLoginSuccessReturnsToken() async throws {
        StubURLProtocol.handler = { request in
            let body = """
            {"userId":"U-0001","displayName":"Siti Aminah","token":"a.b.c"}
            """
            return try Self.response(for: request, status: 200, body: body)
        }

        let result = try await makeRepository().login(
            email: "siti.aminah@example.com",
            password: "secret123"
        )

        XCTAssertEqual(result.userId, UserId("U-0001"))
        XCTAssertEqual(result.token, "a.b.c")
    }

    // MARK: - 401

    /// 登录 401 → `.unauthenticated`。
    ///
    /// 必须是这个 case，不能是 `.validation`：UI 靠它决定说「邮箱或密码错误」，
    /// 而不是行内字段报错 —— 后者会暗示是格式问题，用户可以据此枚举邮箱。
    func testLogin401MapsToUnauthenticated() async {
        StubURLProtocol.handler = { request in
            let body = """
            {"status":401,"code":"INVALID_CREDENTIALS",\
            "message":"Email or password is incorrect."}
            """
            return try Self.response(for: request, status: 401, body: body)
        }

        do {
            _ = try await makeRepository().login(email: "a@b.com", password: "x")
            XCTFail("401 必须抛错，不能当成成功")
        } catch let error as AppError {
            XCTAssertEqual(error, .unauthenticated)
            // 401 是唯一应该踢回登录页的语义（403 绝不踢，历史事故）
            XCTAssertTrue(error.shouldForceLogout)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    // MARK: - 409（这张卡最要紧的一条）

    /// 注册 409 + `EMAIL_ALREADY_REGISTERED` → `.conflict`。
    ///
    /// `.conflict` 是注册页「该邮箱已注册 + 去登录」判据的唯一来源
    /// （AuthViewModel.registrationFailure 把它翻成 .emailAlreadyRegistered）。
    /// 映射成 `.unexpected` 的话，用户看到的是「出了点问题」，然后重新注册一次、
    /// 再收一个 409 —— 这正是 function.md §3.2 描述的死循环。
    func testRegister409EmailAlreadyRegisteredMapsToConflict() async {
        StubURLProtocol.handler = { request in
            let body = """
            {"status":409,"code":"EMAIL_ALREADY_REGISTERED",\
            "message":"This email is already registered. Try signing in instead.",\
            "fieldErrors":[{"field":"email","message":"Email already in use."}]}
            """
            return try Self.response(for: request, status: 409, body: body)
        }

        do {
            _ = try await makeRepository().register(draft())
            XCTFail("409 必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(error, .conflict(currentState: nil))
            // 冲突的处理方式是「刷新/换路」，不是「重发原请求」
            XCTAssertTrue(error.shouldRefreshInsteadOfRetry)
            XCTAssertEqual(error.isRetryable, false)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    /// 409 但 code 不是 `EMAIL_ALREADY_REGISTERED` → `.unexpected`。
    ///
    /// 这条与上一条成对，是「409 怎么和普通失败区分开」的机器证明：
    /// **依据是信封 code，不是状态码。** 后端某天加一个新的 409 原因时，
    /// 客户端不该替它编造「该邮箱已注册」这个它没说过的结论。
    func testRegister409WithOtherCodeMapsToUnexpected() async {
        StubURLProtocol.handler = { request in
            let body = """
            {"status":409,"code":"EMAIL_DOMAIN_BLOCKED",\
            "message":"Registration from this domain is not allowed."}
            """
            return try Self.response(for: request, status: 409, body: body)
        }

        do {
            _ = try await makeRepository().register(draft())
            XCTFail("409 必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(
                error, .unexpected,
                "非 EMAIL_ALREADY_REGISTERED 的 409 不能被报成「该邮箱已注册」"
            )
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    /// 409 但信封缺 code（畸形响应）→ 按 500 处理（PRD AC-FR-13-5）。
    func testRegister409WithoutCodeMapsToUnexpected() async {
        StubURLProtocol.handler = { request in
            let body = #"{"status":409,"message":"Conflict."}"#
            return try Self.response(for: request, status: 409, body: body)
        }

        do {
            _ = try await makeRepository().register(draft())
            XCTFail("409 必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(error, .unexpected)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    // MARK: - 400

    /// 400 → `.validation`，逐字段错误带正确的 field 与 code。
    ///
    /// 契约的 `fieldErrors` 没有 code 只有 message，所以这条同时钉住
    /// 「message → code 反推」这个已知损失点的现行行为：
    /// email 落到 `.invalidFormat`、password 落到 `.tooShort` 且参数是 8。
    func testRegister400MapsToValidationWithFieldCodes() async {
        StubURLProtocol.handler = { request in
            let body = """
            {"status":400,"code":"VALIDATION_FAILED",\
            "message":"One or more fields are invalid.",\
            "fieldErrors":[\
            {"field":"email","message":"Email format is invalid."},\
            {"field":"password","message":"Password must be at least 8 characters."}]}
            """
            return try Self.response(for: request, status: 400, body: body)
        }

        do {
            _ = try await makeRepository().register(draft())
            XCTFail("400 必须抛错")
        } catch let error as AppError {
            guard case .validation(let errors) = error else {
                return XCTFail("400 必须映射成 .validation，实际：\(error)")
            }
            XCTAssertEqual(errors.count, 2)

            let byField = Dictionary(uniqueKeysWithValues: errors.map { ($0.field, $0) })
            XCTAssertEqual(byField["email"]?.code, .invalidFormat)
            XCTAssertEqual(byField["password"]?.code, .tooShort)
            XCTAssertEqual(byField["password"]?.arguments, ["8"])
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    // MARK: - 5xx

    /// 500 → `.dependencyUnavailable(retryable: true)`。
    ///
    /// 不能是 `.unexpected`：UI 靠 `retryable` 决定给不给「重试」按钮，
    /// 5xx 是服务端抖一下就恢复的情况，不给重试等于逼用户手动重填表单。
    func testServerErrorMapsToRetryableDependencyUnavailable() async {
        StubURLProtocol.handler = { request in
            let body = #"{"status":500,"code":"INTERNAL_ERROR","message":"Internal server error."}"#
            return try Self.response(for: request, status: 500, body: body)
        }

        do {
            _ = try await makeRepository().login(email: "a@b.com", password: "x")
            XCTFail("500 必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(error, .dependencyUnavailable(retryable: true))
            XCTAssertTrue(error.isRetryable)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    /// 503 → 同样是可重试的依赖故障（契约 §2.4：503 与 500 都要识别）。
    func testServiceUnavailableMapsToRetryableDependencyUnavailable() async {
        StubURLProtocol.handler = { request in
            let body = #"{"status":503,"code":"SERVICE_UNAVAILABLE","message":"Try later."}"#
            return try Self.response(for: request, status: 503, body: body)
        }

        do {
            _ = try await makeRepository().login(email: "a@b.com", password: "x")
            XCTFail("503 必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(error, .dependencyUnavailable(retryable: true))
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    // MARK: - 传输层

    /// 超时 → `.dependencyUnavailable(retryable: true)`。
    ///
    /// 弱网下「转圈到天荒地老」是真实的坏体验；映射成可重试，UI 才会给重试入口。
    func testTimeoutMapsToRetryableDependencyUnavailable() async {
        StubURLProtocol.handler = { _ in
            throw URLError(.timedOut)
        }

        do {
            _ = try await makeRepository().login(email: "a@b.com", password: "x")
            XCTFail("超时必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(error, .dependencyUnavailable(retryable: true))
            XCTAssertTrue(error.isRetryable)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    /// 断网 → `.dependencyUnavailable(retryable: false)`。
    ///
    /// 与超时**刻意不同**：没网的时候反复点「重试」不会有任何结果，
    /// 文案该是「网络不可用，请检查连接」，而不是「网络错误，请重试」。
    func testOfflineMapsToNonRetryableDependencyUnavailable() async {
        StubURLProtocol.handler = { _ in
            throw URLError(.notConnectedToInternet)
        }

        do {
            _ = try await makeRepository().register(draft())
            XCTFail("断网必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(error, .dependencyUnavailable(retryable: false))
            XCTAssertFalse(error.isRetryable)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    // MARK: - 请求构造

    /// baseURL 可注入：路径必须拼在注入的根地址上，且是 POST。
    ///
    /// 这条守「不要硬编码线上域名」：断言的是**被拦下的那个 request 的 URL**，
    /// 而不是构造函数里传了什么。
    func testRequestUsesInjectedBaseURLAndPostMethod() async throws {
        StubURLProtocol.handler = { request in
            let body = #"{"userId":"U-1","displayName":"A","token":"t"}"#
            return try Self.response(for: request, status: 200, body: body)
        }

        _ = try await makeRepository().login(email: "a@b.com", password: "x")

        guard let request = StubURLProtocol.lastRequest else {
            return XCTFail("没有任何请求被拦下")
        }
        XCTAssertEqual(request.url?.absoluteString, "http://stub.local/auth/login")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Content-Type"),
            "application/json"
        )
    }

    /// 注册请求体**只有**这三个字段 —— 身份字段不可由客户端提交（G-06 / BACKEND-SPEC §7.1）。
    ///
    /// 断言键集合而不是「不含 userId」：以后谁往请求体里加字段，
    /// 这里会直接红，而不是等后端静默忽略它。
    func testRegisterRequestBodyCarriesNoIdentityFields() async throws {
        StubURLProtocol.handler = { request in
            let body = """
            {"userId":"U-0001","displayName":"Siti Aminah","email":"siti.aminah@example.com"}
            """
            return try Self.response(for: request, status: 201, body: body)
        }

        _ = try await makeRepository().register(draft())

        XCTAssertEqual(capturedBodyKeys(), ["displayName", "email", "password"])
    }

    /// 登录请求体只有 email + password。
    func testLoginRequestBodyCarriesOnlyCredentials() async throws {
        StubURLProtocol.handler = { request in
            let body = #"{"userId":"U-1","displayName":"A","token":"t"}"#
            return try Self.response(for: request, status: 200, body: body)
        }

        _ = try await makeRepository().login(email: "a@b.com", password: "x")

        XCTAssertEqual(capturedBodyKeys(), ["email", "password"])
    }

    // MARK: - 解析失败

    /// 2xx 但响应体解不开 → `.unexpected`（服务端违约，不能把原文抛给 UI）。
    func testMalformedSuccessBodyMapsToUnexpected() async {
        StubURLProtocol.handler = { request in
            try Self.response(for: request, status: 200, body: #"{"nope":true}"#)
        }

        do {
            _ = try await makeRepository().login(email: "a@b.com", password: "x")
            XCTFail("解不开的响应体必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(error, .unexpected)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    // MARK: - 收口

    /// 占位 baseURL 必须明显是本地地址（防止有人把它改成线上域名当作默认值）。
    func testPlaceholderBaseURLIsLocalhost() {
        let url = AuthRepositoryLive.placeholderBaseURL
        XCTAssertEqual(url.host, "localhost")
        XCTAssertEqual(url.port, 8080)
    }
}

// MARK: - URLProtocol 桩

/// 拦截所有请求的桩。
///
/// 为什么需要 `lastRequest`：`URLProtocol` 只在这里能看到 request，
/// 而「baseURL 可注入」「请求体没有身份字段」两条只能从 request 本身断言。
final class StubURLProtocol: URLProtocol {

    /// 返回响应或抛错。`nil` 表示用例没配置（当成失败处理，不要静默成功）。
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    private static let lock = NSLock()
    private static var _lastRequest: URLRequest?

    static var lastRequest: URLRequest? {
        lock.lock()
        defer { lock.unlock() }
        return _lastRequest
    }

    private static func record(_ request: URLRequest) {
        lock.lock()
        _lastRequest = request
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.record(request)

        guard let handler = Self.handler else {
            client?.urlProtocol(
                self,
                didFailWithError: URLError(.unknown, userInfo: [
                    NSLocalizedDescriptionKey: "StubURLProtocol.handler 未配置",
                ])
            )
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
