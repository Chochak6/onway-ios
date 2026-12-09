// OnwayUITests —— F-01 两步登录状态机
//
// 卡面要求覆盖四件事：合法邮箱可前进 / 非法不可前进 / back() 保留 email / 初始为 email 步。
// 下面每个用例都对着一条**会写错的地方**，不是对着一个方法名。
//
// 一处刻意的设计取舍写在最前面：本测试**不自己实现邮箱校验**，
// 而是拿 `LoginStepState.canAdvance` 与 `AuthValidation.emailError == nil` 交叉验证——
// 状态机声称「复用既有校验」，那就必须证明两者结论一致，
// 否则「复用」只是注释里的一句话。

import XCTest
@testable import OnwayUI

final class LoginStepTests: XCTestCase {

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 初始状态
    // ═══════════════════════════════════════════════════════════════════

    /// 初始必须是邮箱步——这是卡上的硬要求，也是 Owner 那句
    /// 「先输入账号 → 再输入密码」的起点。
    func testInitialStepIsEmail() {
        let state = LoginStepState()

        XCTAssertEqual(state.step, .email, "初始步必须是 .email")
        XCTAssertTrue(state.isAtEmail)
        XCTAssertFalse(state.isAtPassword)
        XCTAssertEqual(state.email, "", "没有预填时邮箱为空")
        XCTAssertFalse(state.canSubmitPassword, "邮箱步不能直接提交密码")
    }

    /// 预填邮箱不经过校验就被接受：它可能来自上一个页面/服务端，
    /// 此时用户还没操作过，不该被这个状态机判成非法。
    func testPrefilledEmailIsKeptWithoutValidation() {
        let state = LoginStepState(email: "not-an-email")

        XCTAssertEqual(state.email, "not-an-email")
        XCTAssertEqual(state.step, .email, "预填邮箱不会让状态机自动跳步")
    }

