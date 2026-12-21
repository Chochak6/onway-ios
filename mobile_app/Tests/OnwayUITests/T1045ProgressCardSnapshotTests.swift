import XCTest
import SwiftUI
import OnwaySnapshotSupport
import OnwayDomain
import OnwayUIKit
@testable import OnwayUI

/// T1045 · 统一「四步四态」悬浮卡（寄件 S1–S4 / 承运 C1–C4 共用组件）。
///
/// 快照：8 状态浅色 + 2 张深色；结构：四步条节点文案与 29 一致、整卡单一按钮、a11y label 含步数、
/// 状态→步骤映射、点击目的地（S1/C1 → 匹配列表，其余 → 详情页）。
final class T1045ProgressCardSnapshotTests: XCTestCase {

    private let width: CGFloat = 362

    private func stage<V: View>(_ view: V, scheme: ColorScheme = .light) -> some View {
        VStack { view }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(AppSpacing.lg)
            .background(AppGlassCanvas())
            .environment(\.colorScheme, scheme)
    }

    private func model(_ id: String) -> HomeProgressCardModel {
        switch id {
        case "sender-s1":
            return HomeProgressCardModel(role: .sender, step: 1, title: HomeProgressCardCopy.matchingTitle,
                                         line1: "Pavilion KL → Mid Valley", line2: "今天 15:00 · 小包裹 · 预算 RM 18",
                                         badge: HomeProgressCardCopy.candidates(3), glyph: .retry)
        case "sender-s2":
            return HomeProgressCardModel(role: .sender, step: 2, title: HomeProgressCardCopy.senderAcceptedTitle,
                                         line1: "GP-2614", line2: "前往 Pavilion KL 取件", glyph: .car)
        case "sender-s3":
            return HomeProgressCardModel(role: .sender, step: 3, title: HomeProgressCardCopy.pickedUpTitle,
                                         line1: "Pavilion KL → Mid Valley", line2: "送往 Mid Valley", glyph: .box)
        case "sender-s4":
            return HomeProgressCardModel(role: .sender, step: 4, title: HomeProgressCardCopy.deliveredTitle,
                                         line1: "Pavilion KL → Mid Valley", line2: HomeProgressCardCopy.senderDeliveredNote,
                                         glyph: .checkCircle)
        case "carrier-s1":
            return HomeProgressCardModel(role: .carrier, step: 1, title: HomeProgressCardCopy.matchingTitle,
                                         line1: "金马律 → 马哈拉惹里拉路", line2: "12月15日 09:00 · 四轮 · 20 kg",
                                         glyph: .retry)
        case "carrier-s2":
            return HomeProgressCardModel(role: .carrier, step: 2, title: L10n.text("carry.progress.status.accepted"),
                                         line1: "REQ-SEED-4 · Siti Aminah", line2: "前往 Pavilion KL 取件", glyph: .car)
        case "carrier-s3":
            return HomeProgressCardModel(role: .carrier, step: 3, title: HomeProgressCardCopy.pickedUpTitle,
                                         line1: "Pavilion KL → Mid Valley Megamall", line2: "送往 Mid Valley Megamall",
                                         glyph: .box)
        default:
            return HomeProgressCardModel(role: .carrier, step: 4, title: HomeProgressCardCopy.deliveredTitle,
                                         line1: "Pavilion KL → Mid Valley Megamall", line2: "向寄件方收取 RM 18.00 现金",
                                         glyph: .checkCircle)
        }
    }

    private let ids = ["sender-s1","sender-s2","sender-s3","sender-s4",
                       "carrier-s1","carrier-s2","carrier-s3","carrier-s4"]

    @MainActor
    func testProgressCardAllStates() throws {
        for id in ids {
            try SnapshotHarness.assert(
                stage(HomeProgressCard(model: model(id)).frame(width: width)),
                name: "HomeProgressCard_\(id.replacingOccurrences(of: "-", with: "_"))",
                size: CGSize(width: width + 32, height: 150)
            )
        }
    }

    @MainActor
    func testProgressCardDark() throws {
        for id in ["sender-s3", "carrier-s2"] {
            try SnapshotHarness.assert(
                stage(HomeProgressCard(model: model(id)).frame(width: width), scheme: .dark),
                name: "HomeProgressCard_\(id.replacingOccurrences(of: "-", with: "_"))_dark",
                size: CGSize(width: width + 32, height: 150),
                scheme: .dark
            )
        }
    }

    @MainActor
    func testStepBarAllSteps() throws {
        for step in 1...4 {
            try SnapshotHarness.assert(
                stage(HomeProgressStepBar(current: step).padding(.horizontal, 16)),
                name: "HomeProgressStepBar_step\(step)",
                size: CGSize(width: width + 32, height: 60)
            )
        }
        try SnapshotHarness.assert(
            stage(HomeProgressStepBar(current: 3).padding(.horizontal, 16), scheme: .dark),
            name: "HomeProgressStepBar_step3_dark",
            size: CGSize(width: width + 32, height: 60),
            scheme: .dark
        )
    }

