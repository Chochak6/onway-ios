// OnwayUI —— F-01 认证：两步登录状态机
//
// 来源：Owner 明确要求「先输入账号 → 进入下一页 → 输入密码」（2026-12-10），
// 原先邮箱+密码同屏的登录页要拆成两步。本文件**只做状态机**，不碰界面。
//
// ─────────────────────────────────────────────────────────────────
// 这个文件只放类型与纯函数，不放任何视图
// ─────────────────────────────────────────────────────────────────
//
// 与 AuthState.swift / HomeSegment.swift 同一取舍：状态机必须能脱离界面被单测
// 直接构造。视图在 LoginContent / LoginView（另卡），本文件不得 import SwiftUI。
//
// ⚠️ 本文件**不做邮箱归一化**。
//    trim → NFC → en_US_POSIX 小写的唯一实现在 `AuthViewModel.normalizeEmail(_:)`。
//    这里只回答一个问题：「这个邮箱够不够格进下一步」。两处各归一化一次，
//    将来改规则必然改漏一处（这条在 T41 已作为机器化守卫写进测试）。
//
//    唯一的例外是 **trim**：它不是归一化，而是「判断这一栏是不是填了东西」的一部分。
//    手机键盘与自动补全会留首尾空格，用户心里已经填好了，却因为一个空格被拦在门外
//    是不可接受的。为了不与既有校验漂移，这里**不自己 trim 再校验**，
//    而是直接复用 `AuthValidation.emailError`（它内部就是 trim 后调 isValidEmail）。

import Foundation

// MARK: - 步骤

/// 登录的两步。
///
/// 为什么是 enum 而不是 `isPasswordStep: Bool`：
///
///   `Bool` 会诱使调用方写 `if isPasswordStep { … } else { … }`，
///   将来若加第三步（例如验证码），所有 `else` 分支都在悄悄处理它。
///   enum 的 switch 是穷尽的，加 case 编译器立刻报错，逼人回来改。
public enum LoginStep: Equatable, Sendable {

    /// 第一步：输入邮箱
    case email

    /// 第二步：输入密码
    case password
}

// MARK: - 状态机

/// 两步登录的状态。
///
/// 它只用**值语义**，因此：
/// - 可以被 SwiftUI 的 `@State` 持有（改了就重绘）
/// - 可以在单测里逐帧断言，不依赖任何运行时
///
/// 字段都是 `private(set)` / 只读：状态只能通过 `advance` / `back` 改变。
/// 若允许外部直接写 `step = .password`，那「邮箱必须先通过校验」这条规则
/// 就变成了靠自觉——而自觉是会漏的。
public struct LoginStepState: Equatable, Sendable {

    // MARK: 对外状态

    /// 当前步骤。初始为 `.email`（卡上的硬要求：初始就是邮箱步）。
    public private(set) var step: LoginStep

    /// 已确认的邮箱。
    ///
    /// 语义是「用户在这一步确认过的地址」，**不是**「最终发送给服务端的值」。
    /// 只做过 trim，没有小写、没有 NFC——那三步归 AuthViewModel。
    ///
    /// 为什么 `back()` 之后要保留它：用户从密码步退回，是去**改**邮箱，
    /// 不是去重打一遍。清空等于让他在手机上把长邮箱重新敲一次。
    public private(set) var email: String

    // MARK: 初始化

    /// - Parameters:
    ///   - step: 起始步骤，默认 `.email`
    ///   - email: 预填邮箱（例如注册成功后「账号已创建，请登录」带过来）。
    ///     注意：预填值**不经过校验**就会被存下来——它可能来自服务端/上一个页面，
    ///     此时用户还没做任何操作，不该被这个状态机判成非法。
    ///     校验发生在它想前进的时候。
    public init(step: LoginStep = .email, email: String = "") {
        self.step = step
        self.email = email
    }

    // MARK: - 纯函数

    /// 这个邮箱够不够格进密码步。
    ///
    /// 复用 `AuthValidation.emailError` 而不是新写一条正则：
    /// 登录页、注册页、这里三处的「邮箱算不算合法」必须是同一套规则。
    /// 新写一条就会漂移——注册页放行的地址在登录页被拦，用户会以为账号丢了。
    ///
    /// 为什么复用 `emailError` 而不只是 `isValidEmail`：
    /// `emailError` 已经包含「先 trim 再判格式」，并且把空串判成「必填」而非
    /// 「格式错」。只调 `isValidEmail` 就得在这里再补一次 trim，等于把
    /// AuthValidation 的规则抄第二份。`emailError` 内部调的就是 `isValidEmail`，
    /// 复用它是更彻底的一处真源。
    public static func canAdvance(email: String) -> Bool {
        AuthValidation.emailError(email) == nil
    }

    // MARK: - 转移

    /// 前进到密码步。邮箱不合法则**原地不动**并返回 false。
    ///
    /// 返回 Bool 而不是 Void：界面要据此决定「是跳到下一页，还是只在原地标红」。
    /// 若返回 Void，界面只能自己再调一次 `canAdvance` 来猜，等于把这个判断做两遍。
    ///
    /// 邮箱合法时会被 **trim 后存下**（与 `canAdvance` 用的同一个值），
    /// 因此用户在邮箱框里多打的空格不会被带进 Keychain 里的账号标识。
    @discardableResult
    public mutating func advance(email raw: String) -> Bool {
        guard Self.canAdvance(email: raw) else { return false }

        // 与 AuthValidation.emailError 的 trim 口径一致：校验过了，就用校验过的那个值。
        // 不做小写 / NFC —— 那是 AuthViewModel 的职责。
        email = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        step = .password
        return true
    }

    /// 退回邮箱步。**保留 email**（用户是回去改，不是回去重打）。
    ///
    /// 在 `.email` 步调用它是无害的空操作：界面上「返回」按钮可能在没有上一页时
    /// 仍然可点，这里把它做成幂等的，界面就不必自己判断。
    public mutating func back() {
        step = .email
    }

    // MARK: - 便利判据

    /// 是否停在邮箱步。
    public var isAtEmail: Bool { step == .email }

    /// 是否停在密码步。
    public var isAtPassword: Bool { step == .password }

    /// 当前步骤可否提交（邮箱步永远不可提交密码，密码步要求邮箱已通过校验）。
    ///
    /// 用途：界面上「Continue」/「Sign in」按钮的可用性。
    /// 注意它**不判断密码本身**——密码规则归 AuthViewModel 与服务端，
    /// 这里只保证「到达密码步时，手上的邮箱是合法的」。
    public var canSubmitPassword: Bool {
        step == .password && Self.canAdvance(email: email)
    }
}
