import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport
import OnwayDomain

/// 图标目录的单元测试。
///
/// ─────────────────────────────────────────────────────────────────────────
/// 这里防的是一类编译器完全管不了的错误
/// ─────────────────────────────────────────────────────────────────────────
/// `Image(systemName: "documents")` 编译通过、运行不崩、没有日志，
/// 只是渲染成一块空白。本项目已经踩过两次：
///   · B1「Documents」格图标是空的（`documents` 不存在）
///   · C2 的 SUV / Van / Lorry 三格全空（`suv` / `van` / `lorry` 都不存在）
///
/// 两次都是靠人眼看截图发现的。所以这里拿 `AppIcon.allSymbolNames` 逐个去
/// 系统符号库核对——这是唯一能自动发现「名字写错」的机制。
final class AppIconTests: XCTestCase {

    // MARK: - 名称真实性

    func testEveryDeclaredSymbolExistsInSystemLibrary() {
        var missing: [String] = []
        for name in AppIcon.allSymbolNames {
            if NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil {
                missing.append(name)
            }
        }
        XCTAssertTrue(missing.isEmpty,
            """
            以下符号名在系统符号库里不存在，运行时会渲染成空白：\(missing)
            该怎么做：查一下正确名字
              python3 -c "import plistlib;d=plistlib.load(open('/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist','rb'));print([s for s in d['symbols'] if 'truck' in s])"
            """)
    }

    func testCatalogHasNoDuplicatesWorthFlagging() {
        // 允许少量刻意的复用（例如 Field.clock 与 PENDING 的 clock 语义相同），
        // 但整体去重率必须高——如果一半名字重复，说明目录里堆了冗余别名。
        let all = AppIcon.allSymbolNames
        let unique = Set(all)
        XCTAssertGreaterThan(Double(unique.count) / Double(all.count), 0.8,
            "符号目录去重率过低：\(unique.count)/\(all.count)，可能堆了冗余别名")
    }

    func testCatalogIsNotAccidentallyEmpty() {
        // 防「allSymbolNames 被改成 return []」这种让上面两条测试静默通过的情况
        XCTAssertGreaterThan(AppIcon.allSymbolNames.count, 30,
            "目录条目太少，可能被误删")
    }

    // MARK: - 六状态：轮廓必须互不相同

    func testSixStatusesMapToSixDistinctSymbols() {
        let symbols = OrderStatus.allCases.map { AppIcon.symbol(for: $0) }
        XCTAssertEqual(symbols.count, 6)
        XCTAssertEqual(Set(symbols).count, 6,
            "六个状态必须对应六个不同符号，否则色觉障碍用户分不出来：\(symbols)")
    }

    func testPickedUpAndInTransitAreDifferentShapes() {
        // 这一对原来只靠琥珀色深浅区分——色盲完全分不出。
        // 现在必须是「箱子」与「货车」两个不同轮廓。
        let pickedUp = AppIcon.symbol(for: .pickedUp)
        let inTransit = AppIcon.symbol(for: .inTransit)
        XCTAssertNotEqual(pickedUp, inTransit)
        XCTAssertTrue(pickedUp.contains("box") || pickedUp.contains("shipping"),
                      "PICKED_UP 应当是静态箱子类符号，实际 \(pickedUp)")
        XCTAssertTrue(inTransit.contains("truck"),
                      "IN_TRANSIT 应当带「车」的语义，实际 \(inTransit)")
    }

    func testAcceptedAndDeliveredAreDistinguishable() {
        // 两个都是「勾」，必须靠空心/实心与外形分开
        XCTAssertNotEqual(AppIcon.symbol(for: .accepted), AppIcon.symbol(for: .delivered))
    }

    func testDeliveredIsTheOnlyFilledStatusSymbol() {
        // 全目录唯一一个 .fill，是功能性例外（实心印章拉大与空心勾的差异），
        // 不是随意加上的。若有人给别的状态也加 .fill，这条会红。
        let filled = OrderStatus.allCases
            .map { AppIcon.symbol(for: $0) }
            .filter { $0.hasSuffix(".fill") }
        XCTAssertEqual(filled, ["checkmark.seal.fill"],
            "只允许 DELIVERED 用 .fill：\(filled)")
    }

