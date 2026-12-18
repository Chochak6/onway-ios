import XCTest
@testable import OnwayUI

/// T731 → T763：Quantity 步进器的合法区间与夹值（1...99）。
///
/// `AppParcelOptions` 的 Quantity 段随 T763 下线（Sender 改走 inset-grouped 行 + `AppStepper`），
/// 夹值纯函数 `clampedQuantity` / `minQuantity` / `maxQuantity` 一并从组件搬到
/// `SendParcelContent`（同一口径）。快照（`SendParcelSnapshotTests`）钉的是「长什么样」；
/// 这里钉的是「点一下写回什么值」——区间边界与越界种入值必须被夹回，不能把 0 / 100 写进绑定。
final class SendParcelQuantityRangeTests: XCTestCase {

    func testQuantityRangeConstants() {
        XCTAssertEqual(SendParcelContent.minQuantity, 1)
        XCTAssertEqual(SendParcelContent.maxQuantity, 99)
    }

    func testClampedQuantityKeepsInRange() {
        XCTAssertEqual(SendParcelContent.clampedQuantity(-5), 1)
        XCTAssertEqual(SendParcelContent.clampedQuantity(0), 1)
        XCTAssertEqual(SendParcelContent.clampedQuantity(1), 1)
        XCTAssertEqual(SendParcelContent.clampedQuantity(2), 2)
        XCTAssertEqual(SendParcelContent.clampedQuantity(50), 50)
        XCTAssertEqual(SendParcelContent.clampedQuantity(98), 98)
        XCTAssertEqual(SendParcelContent.clampedQuantity(99), 99)
        XCTAssertEqual(SendParcelContent.clampedQuantity(100), 99)
        XCTAssertEqual(SendParcelContent.clampedQuantity(150), 99)
    }

    /// 边界点：从 1 减 → 仍为 1；从 99 加 → 仍为 99；越界种入值一次点按回到区间。
    func testSteppingFromBoundaryNeverEscapesRange() {
        XCTAssertEqual(SendParcelContent.clampedQuantity(1 - 1), 1)
        XCTAssertEqual(SendParcelContent.clampedQuantity(99 + 1), 99)
        XCTAssertEqual(SendParcelContent.clampedQuantity(0 + 1), 1)
        XCTAssertEqual(SendParcelContent.clampedQuantity(150 - 1), 99)
    }
}
