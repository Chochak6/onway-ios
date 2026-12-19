// OnwayUITests —— T732（Sender v3 · Step 1/2/3）行为口径 + 文本边界结构断言
//
// 这里守三类东西：
//   1. 金额口径：整数 RM、下限 RM 1、无推荐值显示 — 且不编数字、
//      提交值映射复用既有 `RequestDraft.userOfferedPrice`（Money，分 = RM×100）；
//   2. 草稿默认值：新字段带默认值，旧调用 `SendReviewDraft(route:when:cargo:)`
//      与 `SendParcelDraft()` 不改也兼容；
//   3. plan §4 文本边界真的写在源码里（lineLimit(2)/fixedSize/truncationMode(.tail)/
//      layoutPriority(1)/lineLimit(3)/AppStepper/AppKeyValueRow 边界档），
//      并且旧 priceBlock / 旧 price 键 / 旧 section 键不再出现。
//
// 像素基线（三卡外观、长文本 1/2/3 行换行、AX1、无推荐值 — 态）在
// `OrderFlowSnapshotTests` 与 `AppKitTests`（AppKeyValueRow 边界档）。

import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayDomain
import OnwayUIKit

final class SendReviewAmountTests: XCTestCase {

    // MARK: 展示串

    func testDisplayTextIntegerRMOrDash() {
        XCTAssertEqual(SendReviewAmount.displayText(20), "RM 20")
        XCTAssertEqual(SendReviewAmount.displayText(1), "RM 1")
        XCTAssertEqual(SendReviewAmount.displayText(1_000), "RM 1000")
        XCTAssertEqual(SendReviewAmount.displayText(nil), "—", "无推荐值只能显示 —，不编数字")
    }

    // MARK: 推荐值归一

    func testNormalizedRecommendationRejectsBelowMinimumAndNil() {
        XCTAssertNil(SendReviewAmount.normalizedRecommendation(nil))
        XCTAssertNil(SendReviewAmount.normalizedRecommendation(0), "推荐值 0 非法 → 视为无推荐值")
        XCTAssertNil(SendReviewAmount.normalizedRecommendation(-5))
        XCTAssertEqual(SendReviewAmount.normalizedRecommendation(1), 1, "下限 RM 1 合法")
        XCTAssertEqual(SendReviewAmount.normalizedRecommendation(20), 20)
        XCTAssertEqual(SendReviewAmount.normalizedRecommendation(SendReviewAmount.maximumRM), SendReviewAmount.maximumRM)
        XCTAssertEqual(SendReviewAmount.normalizedRecommendation(SendReviewAmount.maximumRM + 1), SendReviewAmount.maximumRM)
    }

    // MARK: ± 步进边界

    func testSteppingClampsAtLowerBoundAndNeverEscapes() {
        XCTAssertEqual(SendReviewAmount.stepped(1, by: -1), 1, "RM 1 再减仍是 RM 1（− 禁用态）")
        XCTAssertEqual(SendReviewAmount.stepped(1, by: -99), 1)
        XCTAssertEqual(SendReviewAmount.stepped(2, by: -1), 1)
        XCTAssertEqual(SendReviewAmount.stepped(20, by: 1), 21)
        XCTAssertEqual(SendReviewAmount.stepped(20, by: -1), 19)
        XCTAssertEqual(SendReviewAmount.stepped(SendReviewAmount.maximumRM, by: 1), SendReviewAmount.maximumRM)
    }

    func testSteppingNilStaysNil() {
        XCTAssertNil(SendReviewAmount.stepped(nil, by: 1), "无推荐值时 + 不编数字")
        XCTAssertNil(SendReviewAmount.stepped(nil, by: -1))
        XCTAssertNil(SendReviewAmount.stepped(0, by: 1))
    }

    // MARK: 提交值 → 既有 userOfferedPrice（Money，分）

    func testOfferedPriceMoneyMapsIntegerRMToExistingMoney() {
        let m20 = SendReviewAmount.offeredPriceMoney(20)
        XCTAssertEqual(m20?.cents, 2_000, "RM 20 = 2000 分，复用既有 Money 口径")
        XCTAssertEqual(m20?.currencyCode, "MYR")
        XCTAssertEqual(SendReviewAmount.offeredPriceMoney(1)?.cents, 100)
        XCTAssertEqual(SendReviewAmount.offeredPriceMoney(25)?.cents, 2_500)
    }

