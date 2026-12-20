import XCTest
import OnwayUI
import OnwayUIKit

/// T919（缺陷修复 · P1-3）：「退出登录」不再是死按钮。
///
/// 源码结构 + 文案两层断言：
///  1. `ProfileView` 有 `onSignOut` 回调；点按钮先弹**居中系统原生**确认（`.alert`，T939 从
///     `.confirmationDialog` 改来：iOS 26/27 的 confirmationDialog 是锚定 popover，没有可见的
///     「取消」按钮，确认命中区还与底部悬浮 TabBar 重叠）；不手绘 chrome；`取消`（role .cancel）
///     不改状态、`退出登录`（role .destructive）才调 `onSignOut()`；标题/说明/按钮文案走 L10n（MeCopy）。
///  2. `RootView` 把 `onSignOut` 传进 `MainTabView` → Me 页 `ProfileView(onSignOut:)` 不再漏传；
///     登出动作 = 清 token（同一份 tokenStore）+ 撤 UI 测试自动登录态 + `isAuthenticated = false`。
///  3. 4 条新 L10n key 在中英文里都真的有译文（不是生 key）。
final class T919SignOutTests: XCTestCase {

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/OnwayUITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // mobile_app
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: - 原生确认弹窗（MainTabView 的 Me 页，挂在 ProfileView 实例上）

    func testMePageShowsNativeSignOutConfirmation() throws {
        let profile = try source("Sources/OnwayUI/Profile/ProfileView.swift")
        // ProfileView 仍是玻璃外壳：onSignOut 回调在，且一路传给内容层（点击只「请求」登出）。
        XCTAssertTrue(profile.contains("public init(onSignOut: @escaping () -> Void = {})"), "ProfileView 必须保留 onSignOut 回调")
        XCTAssertTrue(profile.contains("ProfileContent(onSignOut: onSignOut)"), "ProfileView 把 onSignOut 传给内容层的退出按钮")
        XCTAssertTrue(profile.contains("AppButton(MeCopy.actionSignOut, style: .secondary, glass: true)"), "退出登录按钮仍是既有玻璃按钮（外观不动）")

        // 居中原生 .alert（T939；不是手绘 sheet / overlay）挂在 Me 页的 ProfileView 上。
        let app = try source("OnwayApp/OnwayApp.swift")
        let meStart = try XCTUnwrap(app.range(of: "case .me:", options: .backwards)?.lowerBound)
        let meTail = app[meStart...].prefix(2400)
        XCTAssertTrue(meTail.contains("ProfileView(onSignOut: { isShowingSignOutConfirmation = true })"),
                      "Me 页：点按钮只能请求确认（置 state），不能直接登出")
        XCTAssertTrue(meTail.contains(".alert("), "T939：退出登录必须弹居中原生 .alert（两个按钮都在系统模态内可见）")
        XCTAssertFalse(meTail.contains(".confirmationDialog("),
                       "T939：不得退回 .confirmationDialog（iOS 26/27 为锚定 popover：无可见「取消」按钮，确认命中区与底部悬浮 TabBar 重叠）")
        XCTAssertTrue(meTail.contains("isPresented: $isShowingSignOutConfirmation"), "确认弹窗由状态驱动")
        XCTAssertTrue(meTail.contains("actions: {"), "alert 显式带 actions（两个按钮）")
        XCTAssertTrue(meTail.contains("Button(MeCopy.signOutCancel, role: .cancel)"), "取消按钮：可见可点的 role .cancel")
        XCTAssertTrue(meTail.contains("Button(MeCopy.signOutConfirm, role: .destructive)"), "确认按钮：红色「退出登录」")
        XCTAssertTrue(meTail.contains("Text(MeCopy.signOutConfirmMessage)"), "说明句「退出后需重新登录。」")

        // 取消在前、确认在后（T939 指定顺序）；各自只在自己的 block 里生效。
        let cancelRange = try XCTUnwrap(meTail.range(of: "Button(MeCopy.signOutCancel, role: .cancel)"))
        let confirmRange = try XCTUnwrap(meTail.range(of: "Button(MeCopy.signOutConfirm, role: .destructive)"))
        XCTAssertTrue(cancelRange.lowerBound < confirmRange.lowerBound, "alert actions：先「取消」再「退出登录」")
        // 确认按钮的 action 才调 onSignOut()（取到下一个 Button( 之前的本 block）；取消的 block 是空的。
        let afterConfirmStart = meTail[confirmRange.upperBound...]
        let confirmEnd = afterConfirmStart.range(of: "Button(")?.lowerBound ?? afterConfirmStart.endIndex
        XCTAssertTrue(afterConfirmStart[..<confirmEnd].prefix(300).contains("onSignOut()"), "确认按钮必须调 onSignOut()（真正登出）")
        let afterCancelStart = meTail[cancelRange.upperBound...]
        let cancelEnd = afterCancelStart.range(of: "Button(")?.lowerBound ?? afterCancelStart.endIndex
        XCTAssertFalse(afterCancelStart[..<cancelEnd].contains("onSignOut()"), "取消按钮不得触发 onSignOut（只留在原页）")

        // 不是手绘：不得出现自定义底部弹层实现。
        for forbidden in ["ZStack(alignment: .bottom)", "overlay(alignment: .bottom)", "presentationDetents"] {
            XCTAssertFalse(profile.contains(forbidden), "确认弹窗不得手绘 chrome（ProfileView 出现 \(forbidden)）")
        }
    }

