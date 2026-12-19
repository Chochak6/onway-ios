import XCTest
import SwiftUI
@testable import OnwayUI
@testable import OnwayUIKit
import OnwayDomain
import OnwaySnapshotSupport

/// T832 · Carrier 下单流程的像素基线（新 public 可渲染视图各 default + dark 两张，G-16）。
/// T864：Home / Step1 改玻璃版 → 舞台改铺 `AppGlassCanvas`（与真实页面同底）；
/// 另加 `CarryOrderHomeContent_shortcuts_*`（optional 回调整快捷区）与
/// `CarryOrderStep1Content_walking_*`（步行态：小车型 + 车辆类型小档三选）。
///
/// 快照对象（都可离屏渲染；外壳 `CarryOrderStepNView` 因 body 是 `AppScreen`(ScrollView) 不可拍，
/// 由 G-16 的 is_shell_view 结构性豁免，视觉由本文件的内容层基线 + 真机走查共同看守）：
///   · `CarryOrderHomeContent`  —— 承运主页（发车方式分段 / 下一步在内容流里 / 置灰说明）
///   · `CarryOrderStep1Content` —— Step 1 运力（圆 chip / 胶囊 / 件数 / 虚线备注）
///   · `CarryOrderStep2Content` —— Step 2 时间（出发预约时间：单个日期）
///   · `CarryOrderStep3Content` —— Step 3 核对（Route thread / 地址卡 / 详情卡 / 推荐收益卡）
///   · `CarryMatchingCard`      —— 发布后悬浮卡「正在匹配订单」
///
/// 首录：`UPDATE_SNAPSHOTS=1 swift test --filter CarryOrderFlowSnapshotTests`
final class CarryOrderFlowSnapshotTests: XCTestCase {

    private let width: CGFloat = 402

    // MARK: - 夹具

    private func point(_ latitude: Double, _ longitude: Double) -> GeoPoint {
        GeoPoint(latitude: latitude, longitude: longitude)!
    }

    private func fixedDate(hour: Int) -> Date {
        var c = DateComponents()
        c.year = 2026
        c.month = 12
        c.day = 12
        c.hour = hour
        c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    /// 设计帧 01/02/03 的选中态：中型 / 四轮 / 20 kg、1 件、出发预约 12 月 12 日 15:00、RM 20。
    private func readyDraft() -> CarryOrderDraft {
        CarryOrderDraft(
            origin: "Pavilion Kuala Lumpur",
            originPoint: point(3.1579, 101.7123),
            destination: "Mid Valley Megamall",
            destinationPoint: point(3.1184, 101.6767),
            dispatchMode: .pooled,
            vehicleSize: .medium,
            vehicleType: .fourWheel,
            capacity: .kg20,
            parcelCount: 1,
            note: "",
            timeMode: .exact,
            exact: fixedDate(hour: 15),
            earliest: nil,
            latest: nil,
            restrictions: CarryRestrictionsDraft(selected: [.noLimit]),
            offeredPriceRM: 20
        )
    }

    // MARK: - 舞台

    private func stage<V: View>(_ view: V, scheme: ColorScheme = .light) -> some View {
        view
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
            .environment(\.colorScheme, scheme)
    }

    /// T864：玻璃内容层舞台 —— 与真实页面同底（`AppGlassCanvas`，自带 ignoresSafeArea）。
    private func glassStage<V: View>(_ view: V, scheme: ColorScheme = .light) -> some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()
            view
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.vertical, AppSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .environment(\.colorScheme, scheme)
    }

    /// T864：快捷区三行的回调（T865 由 HomeView 接线；这里传入只为展示/锁样）。
    private func shortcutWiring() -> (() -> Void, () -> Void, () -> Void) { ({}, {}, {}) }

    // MARK: - CarryOrderHomeContent（T864 玻璃版）