    func testOfferedPriceMoneyNilForNoAmount() {
        XCTAssertNil(SendReviewAmount.offeredPriceMoney(nil), "无推荐值不得编一个金额提交")
        XCTAssertNil(SendReviewAmount.offeredPriceMoney(0))
        XCTAssertNil(SendReviewAmount.offeredPriceMoney(-1))
    }
}

final class SendDraftDefaultsTests: XCTestCase {

    // MARK: SendReviewDraft 旧调用兼容 + 新字段默认

    func testReviewDraftLegacyInitStillCompilesWithDefaults() {
        let legacy = SendReviewDraft(
            route: [.init(id: "pickup", label: "Pickup", value: "Pavilion KL")],
            when: [.init(id: "when", label: "When", value: "12 Dec 2026, 15:00")],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Small parcel · 2 kg")]
        )
        XCTAssertNil(legacy.senderContact)
        XCTAssertNil(legacy.recipientContact)
        XCTAssertNil(legacy.serviceMode)
        XCTAssertEqual(legacy.quantity, 1)
        XCTAssertNil(legacy.note)
        XCTAssertNil(legacy.recommendedAmount, "旧调用没有推荐值 → nil（界面 — 且步进器禁用）")
        XCTAssertFalse(legacy.isEmpty)
        XCTAssertTrue(SendReviewDraft().isEmpty)
    }

    func testReviewDraftCarriesNewFields() {
        let draft = SendReviewDraft(
            route: [
                .init(id: "pickup", label: "Pickup", value: "Pavilion Kuala Lumpur",
                      detail: "Bukit Bintang, Kuala Lumpur"),
            ],
            when: [.init(id: "when", label: "When", value: "12 Dec 2026, 15:00")],
            cargo: [.init(id: "cargo", label: "Cargo", value: "Parcel · M · 3 kg")],
            senderContact: "Meng Gzuze · +60 12-345 6789",
            recipientContact: "Amir Rahman · +60 12-987 6543",
            serviceMode: .pooled,
            quantity: 2,
            note: "Handle with care — glass inside",
            recommendedAmount: 20
        )
        XCTAssertEqual(draft.route.first?.detail, "Bukit Bintang, Kuala Lumpur")
        XCTAssertEqual(draft.senderContact, "Meng Gzuze · +60 12-345 6789")
        XCTAssertEqual(draft.recipientContact, "Amir Rahman · +60 12-987 6543")
        XCTAssertEqual(draft.serviceMode, .pooled)
        XCTAssertEqual(draft.quantity, 2)
        XCTAssertEqual(draft.note, "Handle with care — glass inside")
        XCTAssertEqual(draft.recommendedAmount, 20)
    }

    func testReviewDraftClampsQuantityAndInvalidRecommendation() {
        let low = SendReviewDraft(quantity: 0, recommendedAmount: 0)
        XCTAssertEqual(low.quantity, 1)
        XCTAssertNil(low.recommendedAmount, "推荐值 < RM 1 视为无推荐值")

        let high = SendReviewDraft(quantity: 150, recommendedAmount: 999_999)
        XCTAssertEqual(high.quantity, 99)
        XCTAssertEqual(high.recommendedAmount, 999_999)
    }

    func testReviewItemDetailDefaultsNil() {
        let old = SendReviewItem(id: "pickup", label: "Pickup", value: "Subang Jaya")
        XCTAssertNil(old.detail)
        XCTAssertEqual(old.icon, AppIcon.Field.parcel)
        let new = SendReviewItem(id: "pickup", label: "Pickup", value: "A", detail: "Region")
        XCTAssertEqual(new.detail, "Region")
    }

    // MARK: SendServiceMode

    func testServiceModeCasesAndCopyKeys() {
        XCTAssertEqual(SendServiceMode.allCases, [.pooled, .charter])
        XCTAssertEqual(SendServiceMode.pooled.titleKey, "send.mode.pooled")
        XCTAssertEqual(SendServiceMode.charter.titleKey, "send.mode.charter")
        XCTAssertEqual(SendServiceMode.pooled.title, L10n.text("send.mode.pooled"))
        XCTAssertEqual(SendServiceMode.charter.title, L10n.text("send.mode.charter"))
        XCTAssertFalse(SendServiceMode.pooled.title.isEmpty)
        XCTAssertNotEqual(SendServiceMode.pooled.title, SendServiceMode.pooled.titleKey, "不得回退成显示 key 原文")
        XCTAssertNotEqual(SendServiceMode.charter.title, SendServiceMode.charter.titleKey)
    }

