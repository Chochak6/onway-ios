import Foundation
import Observation
import OnwayDomain

// MARK: - 认证流程阶段

/// 认证页的阶段状态机。
public enum AuthPhase: Equatable, Sendable {

    /// 空闲，可提交
    case idle

    /// 请求进行中：按钮 loading、禁止重复提交（function.md §4 防弱网重复点击）
    case submitting

    /// 已建立会话
    case succeeded

    /// 注册请求失败 —— **账号没有被创建**
    case registrationFailed(AuthFailure)

    /// 注册成功、但自动登录失败 —— **账号已经创建**
    case registeredButLoginFailed(email: String)

    /// 登录失败
    case loginFailed(AuthFailure)

    /// 是否正在请求中。UI 用它禁用提交按钮。
    public var isSubmitting: Bool {
        if case .submitting = self { return true }
        return false
    }

    /// 账号是否**已经存在**。
    public var accountAlreadyExists: Bool {
        if case .registeredButLoginFailed = self { return true }
        return false
    }
}

// MARK: - 视图模型

@MainActor
@Observable
public final class AuthViewModel {

    // MARK: 对外状态

    /// 认证页阶段。
    public private(set) var phase: AuthPhase = .idle

    /// 会话状态。冷启动判定与登录成功都落在这里。
    public private(set) var session: SessionState = .unauthenticated

    /// 最近一次提交用的**归一化后**邮箱。用于「账号已创建，请登录」时预填登录页。
    public private(set) var lastSubmittedEmail: String = ""

    // MARK: 依赖

    private let repository: any AuthRepository
    private let tokenStore: any AuthTokenStore
    private let now: @Sendable () -> Date

    public init(
        repository: any AuthRepository,
        tokenStore: any AuthTokenStore,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.repository = repository
        self.tokenStore = tokenStore
        self.now = now
    }

    // MARK: - 输入归一化

    /// 邮箱归一化：`trim` → Unicode **NFC** → `en_US_POSIX` locale 转小写。
    public static func normalizeEmail(_ raw: String) -> String {
        raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
            .lowercased(with: Locale(identifier: "en_US_POSIX"))
    }

    // MARK: - 注册

    /// 注册：先 `POST /auth/register`，成功后立刻用同一凭据 `POST /auth/login` 换 token。
    public func register(
        displayName: String,
        email: String,
        password: String,
        confirmation: String
    ) async {
        guard !phase.isSubmitting else { return }

        let normalizedEmail = Self.normalizeEmail(email)
        lastSubmittedEmail = normalizedEmail

        var fieldErrors: [FieldError] = []
        if normalizedEmail.isEmpty {
            fieldErrors.append(FieldError(field: AuthValidation.Field.email, code: .required))
        }
        if password.isEmpty {
            fieldErrors.append(FieldError(field: AuthValidation.Field.password, code: .required))
        }
        if displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fieldErrors.append(FieldError(field: AuthValidation.Field.displayName, code: .required))
        }
        guard fieldErrors.isEmpty else {
            phase = .registrationFailed(.validation(fieldErrors))
            return
        }
        guard password == confirmation else {
            phase = .registrationFailed(.validation([
                FieldError(field: AuthValidation.Field.confirmation, code: .mismatch)
            ]))
            return
        }

        phase = .submitting

        do {
            _ = try await repository.register(
                RegistrationDraft(
                    displayName: displayName,
                    email: normalizedEmail,
                    password: password
                )
            )
        } catch {
            phase = .registrationFailed(Self.registrationFailure(from: error))
            return
        }

        do {
            let result = try await repository.login(
                email: normalizedEmail,
                password: password
            )
            try tokenStore.write(result.token)
            session = .authenticated(userId: result.userId)
            phase = .succeeded
        } catch {
            session = .unauthenticated
            phase = .registeredButLoginFailed(email: normalizedEmail)
        }
    }

    // MARK: - 登录

    /// 登录：`POST /auth/login`，成功则存 token 并建立会话。
    public func login(email: String, password: String) async {
        guard !phase.isSubmitting else { return }

        let normalizedEmail = Self.normalizeEmail(email)
        lastSubmittedEmail = normalizedEmail

        var fieldErrors: [FieldError] = []
        if normalizedEmail.isEmpty {
            fieldErrors.append(FieldError(field: AuthValidation.Field.email, code: .required))
        }
        if password.isEmpty {
            fieldErrors.append(FieldError(field: AuthValidation.Field.password, code: .required))
        }
        guard fieldErrors.isEmpty else {
            phase = .loginFailed(.validation(fieldErrors))
            return
        }

        phase = .submitting

        do {
            let result = try await repository.login(
                email: normalizedEmail,
                password: password
            )
            try tokenStore.write(result.token)
            session = .authenticated(userId: result.userId)
            phase = .succeeded
        } catch {
            session = .unauthenticated
            phase = .loginFailed(Self.loginFailure(from: error))
        }
    }

    // MARK: - 冷启动会话判定

    /// App 启动时先在本地判定会话，再决定显示哪一页（function.md §3.1）。
    public func restoreSession() {
        let storedToken: String?
        do {
            storedToken = try tokenStore.read()
        } catch {
            session = .unauthenticated
            phase = .idle
            return
        }

        guard let token = storedToken, !token.isEmpty else {
            session = .unauthenticated
            phase = .idle
            return
        }

        let expiration = JWTPayloadReader.expirationDate(of: token)
        let subject = JWTPayloadReader.subject(of: token)

        guard let expiration, let subject else {
            try? tokenStore.clear()
            session = .unauthenticated
            phase = .idle
            return
        }

        guard expiration > now() else {
            try? tokenStore.clear()
            session = .unauthenticated
            phase = .idle
            return
        }

        session = .authenticated(userId: UserId(subject))
        phase = .idle
    }

    // MARK: - 错误映射

    /// 注册失败映射。internal（非 private）是为了能被测试直接验证语义 —— 这两个映射的区分是安全相关的（409 注册 vs 登录含义不同）， 只靠集成测试覆盖不到所有分支。
    static func registrationFailure(from error: Error) -> AuthFailure {
        guard let appError = error as? AppError else { return .unexpected }

        switch appError {
        case .validation(let errors):
            return .validation(errors)
        case .conflict:
            return .emailAlreadyRegistered
        case .dependencyUnavailable(let retryable):
            return .network(retryable: retryable)
        case .createdButUnreadable:
            return .createdButUnreadable
        case .unauthenticated, .forbidden, .notFound, .unexpected:
            return .unexpected
        }
    }

    static func loginFailure(from error: Error) -> AuthFailure {
        guard let appError = error as? AppError else { return .unexpected }

        switch appError {
        case .unauthenticated:
            return .credentialsInvalid
        case .validation(let errors):
            return .validation(errors)
        case .dependencyUnavailable(let retryable):
            return .network(retryable: retryable)
        case .createdButUnreadable:
            return .unexpected
        case .forbidden, .notFound, .conflict, .unexpected:
            return .unexpected
        }
    }
}
