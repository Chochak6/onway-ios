import Foundation

// MARK: - 表单状态（可恢复错误的保证）
//
// 来源：.team/wiki/domain-skeleton.md §6 / NFR-11
// 铁律：400 返回后，所有已填字段保留，只标出错误项。不得清空表单。

public struct FormField<Value: Equatable & Sendable>: Equatable, Sendable {
    public var value: Value
    public var error: FieldError?
    public var touched: Bool

    public init(value: Value, error: FieldError? = nil, touched: Bool = false) {
        self.value = value
        self.error = error
        self.touched = touched
    }

    public var hasError: Bool { error != nil }
}

// MARK: - 表单提交状态

public enum FormSubmission: Equatable, Sendable {
    case idle
    case submitting
    case succeeded
    case failed(AppError)

    public var isSubmitting: Bool {
        if case .submitting = self { return true }
        return false
    }
}

// MARK: - 表单引擎
//
// 只做两件事：标记字段错误、保留已填值。
// 这是「可恢复错误」的类型级保证：错误进来时值不会被清掉。

public struct FormState<Value: Equatable & Sendable>: Equatable, Sendable {
    public private(set) var fields: [String: FormField<Value>]
    public private(set) var submission: FormSubmission

    public init(fieldKeys: [String], initialValue: Value) {
        var map: [String: FormField<Value>] = [:]
        for key in fieldKeys {
            map[key] = FormField(value: initialValue)
        }
        self.fields = map
        self.submission = .idle
    }

    public mutating func setValue(_ value: Value, for key: String) {
        guard var field = fields[key] else { return }
        field.value = value
        field.touched = true
        // 用户改了值就清掉这个字段的旧错误——错误已不确定是否还成立
        field.error = nil
        fields[key] = field
        // 只要用户改了任何字段，整体提交态回到 idle
        if case .failed = submission {
            submission = .idle
        }
    }

    /// 400 返回后应用字段错误。**关键：不清空任何已填值。**
    public mutating func applyValidationErrors(_ errors: [FieldError]) {
        for error in errors {
            guard var field = fields[error.field] else { continue }
            field.error = error
            fields[error.field] = field
        }
        submission = .failed(.validation(errors))
    }

    public mutating func beginSubmitting() {
        submission = .submitting
    }

    public mutating func markSucceeded() {
        submission = .succeeded
    }

    public mutating func markFailed(_ error: AppError) {
        submission = .failed(error)
    }

    /// 表单里是否还有用户填过的值。用于「可恢复错误」断言。
    public func hasAnyFilledValue(defaultValue: Value) -> Bool {
        fields.values.contains { $0.value != defaultValue || $0.touched }
    }

    public var errorCount: Int {
        fields.values.filter(\.hasError).count
    }
}
