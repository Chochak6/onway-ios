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

    /// 清 token 失败不得静默（T1128 / 审计 P2-1）：失败记到 stderr，不崩；
    /// 本轮会话结果仍是未登录（token 已被判定不可用）。
    func testRestoreSessionWithClearFailureStillEndsUnauthenticated() {
        let store = ClearFailingTokenStore(initialToken: "not-a-jwt")
        let vm = AuthViewModel(repository: AuthRepositoryMock(), tokenStore: store)

        // 只验证「不崩 + 状态正确」：失败记录走 stderr，不影响本轮会话判定。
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

    /// `release()` 先于 `register()` 时，`register` 必须立刻返回，不能挂起。
    ///
    /// ## 为什么这条测试比「跑 5 次不卡」更有说服力
    ///
    /// 原始缺陷是**竞态**：`waiting = true` 已经对外可见，但 continuation 还没登记；
    /// 此时 `release()` 拿到的 continuation 是 nil，`resume()` 什么也没做，
    /// 随后登记的 continuation 再没人唤醒 —— 永久挂起。
    ///
    /// 竞态要靠机器负载才打开窗口（本机连跑 5 次全量都没复现），所以「跑几次没卡」
    /// 证明不了什么。这一条把最难命中的那个时序**固定下来**：
    /// 先 `release()` 再 `register()`，等价于「放行发生在登记之前」。
    ///
    /// 旧写法在这条测试里**必然**挂起；新写法靠 `releasedAlready` 判定后立刻放行。
    /// 所以它是一条确定性的、不依赖调度的回归护栏。
    ///
    /// ## 为什么不直接 `await`
    ///
    /// 真回归时 `register` 永远不会返回。直接 `await` 会把整个测试挂死
    /// （CI 上表现为「卡住」而不是「失败」，这正是这个 bug 最初难查的原因）。
    /// 所以放到后台任务里，主测试线程定时检查标记 —— 回归变成一条明确的失败。
    func testReleaseBeforeRegisterDoesNotHang() async {
        let repo = GatedAuthRepository()
        // 先放行：等价于「放行发生在 register 登记 continuation 之前」。
        repo.release()

        let draft = RegistrationDraft(
            displayName: "Siti Aminah",
            email: seededEmail,
            password: seededPassword
        )

        let latch = Latch()
        let task = Task {
            _ = try? await repo.register(draft)
            latch.fire()
        }

        // 最多等约 2 秒。正常情况下 register 会立刻返回，第一次检查就退出。
        for _ in 0..<200 {
            if latch.isFired { break }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        XCTAssertTrue(
            latch.isFired,
            "release() 先于 register() 时，register 必须立刻返回；实际永久挂起 —— 说明判定与登记又分成了两次加锁"
        )

        // 回归时这个任务仍然挂着，取消它不影响断言（continuation 不会因为取消被唤醒，
        // 这也正是必须用「检查标记」而不是「await」的原因）。
        task.cancel()
    }
}

/// 线程安全的「事件已发生」标记。
///
/// 只在 `testReleaseBeforeRegisterDoesNotHang` 里用：主测试线程轮询、后台任务置位，
/// 两者跨线程，所以需要锁。
private final class Latch: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false

    var isFired: Bool {
        lock.withLock { fired }
    }

    func fire() {
        lock.withLock { fired = true }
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

/// 读得到、但清不掉的存储（模拟 Keychain 锁定），用于 P2-1 回归。
private final class ClearFailingTokenStore: AuthTokenStore, @unchecked Sendable {
    struct LockedDevice: Error {}

    private let token: String?
    init(initialToken: String?) { self.token = initialToken }

    func read() throws -> String? { token }
    func write(_ token: String) throws { }
    func clear() throws { throw LockedDevice() }
}

/// 把 `register` 卡在 await 上，用于验证「请求中不得重复提交」。
private final class GatedAuthRepository: AuthRepository, @unchecked Sendable {

    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?
    /// `register` 是否正卡在 await 上。
    ///
    /// **只在 continuation 真正登记进 `continuation` 的那一个临界区里置 true**。
    /// 以前是「先 `waiting = true` 放锁，再另起一个临界区登记 continuation」——
    /// 中间那个窗口里 `isWaiting` 已经对外可见，但 `release()` 拿到的
    /// `continuation` 还是 nil，`resume()` 什么都没做，随后登记的 continuation
    /// 再也没人唤醒，测试就永久卡死。见下面的 `register`。
    private var waiting = false
    /// `release()` 是否已经来过。
    ///
    /// 有了它，「判定」和「登记」就能放进同一个临界区：
    /// 如果放行发生在登记之前，登记时看到这个标记就立刻 `resume()`，不挂起。
    private var releasedAlready = false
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
        let pending: CheckedContinuation<Void, Never>? = lock.withLock {
            // 标记与摘取在同一个临界区，`register` 那边才有一个确定的判据。
            releasedAlready = true
            waiting = false
            let pending = continuation
            continuation = nil
            return pending
        }
        // 在锁外 resume：被唤醒的任务可能立刻去拿同一把锁（比如它自己的
        // 收尾逻辑），持锁唤醒会和它抢。
        pending?.resume()
    }

    func register(_ draft: RegistrationDraft) async throws -> RegistrationResult {
        // 计数在挂起**之前**自增：测试要在「请求进行中」读 `registerCallCount`，
        // 而不是等它被放行之后。
        lock.withLock { count += 1 }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            // 「是否已经被放行」的判定与「登记 continuation」必须在同一个临界区。
            // 分成两次加锁就会留下窗口：判定时没被放行、登记前却来了 release，
            // 那个 continuation 就永远不会被唤醒（测试永久卡死）。
            let resumeImmediately: Bool = lock.withLock {
                if releasedAlready {
                    return true
                }
                self.continuation = continuation
                // 只有真的挂起了才算「在等」。`isWaiting` 因此不再是一个
                // 提前宣布的中间状态 —— 它变成「确实停在这里」的事实。
                waiting = true
                return false
            }

            // resume 放在锁外：在临界区里唤醒会让被唤醒的任务和这把锁抢。
            if resumeImmediately {
                continuation.resume()
            }
        }

        throw AppError.unexpected
    }

    func login(email: String, password: String) async throws -> LoginResult {
        throw AppError.unexpected
    }
}