    // MARK: - 结构 / 语义

    func testStepMappingFollowsOrderStatus() {
        XCTAssertEqual(HomeProgressCardModel.step(for: .pending), 1)
        XCTAssertEqual(HomeProgressCardModel.step(for: .accepted), 2)
        XCTAssertEqual(HomeProgressCardModel.step(for: .pickedUp), 3)
        XCTAssertEqual(HomeProgressCardModel.step(for: .inTransit), 3, "inTransit 与 pickedUp 同一节点（设计 29）")
        XCTAssertEqual(HomeProgressCardModel.step(for: .delivered), 4)
    }

    func testStepsMatchProgressPage() {
        // 与 29 同文案：已发布 / 已接单 / 已取件 / 已送达
        let steps = HomeProgressCardCopy.steps
        XCTAssertEqual(steps.count, 4)
        XCTAssertEqual(steps[0], L10n.text("progress.step.published"))
        XCTAssertEqual(steps[1], L10n.text("carry.progress.status.accepted"))
        XCTAssertEqual(steps[2], L10n.text("carry.progress.status.pickedUp"))
        XCTAssertEqual(steps[3], L10n.text("carry.progress.status.delivered"))
        // 测试进程是英文环境（L10n 按 en 解析）；中文值在 zh-Hans 分片里，由 gate 的 G-25/G-27 看守。
        XCTAssertEqual(steps[0], "Published")
    }

    func testAllCopyKeysResolve() {
        for key in HomeProgressCardCopy.allKeys {
            let text = L10n.text(key)
            XCTAssertFalse(text.isEmpty, "\(key) 空串")
            XCTAssertNotEqual(text, key, "\(key) 未解析")
        }
        XCTAssertTrue(HomeProgressCardCopy.candidates(3).contains("3"))
        XCTAssertTrue(HomeProgressCardCopy.stepLabel("已取件", step: 3).contains("3"))
    }

    func testCardIsSingleButtonWithStepAccessibilityLabel() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/OnwayUI/Home/HomeProgressCard.swift"),
                                encoding: .utf8)
        XCTAssertTrue(source.contains("AppPlainButton(action: onTap)"), "整卡单一可点区域")
        XCTAssertTrue(source.contains(".accessibilityElement(children: .combine)"))
        // T800 口径：isButton 角色由原生 Button 自动提供，不手写 trait。
        XCTAssertFalse(source.contains(".accessibilityAddTraits(.isButton)"))
        XCTAssertTrue(source.contains("HomeProgressCardCopy.stepLabel(model.title, step: model.step)"),
                      "label 含当前状态 + 第 X 步共 4 步")
        for gone in ["DragGesture", "onTapGesture", "repeatForever", "isCollapsed"] {
            XCTAssertFalse(source.contains(gone), "不得再有拖拽/折叠/呼吸（\(gone)）")
        }
        XCTAssertTrue(source.contains(".glassSurface(.glassStrong, radius: AppGlassRadius.card)"))
        XCTAssertTrue(source.contains("static let iconTile: CGFloat = 40"))
    }

    func testHomeViewClickDestinations() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let home = try String(contentsOf: root.appendingPathComponent("Sources/OnwayUI/Home/HomeView.swift"),
                              encoding: .utf8)
        // 寄件：pending → 匹配列表，其余 → 订单详情
        XCTAssertTrue(home.contains("if activeSenderStatus == .pending {\n            path.append(.matches)"),
                      "寄件匹配中 → MatchesView")
        XCTAssertTrue(home.contains("path.append(.orderDetail(id))"), "寄件其余状态 → OrderDetailView")
        // 承运：C1 → 27；C2–C4 → 29
        XCTAssertTrue(home.contains("onTap: { path.append(.carryAvailable) }"), "承运匹配中 → 27")
        XCTAssertTrue(home.contains("onTap: { path.append(.carryOrderProgress(carryActiveOrderId)) }"),
                      "承运进行中 → 29")
        // 旧的自绘可展开卡与旧匹配卡已不在
        XCTAssertFalse(home.contains("inProgressCard"), "旧寄件浮卡删除")
        // 旧卡只剩注释里的历史说明，不得再有可执行的引用（构造/类型）。
        XCTAssertFalse(home.contains("CarryMatchingCard(draft:"), "旧承运匹配卡退役（无构造）")
        XCTAssertFalse(home.contains("CarryMatchingCard(") && home.contains("struct CarryMatchingCard"),
                       "旧卡类型已删除")
        // footer 互斥：每段最多一张卡
        XCTAssertTrue(home.contains("if segmentState == .send {"), "按分段互斥")
    }
}
