import XCTest
@testable import OnwayUI
@testable import OnwayData
@testable import OnwayDomain

/// `AuthViewModel` 状态机测试。
///
/// 这份测试的重心是三件会被写错的事：
/// 1. **「注册成功但自动登录失败」必须是独立状态**（不能报「注册失败」）
/// 2. **邮箱归一化在 ViewModel 做，密码绝不 trim**（AC-F01-17 / AC-F01-18）
/// 3. **冷启动本地判 exp 只决定显示哪页**，过期直接进登录页
@MainActor
final class AuthViewModelTests: XCTestCase {

    private let seededEmail = "siti.aminah@example.com"
    private let seededPassword = "secret123"

    private func makeViewModel(
        repo: AuthRepositoryMock? = nil,
        store: (any AuthTokenStore)? = nil
    ) -> AuthViewModel {
        let repository = repo ?? AuthRepositoryMock(
            seededEmail: seededEmail,
            password: seededPassword,
            userId: "U-0001"
        )
        return AuthViewModel(
            repository: repository,
            tokenStore: store ?? InMemoryAuthTokenStore()
        )
    }

    // MARK: - 核心：两种失败必须分开

    /// 注册成功 + 自动登录成功 → 会话建立。
    ///
    /// 注意调用顺序：`register` 内部会自己再调一次 `login`，
    /// 因为 201 不返回 token（decisions.md / function.md §3.2）。
    func testRegisterThenAutoLoginSucceeds() async {
        let repo = AuthRepositoryMock()   // 空库
        let vm = makeViewModel(repo: repo)

        await vm.register(
            displayName: "Siti Aminah",
            email: seededEmail,
            password: seededPassword,
            confirmation: seededPassword
        )

        XCTAssertEqual(vm.phase, .succeeded)
        XCTAssertEqual(vm.session, .authenticated(userId: UserId("U-0001")))
        XCTAssertEqual(repo.accountCount, 1, "账号应已创建")
        XCTAssertEqual(repo.registerCalls.count, 1)
        XCTAssertEqual(repo.loginCalls.count, 1, "注册后必须自动调一次 login 换 token")
    }

    /// 注册成功、但自动登录失败 → 必须是 `.registeredButLoginFailed`，
    /// 且**不能**是 `.registrationFailed`。
    ///
    /// 这是本任务最关键的用例：若两者混用，用户会再注册一次、收到 409、彻底困惑
    /// （function.md §3.2）。
    func testRegisterSucceedsButAutoLoginFailsIsDistinctState() async {
        let repo = AuthRepositoryMock()   // 空库，注册会成功
        repo.failNextLogin = true          // 紧接着的自动登录被打掉
        let vm = makeViewModel(repo: repo)

        await vm.register(
            displayName: "Siti Aminah",
            email: seededEmail,
            password: seededPassword,
            confirmation: seededPassword
        )

        // 状态必须是「账号已创建，请登录」
        XCTAssertEqual(vm.phase, .registeredButLoginFailed(email: seededEmail),
                       "注册成功但自动登录失败必须是独立状态，不能报注册失败")

        // 账号确实已经建好了——这正是不能报「注册失败」的原因
        XCTAssertEqual(repo.accountCount, 1, "账号已经创建，用户再注册一次只会收到 409")

        // 会话没有建立
        XCTAssertEqual(vm.session, .unauthenticated)

        // 类型层面的判别入口
        XCTAssertTrue(vm.phase.accountAlreadyExists)
        XCTAssertFalse(vm.phase.isSubmitting)
    }

    /// 两种失败必须在类型上可区分，且 `accountAlreadyExists` 走向相反。
    func testRegistrationFailureAndAutoLoginFailureAreDifferentStates() async {
        // 情况 A：注册请求本身失败（409 邮箱已存在）→ 账号**没有**被创建
        let repoA = AuthRepositoryMock(seededEmail: seededEmail, password: seededPassword)
        let vmA = makeViewModel(repo: repoA)
        await vmA.register(
            displayName: "Siti Aminah",
            email: seededEmail,
            password: seededPassword,
            confirmation: seededPassword
        )
        XCTAssertEqual(vmA.phase, .registrationFailed(.emailAlreadyRegistered))
        XCTAssertFalse(vmA.phase.accountAlreadyExists, "注册失败时账号不存在，可以放心重试")

        // 情况 B：注册成功但自动登录失败 → 账号**已**创建
        let repoB = AuthRepositoryMock()
        repoB.failNextLogin = true
        let vmB = makeViewModel(repo: repoB)
        await vmB.register(
            displayName: "Siti Aminah",
            email: seededEmail,
            password: seededPassword,
            confirmation: seededPassword
        )
        XCTAssertTrue(vmB.phase.accountAlreadyExists)

        // 两者不相等——这就是「不能共用一条错误提示」的机器可验证形式
        XCTAssertNotEqual(vmA.phase, vmB.phase)
    }

