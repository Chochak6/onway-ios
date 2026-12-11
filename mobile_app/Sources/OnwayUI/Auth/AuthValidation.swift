// OnwayUI —— F-01 认证：前端校验规则（纯逻辑）
//
// 来源：
// - docs/features/F-01-注册登录/product.md §4（AC-F01-1 / AC-F01-2 / AC-F01-17 / AC-F01-18）
// - docs/features/F-01-注册登录/function.md §4 / §4.2 / §6
// - docs/features/F-01-注册登录/decisions.md 决策 2（密码 UTF-8 ≤ 72 字节）
// - docs/api/BACKEND-SPEC（register/login 的字段规则）
//
// ⚠️ 本文件**不 import SwiftUI**（门禁 G-12）。校验必须能脱离界面被单测直接调用。
//
// ⚠️ 本文件**不做邮箱归一化**。归一化（trim → NFC → en_US_POSIX 小写）的唯一
//    实现在 `AuthViewModel.normalizeEmail(_:)`（AuthViewModel.swift:126）。
//    两处各归一化一次，将来改规则必然改漏一处——所以这里只回答一个问题：
//    「这个字符串的格式对不对」。它与「发给服务端的值是什么」是两件事。

import Foundation
import OnwayDomain

// MARK: - 校验规则

/// 注册 / 登录表单的前端校验。
///
/// 设计取舍：**只返回第一条错误**（`FieldError?`），不做「收集全部错误再展示」。
/// 原因是一个字段同一时刻只能显示一行错误（`AppTextField` 只有一个 `errorMessage`），
/// 收集多条最后也要丢弃，多出来的那层只是让人误以为会被展示。
/// 跨字段的整体判断用 `registerIssues` / `loginIssues` 汇总。
public enum AuthValidation {

    // MARK: - 规则常量
    //
    // 这些数字是**契约数字**，不是风格偏好。改任何一个都要先改 BACKEND-SPEC，
    // 否则前端放行的输入会被服务端 400 拒绝，用户看到的是一句无法自救的错误。

    /// 邮箱总长上限（BACKEND-SPEC：VARCHAR(254)，RFC 5321 的路径长度上限）
    public static let emailMaxLength = 254

    /// 邮箱 local part 上限（RFC 5321 §4.5.3.1.1）
    public static let emailLocalPartMaxLength = 64

    /// 显示名上限。**以后端 80 为准**，不是 50（decisions.md 的交叉冲突已裁 80）。
    public static let displayNameMaxCharacters = 80

    /// 密码字符数下限
    public static let passwordMinCharacters = 8

    /// 密码字符数上限。注意「字符」不是「字节」——这条单独存在是不够的，见下。
    public static let passwordMaxCharacters = 64

    /// 密码 UTF-8 字节上限。
    ///
    /// **为什么必须与字符数上限并列存在**（decisions.md 决策 2）：
    /// BCrypt 只处理前 72 字节，超出部分被**静默截断**。
    /// 64 个中文字符 = 192 字节，用户以为自己设了一个 64 字符的强密码，
    /// 实际只有前 24 个汉字（72 字节）生效；他不知道，而且不同 BCrypt 实现
    /// 行为不一致（有的抛错、有的截断），依赖它就是依赖运气。
    ///
    /// 所以两层都要卡：字符数卡「太长记不住」，字节数卡「真正生效的部分」。
    public static let bcryptMaxBytes = 72

    // MARK: - 字段键
    //
    // 键名必须与 `AuthViewModel` 和 `AuthRepositoryMock` 生成的字段名一致，
    // 否则服务端 400 的逐字段错误无法落到对应输入框，整页只能显示一句笼统的错误。

    public enum Field {
        public static let displayName = "displayName"
        public static let email = "email"
        public static let password = "password"
        public static let confirmation = "confirmation"
    }

    // MARK: - 邮箱

    /// 邮箱校验。通过返回 `nil`。
    ///
    /// **只 trim，不做 NFC、不做小写**——那不是校验，是归一化，归 `AuthViewModel`。
    /// 这里 trim 的唯一目的：手机键盘与自动补全会在首尾留空格，
    /// 而首尾空格会被归一化掉，所以「 `" "` 」这种输入实际上是空的，必须当必填报错，
    /// 而不是报「格式不正确」——后者会让用户以为要改内容，其实只要别空格。
    public static func emailError(_ raw: String) -> FieldError? {
        let candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if candidate.isEmpty {
            return FieldError(field: Field.email, code: .required)
        }
        if candidate.count > emailMaxLength {
            return FieldError(
                field: Field.email,
                code: .tooLong,
                arguments: ["\(emailMaxLength)"]
            )
        }
        guard isValidEmail(candidate) else {
            return FieldError(field: Field.email, code: .invalidFormat)
        }
        return nil
    }

