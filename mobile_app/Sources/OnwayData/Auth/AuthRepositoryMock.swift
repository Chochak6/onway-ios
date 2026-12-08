// OnwayData —— F-01 认证：Mock 实现
//
// 形状依据：docs/api/MOCK-CONTRACT.md §4.1
// - `POST /auth/register` → 201 安全投影，**不含 token / password / passwordHash**
// - `POST /auth/register` 失败 → 400 逐字段（fieldErrors）/ 409 EMAIL_ALREADY_REGISTERED
// - `POST /auth/login`    → 200 `{userId, displayName, token}`
// - `POST /auth/login` 失败 → 400 / 401
//
// 为什么要有这个类型：本期后端不做，UI 与状态机必须能跑完所有分支。
// Mock 与 Live 实现共同遵守 `AuthRepository` 协议，切换点只在依赖注入处。
//
// 一条刻意的设计：**本 Mock 不做邮箱归一化。**
// 归一化是 ViewModel 的职责（function.md §4.2）。如果 Mock 也归一化，
// ViewModel 漏掉归一化时测试仍然会绿——那这条验收就被架空了。
// 这里只保存「收到的字符串」，让测试能断言 ViewModel 真的传了归一化后的值。

import Foundation
import OnwayDomain

public final class AuthRepositoryMock: AuthRepository, @unchecked Sendable {

    // MARK: - 账户

    /// 已注册账号。密码明文保存在内存里——这只是 Mock，绝不代表真实实现该这么存。
    public struct Account: Equatable, Sendable {
        public let userId: String
        public let displayName: String
        public let email: String
        public let password: String
    }

    // MARK: - 可配置行为

    /// 模拟网络延迟（纳秒）。默认 0，测试不等待。
    public var latencyNanoseconds: UInt64 = 0

    /// token 有效期。测试用负值可造出「已过期 token」。
    public var tokenLifetime: TimeInterval = 3600

    /// 注入一次性的依赖故障（模拟网络失败）。
    /// 设为非 nil 时，下一个请求抛该错误并自动清空。
    public var nextRequestError: AppError?

    /// 让**下一次** login 失败一次（用尽即复位）。
    ///
    /// 这是复现「注册成功但自动登录失败」的手段：
    /// 注册会成功建号，紧接着的 login 被这个开关打掉。
    public var failNextLogin: Bool = false

    // MARK: - 调用记录（测试断言用）

    public private(set) var registerCalls: [RegistrationDraft] = []
    public private(set) var loginCalls: [LoginCall] = []

    public struct LoginCall: Equatable, Sendable {
        public let email: String
        public let password: String
    }

    // MARK: - 内部状态

    private let lock = NSLock()
    private var accounts: [String: Account]
    /// 记录已签发过的密码，用于校验 login。
    private var issuedUserIdByEmail: [String: String] = [:]
    private var nextUserIdSuffix: Int = 1
    private let now: @Sendable () -> Date

    // MARK: - 初始化

    /// - Parameters:
    ///   - seededAccounts: 预置账号。key 为邮箱（**必须已是归一化形式**，
    ///     因为 Mock 不做归一化，见文件头注释）。
    ///   - now: 注入时钟，便于造过期 token。
    public init(
        seededAccounts: [String: Account] = [:],
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.accounts = seededAccounts
        self.now = now
        for (_, account) in seededAccounts {
            issuedUserIdByEmail[account.email] = account.userId
        }
    }

    /// 便捷初始化：预置一个可用账号（邮箱需已归一化）。
    public convenience init(
        seededEmail: String,
        password: String,
        userId: String = "U-0001",
        displayName: String = "Siti Aminah"
    ) {
        let account = Account(
            userId: userId,
            displayName: displayName,
            email: seededEmail,
            password: password
        )
        self.init(seededAccounts: [seededEmail: account])
    }

    // MARK: - AuthRepository

    public func register(_ draft: RegistrationDraft) async throws -> RegistrationResult {
        recordRegisterCall(draft)
        try await simulateLatencyIfNeeded()

        let email = draft.email

        // 400：字段校验。Mock 模拟后端的格式校验，让 ViewModel 的 400 分支可测。
        let fieldErrors = Self.validateRegistrationFields(draft)
        if !fieldErrors.isEmpty {
            throw AppError.validation(fieldErrors)
        }

        return try withLock {
            if accounts[email] != nil {
                // 409：MOCK-CONTRACT §4.1 错误码 EMAIL_ALREADY_REGISTERED
                throw AppError.conflict(currentState: nil)
            }

            let userId = "U-\(String(format: "%04d", nextUserIdSuffix))"
            nextUserIdSuffix += 1

            let account = Account(
                userId: userId,
                displayName: draft.displayName,
                email: email,
                password: draft.password
            )
            accounts[email] = account
            issuedUserIdByEmail[email] = userId

            // 关键：201 的响应体是安全投影，**不含 token**（NFR-13 / MOCK-CONTRACT §4.1）。
            // `RegistrationResult` 类型本身就没有 token 字段，这一点在类型层面成立。
            return RegistrationResult(
                userId: UserId(userId),
                displayName: account.displayName,
                email: account.email
            )
        }
    }