    /// 注册被 409 打回时，映射到 `emailAlreadyRegistered` 而不是泛化错误。
    func testDuplicateRegistrationMapsToEmailAlreadyRegistered() async {
        let repo = AuthRepositoryMock(seededEmail: seededEmail, password: seededPassword)
        let vm = makeViewModel(repo: repo)

        await vm.register(
            displayName: "Another Name",
            email: seededEmail,
            password: "anotherpass",
            confirmation: "anotherpass"
        )

        XCTAssertEqual(vm.phase, .registrationFailed(.emailAlreadyRegistered))
    }

    /// 网络故障映射到 `.network(retryable:)`，不是 `.unexpected`。
    func testNetworkFailureMapsToRetryableNetworkFailure() async {
        let repo = AuthRepositoryMock(seededEmail: seededEmail, password: seededPassword)
        repo.nextRequestError = .dependencyUnavailable(retryable: true)
        let vm = makeViewModel(repo: repo)

        await vm.login(email: seededEmail, password: seededPassword)

        XCTAssertEqual(vm.phase, .loginFailed(.network(retryable: true)))
        if case .loginFailed(let failure) = vm.phase {
            XCTAssertTrue(failure.isRetryable)
        }
    }

    // MARK: - 归一化（AC-F01-17 / AC-F01-18）

    /// 邮箱：trim + 转小写后再发请求。
    ///
    /// 断言点放在 **Repository 收到的字符串** 上，而不是 ViewModel 的中间变量——
    /// 只看中间变量无法证明「真的传出去的也是归一化后的值」。
    func testEmailIsNormalizedBeforeSending() async {
        let repo = AuthRepositoryMock()
        let vm = makeViewModel(repo: repo)

        await vm.register(
            displayName: "Siti Aminah",
            email: "  Siti.Aminah@Example.COM  ",
            password: seededPassword,
            confirmation: seededPassword
        )

        XCTAssertEqual(repo.registerCalls.count, 1)
        XCTAssertEqual(repo.registerCalls.first?.email, "siti.aminah@example.com",
                       "发出去的邮箱必须是 trim + 小写后的形式")
        XCTAssertEqual(repo.loginCalls.first?.email, "siti.aminah@example.com",
                       "自动登录也要用同一个归一化邮箱，否则注册成功却登不上")
    }

    /// 邮箱：Unicode NFC 正规化。
    ///
    /// iOS 输入法可能给出分解形式（e + U+0301），与服务端的组合形式（U+00E9）
    /// 码点不同。不归一化就会被当成两个不同的邮箱。
    func testEmailIsNormalizedToNFC() async {
        let repo = AuthRepositoryMock()
        let vm = makeViewModel(repo: repo)

        // "jose" + 组合尖音符（U+0301）——分解形式
        let decomposed = "jose\u{0301}@Example.com"
        await vm.register(
            displayName: "Jose",
            email: decomposed,
            password: seededPassword,
            confirmation: seededPassword
        )

        // 组合形式 U+00E9
        XCTAssertEqual(repo.registerCalls.first?.email, "jos\u{00E9}@example.com",
                       "必须输出 NFC 组合形式")
    }

    /// 归一化用 en_US_POSIX，不受当前 locale 影响。
    ///
    /// 土耳其语环境下大写 I 会小写成不带点的 ı，含大写 I 的邮箱会
    /// 注册成功但永远登录不上（decisions.md 点名这条最隐蔽）。
    func testUppercaseIIsLoweredWithPosixLocale() {
        XCTAssertEqual(
            AuthViewModel.normalizeEmail("IVAN@Example.com"),
            "ivan@example.com",
            "大写 I 必须小写成 i，不能变成土耳其语的无点 ı"
        )
        XCTAssertEqual(AuthViewModel.normalizeEmail("  USER@X.COM "), "user@x.com")
    }