    // MARK: SendParcelDraft 新字段

    func testParcelDraftDefaultsAndNewFields() {
        let legacy = SendParcelDraft()
        XCTAssertEqual(legacy.quantity, 1, "Quantity 默认 1")
        XCTAssertEqual(legacy.note, "")
        XCTAssertEqual(legacy.kind, .parcel)

        let filled = SendParcelDraft(
            kind: .fragile, parcelName: "", dimensions: ParcelDimensions(length: "40", width: "30", height: "20"),
            weightText: "3", quantity: 2, note: "Handle with care — glass inside"
        )
        XCTAssertEqual(filled.quantity, 2)
        XCTAssertEqual(filled.note, "Handle with care — glass inside")
        XCTAssertEqual(filled.weightText, "3")
    }

    func testParcelDraftClampsQuantityToRange() {
        XCTAssertEqual(SendParcelDraft(quantity: 0).quantity, 1)
        XCTAssertEqual(SendParcelDraft(quantity: -3).quantity, 1)
        XCTAssertEqual(SendParcelDraft(quantity: 1).quantity, 1)
        XCTAssertEqual(SendParcelDraft(quantity: 99).quantity, 99)
        XCTAssertEqual(SendParcelDraft(quantity: 100).quantity, 99)
        XCTAssertEqual(SendParcelDraft(cargoName: "Fragile").quantity, 1, "编辑回填种子也带默认 quantity/note")
        XCTAssertEqual(SendParcelDraft(cargoName: "Fragile").note, "")
    }
}

/// plan §4 文本边界与废弃清理的源码结构断言。
///
/// 快照看「长文本实际排成几行/有没有被裁」；这里看「那些边界修饰真的写进了
/// 组件与页面」，两者互补（有人删了修饰但刚好样本没超长时，快照不红，这里会红）。
final class SendReviewStructureTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    private func codeLines(of relativePath: String) throws -> [String] {
        try String(
            contentsOf: packageRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
        .split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
    }

    private let reviewPath = "Sources/OnwayUI/Send/SendReviewView.swift"
    private let parcelPath = "Sources/OnwayUI/Send/SendParcelView.swift"
    private let keyValuePath = "Sources/OnwayUIKit/Primitives/AppKeyValueRow.swift"
    private let parcelOptionsPath = "Sources/OnwayUIKit/Primitives/AppParcelOptions.swift"

    // MARK: Review 三卡骨架 + 金额

