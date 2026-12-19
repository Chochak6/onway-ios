import XCTest
import CoreGraphics
import SwiftUI
@testable import OnwayUIKit

/// T840：AppScreen 键盘可见时把 footer 视觉移回物理屏底的位移纯函数。
///
/// 约束：
/// - 根尊重键盘 → footer 布局被键盘安全区顶到键盘顶；位移把它送回
///   「窗口底 − 底部安全区（home indicator）」原位置（被键盘盖住，不上浮）。
/// - 只接受底部停靠、横跨整窗的系统键盘；浮动/拆分键盘不位移。
final class AppScreenKeyboardOffsetTests: XCTestCase {

    private let portraitWindow = CGRect(x: 0, y: 0, width: 402, height: 874)

    func testDockedKeyboardPortraitMatchesOriginalFooterPosition() {
        // iPhone 17 Pro 模拟器实测：键盘顶 y=556、键盘高 318、home indicator 34。
        // 位移 = 318 − 34 = 284 → 底栏从键盘顶（556）回到原底（840）。
        let keyboard = CGRect(x: 0, y: 556, width: 402, height: 318)
        XCTAssertEqual(
            AppScreen<EmptyView, EmptyView>.footerKeyboardOffset(
                keyboardFrameInWindow: keyboard,
                windowBounds: portraitWindow,
                windowBottomSafeArea: 34
            ),
            284
        )
    }

    func testDockedKeyboardWithSuggestionBarUsesFullKeyboardOverlap() {
        // 登录页实测：中文输入法带候选栏时键盘顶 y=529（高 345）；
        // 位移 345 − 34 = 311，footer 仍落回原位置。
        let keyboard = CGRect(x: 0, y: 529, width: 402, height: 345)
        XCTAssertEqual(
            AppScreen<EmptyView, EmptyView>.footerKeyboardOffset(
                keyboardFrameInWindow: keyboard,
                windowBounds: portraitWindow,
                windowBottomSafeArea: 34
            ),
            311
        )
    }

    func testHiddenKeyboardAtBottomEdgeNeedsNoOffset() {
        let offscreen = CGRect(x: 0, y: 874, width: 402, height: 318)
        XCTAssertEqual(
            AppScreen<EmptyView, EmptyView>.footerKeyboardOffset(
                keyboardFrameInWindow: offscreen,
                windowBounds: portraitWindow,
                windowBottomSafeArea: 34
            ),
            0
        )
    }

    func testFloatingOrSplitKeyboardDoesNotShiftFooter() {
        // 宽度小于整窗 → 浮动/拆分键盘，不挤压 ScrollView，也不该位移 footer。
        let floating = CGRect(x: 90, y: 420, width: 240, height: 260)
        XCTAssertEqual(
            AppScreen<EmptyView, EmptyView>.footerKeyboardOffset(
                keyboardFrameInWindow: floating,
                windowBounds: portraitWindow,
                windowBottomSafeArea: 34
            ),
            0
        )
    }

    func testOverlapNoLargerThanBottomSafeAreaNeedsNoOffset() {
        let tinyOverlap = CGRect(x: 0, y: 850, width: 402, height: 24)
        XCTAssertEqual(
            AppScreen<EmptyView, EmptyView>.footerKeyboardOffset(
                keyboardFrameInWindow: tinyOverlap,
                windowBounds: portraitWindow,
                windowBottomSafeArea: 34
            ),
            0
        )
    }

    func testHomeButtonDeviceWithoutBottomSafeAreaUsesWholeOverlap() {
        let window = CGRect(x: 0, y: 0, width: 375, height: 667)
        let keyboard = CGRect(x: 0, y: 367, width: 375, height: 300)
        XCTAssertEqual(
            AppScreen<EmptyView, EmptyView>.footerKeyboardOffset(
                keyboardFrameInWindow: keyboard,
                windowBounds: window,
                windowBottomSafeArea: 0
            ),
            300
        )
    }
}
