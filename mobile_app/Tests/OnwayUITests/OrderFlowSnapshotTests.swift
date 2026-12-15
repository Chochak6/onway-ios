import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwaySnapshotSupport

/// B2 / B3 / B4 + C2 / C3 五个新页面的像素基线。
///
/// ## 为什么拍 `*Content` 而不是 `*View`
///
/// 与本项目其他页面同一原因：`*View` 的 body 是 `AppScreen`，内部是 ScrollView
/// 家族；`ImageRenderer` 没有滚动宿主，整页只剩背景。内容层是普通 `VStack`。
///
/// ## ⚠️ 系统输入框渲染成黄色禁止符，这是已知限制
///
/// `AppTextField` / `DatePicker` 内部是系统控件，在没有 GUI 会话的
/// `ImageRenderer` 里渲染成占位符。与既有 `SendParcelContent_*`、
/// `CarryRouteContent_*` 基线一致，不是 bug。
///
/// 因此这些基线**只负责看守**：区块顺序、行高节奏、分隔线、按钮位置与文案、
/// 选中态高亮、禁用态灰化。**不看守**输入框内的字符与光标。
///
/// ## 尺寸
///
/// 宽 358 = iPhone 390 减两侧 16pt 页边距。高度按内容给足并留余量 ——
/// 高度不足会裁掉内容，然后被误读成布局回归。
final class OrderFlowSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    // MARK: - 固定时刻

    /// 固定时刻。不用 `Date()` —— 那会让基线每天都不一样。
    private func fixedDate(hour: Int) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 12
        components.hour = hour
        components.minute = 0
        components.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        guard let date = Calendar(identifier: .gregorian).date(from: components) else {
            XCTFail("固定时刻构造失败")
            return Date(timeIntervalSince1970: 0)
        }
        return date
    }

    // MARK: - 共用脚手架

    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // ═══════════════════════════════════════════════════════════════
    // MARK: - B2 地点页
    // ═══════════════════════════════════════════════════════════════

    @MainActor
    func testSendPlaceFilled() throws {
        try SnapshotHarness.assert(
            stage(SendPlaceContent(
                initial: SendPlaceDraft(
                    pickup: "Subang Jaya",
                    dropoff: "Kuala Lumpur"
                )
            )),
            name: "SendPlaceContent_default",
            size: CGSize(width: width, height: 420)
        )
    }

    @MainActor
    func testSendPlaceFilledDark() throws {
        try SnapshotHarness.assert(
            stage(SendPlaceContent(
                initial: SendPlaceDraft(
                    pickup: "Subang Jaya",
                    dropoff: "Kuala Lumpur"
                )
            )),
            name: "SendPlaceContent_default_dark",
            size: CGSize(width: width, height: 420),
            scheme: .dark
        )
    }

    // ═══════════════════════════════════════════════════════════════
    // MARK: - B3 时间页
    // ═══════════════════════════════════════════════════════════════

    @MainActor
    func testSendTimeExact() throws {
        try SnapshotHarness.assert(
            stage(SendTimeContent(
                initial: SendTimeDraft(mode: .exact, exact: fixedDate(hour: 15))
            )),
            name: "SendTimeContent_default",
            size: CGSize(width: width, height: 400)
        )
    }

    @MainActor
    func testSendTimeExactDark() throws {
        try SnapshotHarness.assert(
            stage(SendTimeContent(
                initial: SendTimeDraft(mode: .exact, exact: fixedDate(hour: 15))
            )),
            name: "SendTimeContent_default_dark",
            size: CGSize(width: width, height: 400),
            scheme: .dark
        )
    }

    // MARK: - T478 共享时间步骤（显式 role，不吃默认）

    /// 寄件角色（.send）：分段文案应为 Pickup appointment / Pickup window。
    @MainActor
    func testTimeModeSendRole() throws {
        try SnapshotHarness.assert(
            stage(TimeModeContent(
                role: .send,
                draft: .constant(SendTimeDraft(mode: .exact, exact: fixedDate(hour: 15)))
            )),
            name: "TimeModeContent_default",
            size: CGSize(width: width, height: 400)
        )
    }

    /// 承运角色（.carry）：同一布局，分段文案应为 Departure appointment / Departure window。
    @MainActor
    func testTimeModeCarryRoleDark() throws {
        try SnapshotHarness.assert(
            stage(TimeModeContent(
                role: .carry,
                draft: .constant(SendTimeDraft(mode: .exact, exact: fixedDate(hour: 15)))
            )),
            name: "TimeModeContent_dark",
            size: CGSize(width: width, height: 400),
            scheme: .dark
        )
    }

    // ═══════════════════════════════════════════════════════════════
    // MARK: - B4 复核页
    // ═══════════════════════════════════════════════════════════════

    private func reviewDraft() -> SendReviewDraft {
        SendReviewDraft(
            route: [
                .init(id: "pickup", label: "Pickup", value: "Subang Jaya", icon: AppIcon.Field.pickup),
                .init(id: "dropoff", label: "Drop-off", value: "Kuala Lumpur", icon: AppIcon.Field.dropoff),
            ],
            when: [.init(id: "when", label: "When", value: "12 Dec 2026, 15:00", icon: AppIcon.Field.clock)],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Small parcel · 2 kg", icon: AppIcon.Field.parcel)]
        )
    }

    @MainActor
    func testSendReviewFilled() throws {
        try SnapshotHarness.assert(
            stage(SendReviewContent(draft: reviewDraft(), suggestedPrice: "RM 18.00")),
            name: "SendReviewContent_default",
            size: CGSize(width: width, height: 620)
        )
    }

    @MainActor
    func testSendReviewFilledDark() throws {
        try SnapshotHarness.assert(
            stage(SendReviewContent(draft: reviewDraft(), suggestedPrice: "RM 18.00")),
            name: "SendReviewContent_default_dark",
            size: CGSize(width: width, height: 620),
            scheme: .dark
        )
    }

    // ═══════════════════════════════════════════════════════════════
    // MARK: - C2 运力页
    // ═══════════════════════════════════════════════════════════════

    @MainActor
    func testCarryCapacityFilled() throws {
        try SnapshotHarness.assert(
            stage(CarryCapacityContent(
                initial: CarryCapacityDraft(
                    mode: .car,
                    vehicle: .van,
                    capacityText: "1500"
                )
            )),
            name: "CarryCapacityContent_default",
            size: CGSize(width: width, height: 480)
        )
    }

    // ═══════════════════════════════════════════════════════════════
    // MARK: - C2 第二步 可带什么（T658 五步化新增页）
    // ═══════════════════════════════════════════════════════════════

    /// 全空可过态：三段全空、无星号、步条 2/5——看守「可空过」不被改成必填。
    @MainActor
    func testCarryCanCarryEmpty() throws {
        try SnapshotHarness.assert(
            stage(CarryCanCarryContent(initial: CarryCapacityDraft())),
            name: "CarryCanCarryContent_empty",
            size: CGSize(width: width, height: 640)
        )
    }

    @MainActor
    func testCarryCanCarryEmptyDark() throws {
        try SnapshotHarness.assert(
            stage(CarryCanCarryContent(initial: CarryCapacityDraft())),
            name: "CarryCanCarryContent_empty_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark
        )
    }

    /// 已填回显态：尺寸回显 + 重量档高亮 + 类型选中——看守回显不串档。
    @MainActor
    func testCarryCanCarryFilled() throws {
        try SnapshotHarness.assert(
            stage(CarryCanCarryContent(
                initial: CarryCapacityDraft(
                    carryPreset: .medium,
                    carryLength: "40",
                    carryWidth: "30",
                    carryHeight: "20",
                    carryWeight: "5",
                    carryKindRaw: "parcel"
                )
            )),
            name: "CarryCanCarryContent_filled",
            size: CGSize(width: width, height: 640)
        )
    }

    @MainActor
    func testCarryCapacityFilledDark() throws {
        try SnapshotHarness.assert(
            stage(CarryCapacityContent(
                initial: CarryCapacityDraft(
                    mode: .car,
                    vehicle: .van,
                    capacityText: "1500"
                )
            )),
            name: "CarryCapacityContent_default_dark",
            size: CGSize(width: width, height: 480),
            scheme: .dark
        )
    }

    // ═══════════════════════════════════════════════════════════════
    // MARK: - C3 限制页
    // ═══════════════════════════════════════════════════════════════

    /// 普通多选态：勾了两项，没有开「不限制」。
    @MainActor
    func testCarryRestrictionsPartial() throws {
        try SnapshotHarness.assert(
            stage(CarryRestrictionsContent(
                initial: CarryRestrictionsDraft(
                    selected: [.coldChain],
                    sharedDelivery: true,
                    capacitySummary: "1.5–2.0t · side door"
                )
            )),
            name: "CarryRestrictionsContent_default",
            size: CGSize(width: width, height: 560)
        )
    }

    @MainActor
    func testCarryRestrictionsPartialDark() throws {
        try SnapshotHarness.assert(
            stage(CarryRestrictionsContent(
                initial: CarryRestrictionsDraft(
                    selected: [.coldChain],
                    sharedDelivery: true,
                    capacitySummary: "1.5–2.0t · side door"
                )
            )),
            name: "CarryRestrictionsContent_default_dark",
            size: CGSize(width: width, height: 560),
            scheme: .dark
        )
    }

    // ═══════════════════════════════════════════════════════════════
    // MARK: - T481 承运时间步 / 三行入口（G-16 新公共组件看守）

    /// 承运时间步（.carry）：文案应为出发预约时间系，与寄件同布局。
    @MainActor
    func testCarryTimeDefault() throws {
        try SnapshotHarness.assert(
            stage(CarryTimeContent(
                carryDraft: .constant(CarryRouteDraft(departure: fixedDate(hour: 14), arrival: fixedDate(hour: 16)))
            )),
            name: "CarryTimeContent_default",
            size: CGSize(width: width, height: 400)
        )
    }

    @MainActor
    func testCarryTimeDark() throws {
        try SnapshotHarness.assert(
            stage(CarryTimeContent(
                carryDraft: .constant(CarryRouteDraft(departure: fixedDate(hour: 14), arrival: fixedDate(hour: 16)))
            )),
            name: "CarryTimeContent_dark",
            size: CGSize(width: width, height: 400),
            scheme: .dark
        )
    }

    /// 三行入口复用组件（寄件第 1 步与承运第 1 步共用同一份）。
    @MainActor
    func testHomeQuickEntriesDefault() throws {
        try SnapshotHarness.assert(
            stage(HomeQuickEntries()),
            name: "HomeQuickEntries_default",
            size: CGSize(width: width, height: 300)
        )
    }

    @MainActor
    func testHomeQuickEntriesDark() throws {
        try SnapshotHarness.assert(
            stage(HomeQuickEntries()),
            name: "HomeQuickEntries_dark",
            size: CGSize(width: width, height: 300),
            scheme: .dark
        )
    }
}
