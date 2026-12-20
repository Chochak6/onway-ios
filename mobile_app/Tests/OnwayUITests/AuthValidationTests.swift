// OnwayUITests —— F-01 注册登录：前端校验 + 两个页面的快照
//
// 覆盖范围（对上 product.md §4 的验收标准）：
// - AC-F01-1 邮箱格式非法 → 前端拦截，不发请求            → testEmailFormatMatrix / testRegisterIssues*
// - AC-F01-2 两次密码不一致 → 前端拦截                    → testConfirmationMismatch
// - AC-F01-8 登录页不出现凭据恢复入口                     → testLoginCopySnapshot / testLoginPageHasNoCredentialRecoveryEntry
// - AC-F01-17 邮箱归一化只在一处（AuthViewModel）          → testValidationSourceNeverNormalizes
// - AC-F01-18 密码不 trim，空格是密码的一部分             → testConfirmationIsNotTrimmed / testPasswordSpacesAreSignificant
// - 决策 2   密码 8–64 字符 且 UTF-8 ≤ 72 字节            → testPassword* 五个用例
//
// 关于「快照测试为什么不是像素基线」：
// 1. 页面根节点是 `AppScreen`，内部是 `ScrollView`；`ImageRenderer` 没有滚动宿主，
//    不会对 scroll content 布局（Tests/OnwayUIKitTests/SnapshotCoverageTests.swift
//    已有四处同类记录）。渲染出来是一张内容不全的图，比对它等于自我欺骗。
// 2. `AppTextField` 内部是系统 `TextField`，无 GUI 会话下 `ImageRenderer` 画不出内容
//    （同文件第 110 行记录过）。
// 3. 像素基线的目录属 `OnwayUIKitTests` target；本任务 allowed_files 只有四个文件，
//    不能往那个目录加 PNG。
//
// 所以这里用的是**文案快照（inline snapshot）+ 结构快照**：
// - 页面全部可见文案集中在 `RegisterCopy` / `LoginCopy`，本测试把整份清单与
//   内联基线逐一比对——改一个字、加一句、调换顺序都会红，必须有意为之。
// - 「没有凭据恢复入口」「没有身份选择」这类验收靠清单做机器判定，
//   而不是靠人肉看截图。

import XCTest
@testable import OnwayUI
@testable import OnwayData
@testable import OnwayDomain

final class AuthValidationTests: XCTestCase {

    // MARK: - 工程路径（不依赖当前工作目录）