    // MARK: - OnwayApp：接线 / 真实登出

    func testMainTabViewPassesOnSignOutToMePage() throws {
        let app = try source("OnwayApp/OnwayApp.swift")

        // RootView → MainTabView → ProfileView 一路传。
        XCTAssertTrue(app.contains("MainTabView(dependencies: dependencies, onSignOut: { signOut() })"),
                      "RootView 必须把登出回调传给 MainTabView")
        XCTAssertTrue(app.contains("init(dependencies: AppDependencies, onSignOut: @escaping () -> Void = {})"),
                      "MainTabView 接收 onSignOut（默认空闭包仅为预览/旧调用兼容）")
        XCTAssertTrue(app.contains("ProfileView(onSignOut: { isShowingSignOutConfirmation = true })"),
                      "MainTabView 的 Me 页必须传 onSignOut（请求确认）—— 原来写 ProfileView() 是死按钮根因")

        // Me 页不得退回不传 onSignOut 的裸调用（取最后一处 `case .me:` = MainTabView 的页面分支）。
        let meCaseStart = try XCTUnwrap(app.range(of: "case .me:", options: .backwards)?.lowerBound)
        let meCaseTail = app[meCaseStart...].prefix(1600)
        XCTAssertTrue(meCaseTail.contains("ProfileView(onSignOut: { isShowingSignOutConfirmation = true })"),
                      "Me 页分支里必须显式传 onSignOut（请求确认）")
        XCTAssertFalse(meCaseTail.contains("ProfileView()\n"), "Me 页不得退回不传 onSignOut 的 ProfileView() 裸调用")
    }

    func testRootViewSignOutClearsTokenAndReturnsToAuthFlow() throws {
        let app = try source("OnwayApp/OnwayApp.swift")
        let fnStart = try XCTUnwrap(app.range(of: "private func signOut() {")?.lowerBound, "RootView 必须有 signOut()")
        let fnEnd = try XCTUnwrap(app.range(of: "\n    }\n", range: fnStart..<app.endIndex)?.upperBound)
        let body = app[fnStart..<fnEnd]

        XCTAssertTrue(body.contains("dependencies.tokenStore.clear()"), "登出必须清 token（AuthFlowRoot 注入的同一份 tokenStore）")
        XCTAssertTrue(body.contains("didBootstrapUITestSession = false"), "登出要撤掉 UI 测试自动登录态")
        XCTAssertTrue(body.contains("isAuthenticated = false"), "登出要回认证流程（A1 欢迎页）")

        // 认证流程本身没被改坏：onAuthenticated 仍然切回已认证态。
        XCTAssertTrue(app.contains("onAuthenticated: { isAuthenticated = true }"), "登录成功仍应回 Tab 壳")
    }

    // MARK: - L10n

    func testSignOutConfirmationCopyResolves() throws {
        // 中文/英文都不显示生 key（快照测试跑在 en 环境；这里两种语言都查）。
        let keys = ["me.signOut.title", "me.signOut.message", "me.signOut.confirm", "me.signOut.cancel"]
        for key in keys {
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty, "\(key) 取到空串")
            XCTAssertNotEqual(text, key, "\(key) 没有译文，界面会显示生 key")
        }
        XCTAssertEqual(MeCopy.signOutConfirmTitle, L10n.text("me.signOut.title"))
        XCTAssertEqual(MeCopy.signOutConfirm, L10n.text("me.signOut.confirm"))
        XCTAssertEqual(MeCopy.signOutCancel, L10n.text("me.signOut.cancel"))

        // 分片里有中文文案（「退出登录？」/「退出后需重新登录。」/「取消」）。
        let piece = try source("localization/pieces/me.xcstrings")
        for zh in ["退出登录？", "退出后需重新登录。", "退出登录", "取消"] {
            XCTAssertTrue(piece.contains(zh), "me.xcstrings 缺少中文文案「\(zh)」")
        }
    }
}
