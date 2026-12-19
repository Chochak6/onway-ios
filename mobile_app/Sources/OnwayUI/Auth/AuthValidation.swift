import Foundation
import OnwayDomain

// MARK: - 校验规则

/// 注册 / 登录表单的前端校验。
public enum AuthValidation {

    // MARK: - 规则常量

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
    public static let bcryptMaxBytes = 72

    // MARK: - 字段键

    public enum Field {
        public static let displayName = "displayName"
        public static let email = "email"
        public static let password = "password"
        public static let confirmation = "confirmation"
    }

    // MARK: - 邮箱

    /// 邮箱校验。通过返回 `nil`。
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
    public static func isValidEmail(_ email: String) -> Bool {
        guard !email.isEmpty, email.count <= emailMaxLength else { return false }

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

    private static let localPartAllowed = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._%+-"
    )

    private static let domainAllowed = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"
    )

    // MARK: - 密码

    /// 密码校验：**两层**，先字符数、再 UTF-8 字节数。
    public static func passwordError(_ password: String) -> FieldError? {
        if password.isEmpty {
            return FieldError(field: Field.password, code: .required)
        }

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

    /// 两次密码是否一致（AC-F01-02）。**必须逐字节比较，不 trim**： 空格是合法密码字符，`" pass "` 与 `"pass "` 是两个不同密码（AC-F01-18）。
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
    public static func codesByField(_ errors: [FieldError]) -> [String: FieldError] {
        var result: [String: FieldError] = [:]
        for error in errors where result[error.field] == nil {
            result[error.field] = error
        }
        return result
    }
}

// MARK: - 失败文案

/// 认证失败 → 本地化 key。
public enum AuthFailureCopy {

    /// 注册页的整页提示 key。逐字段错误返回 `nil`（由输入框行内承担）。
    public static func registrationKey(for failure: AuthFailure) -> String? {
        switch failure {
        case .validation:
            return nil
        case .emailAlreadyRegistered:
            return "error.auth.emailAlreadyRegistered"
        case .credentialsInvalid:
            return "error.auth.unexpected"
        case .network(let retryable):
            return retryable ? "error.auth.networkRetryable" : "error.auth.networkOffline"
        case .createdButUnreadable:
            return "error.auth.createdButUnreadable"
        case .unexpected:
            return "error.auth.unexpected"
        }
    }

    /// 登录页的整页提示 key。
    public static func loginKey(for failure: AuthFailure) -> String? {
        switch failure {
        case .validation:
            return nil
        case .credentialsInvalid:
            return "error.credentials.invalid"
        case .emailAlreadyRegistered:
            return "error.auth.unexpected"
        case .network(let retryable):
            return retryable ? "error.auth.networkRetryable" : "error.auth.networkOffline"
        case .createdButUnreadable:
            return "error.auth.unexpected"
        case .unexpected:
            return "error.auth.unexpected"
        }
    }
}