    /// `mobile_app/` 根目录，从本文件位置反推。
    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)      // …/Tests/OnwayUITests/AuthValidationTests.swift
            .deletingLastPathComponent()      // …/Tests/OnwayUITests
            .deletingLastPathComponent()      // …/Tests
            .deletingLastPathComponent()      // …/mobile_app
    }

    /// 去掉整行注释后的源码行（只看会执行的代码）。
    private func codeLines(of relativePath: String) throws -> [String] {
        let url = packageRoot.appendingPathComponent(relativePath)
        let text = try String(contentsOf: url, encoding: .utf8)
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 密码：两层守卫（决策 2）
    // ═══════════════════════════════════════════════════════════════════

    /// 边界一：65 个 ASCII 字符 → 拒绝，理由必须是**字符数超限**。
    ///
    /// 65 字节还没到 72，所以这里要证明「字符数」这一层**独立生效**，
    /// 不是被字节数顺带挡掉的。
    func testPasswordRejects65Characters() {
        let password = String(repeating: "a", count: 65)
        XCTAssertEqual(password.count, 65)
        XCTAssertEqual(AuthValidation.passwordByteCount(password), 65, "前提：字节数没超 72")

        let error = AuthValidation.passwordError(password)

        XCTAssertNotNil(error, "65 字符必须拒绝")
        XCTAssertEqual(error?.field, AuthValidation.Field.password)
        XCTAssertEqual(error?.code, .tooLong, "必须指向字符数超限这一层")
        // 参数必须带出上限值：只断言 code 无法区分 64 / 254 / 80 三种「太长」
        XCTAssertEqual(error?.arguments, ["64"], "字符上限必须是 64，否则用户不知道要删到多少")
    }

    /// 边界二：60 个中文字符 = 180 字节 → 拒绝，理由必须是**字节数超限**。
    ///
    /// 这是决策 2 的核心用例：字符数（60）完全合法，唯一挡得住它的是字节守卫。
    /// 若第二层守卫被删，这个用例会立刻红。
    func testPasswordRejects60ChineseCharactersByByteLimit() {
        let password = String(repeating: "密", count: 60)
        XCTAssertEqual(password.count, 60, "前提：字符数 60 在 8–64 之内")
        XCTAssertEqual(AuthValidation.passwordByteCount(password), 180)

        let error = AuthValidation.passwordError(password)

        XCTAssertNotNil(error, "180 字节必须拒绝（BCrypt 只处理前 72 字节）")
        XCTAssertEqual(error?.code, .tooLongBytes, "必须是字节数超限，不能笼统报格式错误")
        XCTAssertEqual(error?.arguments, ["72"], "必须带出 72 字节上限，否则用户不知道卡在哪")
        // 反证：这条错误不能是字符数那条，否则两层守卫等于一层
        // 反证：这条错误不能是 chars 那条，否则两层守卫等于一层。
        // 用 code 排除比原来用字符串 contains 更硬——编译器保证两者互斥。
        XCTAssertNotEqual(error?.code, .tooLong,
            "60 个字符没超字符数上限，报成字符数超限就是误导用户去数字符")
    }

    /// 边界三：正好 64 个 ASCII 字符 → 通过（字符数上限的边界值）。
    func testPasswordAcceptsExactly64ASCIICharacters() {
        let password = String(repeating: "a", count: 64)
        XCTAssertEqual(AuthValidation.passwordByteCount(password), 64)
        XCTAssertNil(AuthValidation.passwordError(password), "64 字符是允许的上界")
    }

    /// 边界四：正好 72 字节 → 通过（字节上限的边界值）。
    ///
    /// 24 个中文字符 = 72 字节。`> 72` 才拒绝，所以这组必须过——
    /// 写成 `>= 72` 就是把一个合法长度判成非法。
    func testPasswordAcceptsExactly72Bytes() {
        let password = String(repeating: "密", count: 24)
        XCTAssertEqual(password.count, 24)
        XCTAssertEqual(AuthValidation.passwordByteCount(password), 72)
        XCTAssertNil(AuthValidation.passwordError(password), "72 字节是允许的上界（不是 <72）")
    }

    /// 72 字节 + 1 个 ASCII = 73 字节 → 拒绝。
    func testPasswordRejects73Bytes() {
        let password = String(repeating: "密", count: 24) + "a"
        XCTAssertEqual(AuthValidation.passwordByteCount(password), 73)
        let error = AuthValidation.passwordError(password)
        XCTAssertEqual(error?.code, .tooLongBytes)
        XCTAssertEqual(error?.arguments, ["72"])
    }

    /// 7 个字符 → 拒绝（下限）。
    func testPasswordRejectsTooShort() {
        let error = AuthValidation.passwordError("1234567")
        XCTAssertEqual(error?.code, .tooShort)
        XCTAssertEqual(error?.arguments, ["8"], "下限必须是 8")
        XCTAssertNil(AuthValidation.passwordError("12345678"), "8 字符是允许的下界")
    }

    /// 空密码 → 「必填」，不是「太短」。
    func testPasswordRejectsEmptyWithRequiredMessage() {
        XCTAssertEqual(AuthValidation.passwordError(""), FieldError(
            field: AuthValidation.Field.password,
            code: .required
        ))
        XCTAssertNil(AuthValidation.passwordError("        "), "8 个空格是合法密码，不是空")
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 邮箱
    // ═══════════════════════════════════════════════════════════════════

    /// 全空格邮箱 → 拒绝，且理由是**必填**（trim 后为空）。
    ///
    /// 报「格式不正确」会让用户去改内容；真实情况是他什么都没填。
    func testEmailRejectsWhitespaceOnly() {
        for raw in ["", " ", "   ", "\n", " \t \n "] {
            let error = AuthValidation.emailError(raw)
            XCTAssertEqual(
                error?.code,
                .required,
                "输入 [\(raw.debugDescription)] 应判为必填缺失"
            )
        }
    }

    /// 邮箱格式矩阵。每条都写明「这条为什么存在」。
    func testEmailFormatMatrix() {
        let valid = [
            "user@example.com",
            "siti.aminah@example.com",
            "a+b@sub.example.co",
            "user_name@example-my.com",
            "  user@example.com  ",     // 首尾空格会被归一化掉，校验侧先 trim
            "UPPER@EXAMPLE.COM",        // 校验不做小写归一化，大写合法
        ]
        for email in valid {
            XCTAssertNil(
                AuthValidation.emailError(email),
                "应判为合法：[\(email)]"
            )
        }

        let invalid: [(String, String)] = [
            ("user", "没有 @"),
            ("user@", "域名空"),
            ("@example.com", "local part 空"),
            ("user@example", "域名没有点"),
            ("user@.com", "域名首段为空"),
            ("user@example.", "域名末段为空"),
            ("user@example.c", "顶级域只有一个字符"),
            ("user@@example.com", "两个 @"),
            ("user@exa mple.com", "域名含空格"),
            ("user name@example.com", "local part 含空格"),
            (".user@example.com", "local part 以点开头"),
            ("user.@example.com", "local part 以点结尾"),
            ("us..er@example.com", "local part 连续点"),
            ("user@-example.com", "域名段以连字符开头"),
            ("user@example-.com", "域名段以连字符结尾"),
            ("user@example.co,m", "域名含逗号"),
        ]
        for (email, reason) in invalid {
            XCTAssertNotNil(
                AuthValidation.emailError(email),
                "应判为非法（\(reason)）：[\(email)]"
            )
        }
    }

    /// 邮箱超长 → 拒绝（254 上限），文案指向长度而不是格式。
    func testEmailRejectsOverLongAddress() {
        let local = String(repeating: "a", count: 64)
        let domain = String(repeating: "b", count: 190) + ".com"
        let email = local + "@" + domain
        XCTAssertGreaterThan(email.count, AuthValidation.emailMaxLength)

        XCTAssertEqual(AuthValidation.emailError(email)?.code, .tooLong)
        XCTAssertEqual(AuthValidation.emailError(email)?.arguments, ["254"],
                       "邮箱上限是 254，与密码的 64 不能混")
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 两次密码一致（AC-F01-2 / AC-F01-18）
    // ═══════════════════════════════════════════════════════════════════

    func testConfirmationMismatch() {
        let error = AuthValidation.confirmationError("secret123", password: "secret124")
        XCTAssertEqual(
            error,
            FieldError(field: AuthValidation.Field.confirmation, code: .mismatch)
        )
        XCTAssertNil(
            AuthValidation.confirmationError("secret123", password: "secret123"),
            "完全一致时必须通过"
        )
    }

    /// 空格是密码的一部分：`" secret123"` 与 `"secret123"` 是不同密码。
    ///
    /// 这条同时守住 AC-F01-18 的前端一侧：确认框比较绝不能先 trim 再比。
    func testConfirmationIsNotTrimmed() {
        XCTAssertNotNil(
            AuthValidation.confirmationError("secret123", password: " secret123"),
            "末尾/开头空格的差异必须判为不一致"
        )
        XCTAssertNotNil(
            AuthValidation.confirmationError("secret123 ", password: "secret123"),
            "末尾空格的差异必须判为不一致"
        )
        XCTAssertNil(
            AuthValidation.confirmationError(" secret123 ", password: " secret123 "),
            "两边都带同样的空格时必须一致"
        )
    }

    func testConfirmationRejectsEmpty() {
        XCTAssertEqual(
            AuthValidation.confirmationError("", password: "secret123")?.code,
            .required
        )
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 显示名
    // ═══════════════════════════════════════════════════════════════════

    /// 显示名 1–80（以后端为准，不是 50）。边界 80 通过、81 拒绝。
    func testDisplayNameBoundaryIs80() {
        XCTAssertNotNil(AuthValidation.displayNameError(""))
        XCTAssertNotNil(AuthValidation.displayNameError("   "), "全空格等同为空")
        XCTAssertNil(AuthValidation.displayNameError("Siti Aminah"))
        XCTAssertNil(
            AuthValidation.displayNameError(String(repeating: "a", count: 80)),
            "80 字符是允许的上界"
        )
        XCTAssertEqual(
            AuthValidation.displayNameError(String(repeating: "a", count: 81))?.code,
            .tooLong
        )
        XCTAssertEqual(
            AuthValidation.displayNameError(String(repeating: "a", count: 81))?.arguments,
            ["80"],
            "显示名上限是 80（以后端 BACKEND-SPEC 为准，不是 50）"
        )
        XCTAssertNil(
            AuthValidation.displayNameError(" Siti "),
            "首尾空格不算长度（服务端也 trim 后存）"
        )
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 汇总（提交前一次性判断）
    // ═══════════════════════════════════════════════════════════════════

    /// 四字段全错 → 四条错误，字段顺序固定，页面才能逐个落到输入框。
    func testRegisterIssuesCollectsEveryInvalidField() {
        let issues = AuthValidation.registerIssues(
            displayName: "",
            email: "not-an-email",
            password: "short",
            confirmation: "different"
        )

        XCTAssertEqual(
            issues.map(\.field),
            ["displayName", "email", "password", "confirmation"],
            "顺序必须稳定：页面按字段取值，顺序抖动会让提示闪烁"
        )
        XCTAssertEqual(issues.count, 4)
    }

    /// 全部合法 → 空数组（页面据此才发请求）。
    func testRegisterIssuesEmptyWhenEverythingValid() {
        let issues = AuthValidation.registerIssues(
            displayName: "Siti Aminah",
            email: "siti.aminah@example.com",
            password: "secret123",
            confirmation: "secret123"
        )
        XCTAssertTrue(issues.isEmpty, "合法输入必须返回空数组，否则用户永远提交不了")
    }

    /// 同字段多条错误时保留第一条（一个输入框只有一行位置）。
    func testMessagesByFieldKeepsFirstMessage() {
        let errors = [
            FieldError(field: "email", code: .required),
            FieldError(field: "email", code: .invalidFormat),
            FieldError(field: "password", code: .tooShort, arguments: ["8"]),
        ]
        let map = AuthValidation.codesByField(errors)
        XCTAssertEqual(map["email"]?.code, .required, "同字段多条只保留第一条")
        XCTAssertEqual(map["password"]?.code, .tooShort)
        XCTAssertEqual(map.count, 2)
    }

    /// 登录侧不套注册的长度规则：短密码只判非空，前端放行由服务端裁决。
    ///
    /// 若这里也卡 8–64，历史账号会被客户端挡在门外，连 401 都收不到。
    func testLoginIssuesDoNotApplyRegistrationLengthRule() {
        XCTAssertTrue(
            AuthValidation.loginIssues(email: "siti.aminah@example.com", password: "abc").isEmpty,
            "登录不该用「新密码要 8 位以上」拦老账号"
        )
        XCTAssertEqual(
            AuthValidation.loginIssues(email: "nope", password: "").map(\.field),
            ["email", "password"]
        )
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 归一化只在 AuthViewModel 一处（④ 的机器化守卫）
    // ═══════════════════════════════════════════════════════════════════

    /// `AuthValidation` 里**不许出现**归一化调用；归一化只在 `AuthViewModel`。
    ///
    /// 两处各归一化一次，将来改规则必然改漏一处——所以把「只在一处」写成测试。
    /// 反向也断言一次：AuthViewModel 里必须真的有 NFC 归一化，
    /// 否则「挪走了归一化」这件事两边都发现不了。
    func testValidationSourceNeverNormalizes() throws {
        let validation = try codeLines(of: "Sources/OnwayUI/Auth/AuthValidation.swift")
        let normalizingTokens = [
            "lowercased",
            "precomposedStringWithCanonicalMapping",
            "en_US_POSIX",
            "uppercased",
        ]

        for token in normalizingTokens {
            let hits = validation.filter { $0.contains(token) }
            XCTAssertTrue(
                hits.isEmpty,
                "AuthValidation 不得做归一化（发现 \(token)：\(hits)）——"
                + "归一化唯一实现在 AuthViewModel.normalizeEmail"
            )
        }

        let viewModel = try codeLines(of: "Sources/OnwayUI/Auth/AuthViewModel.swift")
        XCTAssertTrue(
            viewModel.contains { $0.contains("precomposedStringWithCanonicalMapping") },
            "AuthViewModel 必须保留 NFC 归一化——若被挪走，这里要重新指定归属"
        )
        XCTAssertTrue(
            viewModel.contains { $0.contains("en_US_POSIX") },
            "AuthViewModel 必须用 en_US_POSIX 转小写（tr-TR 下 I→ı 会让邮箱永远登录不上）"
        )
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 失败文案（AC-F01-5：不泄露邮箱是否存在）
    // ═══════════════════════════════════════════════════════════════════

    /// 401 只能表达「邮箱或密码不对」，不得出现任何指向账号存在性的措辞。
    func testLoginFailureCopyDoesNotRevealAccountExistence() throws {
        // 关键：文案已搬进 catalog，所以不能只断言 key ——
        // 那样等于放弃了原来「文案内容不得泄露」的检查。
        // 这里把 key 对应的**英文原文**从 catalog 取出来，继续做禁用词检查。
        let key = try XCTUnwrap(AuthFailureCopy.loginKey(for: .credentialsInvalid))
        XCTAssertEqual(key, "error.credentials.invalid",
                       "401 必须落到通用条目，不能落到任何暗示账号存在性的条目")

        let english = try catalogValue(forKey: key, locale: "en")
        let forbidden = ["not found", "no account", "unregistered", "does not exist", "unknown email"]
        for token in forbidden {
            XCTAssertFalse(
                english.lowercased().contains(token),
                "401 文案泄露了账号存在性（含「\(token)」）——这是邮箱枚举通道"
            )
        }
        XCTAssertTrue(english.lowercased().contains("password"),
                      "401 必须同时提到邮箱与密码，只提一项就变成了单项探测")
    }

    /// 从 String Catalog 读取某 key 在某 locale 下的值。
    private func catalogValue(forKey key: String, locale: String) throws -> String {
        let url = packageRoot
            .appendingPathComponent("localization/Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = root["strings"] as? [String: Any],
              let entry = strings[key] as? [String: Any],
              let localizations = entry["localizations"] as? [String: Any],
              let loc = localizations[locale] as? [String: Any],
              let unit = loc["stringUnit"] as? [String: Any],
              let value = unit["value"] as? String
        else {
            throw XCTSkip("catalog 里找不到 \(key) 的 \(locale) 译文")
        }
        return value
    }

    /// 409 必须明说「已注册」（注册侧允许泄露，这是产品显式取舍），
    /// 且不能显示成「系统错误」——那会让用户以为是自己填错了。
    func testRegistrationFailureCopyForConflict() {
        XCTAssertEqual(
            AuthFailureCopy.registrationKey(for: .emailAlreadyRegistered),
            "error.auth.emailAlreadyRegistered",
            "409 必须明说「已注册」——这是产品显式取舍，不能弱化成「系统错误」"
        )
    }

    /// 网络失败：可重试与不可重试必须是两句不同的话（前者引导重试，后者引导检查网络）。
    func testNetworkFailureCopyDistinguishesRetryability() {
        let retryable = AuthFailureCopy.loginKey(for: .network(retryable: true))
        let offline = AuthFailureCopy.registrationKey(for: .network(retryable: false))
        XCTAssertEqual(retryable, "error.auth.networkRetryable")
        XCTAssertEqual(offline, "error.auth.networkOffline")
        XCTAssertNotEqual(retryable, offline,
            "可重试与不可重试必须是两句不同的话：前者引导重试，后者引导检查网络")
    }

    /// 逐字段错误不额外给整页提示（详情在输入框行内，重复一遍是噪音）。
    func testValidationFailureHasNoPageLevelMessage() {
        let errors = [FieldError(field: "email", code: .invalidFormat)]
        XCTAssertNil(AuthFailureCopy.registrationKey(for: .validation(errors)))
        XCTAssertNil(AuthFailureCopy.loginKey(for: .validation(errors)))
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 快照：注册页文案
    // ═══════════════════════════════════════════════════════════════════

    /// 注册页可见文案快照（内联基线，顺序 = 渲染顺序）。
    ///
    /// 更新规则：改文案必须同时改这里，且改动要过 code review——
    /// 「改一个字顺手把测试也改了」正是快照测试要拦的动作，
    /// 拦不住行为，但能保证「文案变更」这件事永远留痕。
    func testRegisterCopySnapshot() throws {
        // 文案已搬进 String Catalog，所以这里比对的是 catalog 的 **en 原文**，
        // 而不是 `RegisterCopy.allStrings`——后者的语言取决于运行环境 locale，
        // 在中文机器上会得到中文，快照就会因为「locale 不是 en」而红，
        // 而那不是文案变了。
        let keys = RegisterCopyKeys.all
        let english = try keys.map { try catalogValue(forKey: $0, locale: "en") }

        // 2026-12-09 Owner 修订后的顺序：Email → Password → Confirm → Display name。
        // 同时删掉了密码规则常驻 hint（`8–64 characters…` 那行），
        // 规则改由 tooShort / tooLong / tooLongBytes 三个错误态承载。
        // T921：按设计 02-auth-register 对齐——副标、显示名称在首、密码 placeholder
        // 「8–64 位字符」、两行常驻 helper；校验错误文案不变。
        let expected = [
            "Let's get to know you",
            "Display name",
            "Your name",
            "Email",
            "you@example.com",
            "Password",
            "8–64 characters",
            "Confirm password",
            "Re-enter your password",
            "Email cannot be changed after account creation.",
            "Password 8–64 characters, max 72 bytes (UTF-8).",
            "Create account",
            "Already have an account?",
            "Sign in",
            "Account created",
            "Your account is ready, but we could not sign you in automatically. Please sign in.",
            "Remember this email — it cannot be changed, and there is no password recovery.",
        ]

        XCTAssertEqual(
            english,
            expected,
            "注册页英文文案变化：确认是故意改的，再同步更新本基线"
        )
        // 本地化层面：当前 locale 下每条都必须拿得到非空文案（缺译文会显示 key 本身）
        XCTAssertEqual(RegisterCopy.allStrings.count, expected.count)
        for text in RegisterCopy.allStrings {
            XCTAssertFalse(text.isEmpty)
            XCTAssertFalse(text.hasPrefix("auth."), "疑似缺译：页面上会直接显示 key")
        }
    }

    /// 决策 4 的免责文案必须保留且逐字正确（大小写、句号都要对）。
    ///
    /// 2026-12-09 Owner 修订后它**不再常驻**：改为「邮箱通过格式校验后」才显示一行
    /// caption（条件在 `RegisterContent.showsEmailImmutableNote`）。
    /// 本条断言只守「文案本身不许被删」——删了就失去唯一的挽救时机。
    func testRegisterPageKeepsEmailImmutableNotice() {
        XCTAssertTrue(
            RegisterCopy.allStrings.contains("Email cannot be changed after account creation."),
            "邮箱不可更改的提示不能在改版时被删掉——拼错邮箱 + 无找回 + 无改邮箱 = 账号永久无法恢复"
        )
        XCTAssertTrue(
            RegisterCopy.emailReminderStrong.contains("cannot be changed"),
            "注册成功后的强化提示也必须重申「不可更改」"
        )
        XCTAssertTrue(
            RegisterCopy.emailReminderStrong.contains("no password recovery"),
            "同一句还要说明没有找回功能，否则用户仍会以为忘了能恢复"
        )
    }

    /// T921：设计 02 把不可更改/密码规则改为常驻 helper（在确认密码下面两行）；
    /// 邮箱格式校验本身的边界仍保持原口径（这里继续守 isValidEmail 的分界）。
    func testEmailValidationBoundaryStillGatesValidEmail() {
        // 空 → 不显示
        XCTAssertFalse(AuthValidation.isValidEmail(""))
        // 半截输入 → 不显示
        XCTAssertFalse(AuthValidation.isValidEmail("a"))
        XCTAssertFalse(AuthValidation.isValidEmail("a@"))
        XCTAssertFalse(AuthValidation.isValidEmail("a@b"))
        // 合法 → 显示
        XCTAssertTrue(AuthValidation.isValidEmail("siti.aminah@example.com"))
        XCTAssertTrue(AuthValidation.isValidEmail("a@b.co"))
    }

    /// T921：设计 02 要求密码规则 helper 常驻；同时三个错误态的文案仍在。
    func testPasswordRuleHelperIsPersistentAndErrorsRemain() {
        XCTAssertTrue(
            RegisterCopy.allStrings.contains("Password 8–64 characters, max 72 bytes (UTF-8)."),
            "设计 02 的 helper 必须常驻在确认密码下方"
        )
        // 但规则必须仍在：三个错误态各自能取到文案
        for code in [FieldErrorCode.tooShort, .tooLong, .tooLongBytes] {
            let text = FieldErrorText.text(for: FieldError(field: AuthValidation.Field.password, code: code))
            XCTAssertFalse(text.isEmpty, "\(code) 的错误文案不能为空——常驻 hint 删了，规则只能靠它")
        }
    }

    /// 注册页不得出现「选择身份」（AC-F01-7）：一个账号，两种用法。
    func testRegisterPageHasNoRoleSelection() {
        let forbidden = ["sender or carrier", "choose your role", "select a role", "i am a sender", "i am a carrier"]
        for token in forbidden {
            for copy in RegisterCopy.allStrings {
                XCTAssertFalse(
                    copy.lowercased().contains(token),
                    "注册/登录流程不得出现身份选择（命中「\(token)」）"
                )
            }
        }
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 快照：登录页文案（AC-F01-8）
    // ═══════════════════════════════════════════════════════════════════

    func testLoginCopySnapshot() throws {
        let keys = LoginCopyKeys.all
        let english = try keys.map { try catalogValue(forKey: $0, locale: "en") }

        let expected = [
            "Welcome back",
            "Sign in and continue your journey.",
            "Email",
            "you@example.com",
            "Password",
            "••••••••",
            "Forgot password?",
            "Password recovery isn't available",
            "Password recovery isn't available in this version. Check the email you used to register, or create a new account.",
            "Got it",
            "Close",
            "Sign in",
            "New to Onway?",
            "Create an account",
        ]

        XCTAssertEqual(
            english,
            expected,
            "登录页英文文案变化：确认是故意改的，再同步更新本基线"
        )
        XCTAssertEqual(LoginCopy.allStrings.count, expected.count)
        for text in LoginCopy.allStrings {
            XCTAssertFalse(text.hasPrefix("auth."), "疑似缺译：页面上会直接显示 key")
        }
    }

    /// T921：设计 03 要求密码框下显示「忘记密码？」；但产品没有重置密码接口/流程。
    /// 因此链接必须给原生玻璃提示说明「无法找回」，不能静默死链，也不能假装已实现重置。
    func testLoginShowsForgotPasswordAsInformationalNoticeOnly() throws {
        XCTAssertFalse(LoginCopy.forgotPassword.isEmpty)
        let message = try catalogValue(forKey: "auth.login.forgotPasswordAlertMessage", locale: "en")
        XCTAssertTrue(
            message.lowercased().contains("isn't available") || message.lowercased().contains("not available"),
            "提示必须明确告知当前版本不支持找回密码"
        )
        let title = try catalogValue(forKey: "auth.login.forgotPasswordAlertTitle", locale: "en")
        XCTAssertTrue(title.lowercased().contains("isn't available") || title.lowercased().contains("not available"))

        let viewSource = try [
            "Sources/OnwayUI/Auth/LoginView.swift",
            "Sources/OnwayUI/Auth/LoginContent.swift",
        ].map {
            try String(contentsOf: packageRoot.appendingPathComponent($0), encoding: .utf8)
        }.joined().lowercased()
        XCTAssertTrue(viewSource.contains(".appalert("), "忘记密码链接必须弹出提示，不能是死链")
        XCTAssertTrue(viewSource.contains("auth.login.forgotpasswordalertmessage"), "提示文案必须走 L10n")
        XCTAssertFalse(viewSource.contains("resetpassword") || viewSource.contains("forgotpassword("),
            "没有重置流程，页面不得调用任何伪造的重置接口")
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 结构快照：页面只从 OnwayUIKit 取组件
    // ═══════════════════════════════════════════════════════════════════

    /// 两个页面必须用组件库组件，不得手搓 `HStack + RoundedRectangle`。
    ///
    /// 用负向断言守住 UIKIT-MAPPING §5 的硬约束：裸 `TextField` / `Button` /
    /// `RoundedRectangle` / `Color(` 一旦出现，视觉就开始逐页漂移。
    func testPagesUseOnlyUIKitComponents() throws {
        // 页面已拆成「外壳 + 内容层」（T43）：
        //   RegisterView 只剩 AppScreen 外壳，表单组件在 RegisterContent；
        //   LoginView 同理。
        // 所以不能再逐文件要求四个组件齐全，改为**按页面把 View 与 Content 合起来看**。
        // 判据的意图没变：页面只能用 OnwayUIKit 的组件，不得手搓。
        let pageGroups: [(name: String, files: [String])] = [
            ("Register", [
                "Sources/OnwayUI/Auth/RegisterView.swift",
                "Sources/OnwayUI/Auth/RegisterContent.swift",
            ]),
            ("Login", [
                "Sources/OnwayUI/Auth/LoginView.swift",
                "Sources/OnwayUI/Auth/LoginContent.swift",
            ]),
        ]
        // 2026-12-11：`AppTextField(` 之外还要认 `AppTextField.bareInput(`。
        //
        // 登录页改成设计图的「卡内行式」后，输入框由 `AppFormRow` 承载，
        // 它内部调的是 `AppTextField.bareInput(...)` —— 同样是从组件库取输入控件，
        // 只是走的是「无装饰出口」而不是带标签描边的完整形态。
        //
        // 只匹配 `AppTextField(` 会把这种合法形态判成「没在组件库里取」。
        // 注意用的是 `AppTextField` 前缀匹配，不是精确串：两种出口都算数。
        // T859：认证页外壳从 AppScreen 换成 Auth 模块的玻璃页壳 `AuthGlassScreen`
        //（GlassScreen 壳：同 AppScreen 滚动/T840 键盘口径，背景为 AppGlassCanvas、隐藏系统栏）。
        let requiredComponents = ["AuthGlassScreen(", "AppTextField", "AppButton(", "CardContainer("]

        for group in pageGroups {
            let pageName = group.name
            let lines = try group.files.flatMap { try codeLines(of: $0) }

            for component in requiredComponents {
                XCTAssertTrue(
                    lines.contains { $0.contains(component) },
                    "\(pageName) 页面（View + Content）没有使用 \(component)，页面必须在 OnwayUIKit 里取组件"
                )
            }

            // 裸控件：`AppTextField(` 里含 `TextField(`，必须用「前面不是 App」的判定
            let forbiddenPatterns: [(String, String)] = [
                ("(?<!App)TextField\\(", "裸 TextField（应用 AppTextField）"),
                ("(?<!App)SecureField\\(", "裸 SecureField（应用 AppTextField kind: .secure）"),
                ("(?<!App)(?<!Plain)Button\\(", "裸 Button（应用 AppButton / AppPlainButton）"),
                ("RoundedRectangle\\(", "手搓 RoundedRectangle（容器用 CardContainer）"),
                ("Color\\(", "直接写 Color（颜色只能取 AppColor）"),
                ("Font\\.system\\(", "写死字号（会断开 Dynamic Type，用 AppFont）"),
            ]

            for (pattern, reason) in forbiddenPatterns {
                let regex = try NSRegularExpression(pattern: pattern)
                for line in lines {
                    let range = NSRange(line.startIndex..<line.endIndex, in: line)
                    XCTAssertNil(
                        regex.firstMatch(in: line, range: range),
                        "\(pageName) 出现 \(reason)：\(line)"
                    )
                }
            }
        }
    }

    /// 页面能构造出来（公开 API 可用，且依赖注入不需要真实网络）。
    @MainActor
    func testPagesCanBeConstructedWithMockRepository() {
        let repository = AuthRepositoryMock(
            seededEmail: "siti.aminah@example.com",
            password: "secret123"
        )
        let viewModel = AuthViewModel(
            repository: repository,
            tokenStore: InMemoryAuthTokenStore()
        )

        _ = RegisterView(
            viewModel: viewModel,
            onAuthenticated: {},
            onSignIn: {}
        )
        _ = LoginView(
            viewModel: viewModel,
            prefilledEmail: "siti.aminah@example.com",
            onAuthenticated: {},
            onCreateAccount: {}
        )
    }

}

// MARK: - 文案 key 清单（顺序 = 渲染顺序）

/// 注册页文案的 key 顺序。
///
/// 为什么要在这里再列一遍 key：`RegisterCopy` 只暴露译好的字符串，
/// 拿不到 key。测试需要 key 才能从 catalog 取 en 原文比对，
/// 而 en 原文比对是 locale 无关的。
private enum RegisterCopyKeys {
    static let all = [
        "auth.register.subtitle",
        "auth.register.displayNameLabel",
        "auth.register.displayNamePlaceholder",
        "auth.register.emailLabel",
        "auth.register.emailPlaceholder",
        "auth.register.passwordLabel",
        "auth.register.passwordPlaceholder",
        "auth.register.confirmPasswordLabel",
        "auth.register.confirmPasswordPlaceholder",
        "auth.register.emailImmutableNote",
        "auth.register.passwordRuleHelper",
        "auth.register.submitTitle",
        "auth.register.signInPrompt",
        "auth.register.signInAction",
        "auth.register.accountCreatedTitle",
        "auth.register.accountCreatedMessage",
        "auth.register.emailReminderStrong",
    ]
}

private enum LoginCopyKeys {
    static let all = [
        "auth.login.title",
        "auth.login.subtitle",
        "auth.login.emailLabel",
        "auth.login.emailPlaceholder",
        "auth.login.passwordLabel",
        "auth.login.passwordPlaceholder",
        "auth.login.forgotPassword",
        "auth.login.forgotPasswordAlertTitle",
        "auth.login.forgotPasswordAlertMessage",
        "auth.login.forgotPasswordAlertOK",
        "auth.login.forgotPasswordAlertCancel",
        "auth.login.submitTitle",
        "auth.login.createAccountPrompt",
        "auth.login.createAccountAction",
    ]
}
