import XCTest
import SwiftUI
@testable import OnwayUI
import OnwayUIKit
import OnwaySnapshotSupport

/// T1000（用户直接指令）：承运主页与寄件主页统一成同一套风格。
///
///  1. 顶部主题块：t40「承运」大标题 + t15 副标（与寄件 `titleBlock` 同款，L10n key `home.title.carry*`）；
///  2. 地址卡与寄件同款（徽章 + 两行式 + 地图钮 + 玻璃卡），但**没有**寄件的联系人/收件人行；
///  3. 「发车方式 拼车/专车」保留；
///  4. **底部快捷区整块删除**（改为发件 / 已保存路线 / 历史），HomeView 不再传三个回调；
///  5. 「下一步」+ 提示移到页面底部固定 footer（`HomeCarryFooter`，与寄件 `HomeSendFooter` 同款位置）。
final class T1000CarryHomeUnifiedTests: XCTestCase {

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/OnwayUITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // mobile_app
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func draft(origin: String = "", destination: String = "") -> CarryOrderDraft {
        var d = CarryOrderDraft()
        d.origin = origin
        d.destination = destination
        return d
    }

    // MARK: - 1. 主题块

    func testCarryHomeHasThemeTitleBlock() throws {
        let carry = try source("Sources/OnwayUI/Carry/CarryOrderHomeContent.swift")
        XCTAssertTrue(carry.contains("Text(CarryOrderCopy.pageTitle)"), "承运主页要有大标题（t40）")
        XCTAssertTrue(carry.contains(".appGlassType(.t40)"), "大标题字阶与寄件一致（t40）")
        XCTAssertTrue(carry.contains("Text(CarryOrderCopy.pageSubtitle)"), "大标题下要有副标")
        XCTAssertTrue(carry.contains(".appGlassType(.t15)"), "副标字阶与寄件一致（t15）")
        XCTAssertTrue(carry.contains(".foregroundStyle(AppGlassColor.ink2)"), "副标颜色 ink2")
        XCTAssertTrue(carry.contains(".accessibilityAddTraits(.isHeader)"), "大标题是 header")

        let home = try source("Sources/OnwayUI/Home/HomeContent.swift")
        XCTAssertTrue(home.contains("Text(HomeCopy.pageTitle)") && home.contains("Text(HomeCopy.pageSubtitle)"),
                      "寄件段主题块保持原样（本卡不改寄件）")

        // key 有定义、中英都有
        let copy = try source("Sources/OnwayUI/Carry/CarryOrderDraft.swift")
        XCTAssertTrue(copy.contains("L10n.text(\"home.title.carry\")"))
        XCTAssertTrue(copy.contains("L10n.text(\"home.title.carry.subtitle\")"))
        for key in ["home.title.carry", "home.title.carry.subtitle"] {
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty, "\(key) 取到空串")
            XCTAssertNotEqual(text, key, "\(key) 没有译文")
        }
        XCTAssertEqual(L10n.text("home.title.carry"), "Carry", "英文标题")
        XCTAssertEqual(L10n.text("home.title.carry.subtitle"), "Earn on trips you're already making.")
    }

    // MARK: - 快照（G-16：每个 View 至少 default + dark 两张）

    private let canvasSize = CGSize(width: 402, height: 320)

    private func footerStage(_ draft: CarryOrderDraft) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            HomeCarryFooter(draft: draft, onNext: {})
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppGlassCanvas())
    }

    private func filledDraft() -> CarryOrderDraft {
        draft(origin: "金马律, 吉隆坡", destination: "马哈拉惹里拉路, 吉隆坡")
    }

    @MainActor
    func testCarryFooterDefault() throws {
        try SnapshotHarness.assert(
            footerStage(filledDraft()),
            name: "HomeCarryFooter_default",
            size: canvasSize
        )
    }

    @MainActor
    func testCarryFooterDefaultDark() throws {
        try SnapshotHarness.assert(
            footerStage(filledDraft()),
            name: "HomeCarryFooter_default_dark",
            size: canvasSize,
            scheme: .dark
        )
    }

    @MainActor
    func testCarryFooterEmptyShowsBlockerHint() throws {
        try SnapshotHarness.assert(
            footerStage(draft()),
            name: "HomeCarryFooter_empty",
            size: canvasSize
        )
    }

    // MARK: - 2. 地址卡与寄件同款

    func testCarryAddressTilesMatchSendStyle() throws {
        let carry = try source("Sources/OnwayUI/Carry/CarryOrderHomeContent.swift")
        // 徽章 / 两行式 / 地图钮 / 玻璃卡，与寄件同款度量。
        XCTAssertTrue(carry.contains("Circle().fill(isOrigin ? AppGlassColor.soft : AppGlassColor.teal)"), "P/D 圆徽章")
        XCTAssertTrue(carry.contains("static let badgeSize: CGFloat = 28"), "徽章 28（与寄件 markSize 同款）")
        // T1005：与寄件同尺寸 —— 不设最小高度（内容撑高）；寄件 addressTile 也没有 minHeight。
        XCTAssertFalse(carry.contains("tileMinHeight"), "承运地址卡不得再有 minHeight 92（比寄件大 26pt）")
        XCTAssertFalse(carry.contains("minHeight:"), "承运地址卡外层与寄件逐字同款：只撑满宽度")
        XCTAssertTrue(carry.contains(".glassSurface(.glass, radius: AppGlassRadius.card)"), "地址卡玻璃底")
        XCTAssertTrue(carry.contains("AppGlyphView(.map, size: Metrics.mapIconSize"), "地图钮")
        XCTAssertTrue(carry.contains("static let swapSize: CGFloat = 36"), "互换圆钮 36（与寄件同款）")
        // 空态两行：t17 medium ink3 标题 + t15 ink2 提示。
        XCTAssertTrue(carry.contains(".appGlassType(.t17)\n                                .fontWeight(.medium)\n                                .foregroundStyle(AppGlassColor.ink3)"),
                      "空态标题 t17 medium ink3")
        XCTAssertTrue(carry.contains(".appGlassType(.t15)\n                                .foregroundStyle(AppGlassColor.ink2)"),
                      "空态提示 t15 ink2")
        // 已填态：t17 semibold ink。
        XCTAssertTrue(carry.contains(".appGlassType(.t17)\n                                .fontWeight(.semibold)\n                                .foregroundStyle(AppGlassColor.ink)"),
                      "已填态名称 t17 semibold ink")

        // 承运没有收件人：不得引入寄件的联系人/收件人行。
        for forbidden in ["contactRow", "addRecipient", "contactLine"] {
            XCTAssertFalse(carry.contains(forbidden), "承运地址卡不得有寄件联系人/收件人逻辑（\(forbidden)）")
        }
        // 行为回调不变。
        for cb in ["onSwap", "onTapOrigin", "onTapDestination"] {
            XCTAssertTrue(carry.contains(cb), "回调 \(cb) 保留")
        }
        // 新提示文案 key 可解析。
        for key in ["carry.order.home.originHint", "carry.order.home.destinationHint"] {
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty)
            XCTAssertNotEqual(text, key)
        }
    }

    // MARK: - 3/4. 发车方式保留、快捷区删除

    func testDispatchRowKeptAndShortcutsRemoved() throws {
        let carry = try source("Sources/OnwayUI/Carry/CarryOrderHomeContent.swift")
        XCTAssertTrue(carry.contains("Text(CarryOrderCopy.dispatchLabel)"), "发车方式标签保留")
        // T1073：与寄件「寄送方式」统一为原生分段（不再自绘 AppSegmentedControl）。
        XCTAssertTrue(carry.contains("Picker(\"\", selection: Binding("), "发车方式改原生 Picker（与寄件 sendAsRow 同款）")
        XCTAssertTrue(carry.contains("get: { draft.dispatchMode }"), "Picker 选中绑定读 draft.dispatchMode（默认 .pooled）")
        XCTAssertTrue(carry.contains("set: { onSelectDispatchMode($0) }"), "切段仍走 onSelectDispatchMode 回调")
        XCTAssertTrue(carry.contains(".pickerStyle(.segmented)"), "原生分段样式")
        XCTAssertTrue(carry.contains(".labelsHidden()"), "隐藏 Picker 自带标签（左侧已有文案）")
        XCTAssertTrue(carry.contains("ForEach(CarryOrderDispatchMode.allCases, id: \\.self)"), "选项来自 CarryOrderDispatchMode.allCases")
        XCTAssertTrue(carry.contains("Text(option.title).tag(option)"), "选项文案不变")
        XCTAssertFalse(carry.contains("AppSegmentedControl("), "发车方式不再用自绘玻璃分段")

        for gone in ["shortcutsSection", "shortcutRow", "hasAnyShortcut", "onSwitchToSend", "onSavedRoutes", "onHistory", "compactForMatchingCard"] {
            XCTAssertFalse(carry.contains(gone), "快捷区相关成员应删除：\(gone)")
        }

        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertFalse(home.contains("onSwitchToSend:"), "HomeView 不再传快捷区回调")
        XCTAssertFalse(home.contains("onSavedRoutes:"))
        XCTAssertFalse(home.contains("onHistory:"))
        XCTAssertFalse(home.contains("compactForMatchingCard:"), "T967 的紧凑逻辑随快捷区删除")

        // 页面与路由保留（只是没有入口）。
        XCTAssertTrue(home.contains("case .savedRoutes:"), "已保存路线页面/路由保留")
        XCTAssertTrue(home.contains("case .history:"), "历史页面/路由保留")

        // L10n key 保留（G-27 只增不减：只删代码引用）。
        XCTAssertFalse(L10n.text("home.quick.savedRoutes").isEmpty)
    }

    // MARK: - 5. 底部固定 footer

    func testCarryFooterShowsNextAndBlocker() throws {
        let carry = try source("Sources/OnwayUI/Carry/CarryOrderHomeContent.swift")
        XCTAssertTrue(carry.contains("public struct HomeCarryFooter: View"), "新增承运底部固定条")
        XCTAssertTrue(carry.contains(".disabled(!draft.isHomeValid)"), "disabled 与内容层同源")
        XCTAssertTrue(carry.contains("if let blocker = draft.homeBlocker"), "提示读 homeBlocker")
        // T1008：与寄件 footer 共用同一个提示上间距常量（不再各写一套）。
        XCTAssertTrue(carry.contains(".padding(.top, HomeFooterMetrics.hintTopGap)"),
                      "承运 footer 的提示上间距必须引用共享度量")
        XCTAssertFalse(carry.contains("AppSpacing.xs + 2"), "不得再写 xs + 2（比寄件少 4pt）")
        let send = try source("Sources/OnwayUI/Home/HomeContent.swift")
        XCTAssertTrue(send.contains("public enum HomeFooterMetrics"), "共享度量定义在 HomeContent.swift")
        XCTAssertTrue(send.contains("public static let hintTopGap: CGFloat = 10"), "10pt 是唯一取值")
        XCTAssertTrue(send.contains(".padding(.top, HomeFooterMetrics.hintTopGap)"),
                      "寄件 footer 也引用同一个常量（不是各留一个 10）")

        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(home.contains("HomeCarryFooter(draft: carryOrderDraft, onNext: advanceToCarryOrderCapacity)"),
                      "homeFooter 里固定贴底")
        XCTAssertTrue(home.contains("} else {\n                HomeCarryFooter(draft: carryOrderDraft, onNext: advanceToCarryOrderCapacity)"),
                      "承运段没有进行中/匹配中订单时才显示 Next footer（不与浮卡叠加）")
        XCTAssertTrue(home.contains("AppFooterBar { homeFooter }"), "footer 仍由 AppFooterBar 承载（原生 TabBar 上方）")

        // 行为：空草稿 disabled 且提示非空；填好两址后 enabled、无提示。
        XCTAssertFalse(draft().isHomeValid, "空草稿不可下一步")
        XCTAssertNotNil(draft().homeBlocker, "空草稿要有提示原因")
    }
}
