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
    // MARK: - C3 限制页（T818 P0-2：黄条占位图不能当基线，改结构/文案断言）
    // ═══════════════════════════════════════════════════════════════
    //
    // 为什么这两页不再做像素快照：
    // T801 把 2 处裸 `Toggle` 换成 `AppToggle`（内部 `Toggle(...).toggleStyle(.switch)`）。
    // `ImageRenderer` 在无 GUI 会话的测试进程里把系统 switch 渲染成黄条禁止符
    // （`docs/evidence/T801/README.md` 实测 3.2% 黄）—— 这种图是占位符，
    // 不是真实界面；拿它当基线等于「守占位符的像素」，界面改坏了也不会红
    // （gate.sh G-16 同一口径）。所以：
    //   · `CarryRestrictionsContent_default(_dark).png` 保持主干 0.00% 黄的原基线，不重录；
    //   · 这两页改由 **源码结构断言 + 文案断言** 看守：开关必须全部走 AppToggle 原语、
    //     不得回到裸 Toggle / 手势伪装，五个限制项与拼单标签都要解析成真文案。
    // 真机/模拟器的系统 switch 外观与点按行为见 T801 证据 `ios-c3-apptoggle*.png`。

    /// 普通多选态（已选 Cold chain、拼单开启）：C3 的 6 个开关必须全部走 `AppToggle`
    /// 原语，且 `initial:` 重载能构造出页面。
    ///
    /// ⚠️ 不做像素断言 —— 原因见本段上方注释（黄条占位图不能当基线）。
    @MainActor
    func testCarryRestrictionsPartial() throws {
        let draft = CarryRestrictionsDraft(
            selected: [.coldChain],
            sharedDelivery: true,
            capacitySummary: "1.5–2.0t · side door"
        )
        // 原像素快照这一态的输入：只选了冷藏、拼单开、带容量摘要。
        XCTAssertEqual(draft.selected, [.coldChain])
        XCTAssertTrue(draft.sharedDelivery)
        XCTAssertEqual(draft.capacitySummary, "1.5–2.0t · side door")
        // 构造一次：`initial:` 重载与 `CarryRestrictionsContent` 的接线仍在。
        _ = CarryRestrictionsContent(initial: draft)

        // 源码结构：页面层的开关必须全部走 AppToggle 原语。
        let body = try codeLines(of: "Sources/OnwayUI/Carry/CarryRestrictionsView.swift")
            .joined(separator: "\n")
        XCTAssertEqual(
            body.components(separatedBy: "AppToggle(").count - 1, 2,
            "C3 应恰好 2 处 AppToggle：5 个限制项共用一个 restrictionRow + 拼单一个"
        )
        XCTAssertTrue(
            body.contains("label: L10n.text(item.titleKey)"),
            "限制项标签必须由 titleKey 经 L10n 解析，不能手写字符串"
        )
        XCTAssertTrue(
            body.contains("isEnabled: enabled"),
            "禁用态必须交给 AppToggle 的 isEnabled（「不限制」互斥时其余项不可点）"
        )
        XCTAssertTrue(
            body.contains("AppToggle(label: CarryRestrictionsCopy.sharedDelivery, isOn: $draft.sharedDelivery)"),
            "拼单开关必须走 AppToggle 并绑定 draft.sharedDelivery"
        )
        XCTAssertTrue(
            body.contains("ForEach(Array(CarryRestriction.allCases.enumerated()), id: \\.element)"),
            "5 个限制项必须由 allCases 全量渲染，少画一个选项也不能绿"
        )
        // 裸 `Toggle(` 必须消失（先抹掉原语名 `AppToggle(`，避免子串误中）。
        let withoutPrimitive = body.replacingOccurrences(of: "AppToggle(", with: "")
        XCTAssertFalse(
            withoutPrimitive.contains("Toggle("),
            "C3 不得回退到裸 Toggle( —— T801 已改为 AppToggle 原语"
        )
        XCTAssertFalse(
            body.contains("onTapGesture"),
            "C3 的开关必须是原生 AppToggle，不得用手势冒充"
        )
    }

    /// 深色态用的同一份输入：黄条与配色无关（`.switch` 在两种 scheme 下都渲染成占位符），
    /// 因此同样不做像素断言；这里守**文案**：5 个限制项与拼单标签都必须从 catalog
    /// 解析成真文案（不是空串、不是 key 原文）。
    @MainActor
    func testCarryRestrictionsPartialDark() throws {
        let draft = CarryRestrictionsDraft(
            selected: [.coldChain],
            sharedDelivery: true,
            capacitySummary: "1.5–2.0t · side door"
        )
        _ = CarryRestrictionsContent(initial: draft)

        let restrictionKeys = [
            "carry.restrictions.smallCargo",
            "carry.restrictions.coldChain",
            "carry.restrictions.noFragile",
            "carry.restrictions.other",
            "carry.restrictions.noLimit",
        ]
        XCTAssertEqual(Set(restrictionKeys).count, 5, "5 个限制项（3 个后端 tag + other + 互斥 noLimit）一个都不能少")
        let source = try codeLines(of: "Sources/OnwayUI/Carry/CarryRestrictionsView.swift")
            .joined(separator: "\n")
        for key in restrictionKeys {
            XCTAssertTrue(source.contains("\"\(key)\""), "titleKey 映射缺 \(key)")
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty, "\(key) 解析成空串")
            XCTAssertNotEqual(text, key, "\(key) 未解析，界面会直接显示 key 原文")
        }
        XCTAssertEqual(
            L10n.text("carry.restrictions.sharedDelivery"),
            CarryRestrictionsCopy.sharedDelivery
        )
        XCTAssertNotEqual(
            CarryRestrictionsCopy.sharedDelivery, "carry.restrictions.sharedDelivery",
            "拼单开关标签未解析，界面会直接显示 key 原文"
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

    // MARK: - 辅助（源码结构断言）

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    /// 读源码并去掉整行注释（`//`、`///`），结构断言用。
    private func codeLines(of relativePath: String) throws -> [String] {
        try String(
            contentsOf: packageRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
        .split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }
}