    public func login(email: String, password: String) async throws -> LoginResult {
        recordLoginCall(email: email, password: password)
        try await simulateLatencyIfNeeded()

        let freshEmail = email
        let freshPassword = password

        return try withLock {
            // 一次性失败开关：用于复现「注册成功但自动登录失败」。
            if failNextLogin {
                failNextLogin = false
                throw AppError.unauthenticated
            }

            guard let account = accounts[freshEmail] else {
                // 401：**不区分**「邮箱不存在」与「密码错误」，防枚举（function.md §2.2）。
                // 两者返回同一个错误，调用方无法据此判断邮箱是否已注册。
                throw AppError.unauthenticated
            }

            guard account.password == freshPassword else {
                // password 原样比较：不 trim、不改大小写（function.md §4.2）
                throw AppError.unauthenticated
            }

            let token = Self.makeToken(
                userId: account.userId,
                issuedAt: now(),
                lifetime: tokenLifetime
            )

            return LoginResult(
                userId: UserId(account.userId),
                displayName: account.displayName,
                token: token
            )
        }
    }

    // MARK: - 测试辅助

    /// 已注册账号数。
    public var accountCount: Int {
        withLockUnchecked { accounts.count }
    }

    /// 预置一个账号（绕过 register，用于构造已存在状态）。
    public func seed(_ account: Account) {
        withLockUnchecked {
            accounts[account.email] = account
            issuedUserIdByEmail[account.email] = account.userId
        }
    }

    // MARK: - 内部

    /// 400 字段校验，对齐后端 BACKEND-SPEC：
    /// - displayName 1–80
    /// - email 非空 + 基本格式
    /// - password 8–64 字符，且 UTF-8 ≤ 72 字节（decisions.md 决策 2：BCrypt 静默截断）
    static func validateRegistrationFields(_ draft: RegistrationDraft) -> [FieldError] {
        var errors: [FieldError] = []

        let name = draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name.count > 80 {
            errors.append(FieldError(field: "displayName", code: .tooLong, arguments: ["80"]))
        }

        if draft.email.isEmpty || !draft.email.contains("@") || !draft.email.contains(".") {
            errors.append(FieldError(field: "email", code: .invalidFormat))
        }

        let byteCount = draft.password.utf8.count
        if draft.password.count < 8 || draft.password.count > 64 {
            errors.append(FieldError(field: "password", code: .tooShort, arguments: ["8"]))
        } else if byteCount > 72 {
            // 决策 2：必须显式校验，不能指望 BCrypt 抛错（不同实现行为不一致）
            errors.append(FieldError(field: "password", code: .tooLongBytes, arguments: ["72"]))
        }

        return errors
    }

    /// 生成一个**形状合法**的 JWT（header.payload.signature）。
    ///
    /// 签名段是占位串——客户端不校验签名（本来也不该有密钥）。
    /// 这样冷启动的 `exp` 解析能被真实测试覆盖，而不是靠 mock 一个假日期。
    static func makeToken(userId: String, issuedAt: Date, lifetime: TimeInterval) -> String {
        let header = #"{"alg":"HS256","typ":"JWT"}"#
        let exp = Int(issuedAt.addingTimeInterval(lifetime).timeIntervalSince1970)
        let payload = #"{"sub":"\#(userId)","iat":\#(Int(issuedAt.timeIntervalSince1970)),"exp":\#(exp)}"#

        let encodedHeader = base64URLEncode(header)
        let encodedPayload = base64URLEncode(payload)
        // 占位签名：形状对即可，客户端不验签
        let signature = "signature-placeholder"

        return "\(encodedHeader).\(encodedPayload).\(signature)"
    }

    private static func base64URLEncode(_ string: String) -> String {
        let data = Data(string.utf8)
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func recordRegisterCall(_ draft: RegistrationDraft) {
        lock.lock()
        defer { lock.unlock() }
        registerCalls.append(draft)
    }

    private func recordLoginCall(email: String, password: String) {
        lock.lock()
        defer { lock.unlock() }
        loginCalls.append(LoginCall(email: email, password: password))
    }

    private func simulateLatencyIfNeeded() async throws {
        let injectedError: AppError? = withLockUnchecked {
            let error = nextRequestError
            nextRequestError = nil
            return error
        }

        let nanos = withLockUnchecked { latencyNanoseconds }
        if nanos > 0 {
            try? await Task.sleep(nanoseconds: nanos)
        }

        if let injectedError {
            throw injectedError
        }
    }

    /// 加锁执行并返回结果（可抛错）。
    private func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    /// 加锁执行，允许在闭包内修改自身状态。
    ///
    /// 为什么单独一个：`withLock` 标了 `rethrows`，闭包里改 `self` 的可变属性
    /// 在 Swift 5 的独占访问检查下容易触发重叠访问；这里用非 rethrows 版本
    /// 把「读-改-写」收敛在同一把锁内。
    private func withLockUnchecked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