    func testReviewUsesThreeCardsAndSharedStepper() throws {
        let lines = try codeLines(of: reviewPath)
        // T778：设计稿 `review_inner()` 是「细 Route Thread + 一张主卡 + 金额卡」。
        // 顶栏不再是 T731 的 AppStepBar 粗胶囊，改成 `.rsb` 细线 + 圆点 + 文字标签。
        XCTAssertTrue(lines.contains { $0.contains("private var routeThread: some View") },
                      "T778：顶部是设计稿 .rsb 细 Route Thread")
        // T781（设计 T780 裁定）：三步从左到右 Parcel → Schedule → Review，当前步在最右。
        let parcelIndex = lines.firstIndex { $0.contains("routeStep(label: SendParcelCopy.title, state: .done)") }
        let scheduleIndex = lines.firstIndex { $0.contains("routeStep(label: SendTimeCopy.title, state: .done)") }
        let reviewIndex = lines.firstIndex { $0.contains("routeStep(label: SendReviewCopy.title, state: .current)") }
        XCTAssertNotNil(parcelIndex, "第一步 Parcel（.done）")
        XCTAssertNotNil(scheduleIndex, "第二步 Schedule（.done）")
        XCTAssertNotNil(reviewIndex, "第三步 Review（.current）")
        if let p = parcelIndex, let s = scheduleIndex, let r = reviewIndex {
            XCTAssertLessThan(p, s, "Parcel 在 Schedule 之前")
            XCTAssertLessThan(s, r, "Schedule 在 Review 之前（当前步最右，Step 3 of 3）")
        }
        XCTAssertFalse(lines.contains { $0.contains("AppStepBar(current: 3, total: 3)") },
                       "T778：不再用 AppStepBar 粗胶囊（设计稿是细 thread）")
        // 设计稿只有一张主卡（地址 + .hr + Order details）+ 一张金额卡。
        XCTAssertTrue(lines.contains { $0.contains("private var mainCard: some View") },
                      "主卡：地址 + .hr + Order details 同卡")
        XCTAssertFalse(lines.contains { $0.contains("AppInsetGroupedSection {") },
                       "T778：不再用三段 AppInsetGroupedSection（那是 −109pt 净空的根因）")
        XCTAssertFalse(lines.contains { $0.contains("CardContainer {") },
                       "T760：Review 不用 CardContainer")
        XCTAssertTrue(lines.contains { $0.contains("SendReviewCopy.sectionOrder") }
            && lines.contains { $0.contains("SendReviewCopy.sectionAmount") },
            "卡内小标题：Order details / Recommended amount")
        XCTAssertFalse(lines.contains { $0.contains("SendReviewCopy.sectionAddress") },
                       "T778：设计稿 addr_block 没有 Address 段标题")
        // T772：金额卡按设计稿 T769 review-final：44pt 描边圆钮（`.rb`）+ hero 34/700。
        // T802：页面自造的 AmountStepButton 已下沉为 OnwayUIKit 的 AppIconButton
        // （原生 Button + .buttonStyle(.plain)，不再靠 onTapGesture 绕 G-14）。
        XCTAssertTrue(lines.contains { $0.contains("AppIconButton(") },
            "金额 ± 走 AppIconButton（T802 下沉后的 44pt 描边圆钮）")
        XCTAssertFalse(lines.contains { $0.contains("AmountStepButton") },
            "T802：页面不得再留自造的圆钮组件")
        XCTAssertTrue(lines.contains { $0.contains("AppFont.amountHero") },
            "金额用 AppFont.amountHero（34/700，设计稿 .amt）")
        XCTAssertTrue(lines.contains { $0.contains("send.review.amount.suggested") }
            && lines.contains { $0.contains("send.review.amount.adjust") }
            && lines.contains { $0.contains("send.review.amount.cashNote") },
            "小字走 T731 键 + T732 新增 cashNote 键")
        // T772：无推荐值 → 圆钮压暗 0.4 且 adjustAmount 内部 stepped(nil) 不生效。
        XCTAssertTrue(lines.contains { $0.contains(".opacity(amountRM == nil ? 0.4 : 1)") },
            "无推荐值（nil）→ 步进圆钮压暗")
        XCTAssertTrue(lines.contains { $0.contains("AppKeyValueRow(") },
            "Order details 走既有 AppKeyValueRow（不另写一套 key-value）")
        XCTAssertFalse(lines.contains { $0.contains("AppPriceDock") },
            "旧 priceBlock/AppPriceDock 已从 Review 移除")
        XCTAssertFalse(lines.contains { $0.contains("AppPartyPairRow") },
            "旧双方块不再出现在 Review 三卡版")
    }

    // MARK: §4 文本边界真的写在源码里

