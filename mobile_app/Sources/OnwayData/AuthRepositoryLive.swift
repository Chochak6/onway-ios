// OnwayData —— F-01 认证：真实网络实现（Live）
//
// 契约依据：
// - docs/api/MOCK-CONTRACT.md §2.3（统一错误信封）/ §4.1（认证）
// - docs/api/BACKEND-SPEC.md §5.7（错误信封）/ §7.1（register）/ §7.2（login）
//
// ─────────────────────────────────────────────────────────────────────────
// 这个类型解决什么问题
// ─────────────────────────────────────────────────────────────────────────
//
// 在它之前，工程里只有 `AuthRepositoryMock`。后果不是「少了点代码」，是
// **「网络失败怎么办」这条路从来没被跑过**：VERIFY-20261211 对弱网/断网/超时
// 的结论就是「无法验」—— 没有一处真实网络请求存在，没有任何东西可断。
//
// 现在错误路径可以用假 endpoint 跑通（测试用 `URLProtocol` 拦截，不碰外网），
// 后端接上以后换的只是 baseURL，UI 与状态机一行都不用改。
//
// ─────────────────────────────────────────────────────────────────────────
// 三条必须守住的规矩
// ─────────────────────────────────────────────────────────────────────────
//
//   ① 错误映射只在 `HTTPErrorMapper` 与**本文件**发生，状态码字面量不外泄。
//      UI 层拿到的是 `AppError` 语义类型（G-05 / G-11 的机器检查盯着这条）。
//
//   ② **不新造错误类型。** `AppError` / `FieldError` / `AuthFailure` 都已定好，
//      这里只负责把它们填对。多加一个 case 会让 UI 的 switch 变成非穷举。
//
//   ③ **409 必须能被识别成「邮箱已注册」。** 注册页靠它跳登录页
//      （AC-F01-19）；映射错了用户看到的是「出了点问题，请稍后再试」，
//      而正确行为是「该邮箱已注册」+ 可点的登录入口。
//      识别依据是信封里的 `code == EMAIL_ALREADY_REGISTERED`，
//      **不是**「状态码是 409 就算了」—— 见 `mapFailure` 的注释。
//
// 本文件不得出现强制解包与强制 try（门禁 G-01 的检查对象）。
// 所有失败分支都显式返回语义错误，不做「崩了你才知道错了」的那种捷径。

import Foundation
import OnwayDomain

// MARK: - Live 实现

/// `AuthRepository` 的真实网络实现。
///
/// 与 `AuthRepositoryMock` 共用同一份协议签名，切换点只在依赖注入处
/// （`OnwayApp` 目前仍注入 Mock，接线是另一张卡的事）。
///
/// 线程模型：无内部可变状态，`URLSession` 自己管并发；
/// 因此标 `@unchecked Sendable` 是安全的 —— 与 Mock 同一取舍。
public final class AuthRepositoryLive: AuthRepository, @unchecked Sendable {

    // MARK: - 常量

    /// 契约里的稳定错误码。机器判断只认它，**不要**去 match 文案
    /// （BACKEND-SPEC §5.7：`message` 可以随文案改动，`code` 不行）。
    static let emailAlreadyRegisteredCode = "EMAIL_ALREADY_REGISTERED"

    /// 占位 baseURL。
    ///
    /// ⚠️ **后端尚未部署。** 真机联调前把这里（或构造参数）换成真实地址。
    /// 刻意用 localhost 而不是线上域名：占位地址必须一眼看出「这不是生产」，
    /// 否则某天有人以为它已经在打真后端。
    public static let placeholderBaseURL: URL = {
        var components = URLComponents()
        components.scheme = "http"
        components.host = "localhost"
        components.port = 8080
        // scheme + host 齐全时 URLComponents.url 必然非 nil。
        // 仍然走 guard 而不是强制解包：静态常量上的 `!` 一旦成立，
        // 后果是 App 启动即崩，且崩溃点与真实原因隔了一层。
        guard let url = components.url else {
            return URL(fileURLWithPath: "/")
        }
        return url
    }()