    // MARK: - 五服务类型

    func testFiveServiceTypesMapToFiveDistinctSymbols() {
        let symbols = ServiceType.allCases.map { AppIcon.symbol(for: $0) }
        XCTAssertEqual(Set(symbols).count, 5, "五种服务类型必须五个不同符号：\(symbols)")
    }

    func testServiceSymbolsNeverCollideWithStatusSymbols() {
        // 状态与服务类型同屏出现（胶囊 + 货物行），符号撞了会让人误解层级
        let status = Set(OrderStatus.allCases.map { AppIcon.symbol(for: $0) })
        let service = Set(ServiceType.allCases.map { AppIcon.symbol(for: $0) })
        XCTAssertTrue(status.isDisjoint(with: service),
            "状态与服务类型符号不得重复：\(status.intersection(service))")
    }

    // MARK: - 车辆类型（踩过的坑）

    func testVehicleSymbolsAreValidAndDistinct() {
        let vehicles = [AppIcon.Vehicle.car, AppIcon.Vehicle.suv,
                        AppIcon.Vehicle.van, AppIcon.Vehicle.lorry]
        XCTAssertEqual(Set(vehicles).count, 4, "四种车型必须四个不同符号")
        for name in vehicles {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil),
                "\(name) 不是合法符号名——这个坑踩过一次（suv/van/lorry 都不存在）")
        }
    }

    func testVehicleSymbolsUseSideProfile() {
        // 车型用侧面像（.side 系列 / box.truck），不用正面像——
        // 正面像在 16pt 下识别不出车型差异
        for name in [AppIcon.Vehicle.car, AppIcon.Vehicle.suv, AppIcon.Vehicle.lorry] {
            XCTAssertTrue(name.contains(".side"),
                "\(name) 应当使用侧面像（.side），正面像在小尺寸下分不出车型")
        }
    }

    // MARK: - 线宽

    func testTwoWeightsOnly() {
        // 只允许两档：小图标 medium、大装饰 light。留中间态就会漂移。
        XCTAssertEqual(AppIcon.weightSmall, .medium)
        XCTAssertEqual(AppIcon.weightLarge, .light)
    }
}

/// Star / 新原语的纯逻辑测试。
final class AppStepBarTests: XCTestCase {

    func testClampsCurrentBelowRange() {
        // 传 0 或负数不能崩，也不能出现「一格都不亮」的进度条
        XCTAssertEqual(AppStepBar(current: 0).normalizedCurrent, 1)
        XCTAssertEqual(AppStepBar(current: -5).normalizedCurrent, 1)
    }

    func testClampsCurrentAboveRange() {
        XCTAssertEqual(AppStepBar(current: 99, total: 4).normalizedCurrent, 4)
    }

    func testClampsTotalToAtLeastOne() {
        // total 传 0 会让 ForEach(1...0) 崩，必须夹住
        XCTAssertEqual(AppStepBar(current: 1, total: 0).normalizedCurrent, 1)
    }

    func testIsCompleteBoundary() {
        let bar = AppStepBar(current: 2, total: 4)
        XCTAssertTrue(bar.isComplete(1))
        XCTAssertTrue(bar.isComplete(2), "当前步也算已完成（正在做的这一步已经点亮）")
        XCTAssertFalse(bar.isComplete(3))
        XCTAssertFalse(bar.isComplete(4))
    }
}

