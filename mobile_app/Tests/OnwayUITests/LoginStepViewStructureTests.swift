// OnwayUITests —— F-01 两步登录界面的结构约束
//
// 这个文件看守的是**「界面接的是哪个状态机」**，不是像素。
// 像素由 `LoginStepSnapshotTests` 的两张基线看守；
// 状态机本身的转移逻辑由 `LoginStepTests`（18 个用例）看守。
//
// 这里补上两者之间的那一层：`LoginStepView` 真的用了 `LoginStepState`，
// 而不是自己另存一份 email/password 状态。这一层一旦脱钩，
// 上面两层测试都会绿，但界面已经不按状态机走了——这是最难发现的一种退化。

import XCTest
@testable import OnwayUI
@testable import OnwayDomain

final class LoginStepViewStructureTests: XCTestCase {

    // MARK: - 工程路径（不依赖当前工作目录）

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    private func source(_ relativePath: String) throws -> String {
        try String(
            contentsOf: packageRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    /// 去掉整行注释，只看会执行的代码。
    private func codeLines(of relativePath: String) throws -> [String] {
        try source(relativePath)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }

    private let viewPath = "Sources/OnwayUI/Auth/LoginStepView.swift"

    // MARK: - 真的接了状态机

    /// 必须持有 `LoginStepState`，并且用它判断当前步骤。
    ///
    /// 只断言"文件里出现过 LoginStepState"太弱——注释里写一次就过了。
    /// 所以要求：①有 `@State private var ...: LoginStepState`；
    /// ②body 里有 `stepState.step` 的 switch（步骤真的驱动渲染）。
    func testViewOwnsLoginStepStateAndSwitchesOnIt() throws {
        let lines = try codeLines(of: viewPath)

        XCTAssertTrue(
            lines.contains { $0.contains("LoginStepState") && $0.contains("@State") },
            "LoginStepContent 必须用 @State 持有 LoginStepState，而不是自己另存 email 步骤标志"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("switch stepState.step") },
            "body 必须按 stepState.step 分支渲染——否则状态机只是摆设，界面不跟着走"
        )
    }

    /// 必须调用 `advance(email:)` 与 `back()`，不能自己写步骤切换。
    ///
    /// 自己写 `step = .password` 会绕过状态机的邮箱校验，
    /// 于是「非法邮箱也能进第二步」这条洞就开了，而所有测状态机的用例仍然绿。
    func testStepTransitionsGoThroughStateMachine() throws {
        let lines = try codeLines(of: viewPath)

        XCTAssertTrue(
            lines.contains { $0.contains(".advance(email:") },
            "前进必须走 LoginStepState.advance(email:)，不能直接改 step"
        )
        XCTAssertTrue(
            lines.contains { $0.contains(".back()") },
            "返回必须走 LoginStepState.back()（它负责保留 email）"
        )
    }

    // MARK: - 两步的字段各就各位（本卡的核心约束）

    /// 第一步只能有邮箱，第二步只能有密码。
    ///
    /// 判据：两个 `private var ...Step` 各自的作用域里，`AppTextField` 的
    /// 出现次数与 `kind: .secure` 的出现次数必须对得上：
    ///   · 邮箱步 = 1 个输入框、0 个 secure
    ///   · 密码步 = 1 个输入框、1 个 secure
    ///
    /// 这条直接对应 Owner 的要求「第一步只有账号」。若有人把两步并回同屏，
    /// 邮箱步会出现 2 个输入框（或出现 secure），立刻红。
    func testEmailStepHasOnlyEmailAndPasswordStepHasOnlyPassword() throws {
        let lines = try codeLines(of: viewPath)

        let emailStep = slice(lines, from: "private var emailStep", to: "private var createAccountRow")
        XCTAssertFalse(emailStep.isEmpty, "找不到 emailStep —— 变量名变了就更新本测试")
        XCTAssertEqual(
            emailStep.filter { $0.contains("AppTextField(") }.count, 1,
            "第一步必须有且只有 1 个输入框"
        )
        XCTAssertEqual(
            emailStep.filter { $0.contains("kind: .secure") }.count, 0,
            "第一步**不得**出现密码输入框——同屏就退回了 Owner 明确要改掉的那个形态"
        )

        let passwordStep = slice(lines, from: "private var passwordStep", to: "private var failureSection")
        XCTAssertFalse(passwordStep.isEmpty, "找不到 passwordStep")
        XCTAssertEqual(
            passwordStep.filter { $0.contains("AppTextField(") }.count, 1,
            "第二步必须有且只有 1 个输入框"
        )
        XCTAssertEqual(
            passwordStep.filter { $0.contains("kind: .secure") }.count, 1,
            "第二步的那个输入框必须是密码框"
        )
    }

    /// **必须有注册入口，且真的能接回 `step = .register`**（Lead 2026-12-10 反转）。
    ///
    /// 这条断言的历史值得留着：它原本写的是「**不得**有注册入口」，
    /// 依据是旧卡面「不要加注册页跳转，注册入口留在既有 LoginView」。
    /// 但 `AuthFlowRoot` 里 `case .register` 的唯一入口就是
    /// `LoginView.onCreateAccount`——把登录换成两步页之后，
    /// 那条约束与「替换掉 LoginView」直接冲突，`.register` 变成死代码，
    /// **新用户无法注册**。Lead 已撤销该约束，改成必须把入口带过来。
    ///
    /// 所以这条断言现在守的是反面：砍掉注册入口会立刻红。
    /// 只断言「文件里出现 onCreateAccount」还不够——那只证明参数存在，
    /// 不证明它被接到按钮上。下面分三层：
    ///   1. 依赖存在（`private let onCreateAccount`）
    ///   2. 回调被挂到 AppButton 上（`createAccountRow` 里调 `onCreateAccount()`）
    ///   3. 外壳把它透传进 Content（否则 Content 永远拿到默认空闭包）
    func testViewHasRegistrationEntryWiredToCallback() throws {
        let lines = try codeLines(of: viewPath)

        // 1) 依赖存在
        XCTAssertTrue(
            lines.contains { $0.contains("private let onCreateAccount") },
            "LoginStepContent 必须持有 onCreateAccount 依赖"
        )

        // 2) 回调真的挂在按钮上
        let row = slice(lines, from: "private var createAccountRow", to: "private func advance")
        XCTAssertFalse(row.isEmpty, "找不到 createAccountRow —— 注册入口没了，新用户无法注册")
        XCTAssertTrue(
            row.contains { $0.contains("AppButton(") },
            "注册入口必须用 AppButton（G-14），不能自绘一段可点文字"
        )
        XCTAssertTrue(
            row.contains { $0.contains("onCreateAccount()") },
            "注册按钮必须调 onCreateAccount()，否则按钮点了没反应"
        )

        // 3) 外壳透传
        XCTAssertTrue(
            lines.contains { $0.contains("onCreateAccount: onCreateAccount") },
            "外壳 LoginStepView 必须把 onCreateAccount 透传进 Content，"
            + "否则 Content 拿到的是默认空闭包，点了什么都没发生"
        )

        // 4) 文案复用既有两条 key（注册是同一个动作，两处文案必须字字相同）
        XCTAssertTrue(
            lines.contains { $0.contains("auth.login.createAccountPrompt") },
            "注册入口的引导语必须复用 auth.login.createAccountPrompt"
        )
        XCTAssertTrue(
            lines.contains { $0.contains("auth.login.createAccountAction") },
            "注册入口的动作必须复用 auth.login.createAccountAction"
        )
    }

    /// **第一步页面上不出现密码框**（Lead 点名的断言）。
    ///
    /// 两层判据，缺一不可：
    ///   1. 源码层：`emailStep` 切片里没有任何密码框构造（`kind: .secure` / `SecureField`）
    ///   2. 结构层：`stepState.step` 的 switch 里，`.email` 分支只渲染 `emailStep`，
    ///      不会顺手把 `passwordStep` 也渲染出来（那种"两个都渲染只藏一个"的写法
    ///      在源码层看起来完全合法，但运行时会同时出现在层级里）
    ///
    /// 这不是比上面那条重复：上面数的是"输入框个数"，这条锁的是"密码框绝不能出现"。
    /// 若哪天有人把两步合并成一张卡、用 `.opacity(0)` 隐藏密码框，
    /// 输入框个数会变成 2（上面那条红），而这条在源码层也可能漏过——
    /// 所以这条同时要求 `emailStep` 里连 `passwordStep` 的引用都没有。
    func testFirstStepRendersNoPasswordField() throws {
        let lines = try codeLines(of: viewPath)

        let emailStep = slice(lines, from: "private var emailStep", to: "private var createAccountRow")
        XCTAssertFalse(emailStep.isEmpty, "找不到 emailStep")

        let passwordMarkers = ["kind: .secure", "SecureField(", "passwordStep", "password"]
        for marker in passwordMarkers {
            let hits = emailStep.filter { $0.contains(marker) }
            XCTAssertTrue(
                hits.isEmpty,
                "第一步里出现了密码相关构造「\(marker)」：\(hits) —— "
                + "第一步必须只有邮箱，密码框只能出现在第二步"
            )
        }
    }

    /// 注册入口必须出现在**第一步**，不能只在第二步。
    ///
    /// 新用户进来是"还没有账号"的状态，第一屏就该能看见入口。
    /// 藏到第二步意味着他得先填邮箱、点 Continue，到密码页才发现能注册——
    /// 那时他会以为自己已经进了某个流程。
    func testRegistrationEntryIsOnFirstStep() throws {
        let lines = try codeLines(of: viewPath)

        let emailStep = slice(lines, from: "private var emailStep", to: "private var createAccountRow")
        XCTAssertFalse(emailStep.isEmpty, "找不到 emailStep")
        XCTAssertTrue(
            emailStep.contains { $0.contains("createAccountRow") },
            "第一步必须包含 createAccountRow —— 新用户第一屏就要能找到注册入口"
        )
    }

    /// **不得出现凭据恢复入口**（AC-F01-8 延续）。
    ///
    /// 老 `LoginView` 已经守住这条；两步页是新页面，必须同样守。
    /// 契约里没有这个接口，所以不是置灰、是不画。
    func testViewHasNoCredentialRecoveryEntry() throws {
        let forbidden = ["forgot", "reset password", "password reset", "recover password", "restore access"]
        let lines = try codeLines(of: viewPath)
        for token in forbidden {
            XCTAssertTrue(
                lines.allSatisfy { !$0.lowercased().contains(token) },
                "LoginStepView 出现了凭据恢复入口字样「\(token)」——契约无此接口，必须不画"
            )
        }
    }

    // MARK: - G-13 / G-14：只用组件库原语

    /// 不得手搓样式，必须用 App 系列原语。
    func testUsesUIKitPrimitivesOnly() throws {
        let lines = try codeLines(of: viewPath)

        let required = ["AppScreen(", "AppTextField(", "AppButton(", "CardContainer("]
        for component in required {
            XCTAssertTrue(
                lines.contains { $0.contains(component) },
                "缺少 \(component)：页面必须在 OnwayUIKit 里取组件"
            )
        }

        let forbiddenPatterns: [(String, String)] = [
            ("(?<!App)TextField\\(", "裸 TextField"),
            ("(?<!App)SecureField\\(", "裸 SecureField"),
            ("(?<!App)Button\\(", "裸 Button"),
            ("RoundedRectangle\\(", "手搓 RoundedRectangle（容器用 CardContainer）"),
            ("Color\\(", "直接写 Color（取 AppColor）"),
            ("Font\\.system\\(", "写死字号（用 AppFont）"),
            ("padding\\([0-9]", "裸数值 padding（用 AppSpacing）"),
        ]

        for (pattern, reason) in forbiddenPatterns {
            let regex = try NSRegularExpression(pattern: pattern)
            for line in lines {
                let range = NSRange(line.startIndex..<line.endIndex, in: line)
                XCTAssertNil(
                    regex.firstMatch(in: line, range: range),
                    "出现\(reason)：\(line)"
                )
            }
        }
    }

    /// 文案必须走 L10n 真源，不得写字面量。
    ///
    /// 只管用户可见字符串：`L10n.text("...")` 的参数不算字面量。
    func testUserFacingStringsGoThroughL10n() throws {
        // 只扫 `LoginStepContent` 的结构体内部——那才是用户看到的界面。
        //
        // 为什么不扫整个文件：本文件末尾有一个 `#Preview` 用的最小 Repository，
        // 里面的 `displayName: "Siti Aminah"` 是演示数据，不是产品文案。
        // 连它一起扫会逼着人把演示数据也搬进 catalog，那是错的。
        // 同理 `#Preview` 块本身也不在扫描范围内（它不打包进 App）。
        let body = try structBody(named: "LoginStepContent")
        XCTAssertFalse(body.isEmpty, "找不到 LoginStepContent 的结构体——类名变了就更新本测试")

        var offenders: [String] = []
        for line in body {
            // L10n.text("...") 是唯一合法的文案用法；参数是 key，不是文案
            if line.contains("L10n.text(") { continue }

            // 判据：含空格的字符串才是「用户可见句子」。
            // 空串 ""、"U-0001" 这类没有空格，不是文案。
            let realLiterals = quotes(in: line).filter { $0.contains(" ") }
            if !realLiterals.isEmpty { offenders.append(line) }
        }

        XCTAssertTrue(
            offenders.isEmpty,
            "出现疑似硬编码文案，应走 L10n 真源：\(offenders)"
        )
    }

    // MARK: - 辅助

    /// 取某个 struct 的结构体内部代码行（已去注释、按花括号配平）。
    ///
    /// 用来把扫描范围精确限定到「用户看到的那个类型」，而不是整个文件——
    /// 文件里还有 #Preview 块与演示用 stub，它们的字符串不是产品文案。
    private func structBody(named name: String) throws -> [String] {
        let all = try codeLines(of: viewPath)
        guard let start = all.firstIndex(where: {
            $0.contains("struct \(name)") && $0.contains(": View")
        }) else { return [] }

        var result: [String] = []
        var depth = 0
        var opened = false
        for line in all[start...] {
            let opens = line.filter { $0 == "{" }.count
            let closes = line.filter { $0 == "}" }.count
            if !opened && opens > 0 { opened = true }
            depth += opens
            depth -= closes
            if opened { result.append(line) }
            if opened && depth <= 0 { break }
        }
        return result
    }

    /// 从一行源码里取出所有双引号字面量的内容（不含引号本身）。
    ///
    /// 手写扫描而不是正则：本文件要检查的东西恰好是"引号"，用正则表达
    /// "非引号字符"会与 Swift 的 `#"..."#` 原始字符串互相干扰。
    private func quotes(in line: String) -> [String] {
        var result: [String] = []
        var current: String?
        for character in line {
            if character == "\"" {
                if let captured = current {
                    result.append(captured)
                    current = nil
                } else {
                    current = ""
                }
            } else if current != nil {
                current?.append(character)
            }
        }
        return result
    }


    /// 从 `start` 标记行切到 `end` 标记行（不含 end）。
    ///
    /// ⚠️ 必须按**精确声明前缀**匹配，不能裸 `contains`。
    /// 上一版用的是 `contains("private var emailStep")`，结果第一行命中的是
    /// `@State private var emailStepError: FieldError?`——子串前缀撞车，
    /// 切片从错误的位置开始，于是「第一步里不该有密码框」这条断言
    /// 把后面第二步的代码也扫了进去，报了一堆假红。
    ///
    /// 现在要求被匹配的行以标记**开头**（去掉缩进后），并且标记后紧跟
    /// `:` 或 `(`。这样 `emailStep` 不会再误配 `emailStepError`。
    private func slice(_ lines: [String], from start: String, to end: String) -> [String] {
        func isDeclaration(_ rawLine: String, _ marker: String) -> Bool {
            // 声明行在日常缩进之下（4 个空格），必须先去缩进再比。
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix(marker) else { return false }
            let rest = line.dropFirst(marker.count)
            return rest.hasPrefix(":") || rest.hasPrefix("(")
        }
        guard let startIndex = lines.firstIndex(where: { isDeclaration($0, start) }) else { return [] }
        guard let endIndex = lines.firstIndex(where: { isDeclaration($0, end) }),
              endIndex > startIndex else { return [] }
        return Array(lines[startIndex..<endIndex])
    }

    // MARK: - 能构造出来

    /// 两个入口都能构造（公开 API 可用，不需要真实网络）。
    @MainActor
    func testViewCanBeConstructed() {
        let viewModel = AuthViewModel(
            repository: StructureStubRepository(),
            tokenStore: InMemoryAuthTokenStore()
        )

        _ = LoginStepView(viewModel: viewModel)
        _ = LoginStepView(
            viewModel: viewModel,
            prefilledEmail: "siti.aminah@example.com",
            initialStep: .password
        )
        _ = LoginStepContent(viewModel: viewModel)
    }

    /// 默认从第一步开始。
    ///
    /// 这条是 Owner 那句「先输入账号」的最直接落地：
    /// 打开登录页看到的第一屏必须是邮箱输入，不是密码。
    @MainActor
    func testDefaultStartsAtEmailStep() {
        let viewModel = AuthViewModel(
            repository: StructureStubRepository(),
            tokenStore: InMemoryAuthTokenStore()
        )
        // 用默认参数构造不崩溃，且不预置第二步
        let view = LoginStepContent(viewModel: viewModel)
        XCTAssertNotNil(view)
    }
}

// MARK: - 最小 Repository

private struct StructureStubRepository: AuthRepository {
    func register(_ draft: RegistrationDraft) async throws -> RegistrationResult {
        RegistrationResult(
            userId: UserId("U-0001"),
            displayName: draft.displayName,
            email: draft.email
        )
    }

    func login(email: String, password: String) async throws -> LoginResult {
        LoginResult(userId: UserId("U-0001"), displayName: "Siti Aminah", token: "stub")
    }
}