    // MARK: - 依赖

    private let baseURL: URL
    private let session: URLSession
    private let timeoutSeconds: TimeInterval
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    // MARK: - 初始化

    /// - Parameters:
    ///   - baseURL: 后端根地址。默认是**本地占位**，见 `placeholderBaseURL` 的注释。
    ///   - session: 注入点。生产用 `.shared`；测试注入带 `URLProtocol` 的配置，
    ///     这样测试不依赖外网（卡面硬要求）。
    ///   - timeoutSeconds: 单请求超时。弱网下无限等 = 用户看着转圈不知道发生了什么，
    ///     所以有明确上限；超时会映射成可重试的网络错误。
    public init(
        baseURL: URL = AuthRepositoryLive.placeholderBaseURL,
        session: URLSession = .shared,
        timeoutSeconds: TimeInterval = 30
    ) {
        self.baseURL = baseURL
        self.session = session
        self.timeoutSeconds = timeoutSeconds
    }

    /// 用给定超时配置造一个 `URLSession`，供不关心 session 细节的调用方使用。
    ///
    /// 单独一个静态工厂而不是把配置塞进 init：`URLSession` 一旦注入就该由调用方
    /// 负责生命周期（测试要 `invalidateAndCancel`），这里不该偷偷持有它。
    public static func makeSession(
        timeoutSeconds: TimeInterval = 30,
        protocolClasses: [AnyClass]? = nil
    ) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeoutSeconds
        configuration.timeoutIntervalForResource = timeoutSeconds
        configuration.waitsForConnectivity = false
        if let protocolClasses {
            configuration.protocolClasses = protocolClasses
        }
        return URLSession(configuration: configuration)
    }

    // MARK: - AuthRepository

    public func register(_ draft: RegistrationDraft) async throws -> RegistrationResult {
        // 请求体只含这三个字段：身份（userId）不可由客户端指定（BACKEND-SPEC §7.1），
        // 类型层面也拿不到 —— `RegistrationDraft` 里就没有那个字段。
        let body = RegisterRequestBody(
            displayName: draft.displayName,
            email: draft.email,
            password: draft.password
        )

        let data = try await post(path: ["auth", "register"], body: body)

        guard let response = try? decoder.decode(RegisterResponseBody.self, from: data) else {
            // 2xx 但响应体解不开 = 服务端违约（形状不对）。
            //
            // **不能抛 `.unexpected`**：那个语义是「账号没有被创建」，上层会映射成
            // `registrationFailed`。但 201 按 BACKEND-SPEC §5.8 就是「资源已创建」——
            // 把成功说成失败，用户重试注册会撞 409，然后困惑「我不是没注册成功吗」。
            //
            // `.createdButUnreadable` 让上层路由到 `registeredButLoginFailed`：
            // 告诉用户「账号已创建，请直接登录」。那个 phase 本来就在，
            // 只是此前 AppError 里没有能表达它的 case。
            throw AppError.createdButUnreadable
        }

        // 安全投影：只有 userId / displayName / email，**没有 token**
        // （NFR-13）。`RegistrationResult` 类型本身就没有 token 字段，
        // 这条在编译期成立，不靠运行时检查。
        return RegistrationResult(
            userId: UserId(response.userId),
            displayName: response.displayName,
            email: response.email
        )
    }

    public func login(email: String, password: String) async throws -> LoginResult {
        let body = LoginRequestBody(email: email, password: password)
        let data = try await post(path: ["auth", "login"], body: body)

        guard let response = try? decoder.decode(LoginResponseBody.self, from: data) else {
            throw AppError.unexpected
        }

        return LoginResult(
            userId: UserId(response.userId),
            displayName: response.displayName,
            token: response.token
        )
    }

    // MARK: - 请求

    /// POST 一个 JSON 请求并返回成功响应体。
    ///
    /// 非 2xx 一律抛 `AppError`：调用方（`AuthViewModel`）只认语义错误，
    /// 不需要知道 HTTP 存在。
    private func post<Body: Encodable>(path: [String], body: Body) async throws -> Data {
        let request = try makeRequest(path: path, body: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Self.mapTransportFailure(error)
        }

        guard let http = response as? HTTPURLResponse else {
            // 非 HTTP 响应在 URLSession 里几乎只出现在自定义协议栈，
            // 语义上属于「服务端不可用」，不是用户输入的错。
            throw AppError.dependencyUnavailable(retryable: true)
        }

        guard (200...299).contains(http.statusCode) else {
            throw Self.mapFailure(statusCode: http.statusCode, body: data)
        }

        return data
    }

    private func makeRequest<Body: Encodable>(path: [String], body: Body) throws -> URLRequest {
        var url = baseURL
        for component in path {
            url = url.appendingPathComponent(component)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            request.httpBody = try encoder.encode(body)
        } catch {
            // 编码失败只可能是本地构造的请求体不合法（字段含不可编码内容）。
            // 这种情况不该把残缺请求发出去 —— 直接判定为未预期错误。
            throw AppError.unexpected
        }

        return request
    }

    // MARK: - 错误映射

    /// HTTP 错误响应 → 语义错误。
    ///
    /// 唯一一处把「状态码 + 信封 code」翻成 `AppError` 的地方（另一处是
    /// `HTTPErrorMapper`，它只认状态码）。分两步走：
    ///
    ///   1. 用 `HTTPErrorMapper` 拿状态码层面的语义（这一层不知道信封内容）
    ///   2. 只有 409 需要再往细里判：**信封 code 才是「邮箱已注册」的依据**
    ///
    /// 第 2 步为什么不能省：
    ///   `AppError.conflict` 表达的是「状态冲突」，注册页把它解释成
    ///   「该邮箱已注册」并给出登录入口。可是 409 也可能来自别的冲突
    ///   （例如后端某天加了「邮箱域名被禁用」）。若不看 code 一律报
    ///   「该邮箱已注册」，那是在**替服务端编造一个它没说过的原因**，
    ///   用户会照提示去登录，然后被 401 再打回来 —— 比直接说「出了点问题」更糟。
    ///
    /// 信封缺 `code`（畸形响应）时按 500 处理，这是 PRD AC-FR-13-5 的明文要求，
    /// 也是「不要从 message 猜语义」的落点。
    static func mapFailure(statusCode: Int, body: Data) -> AppError {
        let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: body)
        let fieldErrors = (envelope?.fieldErrors ?? []).map(Self.fieldError(fromWire:))

        let mapped = HTTPErrorMapper.map(statusCode: statusCode, fieldErrors: fieldErrors)

        // 「400 但没有任何逐字段错误」那条守卫**故意不在这里写第二遍**。
        //
        // 规则已经下沉到 `HTTPErrorMapper.map` 的 `case 400`：空字段错误时
        // 返回 `.unexpected` 而不是 `.validation([])`。留在两处会漂移——
        // 改了一处、另一处不报错，只在某个仓库实现上悄悄退化。
        // 这里只做认证特有的那一层：409 要不要按信封 `code` 认成「邮箱已注册」。

        guard case .conflict = mapped else {
            return mapped
        }

        // 409：信封里的 code 决定它到底是不是「邮箱已注册」。
        guard let code = envelope?.code else {
            return .unexpected
        }
        guard code == emailAlreadyRegisteredCode else {
            return .unexpected
        }
        // 认证接口的 409 不携带订单状态（`currentState` 是订单领域的东西），
        // 这里给 nil 是「本语义下没有订单状态」，不是「没解析出来」。
        return .conflict(currentState: nil)
    }

    /// 传输层失败（超时 / 断网 / DNS / TLS）→ 语义错误。
    ///
    /// 为什么分「可重试」与「不可重试」两档：文案不同，用户动作也不同。
    ///   · 可重试   「网络错误，请重试」——服务端可能只是抖了一下
    ///   · 不可重试 「网络不可用，请检查连接」——重试一万次也没用，先修网络
    /// 把断网报成「请重试」会让用户在没网的地方反复点，这是真实的坏体验。
    static func mapTransportFailure(_ error: Error) -> AppError {
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else {
            // 取消（Task.cancel）也走这里。取消不是错误，不能诱导用户「重试」，
            // 但协议签名要求 throw —— 给 `.unexpected` 而不是 network，
            // 至少不会让 UI 弹出「网络错误」这种假信息。
            return .unexpected
        }

        switch nsError.code {
        case NSURLErrorTimedOut,
             NSURLErrorNetworkConnectionLost,
             NSURLErrorCannotConnectToHost,
             NSURLErrorCannotFindHost,
             NSURLErrorDNSLookupFailed,
             NSURLErrorSecureConnectionFailed,
             NSURLErrorResourceUnavailable,
             NSURLErrorCannotLoadFromNetwork:
            return .dependencyUnavailable(retryable: true)

        case NSURLErrorNotConnectedToInternet,
             NSURLErrorDataNotAllowed,
             NSURLErrorInternationalRoamingOff,
             NSURLErrorCallIsActive:
            return .dependencyUnavailable(retryable: false)

        case NSURLErrorCancelled:
            return .unexpected

        default:
            return .dependencyUnavailable(retryable: true)
        }
    }

    // MARK: - 信封解析

    /// 把信封里的字段错误翻成 `FieldError`。
    ///
    /// ⚠️ **这里是已知的信息损失点，不是完美映射。**
    /// 契约的 `fieldErrors` 元素只有 `{field, message}`，**没有 code**
    /// （BACKEND-SPEC §5.7），而 `FieldError` 是按 code 渲染文案的。
    /// 所以只能从 message 反推 code —— 契约文案是固定的，反推在现行契约下准确；
    /// 后端一旦改文案，会落到 `.invalidFormat` 兜底（文案变成「输入无效」，
    /// 位置仍然对，不会串到别的字段）。
    ///
    /// 之所以不让上层直接用 message：那会把**英文原句**直接显示给中文用户，
    /// 并且把「文案由产品决定」这条规矩从本地化层偷走。
    static func fieldError(fromWire wire: WireFieldError) -> FieldError {
        let (code, arguments) = inferFieldErrorCode(from: wire.message)
        return FieldError(field: wire.field, code: code, arguments: arguments)
    }

    /// message → (code, 格式化参数)。
    ///
    /// 顺序有意义：`byte` 必须在 `at least` 之前判，否则
    /// 「must be at most 72 bytes」会被当成 tooShort。
    ///
    /// ⚠️ **带 `%@` 的三个 code 只在真的抽到数字时才用**，见
    /// `argumentBearing`。服务端说「Password is too short.」不带数字时，
    /// 若仍返回 `.tooShort` + 空参数，`L10n.text(_:_:)` 会因为参数为空
    /// 直接返回模板原文 —— 用户屏幕上就出现 `Must be at least %@ characters.`
    /// 这种半截模板（P2 症状）。
    static func inferFieldErrorCode(from message: String) -> (FieldErrorCode, [String]) {
        let text = message.lowercased()

        if text.contains("already") {
            return (.alreadyRegistered, [])
        }
        if text.contains("byte") {
            return argumentBearing(.tooLongBytes, in: text)
        }
        if text.contains("at least") || text.contains("too short") || text.contains("minimum") {
            return argumentBearing(.tooShort, in: text)
        }
        if text.contains("at most") || text.contains("too long")
            || text.contains("exceed") || text.contains("maximum") {
            return argumentBearing(.tooLong, in: text)
        }
        if text.contains("do not match") || text.contains("does not match")
            || text.contains("must match") {
            return (.mismatch, [])
        }
        if text.contains("empty") || text.contains("required")
            || text.contains("must not be blank") {
            return (.required, [])
        }
        // 兜底：位置仍然落在正确的字段上，只是文案具体不到「哪里错」。
        return (.invalidFormat, [])
    }

    /// 带数字参数的错误 —— **抽不到数字就不许用**。
    ///
    /// `.tooShort` / `.tooLong` / `.tooLongBytes` 的 catalog 文案都是
    /// 「Must be at least %@ characters.」这类模板，**必须有参数**。
    /// 而 `L10n.text(_:_:)` 在参数为空时是：
    ///
    ///     guard !arguments.isEmpty else { return text(key) }   // ← 原样返回模板
    ///
    /// 也就是说「空参数 + 模板 key」= 用户屏幕上直接看到 `%@`。
    ///
    /// 这里宁可**降级成不带参数的 `.invalidFormat`**（「Enter a valid value.」），
    /// 也不给一个具体不到位的数字：
    ///   · 猜一个默认值（例如硬填 8）是在替服务端宣布一条它没说的规则，
    ///     服务端把下限改成 10 之后这句话就变成误导；
    ///   · 显示 `%@` 更糟 —— 那不是文案，是模板漏到界面上。
    ///
    /// 代价是这种畸形响应下用户只看到「输入无效」而不知道具体是长度问题。
    /// 契约 §5.7 的正常 400 响应都带数字，这条分支只在服务端违约时才走到。
    private static func argumentBearing(
        _ code: FieldErrorCode,
        in text: String
    ) -> (FieldErrorCode, [String]) {
        guard let number = firstNumber(in: text) else {
            return (.invalidFormat, [])
        }
        return (code, [number])
    }

    /// 取句子里第一个连续数字串。用于把「at least 8 characters」翻成参数 `8`。
    private static func firstNumber(in text: String) -> String? {
        var current = ""
        for character in text {
            if character.isNumber {
                current.append(character)
            } else if !current.isEmpty {
                return current
            }
        }
        return current.isEmpty ? nil : current
    }
}