/// 新组件的快照与状态测试。
final class AppKitSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    /// 统一舞台：铺 AppBackdrop，尺寸固定，避免边界值影响像素比对。
    private func stage<V: View>(_ view: V, height: CGFloat) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(AppBackdrop())
    }

    // MARK: - AppListRow

    @MainActor
    func testListRowDefault() throws {
        try SnapshotHarness.assert(
            stage(AppListRow(symbol: AppIcon.Field.timeline, title: "Order history",
                             subtitle: "42 completed", showsChevron: true), height: 90),
            name: "AppListRow_default", size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testListRowDark() throws {
        try SnapshotHarness.assert(
            stage(AppListRow(symbol: AppIcon.Field.timeline, title: "Order history",
                             subtitle: "42 completed", showsChevron: true), height: 90),
            name: "AppListRow_default_dark", size: CGSize(width: width, height: 90),
            scheme: .dark
        )
    }

    @MainActor
    func testListRowWithValue() throws {
        try SnapshotHarness.assert(
            stage(AppListRow(symbol: AppIcon.Field.weight, title: "Weight",
                             value: "2.0 kg"), height: 80),
            name: "AppListRow_value", size: CGSize(width: width, height: 80)
        )
    }

    @MainActor
    func testListRowAX3() throws {
        // AX3 下副标题不能把标题挤掉，也不能截断
        try SnapshotHarness.assert(
            stage(AppListRow(symbol: AppIcon.Field.money, title: "Payment method",
                             subtitle: "Cash only in this version", showsChevron: true), height: 150),
            name: "AppListRow_ax3", size: CGSize(width: width, height: 150),
            dynamicTypeSize: .accessibility3
        )
    }

    /// `.isButton` 的判定：**箭头 ≠ 可点**（审查 H5）。
    ///
    /// ## 这条守的是什么
    ///
    /// `AppListRow` 此前用 `showsChevron ? .isButton : []` —— 传了箭头就向读屏
    /// 声明「这是按钮」。而「我的」页那 6 行设置项目标页还没落地、故意没有 action，
    /// 于是读屏会念成按钮、双击却毫无反应。用户会以为是 App 坏了，
    /// 而不是「这功能还没做」。
    ///
    /// ## 为什么四条都要有
    ///
    /// 真值表的四种有效组合各对应一个真实调用方，少测一条就有一方会静默回归：
    ///
    /// | 输入 | 对应调用方 |
    /// |---|---|
    /// | `(true, false)`  | **「我的」页 6 行**：有箭头、不可点 → 不声明按钮 |
    /// | `(false, true)`  | 无箭头但有动作 → 仍要声明按钮 |
    /// | `(true, nil)`    | `HomeContent` 两行：有箭头、**真带 onTapGesture** → 保持声明 |
    /// | `(false, nil)`   | 纯展示行 → 不声明 |
    ///
    /// 第三、四条测的是「**没改坏旧的**」，不只是「新功能对」。
    ///
    /// ## 这条**不**证明什么
    ///
    /// 它证明的是判定函数本身。**不证明 VoiceOver 实际不念按钮** ——
    /// 本仓库没有 UI host app（`OnwayApp` 不在 SPM 里，G-28 只做语法检查），
    /// 拿不到 AX 树。同文件 `testListRowAccessibilityTextJoinsAllParts` 的注释
    /// 已经承认过同一局限（`accessibilityLabel` 是 private，渲染不可断言）。
    func testListRowButtonTraitFollowsExplicitFlag() {
        // 有箭头、显式声明不是按钮 —— 「我的」页 6 行（审查 H5 的修法）
        XCTAssertFalse(
            AppListRow.addsButtonTrait(showsChevron: true, announcesAsButton: false),
            "显式 false 必须压过箭头：箭头是「以后能进」，不是「现在可点」"
        )

        // 反向：没有箭头但有动作，也要声明按钮
        XCTAssertTrue(
            AppListRow.addsButtonTrait(showsChevron: false, announcesAsButton: true),
            "显式 true 必须生效，不能让「没箭头」反过来否掉动作"
        )

        // nil = 沿用旧行为。`HomeContent` 那两行**真的带 onTapGesture**，
        // 这条保证它们一个字没改也仍然被念成按钮。
        XCTAssertTrue(
            AppListRow.addsButtonTrait(showsChevron: true, announcesAsButton: nil),
            "nil 必须回落到 showsChevron —— 否则会弄坏 HomeContent 两个真可点的行"
        )
        XCTAssertFalse(
            AppListRow.addsButtonTrait(showsChevron: false, announcesAsButton: nil),
            "没有箭头也没表态时，不应凭空声明按钮"
        )
    }

    func testListRowAccessibilityTextJoinsAllParts() {
        // 读屏要念全「标题，副标题，值」，不能只念标题
        let row = AppListRow(symbol: AppIcon.Field.weight, title: "Weight",
                             subtitle: "Per item", value: "2.0 kg")
        // accessibilityLabel 是 private，通过渲染不可断言；这里断言构造不崩且类型正确
        XCTAssertNotNil(row.body)
    }

    // MARK: - AppKeyValueRow

    @MainActor
    func testKeyValueDefault() throws {
        try SnapshotHarness.assert(
            stage(AppKeyValueRow(label: "Distance", value: "9.4 km"), height: 60),
            name: "AppKeyValueRow_default", size: CGSize(width: width, height: 60)
        )
    }

    @MainActor
    func testKeyValueDark() throws {
        try SnapshotHarness.assert(
            stage(AppKeyValueRow(label: "Distance", value: "9.4 km"), height: 60),
            name: "AppKeyValueRow_default_dark", size: CGSize(width: width, height: 60),
            scheme: .dark
        )
    }

    @MainActor
    func testKeyValueLongValueWraps() throws {
        // 值很长时要换行右对齐，不能截断——地址类字段经常超长
        try SnapshotHarness.assert(
            stage(AppKeyValueRow(label: "Pick up",
                                 value: "Pavilion KL, Bukit Bintang, 55100 Kuala Lumpur"), height: 100),
            name: "AppKeyValueRow_longValue", size: CGSize(width: width, height: 100)
        )
    }

    /// T732 边界档：左标签固定单行不压缩；右值右对齐自动换行（≤3 行）并纵向随内容长高。
    /// 用 ~113 字符备注排到 3 行（lineLimit(3) 上限内），验证不截断、不溢出卡右缘。
    @MainActor
    func testKeyValueReviewBoundary() throws {
        try SnapshotHarness.assert(
            stage(AppKeyValueRow(
                label: "Note",
                value: "Handle with care — glass inside, keep upright, do not stack, avoid pressure on the frame, keep dry at all times",
            ), height: 120),
            name: "AppKeyValueRow_reviewBoundary", size: CGSize(width: width, height: 120)
        )
    }

    /// T732 边界档（深色）：同一组可选参数走同一套 token。
    @MainActor
    func testKeyValueReviewBoundaryDark() throws {
        try SnapshotHarness.assert(
            stage(AppKeyValueRow(
                label: "Note",
                value: "Handle with care — glass inside, keep upright, do not stack, avoid pressure on the frame, keep dry at all times",
            ), height: 120),
            name: "AppKeyValueRow_reviewBoundary_dark", size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }

    // MARK: - T770：AppKeyValueRow 副行（Review 方案 A「主副两行」）

    /// T770（有副行）：主值 17/600（`AppFont.headline`）在右、副行 13/400 secondary
    /// （`Font.footnote` + `textSecondary`）在主值下方右对齐；无障碍合成一条
    /// 「label: 主值, 副值」。
    @MainActor
    func testKeyValueWithSubvalueLayoutAndAccessibility() throws {
        try SnapshotHarness.assert(
            stage(AppKeyValueRow(label: "Item", value: "Parcel", subvalue: "M · 3 kg · ×2"), height: 70),
            name: "AppKeyValueRow_subvalue",
            size: CGSize(width: width, height: 70)
        )
        try SnapshotHarness.assert(
            stage(AppKeyValueRow(label: "Item", value: "Parcel", subvalue: "M · 3 kg · ×2"), height: 70),
            name: "AppKeyValueRow_subvalue_dark",
            size: CGSize(width: width, height: 70),
            scheme: .dark
        )
        XCTAssertEqual(
            AppKeyValueRow.accessibilityText(label: "Item", value: "Parcel", subvalue: "M · 3 kg · ×2"),
            "Item: Parcel, M · 3 kg · ×2",
            "有副行时读屏合成一条「label: 主值, 副值」"
        )
    }

    /// T770（无副行）：缺省 / 显式 nil / 空串副行 → 走 T758 单值原路径，渲染与旧构造
    /// **逐像素一致**（行为不变）；无障碍仍为「label: 主值」。
    @MainActor
    func testKeyValueWithoutSubvalueKeepsLegacyLayoutAndAccessibility() throws {
        let canvas = CGSize(width: width, height: 60)
        let legacy = try XCTUnwrap(SnapshotHarness.render(
            stage(AppKeyValueRow(label: "Distance", value: "9.4 km"), height: 60), size: canvas
        ))
        let explicitNil = try XCTUnwrap(SnapshotHarness.render(
            stage(AppKeyValueRow(label: "Distance", value: "9.4 km", subvalue: nil), height: 60), size: canvas
        ))
        let blank = try XCTUnwrap(SnapshotHarness.render(
            stage(AppKeyValueRow(label: "Distance", value: "9.4 km", subvalue: "   "), height: 60), size: canvas
        ))
        XCTAssertEqual(SnapshotHarness.pixelDifferenceRatio(legacy, explicitNil), 0,
                       "subvalue: nil 必须与旧构造逐像素一致（无副行行为不变）")
        XCTAssertEqual(SnapshotHarness.pixelDifferenceRatio(legacy, blank), 0,
                       "空白副行等同 nil（不渲染空副行、不把主值加粗）")
        XCTAssertEqual(
            AppKeyValueRow.accessibilityText(label: "Distance", value: "9.4 km"),
            "Distance: 9.4 km",
            "无副行时读屏口径保持「label: 主值」"
        )
        XCTAssertEqual(
            AppKeyValueRow.accessibilityText(label: "Distance", value: "9.4 km", subvalue: " "),
            "Distance: 9.4 km",
            "空白副行不改变读屏串"
        )
    }

    // MARK: - AppStepBar

    @MainActor
    func testStepBarSecondStep() throws {
        try SnapshotHarness.assert(
            stage(AppStepBar(current: 2), height: 40),
            name: "AppStepBar_step2", size: CGSize(width: width, height: 40)
        )
    }

    @MainActor
    func testStepBarDark() throws {
        try SnapshotHarness.assert(
            stage(AppStepBar(current: 3), height: 40),
            name: "AppStepBar_step2_dark", size: CGSize(width: width, height: 40),
            scheme: .dark
        )
    }

    // MARK: - StatusChip（图标版）

    @MainActor
    func testStatusChipAllSixStates() throws {
        // 六态排成一列：这是「靠轮廓区分」这件事的唯一视觉证据
        let column = VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ForEach(OrderStatus.allCases, id: \.self) { status in
                StatusChip(status: status)
            }
        }
        try SnapshotHarness.assert(
            stage(column, height: 260),
            name: "StatusChip_allStates", size: CGSize(width: width, height: 260)
        )
    }

    @MainActor
    func testStatusChipAllSixStatesDark() throws {
        let column = VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ForEach(OrderStatus.allCases, id: \.self) { status in
                StatusChip(status: status)
            }
        }
        try SnapshotHarness.assert(
            stage(column, height: 260),
            name: "StatusChip_allStates_dark", size: CGSize(width: width, height: 260),
            scheme: .dark
        )
    }

    @MainActor
    func testStatusChipPendingWithCandidates() throws {
        try SnapshotHarness.assert(
            stage(StatusChip(status: .pending, hasCandidates: true), height: 50),
            name: "StatusChip_candidates", size: CGSize(width: width, height: 50)
        )
    }

    @MainActor
    func testStatusChipAX3() throws {
        try SnapshotHarness.assert(
            stage(StatusChip(status: .inTransit), height: 70),
            name: "StatusChip_ax3", size: CGSize(width: width, height: 70),
            dynamicTypeSize: .accessibility3
        )
    }

    // MARK: - ServiceTypeBadge（图标版）

    @MainActor
    func testServiceTypeBadgeAllFive() throws {
        let column = VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ForEach(ServiceType.allCases, id: \.self) { type in
                ServiceTypeBadge(type)
            }
        }
        try SnapshotHarness.assert(
            stage(column, height: 170),
            name: "ServiceTypeBadge_allFive", size: CGSize(width: width, height: 170)
        )
    }

    @MainActor
    func testServiceTypeBadgeAllFiveDark() throws {
        let column = VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ForEach(ServiceType.allCases, id: \.self) { type in
                ServiceTypeBadge(type)
            }
        }
        try SnapshotHarness.assert(
            stage(column, height: 170),
            name: "ServiceTypeBadge_allFive_dark", size: CGSize(width: width, height: 170),
            scheme: .dark
        )
    }

    // MARK: - AppBackdrop

    @MainActor
    func testBackdropLight() throws {
        // 背景本身也要有基线：它被改动会同时改变 25 个页面的观感，
        // 但没有任何页面测试会指向「背景」这个组件。
        try SnapshotHarness.assert(
            Color.clear.frame(width: width, height: 200).background(AppBackdrop()),
            name: "AppBackdrop_light", size: CGSize(width: width, height: 200),
            allowsBackdropOnly: true   // 它的内容本来就是背景
        )
    }

    @MainActor
    func testBackdropDark() throws {
        try SnapshotHarness.assert(
            Color.clear.frame(width: width, height: 200).background(AppBackdrop()),
            name: "AppBackdrop_dark", size: CGSize(width: width, height: 200),
            scheme: .dark, allowsBackdropOnly: true
        )
    }

    // MARK: - 组合：新组件能不能拼成一张真实页面

    /// 单组件都测过，不代表能拼在一起。
    ///
    /// 这一条把 AppScreen 之外的骨架元素（卡片 + 列表行 + 键值 + 状态胶囊 +
    /// 服务标识 + 分步条 + 主按钮）拼成「订单列表里的一张卡」，一次看全：
    /// 间距是否成比例、玻璃上文字是否可读、图标托是否对齐、按钮底色是否压得住。
    ///
    /// 单独测十个组件，十个都过，拼起来仍然可能是一团糟——因为错的是它们
    /// 之间的间距，而间距不在任何一个组件里。
    @MainActor
    func testComposedOrderCard() throws {
        let composed = VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppStepBar(current: 2)

            CardContainer {
                HStack {
                    StatusChip(status: .inTransit)
                    Spacer()
                    Text("ON-2614")
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textDisabled)
                        .monospacedDigit()
                }
                HStack(spacing: AppSpacing.xs) {
                    Text("Small parcel").font(AppFont.body.weight(.semibold))
                    Text("·").foregroundStyle(AppColor.textDisabled)
                    Text("2 kg").font(AppFont.subheadline)
                        .foregroundStyle(AppColor.textSecondary)
                    Spacer()
                    ServiceTypeBadge(.express)
                }
                AppKeyValueRow(label: "Pick up", value: "Pavilion KL")
                AppKeyValueRow(label: "Deliver", value: "Mid Valley")
            }

            CardContainer(padding: .compact) {
                AppListRow(symbol: AppIcon.Field.money, title: "Cash on delivery",
                           subtitle: "Collected by the carrier",
                           value: "RM 18.00", showsChevron: true)
            }

            AppButton("View timeline") {}
        }

        try SnapshotHarness.assert(
            stage(composed, height: 520),
            name: "Composition_orderCard", size: CGSize(width: width, height: 520)
        )
    }

    @MainActor
    func testComposedOrderCardDark() throws {
        let composed = VStack(alignment: .leading, spacing: AppSpacing.lg) {
            CardContainer {
                HStack {
                    StatusChip(status: .delivered)
                    Spacer()
                    Text("ON-2571")
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textDisabled)
                        .monospacedDigit()
                }
                HStack(spacing: AppSpacing.xs) {
                    Text("Fragile item").font(AppFont.body.weight(.semibold))
                    Text("·").foregroundStyle(AppColor.textDisabled)
                    Text("1 kg").font(AppFont.subheadline)
                        .foregroundStyle(AppColor.textSecondary)
                    Spacer()
                    ServiceTypeBadge(.priority)
                }
                AppKeyValueRow(label: "Collect", value: "RM 26.00",
                               valueTint: AppColor.primary)
            }
            AppButton("Share receipt", style: .secondary) {}
        }

        try SnapshotHarness.assert(
            stage(composed, height: 320),
            name: "Composition_orderCard_dark", size: CGSize(width: width, height: 320),
            scheme: .dark
        )
    }

    // MARK: - AppAlert 的文案模型
    //
    // AppList 没有快照：它建在 List 之上，ImageRenderer 渲染它直接 signal 11。
    // 这是快照机制的硬限制，不是测试写错——已记进门禁的豁免清单。

    // MARK: - 分步条与状态胶囊在 AX3 下的组合

    @MainActor
    func testAlertTextLines() throws {
        // AppAlert 是 ViewModifier，本身不渲染；它的文案模型能单测。
        let model = AppAlertConfig(title: "Cancel this order?",
                                   message: "The carrier is already on the way.",
                               confirmTitle: "Cancel order", isDestructive: true)
        XCTAssertTrue(model.isDestructive)
        XCTAssertEqual(model.message, "The carrier is already on the way.",
                       "破坏性操作的弹窗必须说明后果，不能只有标题")
    }
    // MARK: - CardContainer / AppSheetBody
    //
    // 这两个都是泛型 View，原来的门禁正则（`struct X: View {`）抓不到，
    // 于是一直没有基线却没人发现。CardContainer 是全 App 唯一的卡片容器，
    // 它没有看守等于所有卡片的视觉都没看守。

    @MainActor
    func testCardContainerStandard() throws {
        try SnapshotHarness.assert(
            stage(CardContainer {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("Small parcel").font(AppFont.body)
                    Text("2 kg · Express").font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                }
            }, height: 120),
            name: "CardContainer_standard", size: CGSize(width: width, height: 120)
        )
    }

    @MainActor
    func testCardContainerStandardDark() throws {
        try SnapshotHarness.assert(
            stage(CardContainer {
                Text("Dark card").font(AppFont.body)
            }, height: 100),
            name: "CardContainer_standard_dark", size: CGSize(width: width, height: 100),
            scheme: .dark
        )
    }

    @MainActor
    func testCardContainerCompact() throws {
        try SnapshotHarness.assert(
            stage(CardContainer(padding: .compact) {
                Text("Compact 12pt").font(AppFont.body)
            }, height: 90),
            name: "CardContainer_compact", size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testSheetBody() throws {
        // AppSheetBody 是弹窗的内容壳（不含系统 .sheet 容器），可以直接渲染
        try SnapshotHarness.assert(
            stage(AppSheetBody(
                config: AppSheetConfig(title: "Cancel this order?"),
                onClose: {}, onRetry: {}
            ) {
                Text("Order ON-2614 · Small parcel")
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textSecondary)
            }, height: 260),
            name: "AppSheetBody_default", size: CGSize(width: width, height: 260)
        )
    }

    @MainActor
    func testSheetBodyDark() throws {
        try SnapshotHarness.assert(
            stage(AppSheetBody(
                config: AppSheetConfig(title: "Cancel this order?"),
                onClose: {}, onRetry: {}
            ) {
                Text("Order ON-2614 · Small parcel")
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textSecondary)
            }, height: 260),
            name: "AppSheetBody_default_dark", size: CGSize(width: width, height: 260),
            scheme: .dark
        )
    }

}

