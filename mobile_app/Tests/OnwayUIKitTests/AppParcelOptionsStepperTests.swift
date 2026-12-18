import XCTest
@testable import OnwayUIKit

/// T731：Quantity 步进器的合法区间与夹值（1...99）。
///
/// 快照（`SnapshotCoverageTests`）钉的是「长什么样」；这里钉的是「点一下写回什么值」——
/// 区间边界与越界种入值必须被夹回，不能把 0 / 100 写进绑定。
final class AppParcelOptionsStepperTests: XCTestCase {

    func testQuantityRangeConstants() {
        XCTAssertEqual(AppParcelOptions.minQuantity, 1)
        XCTAssertEqual(AppParcelOptions.maxQuantity, 99)
    }

    func testClampedQuantityKeepsInRange() {
        XCTAssertEqual(AppParcelOptions.clampedQuantity(-5), 1)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(0), 1)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(1), 1)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(2), 2)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(50), 50)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(98), 98)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(99), 99)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(100), 99)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(150), 99)
    }

    /// 边界点：从 1 减 → 仍为 1（− 禁用）；从 99 加 → 仍为 99（+ 禁用）；越界种入值一次点按回到区间。
    func testSteppingFromBoundaryNeverEscapesRange() {
        XCTAssertEqual(AppParcelOptions.clampedQuantity(1 - 1), 1)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(99 + 1), 99)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(0 + 1), 1)
        XCTAssertEqual(AppParcelOptions.clampedQuantity(150 - 1), 99)
    }
}
