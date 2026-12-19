import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// T869（玻璃重设计 ②b）：容器 / 导航 / 行 / Sheet / StepBar 的**玻璃档**快照。
///
/// 铁律：旧档（`glass: false` / `glass: nil`）的既有基线一张都不改 —— 本文件只拍新档。
/// 舞台统一铺 `AppGlassCanvas`（新玻璃页面的底），这样渐变/描边/内高光才在真实背景上取样；
/// 宽度取 393（设备逻辑宽）减两侧 20pt 页边距，与设计稿一致。
final class T869GlassContainerNavSnapshotTests: XCTestCase {

    private let width: CGFloat = 393

    /// 玻璃舞台：画布底 + 顶部对齐 + 水平 20pt 页边距。
    private func stage<V: View>(_ view: V, height: CGFloat) -> some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: width, height: height)
    }

    // MARK: - CardContainer（玻璃卡 / strong 浮层）

    @MainActor
    private func assertCardGlass(_ level: AppGlassLevel, suffix: String, scheme: ColorScheme) throws {
        let card: some View = CardContainer(glass: level) {
            VStack(alignment: .leading, spacing: 6) {
                Text(level == .glassStrong ? "推荐收益" : "路线已发布")
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                Text(level == .glassStrong ? "RM 20" : "Pavilion KL → Mid Valley")
                    .appGlassType(.t22)
                    .foregroundStyle(AppGlassColor.ink)
                Text(level == .glassStrong ? "线下现金结算 · 建议 RM 20 · 可调整" : "今天 15:00 出发 · 四轮 · 20 kg")
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
            }
        }
        try SnapshotHarness.assert(
            stage(card, height: 150),
            name: suffix,
            size: CGSize(width: width, height: 150),
            scheme: scheme
        )
    }

    @MainActor
    func testCardContainerGlass() throws {
        try assertCardGlass(.glass, suffix: "CardContainer_glass", scheme: .light)
        try assertCardGlass(.glass, suffix: "CardContainer_glass_dark", scheme: .dark)
    }

    @MainActor
    func testCardContainerGlassStrong() throws {
        try assertCardGlass(.glassStrong, suffix: "CardContainer_glassStrong", scheme: .light)
        try assertCardGlass(.glassStrong, suffix: "CardContainer_glassStrong_dark", scheme: .dark)
    }

    // MARK: - AppStepBar（玻璃步骤条）

    @MainActor
    private func assertStepBar(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                VStack(alignment: .leading, spacing: 16) {
                    AppStepBar(current: 1, total: 4, glass: true)
                    AppStepBar(current: 2, total: 4, glass: true)
                    AppStepBar(current: 3, total: 4, glass: true)
                    AppStepBar(current: 4, total: 4, glass: true)
                },
                height: 120
            ),
            name: suffix,
            size: CGSize(width: width, height: 120),
            scheme: scheme
        )
    }

    @MainActor
    func testStepBarGlass() throws {
        try assertStepBar(suffix: "AppStepBar_glass", scheme: .light)
        try assertStepBar(suffix: "AppStepBar_glass_dark", scheme: .dark)
    }

    // MARK: - AppListRow（glyph 玻璃行）

    @MainActor
    private func assertListRow(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                VStack(spacing: 8) {
                    AppListRow(glyph: .saved, title: "已保存路线", showsChevron: true)
                    AppListRow(glyph: .clock, title: "历史订单", showsChevron: true)
                    AppListRow(glyph: .settings, title: "设置", value: "通知", showsChevron: true)
                },
                height: 220
            ),
            name: suffix,
            size: CGSize(width: width, height: 220),
            scheme: scheme
        )
    }

    @MainActor
    func testListRowGlass() throws {
        try assertListRow(suffix: "AppListRow_glass", scheme: .light)
        try assertListRow(suffix: "AppListRow_glass_dark", scheme: .dark)
    }

    // MARK: - AppInsetGroupedSection / Row（玻璃分组）

    @MainActor
    private func assertInsetGrouped(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                AppInsetGroupedSection(glass: true) {
                    AppInsetGroupedRow(isFirst: true, glass: true) {
                        AppListRow(glyph: .saved, title: "已保存路线", showsChevron: true)
                    }
                    AppInsetGroupedRow(glass: true) {
                        AppListRow(glyph: .clock, title: "历史订单", showsChevron: true)
                    }
                },
                height: 210
            ),
            name: suffix,
            size: CGSize(width: width, height: 210),
            scheme: scheme
        )
    }

    @MainActor
    func testInsetGroupedGlass() throws {
        try assertInsetGrouped(suffix: "AppInsetGroupedSection_glass", scheme: .light)
        try assertInsetGrouped(suffix: "AppInsetGroupedSection_glass_dark", scheme: .dark)
    }

    // MARK: - AppKeyValueRow（玻璃键值行）

    @MainActor
    private func assertKeyValue(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                AppGlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        AppKeyValueRow(label: "重量", value: "2 kg", glass: true)
                        AppKeyValueRow(label: "体积", value: "30×20×10 cm", glass: true)
                        AppKeyValueRow(label: "金额", value: "RM 18.00", glass: true)
                    }
                },
                height: 210
            ),
            name: suffix,
            size: CGSize(width: width, height: 210),
            scheme: scheme
        )
    }

    @MainActor
    func testKeyValueRowGlass() throws {
        try assertKeyValue(suffix: "AppKeyValueRow_glass", scheme: .light)
        try assertKeyValue(suffix: "AppKeyValueRow_glass_dark", scheme: .dark)
    }

    // MARK: - AppFormRow（玻璃表单行）

    @MainActor
    private func assertFormRow(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                AppGlassCard {
                    VStack(spacing: 0) {
                        AppFormRow(icon: AppIcon.Field.email, label: "Email", glass: true) {
                            Text("meng@example.com")
                        }
                        AppFormDivider(glass: true)
                        AppFormRow(icon: AppIcon.Field.lock, label: "Password", glass: true) {
                            Text("••••••••")
                        }
                    }
                },
                height: 230
            ),
            name: suffix,
            size: CGSize(width: width, height: 230),
            scheme: scheme
        )
    }

    @MainActor
    func testFormRowGlass() throws {
        try assertFormRow(suffix: "AppFormRow_glass", scheme: .light)
        try assertFormRow(suffix: "AppFormRow_glass_dark", scheme: .dark)
    }

    // MARK: - AppPartyPairRow（玻璃复核同行）

    private let previewSender = PartyBrief(displayName: "Amir Rahman", avatarSymbol: AppIcon.Field.person, ratingText: "4.8", metaText: "四轮 · 中型")
    private let previewCarrier = PartyBrief(displayName: "Siti Aminah", avatarSymbol: AppIcon.Field.person, ratingText: "4.9", metaText: "轿车 · 中型")

    @MainActor
    private func assertPartyPair(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                AppGlassCard {
                    AppPartyPairRow(sender: previewSender, carrier: previewCarrier, glass: true)
                },
                height: 150
            ),
            name: suffix,
            size: CGSize(width: width, height: 150),
            scheme: scheme
        )
    }

    @MainActor
    func testPartyPairRowGlass() throws {
        try assertPartyPair(suffix: "AppPartyPairRow_glass", scheme: .light)
        try assertPartyPair(suffix: "AppPartyPairRow_glass_dark", scheme: .dark)
    }

    // MARK: - SectionHeader（玻璃区块标题）

    @MainActor
    private func assertSectionHeader(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader("路线详情", glass: true)
                    SectionHeader("订单号", trailingText: "MY-2026-0627-1842", glass: true)
                },
                height: 130
            ),
            name: suffix,
            size: CGSize(width: width, height: 130),
            scheme: scheme
        )
    }

    @MainActor
    func testSectionHeaderGlass() throws {
        try assertSectionHeader(suffix: "SectionHeader_glass", scheme: .light)
        try assertSectionHeader(suffix: "SectionHeader_glass_dark", scheme: .dark)
    }

    // MARK: - AppValueRow（玻璃可点值行）

    @MainActor
    private func assertValueRow(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                AppGlassCard {
                    VStack(spacing: 0) {
                        AppValueRow(icon: nil, label: "出发时间", value: "今天 15:00", placeholder: "选择时间", onTap: {}, glass: true)
                        AppFormDivider(glass: true)
                        AppValueRow(icon: nil, label: "返回时间", value: nil, placeholder: "选择时间", onTap: {}, glass: true)
                    }
                },
                height: 200
            ),
            name: suffix,
            size: CGSize(width: width, height: 200),
            scheme: scheme
        )
    }

    @MainActor
    func testValueRowGlass() throws {
        try assertValueRow(suffix: "AppValueRow_glass", scheme: .light)
        try assertValueRow(suffix: "AppValueRow_glass_dark", scheme: .dark)
    }

    // MARK: - AddressInputRow（玻璃地址 tile）

    @MainActor
    private func assertAddressRow(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                VStack(spacing: 10) {
                    AddressInputRow(
                        kind: .pickup, title: "Pavilion Kuala Lumpur", subtitle: "武吉免登，吉隆坡",
                        state: .filled, onTap: {}, glass: true
                    )
                    AddressInputRow(
                        kind: .dropoff, title: "Mid Valley Megamall", subtitle: "Mid Valley City, Kuala Lumpur",
                        state: .filled, onTap: {}, glass: true
                    )
                },
                height: 210
            ),
            name: suffix,
            size: CGSize(width: width, height: 210),
            scheme: scheme
        )
    }

    @MainActor
    func testAddressInputRowGlass() throws {
        try assertAddressRow(suffix: "AddressInputRow_glass", scheme: .light)
        try assertAddressRow(suffix: "AddressInputRow_glass_dark", scheme: .dark)
    }

    // MARK: - AppBackdrop（玻璃画布入口）

    @MainActor
    func testBackdropGlass() throws {
        try SnapshotHarness.assert(
            Color.clear.frame(width: width, height: 200).background(AppBackdrop(glass: true)),
            name: "AppBackdrop_glass",
            size: CGSize(width: width, height: 200),
            allowsBackdropOnly: true
        )
        try SnapshotHarness.assert(
            Color.clear.frame(width: width, height: 200).background(AppBackdrop(glass: true)),
            name: "AppBackdrop_glass_dark",
            size: CGSize(width: width, height: 200),
            scheme: .dark,
            allowsBackdropOnly: true
        )
    }

    // MARK: - AppSheetBody（玻璃抽屉内容体）

    @MainActor
    private func assertSheetBody(suffix: String, scheme: ColorScheme) throws {
        let config = AppSheetConfig(title: "添加备注", detents: [.large], showsCloseButton: true, glass: true)
        try SnapshotHarness.assert(
            AppSheetBody(config: config, onClose: {}) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("让送件的人知道该注意什么。")
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink2)
                    Text("小心轻放 — 内有玻璃")
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassSurface(.soft, radius: AppGlassRadius.field)
                    AppButton("保存备注", style: .primary) {}
                }
            },
            name: suffix,
            size: CGSize(width: width, height: 380),
            scheme: scheme
        )
    }

    @MainActor
    func testSheetBodyGlass() throws {
        try assertSheetBody(suffix: "AppSheetBody_glass", scheme: .light)
        try assertSheetBody(suffix: "AppSheetBody_glass_dark", scheme: .dark)
    }

    // MARK: - AppNoteSheet / AppContactSheet（玻璃弹层内容）

    private var noteCopy: AppNoteSheetCopy {
        AppNoteSheetCopy(
            subtitle: "让送件的人知道该注意什么。",
            fieldLabel: "备注",
            placeholder: "添加备注（可选）",
            tooLongText: "备注太长了（最多 500 字）。",
            saveTitle: "保存备注",
            cancelTitle: "取消"
        )
    }

    private var contactCopy: AppContactSheetCopy {
        AppContactSheetCopy(
            subtitle: "取件时对方会联系你",
            nameLabel: "姓名",
            namePlaceholder: "怎么称呼你",
            phoneLabel: "手机号",
            phonePlaceholder: "+60 12-345 6789",
            saveTitle: "保存"
        )
    }

    @MainActor
    private func assertNoteSheetGlass(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                AppNoteSheet(
                    copy: noteCopy,
                    note: .constant("小心轻放 — 内有玻璃"),
                    onSave: {},
                    onCancel: {},
                    glass: true
                ),
                height: 360
            ),
            name: suffix,
            size: CGSize(width: width, height: 360),
            scheme: scheme
        )
    }

    @MainActor
    func testNoteSheetGlass() throws {
        try assertNoteSheetGlass(suffix: "AppNoteSheet_glass", scheme: .light)
        try assertNoteSheetGlass(suffix: "AppNoteSheet_glass_dark", scheme: .dark)
    }

    @MainActor
    private func assertContactSheetGlass(suffix: String, scheme: ColorScheme) throws {
        try SnapshotHarness.assert(
            stage(
                AppContactSheet(
                    copy: contactCopy,
                    initialName: "Amir Rahman",
                    initialPhone: "+60 12-987 6543",
                    onSave: { _, _ in },
                    glass: true
                ),
                height: 360
            ),
            name: suffix,
            size: CGSize(width: width, height: 360),
            scheme: scheme
        )
    }

    @MainActor
    func testContactSheetGlass() throws {
        try assertContactSheetGlass(suffix: "AppContactSheet_glass", scheme: .light)
        try assertContactSheetGlass(suffix: "AppContactSheet_glass_dark", scheme: .dark)
    }

    // MARK: - AppGlassTabBar（新组件：悬浮胶囊）

    private enum PreviewTab: Hashable { case home, orders, me }

    private var tabs: [AppGlassTab<PreviewTab>] {
        [
            .init(id: .home, glyph: .home, title: "首页"),
            .init(id: .orders, glyph: .orders, title: "订单"),
            .init(id: .me, glyph: .me, title: "我的"),
        ]
    }

    private func tabStage(_ selection: PreviewTab) -> some View {
        ZStack(alignment: .bottom) {
            AppGlassCanvas()
            AppGlassTabBar(items: tabs, selection: .constant(selection))
        }
        .frame(width: width, height: 140)
    }

    @MainActor
    func testGlassTabBarDefault() throws {
        try SnapshotHarness.assert(
            tabStage(.home),
            name: "AppGlassTabBar_default",
            size: CGSize(width: width, height: 140)
        )
    }

    @MainActor
    func testGlassTabBarDark() throws {
        try SnapshotHarness.assert(
            tabStage(.orders),
            name: "AppGlassTabBar_default_dark",
            size: CGSize(width: width, height: 140),
            scheme: .dark
        )
    }

    // MARK: - AppGlassBackButton（新组件：返回圆钮）

    private func backStage() -> some View {
        ZStack {
            AppGlassCanvas()
            AppGlassBackButton(accessibilityLabel: "返回") {}
        }
        .frame(width: 160, height: 120)
    }

    @MainActor
    func testGlassBackButtonDefault() throws {
        try SnapshotHarness.assert(
            backStage(),
            name: "AppGlassBackButton_default",
            size: CGSize(width: 160, height: 120)
        )
    }

    @MainActor
    func testGlassBackButtonDark() throws {
        try SnapshotHarness.assert(
            backStage(),
            name: "AppGlassBackButton_default_dark",
            size: CGSize(width: 160, height: 120),
            scheme: .dark
        )
    }

    // MARK: - AppGlassPageHeader（玻璃页头辅助）

    private func headerStage(step: AppGlassPageStep?) -> some View {
        let subtitle: String
        if let step {
            subtitle = "第 \(step.current) 步，共 \(step.total) 步"
        } else {
            subtitle = "把包裹托给顺路的人"
        }
        return stage(
            AppGlassPageHeader(
                title: "时间",
                subtitle: subtitle,
                step: step,
                backLabel: "返回",
                onBack: {}
            ),
            height: 260
        )
    }

    @MainActor
    func testGlassPageHeaderDefault() throws {
        try SnapshotHarness.assert(
            headerStage(step: AppGlassPageStep(current: 2, total: 4)),
            name: "AppGlassPageHeader_default",
            size: CGSize(width: width, height: 260)
        )
    }

    @MainActor
    func testGlassPageHeaderDark() throws {
        try SnapshotHarness.assert(
            headerStage(step: AppGlassPageStep(current: 2, total: 4)),
            name: "AppGlassPageHeader_default_dark",
            size: CGSize(width: width, height: 260),
            scheme: .dark
        )
    }
}