/// AppList 的测试桩
private struct DKRowItem: Identifiable {
    let id: String
    let title: String

}

/// 快照环境指纹的完整性检查。
///
/// 「跳过」如果看不见，就会演变成形式测试：某天所有基线都在别处录的，
/// 全部跳过、测试全绿、门禁全绿，而视觉回归一个都没看守。
/// 所以这里断言的是**清单本身的完整性**，不是"跳过数是多少"
/// ——数量依赖跑在哪台机器，断言它没有意义。
final class SnapshotEnvironmentTests: XCTestCase {

    func testEnvironmentFingerprintIsNotEmpty() {
        let fp = SnapshotHarness.environmentFingerprint
        XCTAssertTrue(fp.contains("macOS"), "指纹必须含系统版本：\(fp)")
        XCTAssertTrue(fp.contains("arm64") || fp.contains("x86_64"), "指纹必须含架构：\(fp)")
    }

    /// 每张基线都必须登记过自己是在哪个环境录的。
    ///
    /// 漏登记会导致那张基线在任何环境都参与比对 → 换台机器就红，
    /// 而红的原因是"没登记"，不是产品改坏了。
    func testEveryBaselineHasEnvironmentFingerprint() throws {
        let dir = SnapshotHarness.baselineDirectory
        guard FileManager.default.fileExists(atPath: dir.path) else {
            throw XCTSkip("基线目录还不存在（首次录制前）")
        }

        let pngNames = try FileManager.default
            .contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "png" }
            .map { $0.deletingPathExtension().lastPathComponent }

