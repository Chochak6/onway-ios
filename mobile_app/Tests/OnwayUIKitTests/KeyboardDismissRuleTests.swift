import XCTest
import CoreGraphics
@testable import OnwayUIKit

/// T749：全局键盘收起规则的纯几何判定。
///
/// 规则（用户真机原话）：「点文本输入框（含切到另一个输入框）不收键盘；
/// 点其它任何地方都要收键盘」。
final class KeyboardDismissRuleTests: XCTestCase {

    private let fieldA = CGRect(x: 20, y: 100, width: 300, height: 48)
    private let fieldB = CGRect(x: 20, y: 200, width: 300, height: 48)
    private var fields: [CGRect] { [fieldA, fieldB] }

    /// 点在输入框内部 → 不收键盘。
    func testTapInsideInputKeepsKeyboard() {
        XCTAssertTrue(
            KeyboardDismissRule.shouldKeepKeyboard(
                tapPoint: CGPoint(x: fieldA.midX, y: fieldA.midY),
                editableFrames: fields
            )
        )
    }

    /// 点在**另一个**输入框内 → 同样不收键盘（这是旧实现漏掉的场景：
    /// 旧判定只看当前第一响应者，切输入框会被判成落在外面而收键盘）。
    func testTapOnAnotherInputKeepsKeyboard() {
        XCTAssertTrue(
            KeyboardDismissRule.shouldKeepKeyboard(
                tapPoint: CGPoint(x: fieldB.midX, y: fieldB.midY),
                editableFrames: fields
            ),
            "点另一个输入框也必须保持键盘（否则切换输入框会闪一下）"
        )
    }

    /// 点在空白 → 收键盘。
    func testTapOnEmptySpaceDismisses() {
        XCTAssertFalse(
            KeyboardDismissRule.shouldKeepKeyboard(
                tapPoint: CGPoint(x: 350, y: 600),
                editableFrames: fields
            )
        )
    }

    /// 点在按钮上（非输入控件）→ 收键盘。
    func testTapOnButtonDismisses() {
        let button = CGRect(x: 20, y: 400, width: 300, height: 50)
        XCTAssertFalse(
            KeyboardDismissRule.shouldKeepKeyboard(
                tapPoint: CGPoint(x: button.midX, y: button.midY),
                editableFrames: fields
            ),
            "按钮不是输入控件，点它要收键盘（且按钮点击本身照常生效）"
        )
    }

    /// 没有输入控件（键盘本就没起）→ 判定为「收键盘」也不会有副作用。
    func testNoEditableControlsMeansDismiss() {
        XCTAssertFalse(
            KeyboardDismissRule.shouldKeepKeyboard(
                tapPoint: CGPoint(x: 100, y: 100),
                editableFrames: []
            )
        )
    }

    /// 边界：正好落在输入框边缘算命中（`CGRect.contains` 含 min 边、不含 max 边）。
    func testBoundarySemanticsFollowContains() {
        XCTAssertTrue(
            KeyboardDismissRule.shouldKeepKeyboard(
                tapPoint: CGPoint(x: fieldA.minX, y: fieldA.minY),
                editableFrames: fields
            )
        )
        XCTAssertFalse(
            KeyboardDismissRule.shouldKeepKeyboard(
                tapPoint: CGPoint(x: fieldA.maxX, y: fieldA.midY),
                editableFrames: fields
            ),
            "maxX 是开区间（与 CGRect.contains 一致），避免相邻控件重叠计数"
        )
    }
}
