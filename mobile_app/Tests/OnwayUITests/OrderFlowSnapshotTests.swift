import XCTest
import SwiftUI
import OnwayUI
import OnwayUIKit
import OnwaySnapshotSupport

/// B2 / B3 / B4 三个新页面的像素基线（旧承运 C2/C3 段随 T837 删除旧视图一并移除）。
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
/// `SendPlaceContent_*` 等既有基线一致，不是 bug。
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

    // MARK: - T1038：时间段非法时与承运 22 同款行内错误

    /// 最早改晚于最晚：最晚字段下方出现错误说明（与承运 22 同一条校验/文案），且「继续」不可点。
    @MainActor
    func testSendTimeWindowInvalidShowsInlineError() throws {
        let draft = SendTimeDraft(
            mode: .window,
            earliest: fixedDate(hour: 15),
            latest: fixedDate(hour: 9)
        )
        XCTAssertNotNil(draft.validate(), "最早晚于最晚必须校验不通过")
        try SnapshotHarness.assert(
            stage(SendTimeContent(initial: draft)),
            name: "SendTimeContent_windowInvalid",
            size: CGSize(width: width, height: 480)
        )
    }

    @MainActor
    func testSendTimeWindowInvalidDark() throws {
        let draft = SendTimeDraft(
            mode: .window,
            earliest: fixedDate(hour: 15),
            latest: fixedDate(hour: 9)
        )
        try SnapshotHarness.assert(
            stage(SendTimeContent(initial: draft)),
            name: "SendTimeContent_windowInvalid_dark",
            size: CGSize(width: width, height: 480),
            scheme: .dark
        )
    }

    /// 合法时间段不出现该错误；exact 模式永远不受影响。
    func testSendTimeInlineErrorOnlyForInvalidWindow() {
        XCTAssertNil(SendTimeDraft(
            mode: .window,
            earliest: fixedDate(hour: 9),
            latest: fixedDate(hour: 15)
        ).validate(), "合法时间段不该报错")
        XCTAssertNil(SendTimeDraft(mode: .exact, exact: fixedDate(hour: 15)).validate(), "exact 模式不受窗口校验影响")
        XCTAssertEqual(
            SendTimeDraft(mode: .window, earliest: fixedDate(hour: 15), latest: fixedDate(hour: 9)).validate(),
            SendTimeCopy.errorLatestBeforeEarliest,
            "与承运 22 同一句校验文案"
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

    /// T732：定稿 06 帧的示例数据（Pavilion → Mid Valley、两位联系人、Pooled、×2、20）。
    private func reviewDraft() -> SendReviewDraft {
        SendReviewDraft(
            route: [
                .init(
                    id: "pickup", label: "Pickup", value: "Pavilion Kuala Lumpur",
                    icon: AppIcon.Field.pickup, detail: "Bukit Bintang, Kuala Lumpur"
                ),
                .init(
                    id: "dropoff", label: "Drop-off", value: "Mid Valley Megamall",
                    icon: AppIcon.Field.dropoff, detail: "Lingkaran Syed Putra, Kuala Lumpur"
                ),
            ],
            when: [.init(id: "when", label: "When", value: "12 Dec 2026, 15:00", icon: AppIcon.Field.clock)],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Parcel · M · 3 kg", icon: AppIcon.Field.parcel)],
            senderContact: "Meng Gzuze · +60 12-345 6789",
            recipientContact: "Amir Rahman · +60 12-987 6543",
            serviceMode: .pooled,
            quantity: 2,
            note: "Handle with care — glass inside",
            recommendedAmount: 20
        )
    }

    /// T732 §4.5 长文本样本：
    ///   · 地名 30+ 字符（2 行）：`Kuala Lumpur International Airport, Sepang`（41）
    ///   · 区域 30+ 字符（2 行）：`Sepang District, Selangor Darul Ehsan`（37）
    ///   · 姓名 20+ 字符 + 电话 16 字符（1 行尾部截断）：`Muhammad Amirul Firdaus`（22）+ ` · +60 12-345 6789`
    ///   · 备注 60+ 字符（3 行内换行）：`Handle with care — glass inside, keep upright, do not stack`（65）
    private func longTextReviewDraft() -> SendReviewDraft {
        SendReviewDraft(
            route: [
                .init(
                    id: "pickup", label: "Pickup",
                    value: "Kuala Lumpur International Airport, Sepang",
                    icon: AppIcon.Field.pickup,
                    detail: "Sepang District, Selangor Darul Ehsan"
                ),
                .init(
                    id: "dropoff", label: "Drop-off", value: "Mid Valley Megamall",
                    icon: AppIcon.Field.dropoff, detail: "Lingkaran Syed Putra, Kuala Lumpur"
                ),
            ],
            when: [.init(id: "when", label: "When", value: "12 Dec 2026, 15:00", icon: AppIcon.Field.clock)],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Parcel · M · 3 kg", icon: AppIcon.Field.parcel)],
            senderContact: "Muhammad Amirul Firdaus · +60 12-345 6789",
            recipientContact: "Amir Rahman · +60 12-987 6543",
            serviceMode: .charter,
            quantity: 2,
            note: "Handle with care — glass inside, keep upright, do not stack",
            recommendedAmount: 20
        )
    }

    @MainActor
    func testSendReviewFilled() throws {
        try SnapshotHarness.assert(
            stage(SendReviewContent(draft: reviewDraft(), suggestedPrice: "RM 20")),
            name: "SendReviewContent_default",
            // T747：一屏化后内容层实测 555pt（402pt 宽），画布收到 600 留余量；
            // 原 840 是压缩前的高度，留着会让基线里大半是空白。
            size: CGSize(width: width, height: 600)
        )
    }

    @MainActor
    func testSendReviewFilledDark() throws {
        try SnapshotHarness.assert(
            stage(SendReviewContent(draft: reviewDraft(), suggestedPrice: "RM 20")),
            name: "SendReviewContent_default_dark",
            size: CGSize(width: width, height: 600),
            scheme: .dark
        )
    }

    /// T732 §4.5：长地址 2 行、长备注自动换行 ≤3 行、长联系人 1 行 tail 截断（默认字号档）。
    @MainActor
    func testSendReviewLongText() throws {
        try SnapshotHarness.assert(
            stage(SendReviewContent(draft: longTextReviewDraft(), suggestedPrice: "RM 20")),
            name: "SendReviewContent_longText",
            // 长文本仍要能换行长高（§4 边界），给 720 留足。
            size: CGSize(width: width, height: 720)
        )
    }

    /// T732 §4.6：同上长文本在 Dynamic Type AX1 档（画面放大后边界仍守住）。
    @MainActor
    func testSendReviewLongTextAX1() throws {
        try SnapshotHarness.assert(
            stage(SendReviewContent(draft: longTextReviewDraft(), suggestedPrice: "RM 20")),
            name: "SendReviewContent_longText_ax1",
            size: CGSize(width: width, height: 1180),
            dynamicTypeSize: .accessibility1
        )
    }

    /// T732：无推荐金额 → 金额 `—`、± 禁用（不编数字）；Note 缺省 → `—`。
    @MainActor
    func testSendReviewNoRecommendedAmount() throws {
        let draft = SendReviewDraft(
            route: [
                .init(id: "pickup", label: "Pickup", value: "Subang Jaya", icon: AppIcon.Field.pickup),
                .init(id: "dropoff", label: "Drop-off", value: "Kuala Lumpur", icon: AppIcon.Field.dropoff),
            ],
            when: [.init(id: "when", label: "When", value: "12 Dec 2026, 15:00", icon: AppIcon.Field.clock)],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Small parcel · 2 kg", icon: AppIcon.Field.parcel)],
            recommendedAmount: nil
        )
        try SnapshotHarness.assert(
            stage(SendReviewContent(draft: draft, suggestedPrice: "—")),
            name: "SendReviewContent_noAmount",
            size: CGSize(width: width, height: 560)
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