// MARK: - 线上 DTO
//
// 只在本文件内部使用：把它们暴露出去会让「wire 形状」变成公共契约，
// 以后改字段要过一遍全仓库。
//
// 字段名与 JSON **逐字一致**，不启用 `convertFromSnakeCase`
// （MOCK-CONTRACT §2.1：启用了就再也无法逐字比对契约）。

/// `POST /auth/register` 请求体。
struct RegisterRequestBody: Encodable, Sendable {
    let displayName: String
    let email: String
    let password: String
}

/// `POST /auth/login` 请求体。
struct LoginRequestBody: Encodable, Sendable {
    let email: String
    let password: String
}

/// `POST /auth/register` 201 响应。
///
/// `isAdmin` 是只读回显，客户端不消费，所以不解码 —— 少一个字段就少一处
/// 「客户端以为能写它」的误解面。
struct RegisterResponseBody: Decodable, Sendable {
    let userId: String
    let displayName: String
    let email: String
}

/// `POST /auth/login` 200 响应。
struct LoginResponseBody: Decodable, Sendable {
    let userId: String
    let displayName: String
    let token: String
}

/// 统一错误信封（BACKEND-SPEC §5.7）。
///
/// 所有字段都可选：畸形响应（只有 message、或缺 code）必须能被解出来并
/// 走「按 500 处理」的分支，而不是让 JSONDecoder 抛错把状态码信息一起丢掉。
struct ErrorEnvelope: Decodable, Sendable {
    let status: Int?
    let code: String?
    let message: String?
    let fieldErrors: [WireFieldError]?
    let currentState: String?
}

/// 信封里的单条字段错误。契约里**没有** code，只有 field + message。
struct WireFieldError: Decodable, Sendable {
    let field: String
    let message: String
}
