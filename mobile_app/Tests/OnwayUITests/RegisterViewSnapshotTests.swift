import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
@testable import OnwayData
import OnwaySnapshotSupport

/// `RegisterView` 的整页快照 —— 2026-12-11 **已移除，改由内容层承担**。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 为什么删
/// ─────────────────────────────────────────────────────────────────────────
/// 这两张基线（`RegisterView_default` / `_dark`）之所以拍得出内容，靠的是一个
/// 现在已经不存在的条件：旧 `AppScreen` 的 `scrolls: false` 分支是纯静态布局。
///
/// 那个分支正是要修的问题 —— 页面不可滚，键盘一出现内容既不上推也无处可去，
/// 只能被键盘盖住；同时按钮在内容流里，位置随内容高度漂移（Owner 实测反馈）。
/// `AppScreen` 已改为永远可滚 + 底栏固定（`safeAreaInset`）。
///
/// 可滚之后，`ImageRenderer` 渲染不出 scroll content —— 2026-12-11 实测：
/// 同一份 6 卡片内容，裸 `VStack` 得 uniqueColors=28，包进 `ScrollView` 得
/// uniqueColors=1（只剩背景）。这不是代码坏了，是 `ImageRenderer` 的边界。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 那注册页还看守什么
/// ─────────────────────────────────────────────────────────────────────────
///   1. `RegisterContent` 的像素基线 → `PageSnapshotTests`
///      四个字段顺序、标签文案、行内错误、深色 token 全在那里守
///   2. 结构断言 → `AuthValidationTests`
///      页面只能用 OnwayUIKit 组件、没有 role 选项、有邮箱不可改提示
///   3. 整页外观（导航标题、底栏贴底、键盘弹出时的实际位移）→ 真机截图
///      `docs/screenshots/`，由「键盘 × 布局验证矩阵」看守（G-22）
///
/// **不要**为了让这个文件重新有内容而把 `AppScreen` 改回不可滚 ——
/// 那等于用测试基建的短板反过来绑架产品设计。
final class RegisterViewSnapshotTests: XCTestCase {

    /// 保留一条纯逻辑断言，确保注册页仍能被构造（防止外壳被删空后没人发现）。
    ///
    /// 这是这个文件里唯一还在跑的东西。它不产生基线，但能挡住
    /// 「RegisterView 的 init 签名改了但调用方没跟上」这类编译期抓不到的问题。
    @MainActor
    func testRegisterViewCanBeConstructed() {
        let view = RegisterView(
            viewModel: AuthViewModel(
                repository: AuthRepositoryMock(),
                tokenStore: InMemoryAuthTokenStore()
            )
        )
        // 只要 body 不被求值就说明类型与依赖都齐了；
        // 真渲染归 PageSnapshotTests 与真机截图。
        XCTAssertNotNil(view.body)
    }
}