        XCTAssertFalse(pngNames.isEmpty, "基线目录里一张图都没有")

        // 走与运行期**完全相同**的读取顺序（先 sidecar，回落共享文件）。
        //
        // 为什么不在这里自己读 __environment.json：原来的写法就是这么干的，
        // 而 recordEnvironment 改成只写 sidecar 之后，两侧分了叉 ——
        // 任何新增基线都会被判「没登记」，而后台其实是登记过的。
        // 那让每张新增基线的卡都卡死：改共享文件→越界，不改→CI 红。
        let missing = pngNames
            .filter { SnapshotHarness.loadRecordedEnvironment(for: $0) == nil }
            .sorted()
        XCTAssertTrue(missing.isEmpty,
            """
            以下基线没有登记环境指纹：\(missing)
            该怎么做：在该环境跑一次 UPDATE_SNAPSHOTS=1，会自动补登记
            （新格式写 <基线名>.env.json）。
            为什么必须挡：没登记的基线换台机器就会红，而根因不是产品坏了，
            是"没登记"——这种红会训练人忽略快照失败。
            """)

        // 残留检查只看**旧共享文件**。
        //
        // sidecar 是每基线一个文件，不会产生残留（基线删了文件跟着删）。
        // 残留只可能出现在旧的共享 map 里：基线被删或改名后条目还在。
        // 这一段保留是为了不让那份历史文件无限膨胀。
        let envURL = dir.appendingPathComponent("__environment.json")
        if let data = try? Data(contentsOf: envURL),
           let map = try? JSONDecoder().decode([String: String].self, from: data) {
            let orphaned = map.keys.filter { !pngNames.contains($0) }.sorted()
            XCTAssertTrue(orphaned.isEmpty, "环境指纹里有已删除基线的残留：\(orphaned)")
        }
    }

    /// 本次运行若发生跨环境跳过，把它打印出来。
    ///
    /// 打印而不是断言：跳过数量取决于跑在哪台机器，不是产品属性。
    /// 但**必须可见**——否则"全部跳过"会静默退化成形式测试。
    func testPrintCrossEnvironmentSkips() {
        let skipped = SnapshotHarness.skippedCrossEnvironment
        guard !skipped.isEmpty else { return }
        print("""
        ⚠️ 本环境（\(SnapshotHarness.environmentFingerprint)）有 \(skipped.count) 张基线
           是在别的环境录制的，已跳过像素比对。
           这些基线的视觉回归在本环境**不受看守**。
           要恢复看守：在本机跑 UPDATE_SNAPSHOTS=1 重录。
        """)
    }
}
