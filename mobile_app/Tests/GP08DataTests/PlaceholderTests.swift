import XCTest
@testable import GP08Data

/// 占位测试：保证 target 非空可测。
/// 真实测试随各 Repository 实现一起补。
final class GP08DataModuleTests: XCTestCase {
    func testModuleVersionExists() {
        XCTAssertFalse(GP08DataModuleInfo.version.isEmpty)
    }
}
