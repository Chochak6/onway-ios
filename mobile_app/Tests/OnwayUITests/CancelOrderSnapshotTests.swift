import XCTest
import SwiftUI
import OnwayDomain
import OnwaySnapshotSupport
import OnwayUIKit
@testable import OnwayUI

/// B10 取消确认的快照基线。
///
/// 拍 `CancelOrderContent` 而不是 `CancelOrderSheet`：外壳走 `AppSheet`
/// （`.sheet` 修饰器），`ImageRenderer` 渲染不出弹层，只能拍到宿主。
///
/// 两张图的区别就是本卡最容易写错的那一处：
///   · `_pending`  —— **不该**出现「承运方已经在去取件的路上」
///   · `_accepted` —— 这一句必须在
///
/// 说快了会两头都错：对未接单的用户说「有人在路上」会让他以为有人在等，
/// 反而更容易点取消；对已接单的用户不说，则是隐瞒了他正在让一个真实的人白跑。
final class CancelOrderSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    private func stage<V: View>(
        _ view: V,
        scheme: ColorScheme = .light
    ) -> some View {
        view
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // 必须 AppColor.background，不要 AppBackdrop（macOS 宿主上退化成 material）
            .background(AppColor.background)
            .environment(\.colorScheme, scheme)
    }

    @MainActor
    func testCancelOrderContent_pending() throws {
        try SnapshotHarness.assert(
            stage(
                CancelOrderContent(
                    orderId: "GP-2603",
                    cargoName: "Small parcel",
                    status: .pending,
                    reason: .constant(.planChanged)
                )
                .frame(width: width)
            ),
            name: "CancelOrderContent_pending",
            size: CGSize(width: width + 40, height: 420)
        )
    }

    @MainActor
    func testCancelOrderContent_accepted() throws {
        try SnapshotHarness.assert(
            stage(
                CancelOrderContent(
                    orderId: "GP-2609",
                    cargoName: "Documents",
                    status: .accepted,
                    reason: .constant(.planChanged)
                )
                .frame(width: width)
            ),
            name: "CancelOrderContent_accepted",
            size: CGSize(width: width + 40, height: 460)
        )
    }

    @MainActor
    func testCancelOrderContent_pending_dark() throws {
        try SnapshotHarness.assert(
            stage(
                CancelOrderContent(
                    orderId: "GP-2603",
                    cargoName: "Small parcel",
                    status: .pending,
                    reason: .constant(.planChanged)
                )
                .frame(width: width),
                scheme: .dark
            ),
            name: "CancelOrderContent_pending_dark",
            size: CGSize(width: width + 40, height: 420),
            scheme: .dark
        )
    }

    // MARK: - 纯逻辑断言

    /// 原因默认值必须是「改变主意了」，且**一定有一个**被选中。
    ///
    /// 权威 §7.9 的 `reason` 是可选的，产品设计稿却画了选择器。
    /// 默认选中一项是让两者不冲突的唯一做法：用户可以直接提交，
    /// 不会被「先回答为什么」挡住。
    func testReasonDefaultsToPlanChanged() {
        XCTAssertEqual(CancelOrderReason.default, .planChanged)
        XCTAssertEqual(CancelOrderReason.allCases.count, 4, "预设原因应为 4 条")
    }

    /// 每条原因都有解析后的文案，没有把 key 漏到界面上。
    func testReasonTitlesResolve() {
        for reason in CancelOrderReason.allCases {
            XCTAssertFalse(reason.title.isEmpty, "\(reason.rawValue) 文案为空")
            XCTAssertFalse(
                reason.title.contains("order."),
                "\(reason.rawValue) 显示了未解析的 key：\(reason.title)"
            )
        }
    }

    /// 摘要用位置参数拼，且订单号与货物都在里面。
    ///
    /// 挡住的是「用 `+` 拼字符串」—— 那样不同语言的语序会被写死。
    func testSummaryIncludesBothParts() {
        let text = CancelOrderCopy.summary(orderId: "GP-2614", cargo: "Small parcel")
        XCTAssertTrue(text.contains("GP-2614"), "摘要缺订单号：\(text)")
        XCTAssertTrue(text.contains("Small parcel"), "摘要缺货物名：\(text)")
        XCTAssertFalse(text.contains("%1$@"), "位置参数没被替换：\(text)")
    }

    /// 全量文案都已解析。
    func testCopyResolves() {
        for text in CancelOrderCopy.allStrings {
            XCTAssertFalse(text.isEmpty)
            XCTAssertFalse(text.contains("order."), "未解析的 key：\(text)")
        }
    }
}
