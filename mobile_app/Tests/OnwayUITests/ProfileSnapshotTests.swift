import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwaySnapshotSupport

/// Me Tab（个人中心）的像素基线与文案清单。
///
/// ## 为什么拍 `ProfileContent` 而不是 `ProfileView`
///
/// `ProfileView` 的 body 是 `NavigationStack { AppScreen { … } }`，
/// 而 `AppScreen` 内部是 `ScrollView`。`ImageRenderer` 没有滚动宿主、
/// 不布局 scroll content —— 整页渲染出来只剩背景，一张基线也拿不到。
///
/// 所以页面拆成「内容层 + 外壳」：
/// - `ProfileContent` 是普通 `VStack`，可离屏渲染 → **本文件拍它**
/// - `ProfileView` 只剩导航骨架，不承载视觉信息 → 不拍基线
///   （门禁 G-16 的 `is_shell_view` 会按结构自动豁免它）
///
/// 这条约定对全项目 25 个页面同样成立：**先抽 Content，再拍基线**。
///
/// ## 基线守的是什么
///
/// - 卡片、分组、页脚的**排列顺序**（Sent → Completed → Rating；
///   Account 组 Order history → Payment method → Notifications；
///   Support 组 Help → Privacy → About Onway）—— 顺序即产品规格
/// - 图标底托、行高、发丝线的视觉节奏（`AppListRow` / `AppFormDivider`）
/// - 深色 token（`AppColor.background` / `surface` / `textPrimary` / `textSecondary`）
/// - 头像圆形的尺寸与底色（`AppTile.size * 2` + `AppColor.tileFill`）
///
/// **不守**：真实用户资料（那是 `ProfileSampleData` 的静态样例，接接口后整块替换），
/// 也不守行点击后的跳转 —— 六个目标页都还没落地。
///
/// ## 尺寸
///
/// 宽 358 = iPhone 390 减两侧 16pt 页边距，与既有基线一致。
/// 高度按内容实际高度给足（内容是固定的静态样例，不会随数据变高），
/// **高度不足会把页脚裁掉，然后被误读成布局回归**。
final class ProfileSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    /// 内容层在 358 宽下的实际高度实测约 705pt（含页脚的版本号那一行）。
    ///
    /// 第一版给的 700 差 5pt，页脚最后一行正好压在底边上 —— 这种「差一点」
    /// 在基线里看起来像「本来就这么贴底」，很容易被后来的人当成设计意图。
    /// 留 55pt 余量，让页脚下方明确是空白。
    /// T867 玻璃化后字阶加大（t22/t13）内容变高（实测 > 760，会把头像/页脚裁掉）；
    /// 抬到 900 留足余量，基线仍是整页内容不被裁切。
    private let height: CGFloat = 900

    // MARK: - 脚手架

    /// 给内容层套上页面底色与页边距。
    ///
    /// 不套 `AppColor.background` 的话画布是透明的，
    /// 深色基线在透明底上肉眼分不出深色到底生效没有。
    private func stage<V: View>(_ view: V) -> some View {
        // T867 玻璃重设计：页面底换成 AppGlassCanvas（与 ProfileView 玻璃外壳一致）。
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(AppSpacing.pageHorizontal)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - 像素基线

    @MainActor
    func testProfileContentDefault() throws {
        try SnapshotHarness.assert(
            stage(ProfileContent()),
            name: "ProfileContent_default",
            size: CGSize(width: width, height: height)
        )
    }

    @MainActor
    func testProfileContentDark() throws {
        try SnapshotHarness.assert(
            stage(ProfileContent()),
            name: "ProfileContent_default_dark",
            size: CGSize(width: width, height: height),
            scheme: .dark
        )
    }

    // MARK: - 文案清单

    /// 15 条 `me.*` 必须真的能取到译文。
    ///
    /// 挡住的是**静默失败**：key 写进 xcstrings 但没生成进 .lproj 时，
    /// `NSLocalizedString` 会把 key 原样返回 —— 界面上直接显示
    /// `me.row.about` 这种生 key，既不报错也不崩溃，只有人眼能发现。
    ///
    /// 断言到「取出来不是 key 本身」，而不是「不为空」：
    /// 后者对上面那种情形完全无效（`"me.row.about"` 也不为空）。
    func testMeCopyKeysResolveToTranslations() {
        for key in MeCopy.allKeys {
            let text = L10n.text(key)
            XCTAssertFalse(
                text.isEmpty,
                "me.* 文案取到了空串：\(key)"
            )
            XCTAssertNotEqual(
                text,
                key,
                "me.* 文案没有译文，界面会显示生 key：\(key)"
            )
        }
    }

    /// 清单本身要覆盖 20 条 key（原 16 + T919 退出确认 4 条），且不重复。
    ///
    /// 这条防的是「加了 key 却没进 allKeys」：那种情况下
    /// `testMeCopyKeysResolveToTranslations` 会静默地少测一条，
    /// 测试还是绿的。
    func testMeCopyKeyListIsComplete() {
        let expected = [
            "me.title",
            "me.stat.sent", "me.stat.completed", "me.stat.rating",
            "me.section.account",
            "me.row.orderHistory", "me.row.paymentMethod", "me.row.notifications",
            "me.section.support",
            "me.row.help", "me.row.privacy", "me.row.about",
            // 设置项右侧的「即将上线」标记（审查 H5）。位置跟渲染顺序一致：
            // 它出现在 6 行设置项上，而那些行在 Support 组之后、
            // Sign out 之前 —— 所以插在这里而不是追加到末尾。
            "me.settings.comingSoon",
            "me.action.signOut",
            // T919：退出登录原生确认弹窗四条（标题 / 说明 / 确认 / 取消）。
            "me.signOut.title", "me.signOut.message",
            "me.signOut.confirm", "me.signOut.cancel",
            "me.note.cashOnly", "me.version",
        ]

        XCTAssertEqual(MeCopy.allKeys, expected, "MeCopy.allKeys 与工单登记的 20 条 key 不一致")
        XCTAssertEqual(
            Set(MeCopy.allKeys).count,
            MeCopy.allKeys.count,
            "MeCopy.allKeys 里有重复 key"
        )
    }
}
