// OnwayUI —— F-01 认证：状态机
//
// 来源：
// - docs/features/F-01-注册登录/function.md §3.1 / §3.2 / §4.2
// - docs/features/F-01-注册登录/decisions.md 决策 1 / 2 / 3
// - docs/features/F-01-注册登录/engineering-frontend.md §3
//
// 本文件只做编排：归一化输入 → 调 Repository → 落到 AuthPhase。
// 本文件刻意不引入 SwiftUI（门禁 G-12），因此可以脱离界面被单测直接构造。

import Foundation
import Observation
import OnwayDomain

// MARK: - 认证流程阶段

/// 认证页的阶段状态机。
///
/// **本类型的核心价值在 `registeredButLoginFailed` 这个 case。**
///
/// 依据 function.md §3.2 与 decisions.md：`POST /auth/register` 返回 201
/// **不含 token**，token 只在 `POST /auth/login` 签发。所以注册成功后必须
/// 立刻用刚填的凭据再调一次 login。于是产生两种**完全不同**的失败：
///
/// | 情况 | 账号状态 | 必须给的状态 | 用户该做什么 |
/// |---|---|---|---|
/// | 注册请求本身失败（400/409/网络/500） | 没建 | `.registrationFailed` | 改输入重试 |
/// | 注册成功、自动登录失败 | **已建** | `.registeredButLoginFailed` | 去登录 |
///
/// 若两者共用一个「注册失败」提示，用户会再注册一次、收到 409、彻底困惑
/// （function.md §3.2 原文）。所以这里刻意做成两个 case，
/// 让「账号已创建」在**类型层面**无法被误报成「注册失败」。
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
    ///
    /// 携带归一化后的邮箱，供登录页预填（function.md §2.1：引导到登录页并预填邮箱）。
    /// 这是「账号已创建，请登录」这条文案的唯一来源。
    case registeredButLoginFailed(email: String)

    /// 登录失败
    case loginFailed(AuthFailure)

    /// 是否正在请求中。UI 用它禁用提交按钮。
    public var isSubmitting: Bool {
        if case .submitting = self { return true }
        return false
    }

    /// 账号是否**已经存在**。
    ///
    /// 这是「两种失败」的判别入口：
    /// - `registrationFailed` → 账号不存在，用户可以放心重试注册
    /// - `registeredButLoginFailed` → 账号已存在，**绝不能**让用户再注册一次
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
    ///
    /// 为什么与 `phase` 分开：`phase` 描述「这一次提交进行到哪」，
    /// `session` 描述「当前有没有可用会话」。两者生命周期不同——
    /// 冷启动时还没有任何提交，但会话可能已经有效。
    public private(set) var session: SessionState = .unauthenticated

    /// 最近一次提交用的**归一化后**邮箱。用于「账号已创建，请登录」时预填登录页。
    public private(set) var lastSubmittedEmail: String = ""

    // MARK: 依赖

    private let repository: any AuthRepository
    private let tokenStore: any AuthTokenStore
    /// 注入时钟，便于测试过期判定而不依赖真实时间。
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
    ///
    /// **必须在这里做，不能在 Repository 或页面里做。** 理由（function.md §4.2）：
    /// 存储侧规定了小写归一化，但 login 侧契约的措辞不同、容易漏。客户端两端
    /// 都归一化，才能避免「注册成功却永远登录不上」。
    ///
    /// 三步各自解决一个真实问题：
    /// - `trim`：手机键盘与自动补全会在邮箱首尾留空格
    /// - `precomposedStringWithCanonicalMapping`（NFC）：iOS 输入法可能给出分解形式
    ///   （`e` + 组合音标），服务端按码点比较时会被当成不同字符串
    /// - `en_US_POSIX`：**不是** `lowercased()` 默认的当前 locale。土耳其语环境下
    ///   大写 `I` 会小写成 `ı`（不带点），含大写 I 的邮箱将注册成功但永远登录不上
    ///   （decisions.md 明确点名这条最隐蔽）
    public static func normalizeEmail(_ raw: String) -> String {
        raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
            .lowercased(with: Locale(identifier: "en_US_POSIX"))
    }

    // MARK: - 注册

    /// 注册：先 `POST /auth/register`，成功后立刻用同一凭据 `POST /auth/login` 换 token。
    ///
    /// - Parameters:
    ///   - displayName: 显示名（1–80 字符，以后端 BACKEND-SPEC 为准）
    ///   - email: 原始输入，方法内部归一化
    ///   - password: **原样使用，绝不 trim**（见下方注释）
    ///   - confirmation: 确认密码，仅用于本地一致性校验，不发送
    public func register(
        displayName: String,
        email: String,
        password: String,
        confirmation: String
    ) async {
        guard !phase.isSubmitting else { return }

        let normalizedEmail = Self.normalizeEmail(email)
        lastSubmittedEmail = normalizedEmail

        // 前端拦截：不满足条件时不发请求（function.md §4 / §2.1）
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

        // ── 第 1 步：注册。201 只返回用户信息，**不含 token** ──────────
        //
        // 注意 password 这里原样传入：空格是合法密码字符，trim 会让
        // 「密码末尾有空格」的用户永远登录不上，而且永远查不出原因
        // （function.md §4.2，AC-F01-18 钉死这条）。
        do {
            _ = try await repository.register(
                RegistrationDraft(
                    displayName: displayName,
                    email: normalizedEmail,
                    password: password
                )
            )
        } catch {
            // 注册请求本身失败 → 账号**没有**被创建
            phase = .registrationFailed(Self.registrationFailure(from: error))
            return
        }

        // ── 第 2 步：注册已成功，账号此刻真实存在。立刻登录换 token ─────
        do {
            let result = try await repository.login(
                email: normalizedEmail,
                password: password
            )
            try tokenStore.write(result.token)
            session = .authenticated(userId: result.userId)
            phase = .succeeded
        } catch {
            // ★ 账号已创建，只是会话没拿到（login 失败，或 token 落不了盘）。
            //   这里**必须**用 registeredButLoginFailed，不能报「注册失败」——
            //   否则用户会再注册一次，然后收到 409，彻底困惑（function.md §3.2）。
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
            // password 同样原样传入，原因见 register 的注释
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
    ///
    /// 五条分支与 function.md §3.1 的表格一一对应：
    /// 无 token / 有 token 未过期 / 已过期 / 解不出 exp（损坏）/ 读取失败。
    ///
    /// ⚠️ **这段本地解 `exp` 只用于决定显示哪一页，不做签名校验。**
    /// 客户端没有签名密钥，也不该有——把密钥打进 App 包等于公开它。
    /// 真正的鉴权永远发生在服务端；任何把这里当成安全边界的写法都是错的。
    /// 这里的唯一职责是「别让用户先进首页闪一下再被踢回登录页」。
    public func restoreSession() {
        let storedToken: String?
        do {
            storedToken = try tokenStore.read()
        } catch {
            // Keychain 读取失败（设备锁定等）→ 当未登录处理，**绝不崩**（function.md §3.1）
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

        // 解不出 exp 或 sub（token 损坏 / 不是 JWT）→ 清掉，直接进登录页
        guard let expiration, let subject else {
            try? tokenStore.clear()
            session = .unauthenticated
            phase = .idle
            return
        }

        // 已过期 → 清掉并直接进登录页，不要先进首页再被 401 踢出来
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
    //
    // 为什么分两个映射而不是一个：同一个 AppError 在注册与登录里含义不同。
    // 尤其 409——注册场景是「邮箱已注册」（用户要看懂），
    // 登录场景不该出现，真出现了只能算 unexpected。
    // 合并成一个映射会让 401 在注册页被显示成「凭证错误」，误导用户。

    /// 注册失败映射。internal（非 private）是为了能被测试直接验证语义 ——
    /// 这两个映射的区分是安全相关的（409 注册 vs 登录含义不同），
    /// 只靠集成测试覆盖不到所有分支。
    static func registrationFailure(from error: Error) -> AuthFailure {
        guard let appError = error as? AppError else { return .unexpected }

        switch appError {
        case .validation(let errors):
            return .validation(errors)
        case .conflict:
            // 注册场景的 409 只可能是邮箱重复（decisions.md 决策 3：EMAIL_ALREADY_REGISTERED）
            return .emailAlreadyRegistered
        case .dependencyUnavailable(let retryable):
            return .network(retryable: retryable)
        case .createdButUnreadable:
            // 账号已创建、响应读不出。不能用 .unexpected（那是「没创建」）。
            return .createdButUnreadable
        case .unauthenticated, .forbidden, .notFound, .unexpected:
            return .unexpected
        }
    }

    static func loginFailure(from error: Error) -> AuthFailure {
        guard let appError = error as? AppError else { return .unexpected }

        switch appError {
        case .unauthenticated:
            // 401 只能表达为「账号或密码错误」，不得区分是邮箱错还是密码错
            // （function.md §2.2：否则可被用来枚举已注册邮箱）
            return .credentialsInvalid
        case .validation(let errors):
            return .validation(errors)
        case .dependencyUnavailable(let retryable):
            return .network(retryable: retryable)
        case .createdButUnreadable:
            // 登录不创建资源，这个 case 在登录路径上不该出现。
            // 真出现说明服务端行为异常，归 unexpected。
            return .unexpected
        case .forbidden, .notFound, .conflict, .unexpected:
            return .unexpected
        }
    }
}
