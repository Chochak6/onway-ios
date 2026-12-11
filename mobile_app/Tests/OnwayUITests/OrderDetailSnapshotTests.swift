import XCTest
import SwiftUI
import OnwayDomain
import OnwaySnapshotSupport
import OnwayUIKit
@testable import OnwayUI

/// B9 订单详情的快照基线。
///
/// 拍 `OrderDetailContent` 而不是 `OrderDetailView`：
/// 外壳套了 `AppScreen`，它的 body 是 `ScrollView`，而 `ImageRenderer`
/// 不布局 scroll content —— 拍外壳会得到一张纯背景。
///
/// 三张图的区别，肉眼应能逐条核对：
///   · `_default`      —— 运输中、有承运人、有取消按钮
///   · `_default_dark` —— 同上，深色 token
///   · `_pending`      —— 待接单、**承运人整块不存在**、无 `Call`
///
/// 第三张不是凑数：卡面硬要求「carrier == nil 整块隐藏，不显示待分配」。
/// 只有拍一张「真的没有承运人」的图，才看得出那条有没有被实现成一句占位文字。
final class OrderDetailSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    private func stage<V: View>(
        _ view: V,
        scheme: ColorScheme = .light
    ) -> some View {
        view
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // 必须用 AppColor.background，**不要** AppBackdrop：
            // 后者在 macOS 宿主上会退化成 material，与真机不一致。
            .background(AppColor.background)
            .environment(\.colorScheme, scheme)
    }

    // MARK: - 样例

    /// 运输中、有承运人、有金额。取消按钮应出现（canCancel 为 true）。
    private var inTransit: OrderDetail {
        OrderDetail(
            orderId: "GP-2614",
            status: .inTransit,
            statusText: "Arriving today, 16:20",
            pickupLabel: "Pavilion KL",
            dropoffLabel: "Mid Valley Megamall",
            distanceText: "12.4 km",
            windowText: "Today 14:00–18:00",
            cargoName: "Small parcel",
            serviceType: "Express",
            weightText: "2 kg",
            itemNote: "Birthday gift",
            carrier: CarrierBrief(
                userId: "U-2",
                displayName: "Aiman R.",
                vehicleSummary: "Perodua Bezza · 4.9",
                phone: "01112345678"
            ),
            totalAmount: Money(cents: 1800)
        )
    }

    /// 待接单：承运人为 nil、距离与物品备注也为 nil —— 三处空值一起验。
    private var pending: OrderDetail {
        OrderDetail(
            orderId: "GP-2603",
            status: .pending,
            statusText: "2 matches found",
            pickupLabel: "Pavilion KL",
            dropoffLabel: "Mid Valley Megamall",
            cargoName: "Small parcel",
            serviceType: "Open Bid",
            weightText: "1.2 kg",
            totalAmount: Money(cents: 1500)
        )
    }

    /// 已接单：承运人块可见 **且** Cancel 可见 —— 这是唯一两个都存在态。
    ///
    /// 单拍 inTransit（无 Cancel）与 pending（无承运人）会漏掉这个组合，
    /// 而「已接单能取消」正是 M-05-05 的核心场景。
    private var accepted: OrderDetail {
        OrderDetail(
            orderId: "GP-2609",
            status: .accepted,
            statusText: "Carrier is on the way to pick up",
            pickupLabel: "KL Sentral",
            dropoffLabel: "Bangsar South",
            distanceText: "8.1 km",
            windowText: "Today 15:00–17:00",
            cargoName: "Documents",
            serviceType: "Same Day",
            weightText: "0.5 kg",
            carrier: CarrierBrief(
                userId: "U-3",
                displayName: "Siti N.",
                vehicleSummary: "Honda City · 4.8",
                phone: "0129876543"
            ),
            totalAmount: Money(cents: 1200)
        )
    }

    // MARK: - 基线

    @MainActor
    func testOrderDetailContent_default() throws {
        try SnapshotHarness.assert(
            stage(OrderDetailContent(detail: inTransit).frame(width: width)),
            name: "OrderDetailContent_default",
            size: CGSize(width: width + 32, height: 720)
        )
    }

    @MainActor
    func testOrderDetailContent_default_dark() throws {
        try SnapshotHarness.assert(
            stage(OrderDetailContent(detail: inTransit).frame(width: width), scheme: .dark),
            name: "OrderDetailContent_default_dark",
            size: CGSize(width: width + 32, height: 720),
            scheme: .dark
        )
    }

    /// 待接单态：承运人块必须**完全不存在**（不是占位文字），
    /// `Distance` / `Item` 两行也必须消失。
    @MainActor
    func testOrderDetailContent_pending() throws {
        try SnapshotHarness.assert(
            stage(OrderDetailContent(detail: pending).frame(width: width)),
            name: "OrderDetailContent_pending",
            size: CGSize(width: width + 32, height: 620)
        )
    }

    /// 已接单态：承运人块 + Call + Cancel 同时出现。
    @MainActor
    func testOrderDetailContent_accepted() throws {
        try SnapshotHarness.assert(
            stage(OrderDetailContent(detail: accepted).frame(width: width)),
            name: "OrderDetailContent_accepted",
            size: CGSize(width: width + 32, height: 720)
        )
    }

    // MARK: - 纯逻辑断言（比截图更能钉住语义）

    /// 取消按钮的出现条件只有一个真源：`OrderDetail.canCancel`。
    ///
    /// 这条挡的是「页面自己写 `if status == .pending || .accepted`」——
    /// 那样写将来改状态机必然漏改一处，而漏掉的那处不报错。
    func testCancelAvailabilityIsCentralised() {
        let cancellable: [OrderStatus] = [.pending, .accepted]
        let notCancellable: [OrderStatus] = [.pickedUp, .inTransit, .delivered, .cancelled]

        for status in cancellable {
            XCTAssertTrue(
                detail(with: status).canCancel,
                "\(status.rawValue) 应该可以取消 —— 取件前承运方还没拿到货"
            )
        }
        for status in notCancellable {
            XCTAssertFalse(
                detail(with: status).canCancel,
                "\(status.rawValue) 不该可以取消 —— 货已在路上或已完结"
            )
        }
    }

    /// 里程碑索引：`inTransit` 与 `pickedUp` **都停在 2**。
    ///
    /// 设计稿的四个刻度是 Published / Accepted / Picked up / Delivered，
    /// 没有「运输中」这一格。`inTransit` 已过取件、未到送达，所以停在 2。
    /// 这条断言把「别改成 3」写进机器检查。
    func testMilestoneIndexFollowsFourMilestones() {
        XCTAssertEqual(detail(with: .pending).milestoneIndex, 0, "Published")
        XCTAssertEqual(detail(with: .accepted).milestoneIndex, 1, "Accepted")
        XCTAssertEqual(detail(with: .pickedUp).milestoneIndex, 2, "Picked up")
        XCTAssertEqual(detail(with: .inTransit).milestoneIndex, 2, "In transit 仍停在 Picked up")
        XCTAssertEqual(detail(with: .delivered).milestoneIndex, 3, "Delivered")
    }

    /// 文案清单不为空、且都已解析（没有把 key 原样漏到界面上）。
    func testCopyResolves() {
        let strings = OrderDetailCopy.allStrings
        XCTAssertFalse(strings.isEmpty)
        for text in strings {
            XCTAssertFalse(text.isEmpty, "有一条文案解析成了空串")
            XCTAssertFalse(text.contains("order."), "文案里出现了未解析的 key：\(text)")
        }
        XCTAssertEqual(OrderDetailCopy.milestones.count, 4, "里程碑必须正好四个刻度")
    }

    // MARK: - 辅助

    private func detail(with status: OrderStatus) -> OrderDetail {
        OrderDetail(
            orderId: "GP-1",
            status: status,
            pickupLabel: "A",
            dropoffLabel: "B",
            cargoName: "Box",
            serviceType: "Express",
            weightText: "1 kg"
        )
    }
}