    /// 显式指定起始步也成立（后续「刷新后停在密码步」之类场景要用）。
    func testCanStartAtPasswordStep() {
        let state = LoginStepState(step: .password, email: "siti.aminah@example.com")

        XCTAssertEqual(state.step, .password)
        XCTAssertTrue(state.isAtPassword)
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 合法邮箱可前进
    // ═══════════════════════════════════════════════════════════════════

    /// 合法邮箱 → 前进到密码步，且 email 被存下。
    func testValidEmailAdvancesToPasswordStep() {
        var state = LoginStepState()

        let advanced = state.advance(email: "siti.aminah@example.com")

        XCTAssertTrue(advanced, "合法邮箱必须能前进")
        XCTAssertEqual(state.step, .password)
        XCTAssertEqual(state.email, "siti.aminah@example.com")
        XCTAssertTrue(state.canSubmitPassword)
    }

    /// 首尾空格不算错：手机键盘与自动补全会留空格。
    ///
    /// 这条同时钉住「存下来的 email 是 trim 过的」——不 trim 就会把空格
    /// 一路带到服务端的账号标识里。
    func testValidEmailWithSurroundingSpacesAdvancesAndIsTrimmed() {
        var state = LoginStepState()

        let advanced = state.advance(email: "  siti.aminah@example.com  ")

        XCTAssertTrue(advanced, "首尾空格不该拦住用户")
        XCTAssertEqual(state.step, .password)
        XCTAssertEqual(
            state.email,
            "siti.aminah@example.com",
            "存下来的必须是 trim 后的值，否则空格会被带进后续流程"
        )
    }

    /// 前进只做 trim，**不做小写、不做 NFC**——
    /// 那三步归一化的唯一实现在 AuthViewModel，这里再做一次就是两处规则。
    func testAdvanceDoesNotLowercaseOrNormalize() {
        var state = LoginStepState()

        state.advance(email: "Siti.Aminah@EXAMPLE.COM")

        XCTAssertEqual(
            state.email,
            "Siti.Aminah@EXAMPLE.COM",
            "状态机不得转小写：归一化只在 AuthViewModel 一处，否则改规则必然改漏"
        )
    }

    /// 一组真实会出现的合法地址都必须能前进（含 `+` 标签、多级域名、`%`）。
    func testAdvanceAcceptsRealWorldEmailShapes() {
        let valid = [
            "user@example.com",
            "siti.aminah@example.com",
            "a+b@sub.example.co",
            "user_name@example-my.com",
            "u%tag@example.org",
        ]

        for email in valid {
            var state = LoginStepState()
            XCTAssertTrue(state.advance(email: email), "应能前进：[\(email)]")
            XCTAssertEqual(state.step, .password, "应进入密码步：[\(email)]")
            XCTAssertEqual(state.email, email, "应原样存下（仅 trim）：[\(email)]")
        }
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 非法不可前进
    // ═══════════════════════════════════════════════════════════════════

    /// 非法邮箱 → **原地不动**，且 email 不被污染。
    ///
    /// 「原地不动」比「报错了但状态已变」重要：状态变了，界面就会跳到密码页，
    /// 用户对着一个空邮箱输完密码才发现上一步是错的。
    func testInvalidEmailDoesNotAdvanceAndKeepsState() {
        var state = LoginStepState(email: "siti.aminah@example.com")   // 先有合法值

        let advanced = state.advance(email: "not-an-email")

        XCTAssertFalse(advanced, "非法邮箱必须返回 false")
        XCTAssertEqual(state.step, .email, "必须原地不动，不能跳到密码页")
        XCTAssertEqual(
            state.email,
            "siti.aminah@example.com",
            "被拒的输入不得覆盖已有的合法邮箱"
        )
    }

    /// 空与全空格：都是「没填」，不能前进。
    ///
    /// 特别注意全空格——若只判 `isEmpty`，`"   "` 会被当成填了东西。
    func testEmptyAndWhitespaceOnlyEmailCannotAdvance() {
        for raw in ["", " ", "   ", "\n", " \t \n "] {
            var state = LoginStepState()
            XCTAssertFalse(
                state.advance(email: raw),
                "输入 [\(raw.debugDescription)] 必须不能前进"
            )
            XCTAssertEqual(state.step, .email)
            XCTAssertTrue(state.email.isEmpty, "被拒输入不得写入 email")
        }
    }

    /// 常见错字矩阵：每条都是真实手误，必须全部拦住。
    func testMalformedEmailMatrixCannotAdvance() {
        let invalid: [(String, String)] = [
            ("user", "没有 @"),
            ("user@", "域名空"),
            ("@example.com", "local part 空"),
            ("user@example", "域名没有点"),
            ("user@example.c", "顶级域只有一个字符"),
            ("user@@example.com", "两个 @"),
            ("user name@example.com", "local part 含空格"),
            ("us..er@example.com", "local part 连续点"),
            (".user@example.com", "local part 以点开头"),
            ("user@-example.com", "域名段以连字符开头"),
        ]

        for (email, reason) in invalid {
            var state = LoginStepState()
            XCTAssertFalse(
                state.advance(email: email),
                "应拦住（\(reason)）：[\(email)]"
            )
            XCTAssertEqual(state.step, .email)
        }
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - back() 保留 email
    // ═══════════════════════════════════════════════════════════════════

    /// 从密码步返回 → 回到邮箱步，**email 原样还在**。
    ///
    /// 这是卡上点名的一条：用户返回是去「改」邮箱，不是去重打一遍。
    func testBackReturnsToEmailStepAndKeepsEmail() {
        var state = LoginStepState()
        state.advance(email: "siti.aminah@example.com")
        XCTAssertEqual(state.step, .password)

        state.back()

        XCTAssertEqual(state.step, .email)
        XCTAssertEqual(
            state.email,
            "siti.aminah@example.com",
            "back() 不得清空 email——用户是回去改，不是回去重打"
        )
        XCTAssertFalse(state.canSubmitPassword, "回到邮箱步后不能直接提交密码")
    }

    /// back() 是幂等的：已经在邮箱步时再调一次不出事。
    ///
    /// 界面上「返回」按钮可能在没有上一页时仍可点。把它做成幂等，
    /// 界面就不必自己判断「有没有上一页」。
    func testBackIsIdempotentAtEmailStep() {
        var state = LoginStepState(email: "siti.aminah@example.com")

        state.back()
        state.back()

        XCTAssertEqual(state.step, .email)
        XCTAssertEqual(state.email, "siti.aminah@example.com")
    }

    /// 完整往返：前进 → 返回 → 改邮箱 → 再前进。
    ///
    /// 这条覆盖真实交互：用户发现邮箱打错了，退回去改一个字，再继续。
    func testRoundTripAllowsEditingEmail() {
        var state = LoginStepState()
        XCTAssertTrue(state.advance(email: "siti.aminha@example.com"))   // 打错

        state.back()
        XCTAssertEqual(state.step, .email)
        XCTAssertEqual(state.email, "siti.aminha@example.com", "退回后仍能看到打错的那个值")

        XCTAssertTrue(state.advance(email: "siti.aminah@example.com"))   // 改对
        XCTAssertEqual(state.step, .password)
        XCTAssertEqual(state.email, "siti.aminah@example.com", "改完后存的是新值")
    }

    /// 退回后输入非法邮箱 → 停在邮箱步，但**上一次的合法邮箱仍在**。
    ///
    /// 真实场景：用户回去想把地址改成另一个，改了半截（还没打完）点继续。
    /// 此时既不该前进，也不该把他已经确认过的地址弄丢。
    func testBackThenInvalidInputKeepsPreviousEmail() {
        var state = LoginStepState()
        state.advance(email: "siti.aminah@example.com")
        state.back()

        XCTAssertFalse(state.advance(email: "siti@"))

        XCTAssertEqual(state.step, .email)
        XCTAssertEqual(state.email, "siti.aminah@example.com")
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 复用既有校验（「不许新写正则」的机器化守卫）
    // ═══════════════════════════════════════════════════════════════════

    /// 状态机的判定必须与 `AuthValidation` **完全一致**。
    ///
    /// 若哪天有人在这里塞一条自己的正则，两边结论就会分叉，
    /// 这个用例会立刻红。它守的是「一处真源」，不是某个具体地址。
    func testCanAdvanceMatchesAuthValidationExactly() {
        let samples = [
            "user@example.com",
            "  user@example.com  ",
            "UPPER@EXAMPLE.COM",
            "a+b@sub.example.co",
            "",
            " ",
            "user",
            "user@",
            "@example.com",
            "user@example",
            "user@example.c",
            "us..er@example.com",
            ".user@example.com",
            "user@-example.com",
            "user name@example.com",
            String(repeating: "a", count: 64) + "@example.com",    // local part 正好 64，合法
            String(repeating: "a", count: 65) + "@example.com",    // local part 超限，非法
        ]

        for email in samples {
            XCTAssertEqual(
                LoginStepState.canAdvance(email: email),
                AuthValidation.emailError(email) == nil,
                "状态机与 AuthValidation 结论分叉（说明有人新写了一条规则）：[\(email)]"
            )
        }
    }

    /// `isValidEmail` 的入参不做 trim，所以「只有空格的输入」在它那里的语义
    /// 与 `emailError` 不同（后者先 trim、再判必填）。
    ///
    /// 状态机走的是 `emailError`——这条用例把这个选择钉死，
    /// 否则下一个人「为了快一点」改成裸的 `isValidEmail`，空格输入就会漏过去。
    func testCanAdvanceUsesEmailErrorNotBareIsValidEmailForEmptiness() {
        XCTAssertFalse(LoginStepState.canAdvance(email: "   "))
        XCTAssertNotNil(AuthValidation.emailError("   "), "emailError 必须把它判成必填缺失")

        let whitespaceCases = ["", " ", "\n", "\t"]
        for raw in whitespaceCases {
            XCTAssertEqual(
                LoginStepState.canAdvance(email: raw),
                AuthValidation.emailError(raw) == nil,
                "空/空白输入必须与 emailError 同口径：[\(raw.debugDescription)]"
            )
            XCTAssertFalse(
                LoginStepState.canAdvance(email: raw),
                "空/空白输入永远不能前进：[\(raw.debugDescription)]"
            )
        }
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 值语义（可以被 @State 持有）
    // ═══════════════════════════════════════════════════════════════════

    /// 状态是值类型：拷贝出去之后互不影响，SwiftUI `@State` 才能靠它触发重绘。
    func testStateIsValueSemantic() {
        var original = LoginStepState()
        original.advance(email: "siti.aminah@example.com")

        var copy = original
        copy.back()

        XCTAssertEqual(original.step, .password, "原值不受副本影响")
        XCTAssertEqual(copy.step, .email)
        XCTAssertEqual(original.email, copy.email, "email 是值拷贝，两边都还在")
    }

    /// 相等的状态必须 `==`（`Equatable` 是 `onChange` / diff 能工作的前提）。
    func testEquatableByStepAndEmail() {
        var a = LoginStepState()
        var b = LoginStepState()

        XCTAssertEqual(a, b, "两个初始状态相等")

        a.advance(email: "siti.aminah@example.com")
        XCTAssertNotEqual(a, b, "步不同则不相等")

        b.advance(email: "siti.aminah@example.com")
        XCTAssertEqual(a, b, "同一步同一邮箱则相等")

        var c = LoginStepState()
        c.advance(email: "other@example.com")
        XCTAssertNotEqual(a, c, "邮箱不同则不相等")
    }
}