    func testReviewTextBoundariesAreEncoded() throws {
        let review = try codeLines(of: reviewPath)
        // 地址（T778 按设计稿 .l1/.l2/.l3c 都是单行省略，区域/联系人是 13pt）
        XCTAssertTrue(review.contains { $0.contains(".lineLimit(1)") },
            "地名/联系人单行省略（设计稿 .l1/.l3c white-space:nowrap）")
        XCTAssertTrue(review.contains { $0.contains(".truncationMode(.tail)") },
            "tail 截断")
        XCTAssertTrue(review.contains { $0.contains(".layoutPriority(1)") },
            "文本列 layoutPriority(1) 不被圆标压缩")
        XCTAssertTrue(review.contains { $0.contains(".fixedSize(horizontal: false, vertical: true)") },
            "地名/区域 fixedSize(horizontal: false, vertical: true)")
        // T778：Order details 行按设计稿 `.dv:not(.noteval){white-space:nowrap;overflow:hidden}`
        // 一律单行省略；只有 Note 有 2 行 clamp + More 展开。
        XCTAssertTrue(review.contains { $0.contains(".lineLimit(isNoteExpanded ? nil : 2)") },
            "Note 2 行 clamp（展开后取消）")
        XCTAssertTrue(review.contains { $0.contains("DetailRow(id: \"note\", label: SendReviewCopy.note, value: noteText,") }
            && review.contains { $0.contains("symbol: AppIcon.Cargo.documents)") },
            "Note 行：文档图标 + 2 行 clamp（T772 More 可点展开）")
        XCTAssertFalse(review.contains { $0.contains("var lineLimit: Int = 3") },
            "T778：DetailRow 不再带 lineLimit 属性（设计稿行距由 .drow padding 4 表达）")

        let kv = try codeLines(of: keyValuePath)
        XCTAssertTrue(kv.contains { $0.contains("LabeledContent {") },
            "AppKeyValueRow 旧路径仍用系统 LabeledContent（无 symbol 的 16 处调用不变）")
        XCTAssertFalse(kv.contains { $0.contains("labelSingleLine") || $0.contains("valueLineLimit") || $0.contains("valueWraps") },
            "T758：三个文本边界参数必须已删（改由 LabeledContent + 调用处 lineLimit 表达）")
        // T758：`fixedSize` 由 LabeledContent 的系统排版承担，不再由组件显式设置；
        // 需要换行的场景由调用处 `.lineLimit(n)` 表达（上一行已断言）。

        XCTAssertTrue(kv.contains { $0.contains(".multilineTextAlignment(.trailing)") },
            "AppKeyValueRow 右值 trailing 右对齐")

        let opts = try codeLines(of: parcelOptionsPath)
        XCTAssertTrue(opts.contains { $0.contains(".monospacedDigit()") },
            "金额/数量步进值 monospacedDigit 防 ± 跳动")
        XCTAssertTrue(opts.contains { $0.contains(".lineLimit(1)") }
            && opts.contains { $0.contains(".minimumScaleFactor(0.6)") },
            "金额位数多时缩小策略：lineLimit(1) + minimumScaleFactor(0.6)，不与圆钮重叠")
    }

    // MARK: 旧代码/旧键不再出现

    func testReviewOldPriceAndSectionCodeRemoved() throws {
        let review = try codeLines(of: reviewPath)
        for token in [
            "priceBlock", "send.review.priceLabel", "send.review.priceNote",
            "send.review.sectionRoute", "send.review.sectionWhen", "send.review.sectionCargo",
            "AppFormRow(", "AppPriceDock(",
        ] {
            XCTAssertFalse(review.contains { $0.contains(token) },
                           "Review 重写后不得再出现旧块/旧键：\(token)")
        }
        XCTAssertTrue(review.contains { $0.contains("SendServiceMode") },
            "Order details 的 Send as 用 T732 新增 SendServiceMode（pooled/charter）")
    }

    func testParcelPageDropsVehicleSelectionAndOldCopy() throws {
        let parcel = try codeLines(of: parcelPath)
        for token in [
            "vehicleClass", "specificModel", "vehicleSection", "vehicleClassChips",
            "selectVehicle", "vehicleReferenceHint", "exceedsVehicleReference", "metreRange",
            "send.parcel.vehicle", "HomeQuickEntries",
        ] {
            XCTAssertFalse(parcel.contains { $0.contains(token) },
                           "Sender 侧车型选择/旧入口已删：\(token)")
        }
        XCTAssertTrue(parcel.contains { $0.contains("send.parcel.caption") },
                      "顶部说明句走 send.parcel.caption")
        XCTAssertTrue(parcel.contains { $0.contains("sectionOrder: [.size, .kind, .weight]") }
            && parcel.contains { $0.contains("kindOrder: [\"documents\", \"parcel\", \"fragile\", \"box\", \"other\"]") },
            "段序 Size→Item type→Weight 与胶囊序按定稿传入（组件默认旧序给 Carry）")
    }

    /// 组件默认值必须仍是旧序（Carry 与旧基线零变化）：默认分支不得改常量旧序。
    func testParcelOptionsDefaultsKeepLegacyOrderForCarry() throws {
        let opts = try codeLines(of: parcelOptionsPath)
        XCTAssertTrue(opts.contains { $0.contains("sectionOrder ?? [.size, .weight, .kind]") },
            "sectionOrder 默认 nil → 旧序 size → weight → kind（Carry 不受影响）")
        XCTAssertTrue(opts.contains { $0.contains("kindOrder ?? Self.kindRaws") },
            "kindOrder 默认 nil → 旧胶囊序 kindRaws")
        XCTAssertTrue(opts.contains { $0.contains("[\"documents\", \"parcel\", \"box\", \"fragile\", \"other\"]") },
            "kindRaws 常量保持旧序不变")
    }
}