    /// 邮箱格式是否合法。**纯格式判断，不改变入参**。
    ///
    /// 刻意手写解析而不用正则：
    /// - 正则里 `\.` 与字符类容易写错，而这里每一段都能单测到
    /// - 手写能在失败处返回具体原因（虽然对外只暴露一句话）
    ///
    /// 规则（够严到挡住真实错字，不严到拒绝合法地址）：
    /// - 恰好一个 `@`
    /// - local part 非空、≤64、不以点开头/结尾、无连续点
    /// - 域名至少两段、每段 1–63 个 `[A-Za-z0-9-]`、不以连字符开头/结尾
    /// - 顶级域至少 2 个字符（挡掉 `user@example.c`）
    /// - 任何位置不得有空白或控制字符
    ///
    /// **不做**：不拒绝 `+` 标签（`a+b@x.com` 合法）、不要求字母数字以外的
    /// 特殊字符一律拒绝——local part 允许 `._%+-`，这是 RFC 5322 的常见子集。
    public static func isValidEmail(_ email: String) -> Bool {
        guard !email.isEmpty, email.count <= emailMaxLength else { return false }

        // 空白与控制字符：邮箱里不可能出现，出现就是粘贴带进来的
        for scalar in email.unicodeScalars {
            if scalar.properties.isWhitespace { return false }
            if CharacterSet.controlCharacters.contains(scalar) { return false }
        }

        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }

        let local = parts[0]
        let domain = parts[1]

        guard !local.isEmpty, local.count <= emailLocalPartMaxLength else { return false }
        guard local.first != ".", local.last != "." else { return false }
        guard !local.contains("..") else { return false }
        for scalar in local.unicodeScalars where !Self.localPartAllowed.contains(scalar) {
            return false
        }

        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return false }
        guard !labels.contains(where: { $0.isEmpty }) else { return false }
        guard let topLevel = labels.last, topLevel.count >= 2 else { return false }

        for label in labels {
            guard label.count <= 63 else { return false }
            guard label.first != "-", label.last != "-" else { return false }
            for scalar in label.unicodeScalars where !Self.domainAllowed.contains(scalar) {
                return false
            }
        }

        return true
    }

    /// local part 允许的字符：`[A-Za-z0-9._%+-]`。
    ///
    /// 非 ASCII 的 local part（如 `中文@example.com`）本期不接受——
    /// 契约没有要求 IDN，放行只会让「客户端通过、服务端 400」的概率上升。
    /// 这条限制写在常量里，将来要支持 IDN 时改一处。
    private static let localPartAllowed = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._%+-"
    )

    /// 域名允许的字符：`[A-Za-z0-9-]`。
    private static let domainAllowed = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"
    )

    // MARK: - 密码

    /// 密码校验：**两层**，先字符数、再 UTF-8 字节数。
    ///
    /// 顺序有讲究：65 个 ASCII 字符既要报「字符数超限」，也不该报「字节数超限」
    /// （65 字节还没到 72）。先判字符数，用户得到的提示才是他真正要改的那一条。
    public static func passwordError(_ password: String) -> FieldError? {
        if password.isEmpty {
            return FieldError(field: Field.password, code: .required)
        }

        // 守卫 1：字符数（用户能数的那个数）
        let characterCount = password.count
        if characterCount < passwordMinCharacters {
            return FieldError(
                field: Field.password,
                code: .tooShort,
                arguments: ["\(passwordMinCharacters)"]
            )
        }
        if characterCount > passwordMaxCharacters {
            return FieldError(
                field: Field.password,
                code: .tooLong,
                arguments: ["\(passwordMaxCharacters)"]
            )
        }

        // 守卫 2：UTF-8 字节数（BCrypt 真正处理的长度）
        //
        // 文案必须直说「太长」+「字节上限」，不能只说「格式错误」——
        // 用户看到「格式错误」会去数字符，数出来明明没超 64，只会更困惑。
        let byteCount = password.utf8.count
        if byteCount > bcryptMaxBytes {
            return FieldError(
                field: Field.password,
                code: .tooLongBytes,
                arguments: ["\(bcryptMaxBytes)"]
            )
        }

        return nil
    }

    /// 密码的 UTF-8 字节数。给测试与诊断用（界面上不展示这个数字）。
    public static func passwordByteCount(_ password: String) -> Int {
        password.utf8.count
    }

    // MARK: - 确认密码

    /// 两次密码是否一致（AC-F01-02）。**必须逐字节比较，不 trim**：
    /// 空格是合法密码字符，`" pass "` 与 `"pass "` 是两个不同密码（AC-F01-18）。
    public static func confirmationError(_ confirmation: String, password: String) -> FieldError? {
        if confirmation.isEmpty {
            return FieldError(field: Field.confirmation, code: .required)
        }
        if confirmation != password {
            return FieldError(field: Field.confirmation, code: .mismatch)
        }
        return nil
    }

    // MARK: - 显示名

    /// 显示名：trim 后 1–80 字符。
    ///
    /// 与邮箱不同，这里 trim 是**语义**的一部分：前后空格不是名字的一部分，
    /// 服务端也会 trim 后存（Mock 的 400 规则同样是先 trim 再判空）。
    /// 但 trim 后的值不会在这里回传——View 提交原值，归一化归 AuthViewModel。
    public static func displayNameError(_ raw: String) -> FieldError? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty {
            return FieldError(field: Field.displayName, code: .required)
        }
        if trimmed.count > displayNameMaxCharacters {
            return FieldError(
                field: Field.displayName,
                code: .tooLong,
                arguments: ["\(displayNameMaxCharacters)"]
            )
        }
        return nil
    }

    // MARK: - 汇总（提交前一次性判断）

    /// 注册页提交前的整体校验。**空数组 = 可以发请求**。
    ///
    /// 页面拿到非空数组就直接 return，不发请求（AC-F01-1 / AC-F01-2）。
    public static func registerIssues(
        displayName: String,
        email: String,
        password: String,
        confirmation: String
    ) -> [FieldError] {
        [
            displayNameError(displayName),
            emailError(email),
            passwordError(password),
            confirmationError(confirmation, password: password),
        ].compactMap { $0 }
    }

    /// 登录页的密码校验：**只要求非空**。
    ///
    /// 刻意不复用 `passwordError`：登录时不该拿「新密码的长度规则」卡用户。
    /// 若在线登录也卡 8–64，历史账号（或后端规则调整前建的账号）会被客户端
    /// 直接挡在门外，连 401 都收不到——用户永远查不出原因。
    public static func loginPasswordError(_ password: String) -> FieldError? {
        password.isEmpty
            ? FieldError(field: Field.password, code: .required)
            : nil
    }

    /// 登录页提交前的整体校验。
    public static func loginIssues(email: String, password: String) -> [FieldError] {
        var issues: [FieldError] = []
        if let emailError = emailError(email) { issues.append(emailError) }
        if let passwordError = loginPasswordError(password) { issues.append(passwordError) }
        return issues
    }

    /// 把逐字段错误转成「字段 → 文案」字典，便于页面按字段取值。
    ///
    /// 同字段多条时**保留第一条**：一个输入框只有一行位置，
    /// 后到的错误覆盖先到的会让提示在用户眼前跳变。
    public static func codesByField(_ errors: [FieldError]) -> [String: FieldError] {
        var result: [String: FieldError] = [:]
        for error in errors where result[error.field] == nil {
            result[error.field] = error
        }
        return result
    }
}