    /// 密码：**绝不 trim**。首尾空格是密码的一部分。
    ///
    /// AC-F01-18 钉死这条。看到邮箱归一化的人很容易顺手把密码也 trim 掉，
    /// 结果是「密码末尾有空格」的用户永远登录不上，且永远查不出原因
    /// （function.md §4.2）。
    func testPasswordIsNeverTrimmed() async {
        let repo = AuthRepositoryMock()
        let vm = makeViewModel(repo: repo)
        let passwordWithSpaces = "  secret123  "

        await vm.register(
            displayName: "Siti Aminah",
            email: seededEmail,
            password: passwordWithSpaces,
            confirmation: passwordWithSpaces
        )

        XCTAssertEqual(repo.registerCalls.first?.password, passwordWithSpaces,
                       "注册请求里的密码必须与输入完全一致，不得 trim")
        XCTAssertEqual(repo.loginCalls.first?.password, passwordWithSpaces,
                       "自动登录也必须用原始密码，否则注册成功却登不上")
    }

    /// 登录同样不 trim 密码。
    func testLoginPasswordIsNeverTrimmed() async {
        let repo = AuthRepositoryMock(seededEmail: seededEmail, password: "  secret123  ")
        let vm = makeViewModel(repo: repo)

        await vm.login(email: seededEmail, password: "  secret123  ")

        XCTAssertEqual(vm.phase, .succeeded, "带空格的密码应与 Mock 里存的原样一致")
        XCTAssertEqual(repo.loginCalls.first?.password, "  secret123  ")
    }

    /// 两次密码不一致 → 前端拦截，**不发请求**（function.md §4）。
    func testPasswordMismatchDoesNotSendRequest() async {
        let repo = AuthRepositoryMock()
        let vm = makeViewModel(repo: repo)

        await vm.register(
            displayName: "Siti Aminah",
            email: seededEmail,
            password: "secret123",
            confirmation: "secret124"
        )

        guard case .registrationFailed(.validation(let errors)) = vm.phase else {
            return XCTFail("应为逐字段校验失败，实际 \(vm.phase)")
        }
        XCTAssertEqual(errors.first?.field, "confirmation")
        XCTAssertTrue(repo.registerCalls.isEmpty, "前端拦截时不得发请求")
    }

    // MARK: - 登录失败

    /// 401 → credentialsInvalid（文案不区分哪项错）。
    func testLoginFailureMapsToCredentialsInvalid() async {
        let repo = AuthRepositoryMock(seededEmail: seededEmail, password: seededPassword)
        let vm = makeViewModel(repo: repo)

        await vm.login(email: seededEmail, password: "wrongpass")

        XCTAssertEqual(vm.phase, .loginFailed(.credentialsInvalid))
        XCTAssertEqual(vm.session, .unauthenticated, "登录失败不得建立会话")
    }

    // MARK: - 冷启动判定（function.md §3.1 五条分支）

    /// 无 token → 未登录。
    func testRestoreSessionWithoutTokenIsUnauthenticated() {
        let vm = makeViewModel()

        vm.restoreSession()

        XCTAssertEqual(vm.session, .unauthenticated)
        XCTAssertEqual(vm.phase, .idle)
    }

    /// 有 token 且未过期 → 已登录，userId 来自 token 的 sub。
    func testRestoreSessionWithValidTokenIsAuthenticated() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let token = AuthRepositoryMock.makeToken(
            userId: "U-0001",
            issuedAt: now,
            lifetime: 3600
        )
        let store = InMemoryAuthTokenStore(initialToken: token)
        let vm = AuthViewModel(
            repository: AuthRepositoryMock(),
            tokenStore: store,
            now: { now }
        )

        vm.restoreSession()

