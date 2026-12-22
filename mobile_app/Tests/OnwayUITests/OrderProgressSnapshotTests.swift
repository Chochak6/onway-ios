import XCTest
import SwiftUI
import OnwaySnapshotSupport
import OnwayDomain
import OnwayUIKit
@testable import OnwayUI

/// C8 任务进度页的快照基线。
///
/// 拍 `OrderProgressContent` 而不是 `OrderProgressView`：
/// 外壳套了 `AppScreen`，它的 body 是 `ScrollView`，而 `ImageRenderer`
/// 不布局 scroll content —— 拍外壳会得到一张空图。
///
/// 三张基线（ACCEPTED / IN_TRANSIT / DELIVERED）要一起证明本页的**唯一硬约束**：
/// 按钮不是并列的三个，而是当前状态下一步的那一个。
/// 并排看这三张，应当能数出：任何一张上都只有**一个**推进按钮，
/// 且按钮文案随状态变、到 DELIVERED 时按钮消失换成完成卡。
final class OrderProgressSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    private func stage<V: View>(
        _ view: V,
        scheme: ColorScheme = .light
    ) -> some View {
        view
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppGlassCanvas())
            .environment(\.colorScheme, scheme)
    }

    /// 到付现金。用分构造，不经过浮点。
    private var cash: Money? { Money(cents: 1800) }

    private func job(status: OrderStatus) -> OrderProgressJob {
        OrderProgressJob(
            orderNumber: "GP-2614",
            status: status,
            pickup: "Pavilion KL",
            dropoff: "Mid Valley",
            parcel: "Birthday gift · 2 kg",
            collectCash: cash,
            senderName: "Meng Z.",
            senderDetail: "Sender · Siti Aminah",
            // 演示号（T594）：与样本/详情页样例同口径（`01112345678`），非真号。
            // 带号才能渲染 Call 行——旧基线本有 Call，无号时新守卫不画（正好反证）。
            senderPhone: "01112345678",
            arrivalText: "15:40"
        )
    }

    /// ACCEPTED：按钮是「I have picked up the parcel」，hint 指向取件点。
    @MainActor
    func testOrderProgressContent_accepted() throws {
        let view = stage(
            OrderProgressContent(job: job(status: .accepted))
                .frame(width: width)
        )

        try SnapshotHarness.assert(
            view,
            name: "OrderProgressContent_accepted",
            size: CGSize(width: width + 32, height: 720)
        )
    }

    /// IN_TRANSIT：同一位置、同一个按钮，但文案换成「I have delivered it」——
    /// 这张基线存在的理由就是证明**按钮会随状态变**，而不是写死的。
    @MainActor
    func testOrderProgressContent_inTransit() throws {
        let view = stage(
            OrderProgressContent(job: job(status: .inTransit))
                .frame(width: width)
        )

        try SnapshotHarness.assert(
            view,
            name: "OrderProgressContent_inTransit",
            size: CGSize(width: width + 32, height: 720)
        )
    }

    /// DELIVERED：**没有按钮**，换成 success 色的 Job complete 卡。
    /// 这张基线守的是「做完了就不该再有一个可点的推进按钮」。
    @MainActor
    func testOrderProgressContent_delivered() throws {
        let view = stage(
            OrderProgressContent(job: job(status: .delivered))
                .frame(width: width)
        )

        try SnapshotHarness.assert(
            view,
            name: "OrderProgressContent_delivered",
            size: CGSize(width: width + 32, height: 600)
        )
    }
}
