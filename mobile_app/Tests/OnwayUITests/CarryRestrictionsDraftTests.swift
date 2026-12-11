import XCTest
@testable import OnwayUI

/// C3 互斥逻辑的单元测试。
///
/// ## 为什么单独测这个
///
/// 「不限制」与其余三项互斥，两个方向都要正确：
///
///   · 勾上「不限制」→ 其余置灰**且已勾的项被清掉**
///   · 取消「不限制」→ 其余**恢复可选**
///
/// 这类逻辑最常见的 bug 是只做了前半段：取消之后 `isEnabled` 恒为 false，
/// 于是页面从此点不动。界面快照看不出来（像素一样），只能靠单测锁住。
final class CarryRestrictionsDraftTests: XCTestCase {

    // MARK: - 基本多选

    func testToggleOnAndOff() {
        var d = CarryRestrictionsDraft()
        XCTAssertFalse(d.isOn(.coldChain))

        d.toggle(.coldChain)
        XCTAssertTrue(d.isOn(.coldChain))
        XCTAssertEqual(d.selectedCount, 1)

        d.toggle(.coldChain)
        XCTAssertFalse(d.isOn(.coldChain))
        XCTAssertEqual(d.selectedCount, 0)
    }

    func testMultipleConcreteItems() {
        var d = CarryRestrictionsDraft()
        d.toggle(.coldChain)
        d.toggle(.noFragile)
        XCTAssertEqual(d.selectedCount, 2)
        XCTAssertFalse(d.isUnlimited)
    }

    // MARK: - 互斥：勾上「不限制」

    func testEnablingNoLimitClearsOthers() {
        var d = CarryRestrictionsDraft(selected: [.coldChain, .noFragile])
        XCTAssertEqual(d.selectedCount, 2)

        d.toggle(.noLimit)

        XCTAssertTrue(d.isUnlimited)
        XCTAssertEqual(d.selectedCount, 1, "「不限制」必须清掉其余项")
        XCTAssertFalse(d.isOn(.coldChain))
        XCTAssertFalse(d.isOn(.noFragile))
    }

    func testConcreteItemsDisabledWhileUnlimited() {
        var d = CarryRestrictionsDraft()
        d.toggle(.noLimit)

        XCTAssertFalse(d.isEnabled(.coldChain))
        XCTAssertFalse(d.isEnabled(.noFragile))
        XCTAssertTrue(d.isEnabled(.noLimit), "「不限制」自己永远可点，它是唯一出口")
    }

    func testDisabledItemCannotBeToggled() {
        var d = CarryRestrictionsDraft()
        d.toggle(.noLimit)

        // 试图勾一个被禁用的项 —— 应该被忽略，不改变状态
        d.toggle(.coldChain)

        XCTAssertEqual(d.selectedCount, 1)
        XCTAssertFalse(d.isOn(.coldChain))
    }

    // MARK: - 互斥：取消「不限制」（最容易漏掉的那一半）

    func testDisablingNoLimitRestoresOthers() {
        var d = CarryRestrictionsDraft()
        d.toggle(.noLimit)
        XCTAssertFalse(d.isEnabled(.coldChain))

        d.toggle(.noLimit)

        XCTAssertFalse(d.isUnlimited)
        XCTAssertEqual(d.selectedCount, 0)
        XCTAssertTrue(d.isEnabled(.coldChain), "取消后必须恢复可选")
        XCTAssertTrue(d.isEnabled(.noFragile), "取消后必须恢复可选")
    }

    func testCanSelectAfterDisablingNoLimit() {
        var d = CarryRestrictionsDraft()
        d.toggle(.noLimit)
        d.toggle(.noLimit)   // 取消

        d.toggle(.coldChain) // 现在应该能勾上

        XCTAssertTrue(d.isOn(.coldChain))
        XCTAssertEqual(d.selectedCount, 1)
    }

    // MARK: - 非法初始态归一化

    func testInitNormalizesIllegalCombination() {
        // 外部传入「不限制 + 具体项」是 UI 表达不了的态
        let d = CarryRestrictionsDraft(selected: [.noLimit, .coldChain])

        XCTAssertTrue(d.isUnlimited)
        XCTAssertEqual(d.selectedCount, 1, "init 必须归一化，只留「不限制」")
        XCTAssertFalse(d.isOn(.coldChain))
    }

    // MARK: - 空选合法

    func testEmptySelectionIsValid() {
        let d = CarryRestrictionsDraft()
        XCTAssertNil(d.validate(), "一项都不选等于「什么都接」，合法")
    }
}
