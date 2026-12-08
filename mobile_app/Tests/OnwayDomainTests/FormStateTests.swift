import XCTest
@testable import OnwayDomain

/// 表单状态测试。
/// 核心：NFR-11 要求可恢复错误保留已填内容。这条只能靠测试守。
final class FormStateTests: XCTestCase {

    private func makeForm() -> FormState<String> {
        FormState(fieldKeys: ["email", "password"], initialValue: "")
    }

    // MARK: - 400 后必须保留已填值（NFR-11 核心要求）

    func testValidationErrorsPreserveFilledValues() {
        var form = makeForm()
        form.setValue("user@example.com", for: "email")
        form.setValue("secret123", for: "password")

        form.applyValidationErrors([
            FieldError(field: "email", code: .alreadyRegistered)
        ])

        XCTAssertEqual(form.fields["email"]?.value, "user@example.com",
            "字段错误不能让用户重填邮箱")
        XCTAssertEqual(form.fields["password"]?.value, "secret123",
            "未报错字段的值更不能被清掉")
        XCTAssertEqual(form.fields["email"]?.error?.code, .alreadyRegistered,
            "错误必须原样保留 code——它在视图层才被翻成文案")
        XCTAssertNil(form.fields["password"]?.error)
    }

    // MARK: - 修改字段会清掉该字段的旧错误

    func testEditingFieldClearsItsOwnError() {
        var form = makeForm()
        form.setValue("bad", for: "email")
        form.applyValidationErrors([FieldError(field: "email", code: .invalidFormat)])
        XCTAssertTrue(form.fields["email"]!.hasError)

        form.setValue("good@example.com", for: "email")
        XCTAssertFalse(form.fields["email"]!.hasError, "用户改了值，旧错误应清除")
        XCTAssertEqual(form.fields["email"]?.value, "good@example.com")
    }

    // MARK: - 提交失败后回到 idle 才能重提

    func testSubmissionReturnsToIdleAfterEdit() {
        var form = makeForm()
        form.setValue("a@b.c", for: "email")
        form.beginSubmitting()
        XCTAssertTrue(form.submission.isSubmitting)

        form.applyValidationErrors([FieldError(field: "email", code: .invalidFormat)])
        XCTAssertFalse(form.submission.isSubmitting)

        form.setValue("a@b.co", for: "email")
        XCTAssertEqual(form.submission, .idle, "改动后应回到 idle 允许重提")
    }

    // MARK: - 提交中性错误（非 400）也要保留值

    func testNetworkErrorPreservesValues() {
        var form = makeForm()
        form.setValue("user@example.com", for: "email")
        form.setValue("pass", for: "password")

        form.markFailed(.dependencyUnavailable(retryable: true))

        XCTAssertEqual(form.fields["email"]?.value, "user@example.com")
        XCTAssertEqual(form.fields["password"]?.value, "pass")
        XCTAssertEqual(form.errorCount, 0, "网络错误不该给字段打错误标记")
    }

    // MARK: - 错误计数

    func testErrorCountReflectsFieldsWithErrors() {
        var form = makeForm()
        form.applyValidationErrors([
            FieldError(field: "email", code: .required),
            FieldError(field: "password", code: .required),
        ])
        XCTAssertEqual(form.errorCount, 2)

        form.setValue("x", for: "email")
        XCTAssertEqual(form.errorCount, 1, "清掉一个字段的错误后计数应减少")
    }

    // MARK: - 未知字段的错误不能崩

    func testUnknownFieldErrorIsIgnored() {
        var form = makeForm()
        form.applyValidationErrors([FieldError(field: "nonexistent", code: .required)])
        XCTAssertEqual(form.fields.count, 2, "未知字段错误不应新增字段")
    }

    // MARK: - 是否填过值

    func testHasAnyFilledValue() {
        var form = makeForm()
        XCTAssertFalse(form.hasAnyFilledValue(defaultValue: ""))

        form.setValue("something", for: "email")
        XCTAssertTrue(form.hasAnyFilledValue(defaultValue: ""))
    }
}
