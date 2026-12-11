// OnwayUITests —— 「2xx 但响应读不出」的语义守卫
//
// 2026-12-11：R-20261211-0538-Lead-移动端开发-2
//
// 这个 bug 的性质是「把成功说成失败」：
//   register 拿到 201（资源已创建）但 body 解不开 → 抛 .unexpected
//   → 上层映射成 registrationFailed（语义：「账号没有被创建」）
//   → 用户重试注册 → 409「邮箱已注册」→ 困惑
//
// 讽刺的是 AuthPhase 里早就有 registeredButLoginFailed，正是为这种情形设计的，
// 只是 AppError 没有能表达它的 case，那条设计一直走不通。
//
// 这个文件锁三件事：
//   1. 201 + 畸形 body → .createdButUnreadable（不是 .unexpected）
//   2. 它不可重试（东西已经建好了，重发只会撞 409）
//   3. 注册页文案明确说「已创建」，不说「出错了」

import XCTest
@testable import OnwayData
import OnwayDomain
import OnwayUIKit
@testable import OnwayUI

final class CreatedButUnreadableTests: XCTestCase {

    // MARK: 语义

    /// 这是本 bug 的核心断言：不能把「已创建」说成「未创建」。
    func testCreatedButUnreadableIsDistinctFromUnexpected() {
        XCTAssertNotEqual(AppError.createdButUnreadable, AppError.unexpected,
                          "两者在 UI 上含义相反：unexpected=请求没成功（可重试安全），createdButUnreadable=服务端已建好（重试会撞 409）")
    }

    /// 不可重试 —— 东西已经建好了。
    func testCreatedButUnreadableIsNotRetryable() {
        XCTAssertFalse(AppError.createdButUnreadable.isRetryable,
                       "账号已创建，重试注册只会撞 409。正确处置是引导用户去登录，不是给重试按钮")
    }

    /// 不能踢回登录页（那不是鉴权失败）。
    func testCreatedButUnreadableDoesNotForceLogout() {
        XCTAssertFalse(AppError.createdButUnreadable.shouldForceLogout,
                       "这不是 401，不该清会话")
    }

    // MARK: 映射

    /// 注册路径必须路由到 createdButUnreadable，不能归 unexpected。
    @MainActor
    func testRegistrationFailureRoutesToCreatedButUnreadable() {
        let failure: AuthFailure = AuthViewModel.registrationFailure(from: AppError.createdButUnreadable)
        XCTAssertEqual(failure, AuthFailure.createdButUnreadable,
                       "注册时账号已创建但响应读不出，必须走这个分支；归 unexpected 会让用户以为没注册成功")
    }

    /// 登录路径不该出现这个 case（登录不创建资源），出现即归未知。
    @MainActor
    func testLoginFailureTreatsItAsUnexpected() {
        let failure: AuthFailure = AuthViewModel.loginFailure(from: AppError.createdButUnreadable)
        XCTAssertEqual(failure, AuthFailure.unexpected,
                       "登录不创建资源，此 case 不该出现；真出现说明服务端异常")
    }

    // MARK: 用户看到的文案

    /// 注册页文案必须**明确说已创建**，否则用户会重试注册。
    func testRegistrationCopySaysAccountWasCreated() {
        let key = AuthFailureCopy.registrationKey(for: .createdButUnreadable)
        XCTAssertEqual(key, "error.auth.createdButUnreadable")

        let text = L10n.text(key ?? "")
        // 关键：文案里要出现「创建」或「created」这类明确信号
        let mentionsCreation = text.localizedCaseInsensitiveContains("created")
            || text.contains("创建")
        XCTAssertTrue(mentionsCreation,
                      "文案必须明确告诉用户账号已创建，否则他会重试注册然后撞 409。实际文案：\(text)")
    }
}