        XCTAssertEqual(vm.session, .authenticated(userId: UserId("U-0001")))
    }

    /// 有 token 但已过期 → 直接进登录页，并清掉 token。
    ///
    /// 关键行为：**不要**先进首页闪一下再被 401 踢出来。
    func testRestoreSessionWithExpiredTokenClearsIt() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        // 负数有效期 → 签发即过期
        let token = AuthRepositoryMock.makeToken(
            userId: "U-0001",
            issuedAt: now,
            lifetime: -60
        )
        let store = InMemoryAuthTokenStore(initialToken: token)
        let vm = AuthViewModel(
            repository: AuthRepositoryMock(),
            tokenStore: store,
            now: { now }
        )

        vm.restoreSession()

        XCTAssertEqual(vm.session, .unauthenticated, "过期后不得建立会话")
        XCTAssertTrue(store.isEmpty, "过期 token 必须清掉")
    }

    /// token 损坏（不是三段式 / payload 不是 JSON）→ 当未登录处理并清掉，不崩。
    func testRestoreSessionWithCorruptTokenClearsIt() {
        let store = InMemoryAuthTokenStore(initialToken: "not-a-jwt")
        let vm = AuthViewModel(repository: AuthRepositoryMock(), tokenStore: store)

        vm.restoreSession()

        XCTAssertEqual(vm.session, .unauthenticated)
        XCTAssertTrue(store.isEmpty)
    }

    /// token 能解出 payload 但没有 exp → 同样视为不可用。
    func testRestoreSessionWithMissingExpIsUnauthenticated() {
        let payload = #"{"sub":"U-0001"}"#
        let encoded = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        let store = InMemoryAuthTokenStore(initialToken: "header.\(encoded).sig")
        let vm = AuthViewModel(repository: AuthRepositoryMock(), tokenStore: store)

        vm.restoreSession()

        XCTAssertEqual(vm.session, .unauthenticated)
        XCTAssertTrue(store.isEmpty, "解不出 exp 的 token 不可用，应清掉")
    }

    /// Keychain 读取失败（设备锁定等）→ 进登录页，**不崩**。
    func testRestoreSessionSurvivesTokenStoreReadFailure() {
        let vm = AuthViewModel(
            repository: AuthRepositoryMock(),
            tokenStore: ReadFailingTokenStore()
        )

        vm.restoreSession()

        XCTAssertEqual(vm.session, .unauthenticated)
        XCTAssertEqual(vm.phase, .idle)
    }

    // MARK: - 防重复提交

    /// 请求进行中再次提交必须被忽略（function.md §4：弱网重复点击）。
    func testSecondSubmitWhileSubmittingIsIgnored() async {
        let repo = GatedAuthRepository()
        let vm = AuthViewModel(repository: repo, tokenStore: InMemoryAuthTokenStore())

        let first = Task {
            await vm.register(
                displayName: "Siti Aminah",
                email: seededEmail,
                password: seededPassword,
                confirmation: seededPassword
            )
        }

        // 等第一次进入「请求中」
        for _ in 0..<200 {
            if repo.isWaiting { break }
            await Task.yield()
        }
        XCTAssertTrue(repo.isWaiting, "第一次请求应已进入等待")
        XCTAssertTrue(vm.phase.isSubmitting)

        // 第二次提交：应当直接返回，不产生第二次请求
        await vm.register(
            displayName: "Siti Aminah",
            email: seededEmail,
            password: seededPassword,
            confirmation: seededPassword
        )
        XCTAssertEqual(repo.registerCallCount, 1, "请求进行中不得重复发请求")

        repo.release()
        await first.value
    }
}

// MARK: - 测试替身

/// 只实现协议，用来模拟「Keychain 读取失败」。
private final class ReadFailingTokenStore: AuthTokenStore, @unchecked Sendable {
    struct LockedDevice: Error {}

    func read() throws -> String? { throw LockedDevice() }
    func write(_ token: String) throws { }
    func clear() throws { }
}

/// 把 `register` 卡在 await 上，用于验证「请求中不得重复提交」。
private final class GatedAuthRepository: AuthRepository, @unchecked Sendable {

    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?
    private var waiting = false
    private var count = 0

    var isWaiting: Bool {
        lock.lock(); defer { lock.unlock() }
        return waiting
    }

    var registerCallCount: Int {
        lock.lock(); defer { lock.unlock() }
        return count
    }

    func release() {
        lock.lock()
        let pending = continuation
        continuation = nil
        waiting = false
        lock.unlock()
        pending?.resume()
    }

    func register(_ draft: RegistrationDraft) async throws -> RegistrationResult {
        lock.lock()
        count += 1
        waiting = true
        lock.unlock()

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            self.continuation = continuation
            lock.unlock()
        }

        throw AppError.unexpected
    }

    func login(email: String, password: String) async throws -> LoginResult {
        throw AppError.unexpected
    }
}