    @MainActor
    func testHomeContentDefault() throws {
        try SnapshotHarness.assert(
            glassStage(CarryOrderHomeContent(draft: readyDraft())),
            name: "CarryOrderHomeContent_default",
            size: CGSize(width: width, height: 470)
        )
    }

    @MainActor
    func testHomeContentDark() throws {
        try SnapshotHarness.assert(
            glassStage(CarryOrderHomeContent(draft: readyDraft()), scheme: .dark),
            name: "CarryOrderHomeContent_default_dark",
            size: CGSize(width: width, height: 470),
            scheme: .dark
        )
    }

    /// T864：快捷区（设计页 20）——传 optional 回调才渲染：改为发件 / 已保存路线 / 历史。
    @MainActor
    func testHomeContentShortcutsDefault() throws {
        let callbacks = shortcutWiring()
        try SnapshotHarness.assert(
            glassStage(
                CarryOrderHomeContent(
                    draft: readyDraft(),
                    onSwitchToSend: callbacks.0,
                    onSavedRoutes: callbacks.1,
                    onHistory: callbacks.2
                )
            ),
            name: "CarryOrderHomeContent_shortcuts_default",
            size: CGSize(width: width, height: 620)
        )
    }

    @MainActor
    func testHomeContentShortcutsDark() throws {
        let callbacks = shortcutWiring()
        try SnapshotHarness.assert(
            glassStage(
                CarryOrderHomeContent(
                    draft: readyDraft(),
                    onSwitchToSend: callbacks.0,
                    onSavedRoutes: callbacks.1,
                    onHistory: callbacks.2
                ),
                scheme: .dark
            ),
            name: "CarryOrderHomeContent_shortcuts_default_dark",
            size: CGSize(width: width, height: 620),
            scheme: .dark
        )
    }

    // MARK: - CarryOrderStep1Content（T864 玻璃版：中 · 轿车/四轮 · 20 kg）

    @MainActor
    func testStep1ContentDefault() throws {
        try SnapshotHarness.assert(
            glassStage(
                CarryOrderStep1Content(
                    draft: .constant(readyDraft()),
                    hasAttemptedNext: .constant(false)
                )
            ),
            name: "CarryOrderStep1Content_default",
            size: CGSize(width: width, height: 640)
        )
    }

    @MainActor
    func testStep1ContentDark() throws {
        try SnapshotHarness.assert(
            glassStage(
                CarryOrderStep1Content(
                    draft: .constant(readyDraft()),
                    hasAttemptedNext: .constant(false)
                ),
                scheme: .dark
            ),
            name: "CarryOrderStep1Content_default_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark
        )
    }

    /// T864：步行态（小 · 步行）——顶部「步行」选中 + 车辆类型小档三选（步行/骑行/摩托车）。
    private func walkingDraft() -> CarryOrderDraft {
        var draft = readyDraft()
        draft.vehicleSize = .small
        draft.vehicleType = .walking
        return draft
    }

    @MainActor
    func testStep1ContentWalkingDefault() throws {
        try SnapshotHarness.assert(
            glassStage(
                CarryOrderStep1Content(
                    draft: .constant(walkingDraft()),
                    hasAttemptedNext: .constant(false)
                )
            ),
            name: "CarryOrderStep1Content_walking_default",
            size: CGSize(width: width, height: 640)
        )
    }

    @MainActor
    func testStep1ContentWalkingDark() throws {
        try SnapshotHarness.assert(
            glassStage(
                CarryOrderStep1Content(
                    draft: .constant(walkingDraft()),
                    hasAttemptedNext: .constant(false)
                ),
                scheme: .dark
            ),
            name: "CarryOrderStep1Content_walking_default_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark
        )
    }

    // MARK: - CarryOrderStep1View（T864 玻璃页外壳：Canvas + 页头 + 内容 + 底栏）

