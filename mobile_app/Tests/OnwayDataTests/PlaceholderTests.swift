import XCTest
@testable import OnwayData

/// 占位测试：保证 target 非空可测。
/// 真实测试随各 Repository 实现一起补。
final class OnwayDataModuleTests: XCTestCase {
    func testModuleVersionExists() {
        XCTAssertFalse(OnwayDataModuleInfo.version.isEmpty)
    }
}
