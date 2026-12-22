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

    // ═══════════════════════════════════════════════════════════════════════
    // MARK: - P1：400 但没有任何逐字段错误
    // ═══════════════════════════════════════════════════════════════════════
    //
    // 症状：按钮转一圈，屏幕上什么都不变。
    // 成因：400 + 空 fieldErrors → `.validation([])`；UI 侧逐字段错误走行内、
    //       整页提示按设计对 `.validation` 返回 nil → 一个字节都不显示。
    //
    // 这两条断言的是**用户能看到东西**，不是「抛了个错」。

    /// 400 且响应体里没有 `fieldErrors` 键（服务端只给了 message）。
    func testValidationWithoutFieldErrorsProducesAVisibleMessage() async throws {
        StubURLProtocol.handler = { request in
            let body = """
            {"status":400,"code":"VALIDATION_FAILED",\
            "message":"One or more fields are invalid."}
            """
            return try Self.response(for: request, status: 400, body: body)
        }

        do {
            _ = try await makeRepository().register(draft())
            XCTFail("400 必须抛错")
        } catch let error as AppError {
            XCTAssertNotEqual(
                error, .validation([]),
                "空数组的 validation 在 UI 上没有出口：行内没字段可画、整页提示又对它返回 nil，"
                    + "用户屏幕上会一个字都没有"
            )
            XCTAssertEqual(error, .unexpected)
            try Self.assertHasUserVisibleSentence(for: error, page: .register)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    /// 400 且 `fieldErrors` 是**显式空数组**（另一种常见畸形形状）。
    func testValidationWithEmptyFieldErrorsArrayProducesAVisibleMessage() async throws {
        StubURLProtocol.handler = { request in
            let body = """
            {"status":400,"code":"VALIDATION_FAILED",\
            "message":"One or more fields are invalid.","fieldErrors":[]}
            """
            return try Self.response(for: request, status: 400, body: body)
        }

        do {
            _ = try await makeRepository().login(email: "a@b.com", password: "x")
            XCTFail("400 必须抛错")
        } catch let error as AppError {
            XCTAssertEqual(error, .unexpected)
            try Self.assertHasUserVisibleSentence(for: error, page: .login)
        } catch {
            XCTFail("必须抛 AppError，实际：\(error)")
        }
    }

    // ═══════════════════════════════════════════════════════════════════════
    // MARK: - P2：`%@` 不能原样显示给用户
    // ═══════════════════════════════════════════════════════════════════════
    //
    // 症状：屏幕上出现 `Must be at least %@ characters.` 这种半截模板。
    // 成因：`.tooShort` / `.tooLong` / `.tooLongBytes` 的 catalog 文案是模板，
    //       `L10n.text(_:_:)` 在参数为空时**原样返回模板**
    //       （`Localization.swift`：`guard !arguments.isEmpty else { return text(key) }`）。
    //       所以「这三个 code + 空参数」= 必然漏 `%@`。

    /// 「Password is too short.」——服务端没给数字。
    func testTooShortWithoutNumberNeverRendersPlaceholder() throws {
        try assertNoPlaceholder(
            for: "Password is too short.",
            expectingCodeNot: .tooShort
        )
    }

    /// 「Password is too long.」——服务端没给数字。
    func testTooLongWithoutNumberNeverRendersPlaceholder() throws {
        try assertNoPlaceholder(
            for: "Password is too long.",
            expectingCodeNot: .tooLong
        )
    }

    /// 「Password is too many bytes.」——服务端没给数字。
    func testTooLongBytesWithoutNumberNeverRendersPlaceholder() throws {
        try assertNoPlaceholder(
            for: "Password is too many bytes.",
            expectingCodeNot: .tooLongBytes
        )
    }

    /// 全量不变量：**任何**一条服务端文案，渲染出来都不许带占位符、也不许为空。
    ///
    /// 这条比上面三条更宽：它不针对某个具体 code，而是把「带 %@ 的模板 + 空参数」
    /// 这个组合整体堵死。以后有人给 inference 加新分支，只要忘了参数，这里就红。
    func testNoServerMessageEverRendersAPlaceholder() throws {
        let messages = [
            // 契约里的正常文案（都带数字）
            "Password must be at least 8 characters.",
            "Password must be at most 64 characters.",
            "Password must be at most 72 bytes.",
            "Display name must not be empty.",
            "Email format is invalid.",
            "Email already in use.",
            "Passwords do not match.",
            // 畸形 / 变体文案：不带数字 —— 这正是 P2 的来源
            "Password is too short.",
            "Password is too long.",
            "Password is too many bytes.",
            "Too short.",
            "Too long.",
            "Value exceeds the limit.",
            "Value is below the minimum.",
            "",
        ]

        for message in messages {
            let (code, arguments) = WireErrorTranslator.inferCode(from: message)
            let rendered = try Self.renderFieldMessage(code: code, arguments: arguments)
            XCTAssertFalse(
                Self.containsFormatPlaceholder(rendered),
                "服务端文案「\(message)」渲染成了「\(rendered)」——占位符漏到界面上了"
            )
            XCTAssertFalse(
                rendered.isEmpty,
                "服务端文案「\(message)」渲染成了空串"
            )
        }
    }

    /// 契约里的正常文案仍然落到具体 code（修 P2 不能顺手把正常路径做糙）。
    func testContractMessagesStillKeepTheirSpecificCodes() {
        let cases: [(String, FieldErrorCode, [String])] = [
            ("Password must be at least 8 characters.", .tooShort, ["8"]),
            ("Password must be at most 64 characters.", .tooLong, ["64"]),
            ("Password must be at most 72 bytes.", .tooLongBytes, ["72"]),
            ("Email already in use.", .alreadyRegistered, []),
        ]

        for (message, expectedCode, expectedArguments) in cases {
            let (code, arguments) = WireErrorTranslator.inferCode(from: message)
            XCTAssertEqual(code, expectedCode, "「\(message)」的 code 变了")
            XCTAssertEqual(arguments, expectedArguments, "「\(message)」的参数变了")
        }
    }

    /// 每个 `FieldErrorCode` 都必须在 catalog 里有文案（否则界面上显示 key 本身）。
    ///
    /// 这条同时守住上面那些渲染断言的**前提**：如果 key 不存在，渲染出来的
    /// 是 "error.field.xxx" 而不是文案，`%@` 检查就变成了一句空话。
    func testEveryFieldErrorCodeHasCatalogText() throws {
        for code in FieldErrorCode.allCases {
            let text = try Self.catalogText(forFieldErrorCode: code)
            XCTAssertFalse(
                text.isEmpty,
                "FieldErrorCode.\(code) 没有 catalog 文案"
            )
            XCTAssertFalse(
                text.hasPrefix("error.field."),
                "FieldErrorCode.\(code) 的 catalog key 没解析出文案（拿到的是 key 本身）"
            )
        }
    }

    // MARK: - 文案渲染（与 OnwayUI 的 L10n 同规则）

    /// 断言：这条语义在页面上确实有一句用户看得见的话。
    ///
    /// 数据层测试不该 import OnwayUI（`OnwayDataTests` 只依赖 Data + Domain），
    /// 所以这里只做两件事：把 UI 侧那套「语义 → 文案 key」的映射照抄一遍，
    /// 再从 catalog 取原文，按 `L10n.text` 的规则渲染，最后检查
    /// 「非空 且 不含占位符」。
    private static func assertHasUserVisibleSentence(
        for error: AppError,
        page: ErrorPage
    ) throws {
        let key: String
        switch error {
        case .validation:
            key = ""   // 逐字段错误走行内，本函数不负责它
        case .unauthenticated:
            key = page == .register ? "error.auth.unexpected" : "error.credentials.invalid"
        case .conflict:
            key = "error.auth.emailAlreadyRegistered"
        case .dependencyUnavailable(let retryable):
            key = retryable ? "error.auth.networkRetryable" : "error.auth.networkOffline"
        case .createdButUnreadable:
            // 2026-12-11：2xx 但响应读不出。注册页有专门文案（明确说「已创建」），
            // 登录页不该出现此 case，归未知。
            key = page == .register ? "error.auth.createdButUnreadable" : "error.auth.unexpected"
        case .forbidden, .notFound, .unexpected:
            key = "error.auth.unexpected"
        }

        XCTAssertFalse(key.isEmpty, "\(error) 在 \(page) 页没有任何整页提示 key")
        let text = try catalogText(forKey: key)
        XCTAssertFalse(text.isEmpty, "\(key) 取不到文案")
        XCTAssertFalse(
            containsFormatPlaceholder(text),
            "\(key) 的文案里带占位符：\(text)"
        )
    }

    /// 把 `FieldError` 渲染成用户在输入框下方看到的那句话。
    ///
    /// **必须逐分支复刻 `OnwayUI/Auth/FieldErrorText.text(for:)`**，不能只按
    /// `L10n.text(_:_:)` 的通用规则推。差别在 `.required`：
    ///
    ///     case .required:
    ///         return L10n.text("error.field.required", [fieldLabel])   // ← 传的是字段名
    ///     case .tooShort:
    ///         return L10n.text("error.field.tooShort", args)           // ← 传的是 error.arguments
    ///
    /// 也就是说 `.required` 的 `%@` 由 UI 用字段名填，`error.arguments` 为空是**正常**的；
    /// 而 `.tooShort` / `.tooLong` / `.tooLongBytes` 只能靠 `error.arguments`，
    /// 为空时 `L10n` 原样返回模板 —— P2 就出在这三个上。
    ///
    /// 第一版测试没区分这两类，把 `.required` 误报成了 `%@` 泄漏。这正好说明
    /// 「渲染规则必须照抄 UI 的实现，而不是照抄 L10n 的通用规则」。
    private static func renderFieldMessage(
        code: FieldErrorCode,
        arguments: [String],
        field: String = "password"
    ) throws -> String {
        let template = try catalogText(forFieldErrorCode: code)

        switch code {
        case .required:
            // UI 用字段名填这个 %@，与 error.arguments 无关
            let label = field.isEmpty ? "value" : field
            return String(format: template, label)

        case .tooShort, .tooLong, .tooLongBytes:
            // 这三个只能靠 error.arguments；为空时 L10n 返回模板原文 → %@ 上屏
            guard !arguments.isEmpty else {
                return template
            }
            return String(format: template, arguments: arguments)

        case .invalidFormat, .mismatch, .alreadyRegistered:
            return template
        }
    }

    private static func catalogText(forFieldErrorCode code: FieldErrorCode) throws -> String {
        try catalogText(forKey: catalogKey(forFieldErrorCode: code))
    }

    /// code → catalog key。与 `OnwayUI/Auth/FieldErrorText.swift` 的 switch 一一对应，
    /// 并由 `testEveryFieldErrorCodeHasCatalogText` 核对 key 真的存在。
    private static func catalogKey(forFieldErrorCode code: FieldErrorCode) -> String {
        switch code {
        case .required:          return "error.field.required"
        case .invalidFormat:     return "error.field.invalidFormat"
        case .tooShort:          return "error.field.tooShort"
        case .tooLong:           return "error.field.tooLong"
        case .tooLongBytes:      return "error.field.tooLongBytes"
        case .mismatch:          return "error.field.mismatch"
        case .alreadyRegistered: return "error.field.alreadyRegistered"
        }
    }

    /// 从仓库里的 en catalog 取一条原文。
    ///
    /// 为什么不走 `L10n`：`L10n` 在 `OnwayUIKit`，而 `OnwayDataTests` 不依赖它。
    /// 直接读源文件是结构测试的常规做法（同仓库已有先例：读源码做结构断言）。
    private static func catalogText(forKey key: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayDataTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
            .appendingPathComponent("Sources/OnwayUIKit/Resources/en.lproj/Localizable.strings")

        // 保护不能静默失效（T1129）：catalog 路径变了/解析失败必须红，不能 skip。
        // 失败后仍返回 key 本身，让调用方的「非空 / 不是 key」断言给出具体原因。
        guard let data = try? Data(contentsOf: url) else {
            XCTFail("找不到 catalog：\(url.path)")
            return key
        }

        let plist: Any
        do {
            plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        } catch {
            XCTFail("catalog 解析失败：\(error)")
            return key
        }

        guard let strings = plist as? [String: String] else {
            XCTFail("catalog 不是 [String: String]")
            return key
        }
        return strings[key] ?? ""
    }

    /// 文案里是否还有没被替换掉的格式占位符（`%@` / `%d` / `%1$@` …）。
    static func containsFormatPlaceholder(_ text: String) -> Bool {
        text.range(of: #"%[0-9]*\$?[@d]"#, options: .regularExpression) != nil
    }

    /// 断言：这条文案渲染出来不带占位符，且 code 不是那个「必须要数字」的 code。
    private func assertNoPlaceholder(
        for message: String,
        expectingCodeNot forbiddenCode: FieldErrorCode
    ) throws {
        let (code, arguments) = WireErrorTranslator.inferCode(from: message)
        XCTAssertNotEqual(
            code, forbiddenCode,
            "「\(message)」没有数字，不该落到需要参数的 .\(forbiddenCode)"
        )
        XCTAssertTrue(
            arguments.isEmpty,
            "没有数字却带了参数：\(arguments)"
        )
        let rendered = try Self.renderFieldMessage(code: code, arguments: arguments)
        XCTAssertFalse(
            Self.containsFormatPlaceholder(rendered),
            "「\(message)」渲染成了「\(rendered)」——占位符漏到界面上了"
        )
        XCTAssertFalse(rendered.isEmpty)
    }

    /// 断言里的「哪个页面」——注册与登录对同一个 `AppError` 的整页文案不同。
    private enum ErrorPage {
        case register
        case login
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