// MARK: - 失败文案
//
// 为什么文案放在这里而不在 View 里：它是**契约的一部分**。
// 尤其 401 那句——写成「该邮箱未注册」就等于给攻击者一个邮箱枚举接口
// （AC-F01-5 / function.md §2.2）。放在纯逻辑层，测试才能逐条钉住。

/// 认证失败 → 本地化 key。
///
/// 这里只产出 **key**，不产出文案：文案在 String Catalog 里，
/// 由视图层的本地化查表解析（见 FieldErrorText.swift）。逻辑层一旦写死某种语言，
/// 就又回到「领域/逻辑层替产品决定语言」的老路。
///
/// 为什么 key 的选择要放在这里而不是 View 里：key 的选择本身就是契约——
/// 尤其 401 必须落到 `error.credentials.invalid`，绝不能落到任何暗示
/// 「邮箱未注册」的条目上（AC-F01-5 / function.md §2.2）。
public enum AuthFailureCopy {

    /// 注册页的整页提示 key。逐字段错误返回 `nil`（由输入框行内承担）。
    public static func registrationKey(for failure: AuthFailure) -> String? {
        switch failure {
        case .validation:
            return nil
        case .emailAlreadyRegistered:
            return "error.auth.emailAlreadyRegistered"
        case .credentialsInvalid:
            // 注册场景不该出现 401；真出现按未知处理，不泄露任何账号信息
            return "error.auth.unexpected"
        case .network(let retryable):
            return retryable ? "error.auth.networkRetryable" : "error.auth.networkOffline"
        case .createdButUnreadable:
            // 账号已创建、会话未得。文案要**明确说已创建**并引导去登录，
            // 不能说「出错了」——那会让用户重试注册，然后撞 409。
            return "error.auth.createdButUnreadable"
        case .unexpected:
            return "error.auth.unexpected"
        }
    }

    /// 登录页的整页提示 key。
    ///
    /// 401 只说「邮箱或密码不对」，**绝不**区分是哪一项错——
    /// 否则任何人都能拿登录接口枚举已注册邮箱（AC-F01-5）。
    public static func loginKey(for failure: AuthFailure) -> String? {
        switch failure {
        case .validation:
            return nil
        case .credentialsInvalid:
            return "error.credentials.invalid"
        case .emailAlreadyRegistered:
            // 登录页不该出现 409。若出现，仍不能泄露，按未知处理
            return "error.auth.unexpected"
        case .network(let retryable):
            return retryable ? "error.auth.networkRetryable" : "error.auth.networkOffline"
        case .createdButUnreadable:
            // 登录不创建资源，不该出现。真出现归未知。
            return "error.auth.unexpected"
        case .unexpected:
            return "error.auth.unexpected"
        }
    }
}
