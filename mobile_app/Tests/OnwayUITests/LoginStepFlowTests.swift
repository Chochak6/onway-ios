// OnwayUITests —— F-01 两步登录：状态机在界面里的转移
//
// 三层分工，互不重叠：
//   · `LoginStepTests`           —— 状态机自己的纯逻辑（18 个用例，不含界面）
//   · 本文件                      —— 「界面按什么顺序把状态机推过去」这条链
//   · `LoginStepSnapshotTests`   —— 两张像素基线（布局与非空白）
//   · `LoginStepViewStructureTests` —— 界面接的是状态机，不是自己另存状态
//
// 本文件为什么要有：状态机测试全绿、快照全绿、结构测试全绿，但界面完全可能
// 「点 Continue 什么都没发生」——三层的断言都碰不到这条。这里用真实的状态机
// 走一遍两步流程，把那条缝补上。
//
// 本文件**不渲染界面**（`swift test` 里没有 XCTest UI hosting，点不了真按钮），
// 它模拟的是界面的按钮动作所调用的那条路径：用与界面完全相同的顺序操作状态机。
// 这不等于 UI 自动化；它证明的是「界面那几个动作的组合能走通」，
// 真机点击仍需人工验（已写进 PR 正文，不假装测过）。

import XCTest
@testable import OnwayUI
@testable import OnwayDomain

final class LoginStepFlowTests: XCTestCase {

    // MARK: - 两步流程

    /// 完整主路径：输入合法邮箱 → 前进 → 输密码 → 可提交。
    ///
    /// 这条用例对应 Owner 要求的那条路径本身：「先输入账号 → 进入下一页 → 输入密码」。
    func testHappyPathEmailThenPassword() {
        var state = LoginStepState()
        XCTAssertEqual(state.step, .email, "第一屏必须是邮箱")

        // 第一步的 Continue 动作
        XCTAssertTrue(state.advance(email: "siti.aminah@example.com"))
        XCTAssertEqual(state.step, .password, "合法邮箱后进入第二步")
        XCTAssertEqual(state.email, "siti.aminah@example.com")

        // 第二步的 Sign in 前置条件
        XCTAssertTrue(state.canSubmitPassword, "到了第二步、邮箱合法 → 可以提交")
    }

    /// 非法邮箱点 Continue：**原地不动**，且不会产生"半个前进"的中间态。
    ///
    /// 「半个前进」是最难查的一种：步数是 email，但 email 已被半截值覆盖，
    /// 用户再改就得从错的东西上改起。
    func testInvalidEmailKeepsUserOnFirstStepWithStateIntact() {
        var state = LoginStepState()
        state.advance(email: "siti.aminah@example.com")   // 先确认一个合法值
        state.back()

        // 改成非法值再点 Continue
        XCTAssertFalse(state.advance(email: "siti@"))

        XCTAssertEqual(state.step, .email, "必须留在第一步")
        XCTAssertEqual(state.email, "siti.aminah@example.com", "非法输入不得覆盖已确认的邮箱")
    }

    /// 返回上一步后 email 仍在，用户能直接改一个字继续。
    ///
    /// 这是任务卡点名要求的「返回保留 email」在界面流程里的样子。
    func testBackKeepsEmailSoUserCanEdit() {
        var state = LoginStepState()
        state.advance(email: "siti.aminha@example.com")   // 打错一个字母

        // 点「Use a different email」
        state.back()
        XCTAssertEqual(state.step, .email)
        XCTAssertEqual(
            state.email,
            "siti.aminha@example.com",
            "返回后必须还能看到原来那个（错的）地址，否则用户不知道要改哪个字母"
        )

        // 改对后继续
        XCTAssertTrue(state.advance(email: "siti.aminah@example.com"))
        XCTAssertEqual(state.step, .password)
        XCTAssertEqual(state.email, "siti.aminah@example.com")
    }

    // MARK: - 与既有登录校验的一致性

    /// 第一步的放行标准必须与 `AuthValidation.emailError` 完全一致。
    ///
    /// 界面在 `advance()` 里先调 `AuthValidation.emailError` 决定要不要标红，
    /// 再让状态机决定要不要前进。两者若分叉，会出现「没标红但也没前进」
    /// 或「标红了却前进了」——用户完全无法理解。
    ///
    /// 这条就是钉住那个"两者用的是同一个判据"。
    func testFirstStepGateMatchesValidationExactly() {
        let samples = [
            "siti.aminah@example.com",
            "  siti.aminah@example.com  ",
            "UPPER@EXAMPLE.COM",
            "",
            " ",
            "siti@",
            "siti",
            "@example.com",
            "siti@example",
        ]

        for email in samples {
            var state = LoginStepState()
            let advanced = state.advance(email: email)
            let hasValidationError = (AuthValidation.emailError(email) != nil)

            XCTAssertEqual(
                advanced,
                !hasValidationError,
                "前进判定与校验判定分叉：[\(email)] advance=\(advanced) error=\(hasValidationError)"
            )
        }
    }

    /// 第一步 trim、但**不**转小写——归一化只在 AuthViewModel 一处。
    ///
    /// 若界面这层也转小写，界面上显示给用户的邮箱会和他刚打的不一样，
    /// 而 ViewModel 又转一次，两处规则开始各自演化。
    func testFirstStepTrimsButDoesNotLowercase() {
        var state = LoginStepState()
        state.advance(email: "  Siti.Aminah@EXAMPLE.COM  ")

        XCTAssertEqual(state.email, "Siti.Aminah@EXAMPLE.COM")
        XCTAssertFalse(
            state.email.contains(" "),
            "首尾空格必须被 trim 掉（不然会被带进登录请求）"
        )
    }

    // MARK: - 登录侧不套注册的长度规则

    /// 短密码在第二步必须放行到"可以提交"。
    ///
    /// 登录页不该用「新密码要 8 位以上」拦老账号——那会把历史账号挡在客户端门口，
    /// 用户连 401 都收不到，永远查不出原因。
    /// 这里守的是**状态机侧**不引入长度限制（密码长度不由它判断）。
    func testShortPasswordIsNotBlockedByStepGate() {
        var state = LoginStepState()
        state.advance(email: "siti.aminah@example.com")

        // 密码内容不参与 step 的门槛判断——`canSubmitPassword` 只看邮箱与步骤
        XCTAssertTrue(
            state.canSubmitPassword,
            "密码长度不该影响能否提交；长度规则归服务端与 AuthViewModel"
        )
    }

    /// 第一步（邮箱步）永远不可提交密码，即使 email 已经合法。
    ///
    /// 防止有人为了省事把两个按钮接到同一个动作上。
    func testEmailStepCanNeverSubmitPassword() {
        var state = LoginStepState(email: "siti.aminah@example.com")
        XCTAssertFalse(state.canSubmitPassword, "第一步不能提交密码")

        state.advance(email: "siti.aminah@example.com")
        XCTAssertTrue(state.canSubmitPassword, "到了第二步才行")
    }
}