    /// 整页**扁平构图**：页头 `AppGlassPageHeader` + `CarryOrderStep1Content` + internal
    /// `CarryOrderStep1Footer`，同一批生产组件；不含 ScrollView 容器。
    ///
    /// 为什么不直接拍 `CarryOrderStep1View`：外壳是 `ZStack { AppGlassCanvas(); ScrollView {…} }`，
    /// `ImageRenderer` 不布局 ScrollView 内容 → 只剩画布 + 底栏（等于没测，见 G-16 注记）。
    private func step1PageComposition(draft: CarryOrderDraft) -> some View {
        ZStack {
            AppGlassCanvas()
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: CarryOrderCopy.step1Title,
                        subtitle: CarryOrderCopy.step1Subtitle,
                        step: AppGlassPageStep(current: 1, total: 4),
                        backLabel: CarryOrderCopy.back,
                        onBack: {}
                    )
                    CarryOrderStep1Content(
                        draft: .constant(draft),
                        hasAttemptedNext: .constant(false)
                    )
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.xs)
                Spacer(minLength: 0)
                CarryOrderStep1Footer(isNextEnabled: draft.isCapacityStepValid, blockerMessage: nil, onNext: {})
            }
        }
    }

    @MainActor
    func testStep1ViewDefault() throws {
        try SnapshotHarness.assert(
            step1PageComposition(draft: readyDraft()),
            name: "CarryOrderStep1View_default",
            size: CGSize(width: 402, height: 874)
        )
    }

    @MainActor
    func testStep1ViewDark() throws {
        try SnapshotHarness.assert(
            step1PageComposition(draft: readyDraft()).environment(\.colorScheme, .dark),
            name: "CarryOrderStep1View_default_dark",
            size: CGSize(width: 402, height: 874),
            scheme: .dark
        )
    }

    // MARK: - CarryOrderStep2Content（.exact 单日期）

    @MainActor
    func testStep2ContentDefault() throws {
        try SnapshotHarness.assert(
            stage(CarryOrderStep2Content(draft: .constant(readyDraft()))),
            name: "CarryOrderStep2Content_default",
            size: CGSize(width: width, height: 320)
        )
    }

    @MainActor
    func testStep2ContentDark() throws {
        try SnapshotHarness.assert(
            stage(CarryOrderStep2Content(draft: .constant(readyDraft())), scheme: .dark),
            name: "CarryOrderStep2Content_default_dark",
            size: CGSize(width: width, height: 320),
            scheme: .dark
        )
    }

    // MARK: - CarryOrderStep3Content

    @MainActor
    func testStep3ContentDefault() throws {
        try SnapshotHarness.assert(
            stage(CarryOrderStep3Content(draft: readyDraft())),
            name: "CarryOrderStep3Content_default",
            size: CGSize(width: width, height: 640)
        )
    }

    @MainActor
    func testStep3ContentDark() throws {
        try SnapshotHarness.assert(
            stage(CarryOrderStep3Content(draft: readyDraft()), scheme: .dark),
            name: "CarryOrderStep3Content_default_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark
        )
    }

    // MARK: - CarryMatchingCard

    private func matchingDraft() -> CarryOrderDraft {
        var draft = readyDraft()
        draft.origin = "Pavilion KL"
        draft.destination = "Mid Valley"
        return draft
    }

    @MainActor
    func testMatchingCardDefault() throws {
        try SnapshotHarness.assert(
            stage(CarryMatchingCard(draft: matchingDraft(), referenceDate: fixedDate(hour: 12))),
            name: "CarryMatchingCard_default",
            size: CGSize(width: width, height: 170)
        )
    }

    @MainActor
    func testMatchingCardDark() throws {
        try SnapshotHarness.assert(
            stage(
                CarryMatchingCard(draft: matchingDraft(), referenceDate: fixedDate(hour: 12)),
                scheme: .dark
            ),
            name: "CarryMatchingCard_default_dark",
            size: CGSize(width: width, height: 170),
            scheme: .dark
        )
    }
}
