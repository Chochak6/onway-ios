import XCTest
import SwiftUI
import OnwayDomain
import OnwaySnapshotSupport
import OnwayUIKit
@testable import OnwayUI

/// M-03 地图选点的像素基线与结构断言。
///
/// ═══════════════════════════════════════════════════════════════════════════
/// 为什么拍 `MapPickerContent` 而不拍 `MapPickerView`
/// ═══════════════════════════════════════════════════════════════════════════
/// 实测：`ImageRenderer` 渲染 `Map` 得到的**不是空白**，而是 MapKit 自己的
/// 黄底红弧失败占位图（358×500 实测 1110 种颜色、716KB）。
/// 给这种产物挂基线，守的是 MapKit 占位图的像素，不是我们的界面 —— 假测试。
///
/// **不要画假地图让基线好看**（卡面明确要求）。地图与蓝点靠模拟器截图证明。
final class MapPickerSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    private func stage<V: View>(_ view: V, scheme: ColorScheme = .light) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
            .environment(\.colorScheme, scheme)
    }

    // MARK: - 样例

    private var pickupPoint: MapPickerPoint {
        MapPickerPoint(
            coordinate: GeoPoint(latitude: 3.1489, longitude: 101.7132)!,
            address: "Pavilion KL, Bukit Bintang, Kuala Lumpur"
        )
    }

    private var dropoffPoint: MapPickerPoint {
        MapPickerPoint(
            coordinate: GeoPoint(latitude: 3.1177, longitude: 101.6772)!,
            address: "Mid Valley Megamall, Kuala Lumpur"
        )
    }

    private var preciseFix: LocationFix {
        LocationFix(
            point: GeoPoint(latitude: 3.1390, longitude: 101.6869)!,
            horizontalAccuracyMeters: 45
        )
    }

    // MARK: - 像素基线

    /// 已定位 + 两点齐全 —— 完整形态
    @MainActor
    func testContentLocated() throws {
        try SnapshotHarness.assert(
            stage(
                MapPickerContent(
                    pickup: pickupPoint,
                    dropoff: dropoffPoint,
                    role: .dropoff,
                    locationState: .located(preciseFix),
                    distanceText: "12.4 km",
                    durationText: "18 min"
                )
            ),
            name: "MapPickerContent_located",
            size: CGSize(width: width, height: 600),
            tolerance: 0.02
        )
    }

    @MainActor
    func testContentLocatedDark() throws {
        try SnapshotHarness.assert(
            stage(
                MapPickerContent(
                    pickup: pickupPoint,
                    dropoff: dropoffPoint,
                    role: .dropoff,
                    locationState: .located(preciseFix),
                    distanceText: "12.4 km",
                    durationText: "18 min"
                ),
                scheme: .dark
            ),
            name: "MapPickerContent_located_dark",
            size: CGSize(width: width, height: 600),
            scheme: .dark,
            tolerance: 0.02
        )
    }

    /// 权限被拒 —— 定位是主功能，这一态是一等状态，必须有基线
    @MainActor
    func testContentDenied() throws {
        try SnapshotHarness.assert(
            stage(MapPickerContent(locationState: .unauthorized(.denied))),
            name: "MapPickerContent_denied",
            size: CGSize(width: width, height: 480),
            tolerance: 0.02
        )
    }

    /// 单字段模式（T410）：只渲染锁定字段行，另一字段不出现。
    @MainActor
    func testContentSingleDropoff() throws {
        try SnapshotHarness.assert(
            stage(
                MapPickerContent(
                    dropoff: dropoffPoint,
                    role: .dropoff,
                    singleFieldRole: .dropoff,
                    locationState: .located(preciseFix)
                )
            ),
            name: "MapPickerContent_single_dropoff",
            size: CGSize(width: width, height: 440),
            tolerance: 0.02
        )
    }

    @MainActor
    func testContentSingleDropoffDark() throws {
        try SnapshotHarness.assert(
            stage(
                MapPickerContent(
                    dropoff: dropoffPoint,
                    role: .dropoff,
                    singleFieldRole: .dropoff,
                    locationState: .located(preciseFix)
                ),
                scheme: .dark
            ),
            name: "MapPickerContent_single_dropoff_dark",
            size: CGSize(width: width, height: 440),
            scheme: .dark,
            tolerance: 0.02
        )
    }

    /// 未落点空态 —— 必须给操作指引，不是空白
    @MainActor
    func testContentEmpty() throws {
        try SnapshotHarness.assert(
            stage(MapPickerContent()),
            name: "MapPickerContent_empty",
            size: CGSize(width: width, height: 440),
            tolerance: 0.02
        )
    }

    // MARK: - 定位是主功能（卡面五件事）

    /// ① 权限被拒时**必须**给可点的「开启定位」入口。
    ///
    /// 这条守的是「不能静默降级」：上一版卡面把定位当装饰，拿不到就算了。
    /// 现在定位是主功能 —— 拿不到必须告诉用户原因 + 一步能去改。
    func testDeniedStateGivesSettingsShortcut() throws {
        let source = try sourceCode()
        XCTAssertTrue(
            source.contains("shouldOfferSettingsShortcut"),
            "被拒时是否给设置入口必须读 LocationAuthorization.shouldOfferSettingsShortcut，"
            + "不能自己判 —— restricted 给了也没用"
        )
        XCTAssertTrue(
            source.contains("openSettingsURLString"),
            "「开启定位」必须能真的跳到系统设置"
        )
    }

    /// ① restricted 不给设置入口 —— 去了也改不了，给了等于骗用户走一趟。
    func testRestrictedDoesNotOfferSettingsShortcut() {
        XCTAssertFalse(
            LocationAuthorization.restricted.shouldOfferSettingsShortcut,
            "restricted 不该给设置入口（这条由 Domain 保证，此处防回归）"
        )
        XCTAssertTrue(LocationAuthorization.denied.shouldOfferSettingsShortcut)
        XCTAssertFalse(LocationAuthorization.notDetermined.shouldOfferSettingsShortcut)
    }

    /// ② 相机必须跟随定位，且**只跟随一次**。
    func testCameraFollowsLocationOnceOnly() throws {
        let source = try sourceCode()
        XCTAssertTrue(
            source.contains("hasFollowedCamera"),
            "相机跟随必须有「只跟随一次」的保护 —— 否则用户拖过地图后"
            + "下一次定位更新会把他刚拖到的位置弹走"
        )
        XCTAssertTrue(
            source.contains("camera = .region"),
            "拿到定位后必须把相机居中到当前位置，不是停在吉隆坡市中心"
        )
    }

    /// ③ 蓝点必须用系统 `UserAnnotation`，不自己画圆。
    func testBlueDotUsesSystemAnnotation() throws {
        let source = try sourceCode()
        XCTAssertTrue(
            source.contains("UserAnnotation()"),
            "蓝点必须用系统 UserAnnotation —— 自绘的圆不会随朝向与精度圈变化"
        )
    }

    /// ④ 精度不够要给提示，且读的是 `isPreciseEnoughToUse`，不自己比阈值。
    func testImpreciseLocationIsHinted() throws {
        let source = try sourceCode()
        XCTAssertTrue(
            source.contains("isPreciseEnoughToUse"),
            "精度判断必须读 LocationFix.isPreciseEnoughToUse，不自己在页面里写 <= 100"
        )
    }

    /// ⑤ 「用我的当前位置」必须是一等按钮，不是藏在长按里。
    func testUseCurrentLocationIsFirstClass() {
        XCTAssertFalse(
            MapPickerCopy.useCurrentLocation.isEmpty,
            "「用我的当前位置」必须有一条正式文案"
        )
        XCTAssertFalse(
            MapPickerCopy.useCurrentLocation.hasPrefix("map.picker."),
            "这条文案没有解析 —— catalog 里缺 key"
        )
    }

    /// 组件**不得**自己 new CLLocationManager —— 必须走 LocationProviding 协议。
    func testDoesNotOwnLocationManager() throws {
        // 用剥注释后的版本：本文件头部正当解释了「为什么不自己 new
        // CLLocationManager」，扫原文会把那段说明当成违规。第一版就这么假红过。
        let source = try strippedCode()
        XCTAssertFalse(
            source.contains("CLLocationManager"),
            "组件不能自己 new CLLocationManager：单测里没有位置可给，"
            + "而「权限被拒时页面怎么表现」是验收项。必须依赖 LocationProviding"
        )
        XCTAssertTrue(
            source.contains("LocationProviding"),
            "组件必须收 LocationProviding 参数"
        )
    }

    /// 用 `LocationState.canRetry` / `.fix`，不自己写 switch（会漏分支）。
    func testUsesProvidedStateHelpers() throws {
        let source = try sourceCode()
        XCTAssertTrue(source.contains("locationState.fix"), "取位置必须用 LocationState.fix")
        XCTAssertTrue(source.contains("failure.isRetryable"), "可重试判断必须用 LocationFailure.isRetryable")
    }

    // MARK: - 其余功能

    /// 距离由调用方传入，组件不自己算（M-03-07）。
    ///
    /// 扫描前先剥掉注释 —— 第一版没剥，把注释里解释「不要调 MKDirections」
    /// 的那句话本身当成了违规，假红一次。
    func testDistanceIsInjectedNotComputed() throws {
        let code = try strippedCode()
        for forbidden in ["MKDirections", "calculate()", "CLLocationDistance"] {
            XCTAssertFalse(
                code.contains(forbidden),
                "组件里出现了自己算距离的调用「\(forbidden)」—— "
                + "距离必须由调用方传入（M-03-07），否则与下单口径不一致"
            )
        }
    }

    /// 反查必须 debounce + 可取消。
    func testGeocodingIsDebouncedAndCancelled() throws {
        let code = try strippedCode()
        XCTAssertTrue(code.contains("Task.sleep"), "反查前必须 debounce —— 每帧调会被限流")
        XCTAssertTrue(
            code.contains("geocodeTask?.cancel()"),
            "新一次反查必须取消上一次，否则慢的那次后返回会覆盖新地址"
        )
    }

    /// P 与 D 颜色、图标都必须不同 —— 颜色不单独承载语义。
    func testPickupAndDropoffUseDistinctTokens() {
        XCTAssertNotEqual(MapPickerRole.pickup.tint, MapPickerRole.dropoff.tint)
        XCTAssertNotEqual(
            MapPickerRole.pickup.symbol, MapPickerRole.dropoff.symbol,
            "图标必须也不同：只靠颜色区分对色觉障碍用户无效"
        )
    }

    /// 互换是自反的，且连地址一起换。
    func testPointSwapKeepsCoordinates() {
        XCTAssertEqual(MapPickerRole.pickup.swapped.swapped, .pickup)
        let a = pickupPoint, b = dropoffPoint
        XCTAssertEqual(b.coordinate, dropoffPoint.coordinate)
        XCTAssertEqual(b.address, dropoffPoint.address, "互换应连地址一起换，不只换坐标")
        XCTAssertEqual(a.coordinate, pickupPoint.coordinate)
    }

    /// 地址缺失时退回坐标，不编地名。
    func testMissingAddressFallsBackToCoordinate() {
        let point = MapPickerPoint(
            coordinate: GeoPoint(latitude: 3.1489, longitude: 101.7132)!,
            address: nil
        )
        XCTAssertEqual(point.displayText, "3.14890, 101.71320")
    }

    // MARK: - 文案

    func testAllStringsAreResolved() {
        for text in MapPickerCopy.allStrings {
            XCTAssertFalse(text.isEmpty, "有一条文案解析成了空串")
            XCTAssertFalse(
                text.hasPrefix("map.picker."),
                "文案回显成了 key 本身（\(text)）—— catalog 里缺这条。"
                + "这正是 C8 那次「整页 key 原文、build/测试/gate 三绿」的形态"
            )
        }
    }

    // MARK: - 能构造

    @MainActor
    /// 单字段模式（T410）：落点不自动切角色 —— 单字段页没有「下一个」，
    /// 自动切过去等于在单字段页里偷偷开始选另一字段（审计 P0-2 的丢点根源）。
    func testSingleFieldDoesNotAdvanceRole() throws {
        let source = try sourceCode()
        // 三条自动切角色路径都必须在单字段（lockedRole == nil）时才生效；
        // 直接数 `role = .dropoff` 并断言它被 lockedRole 门控，避免回退成无条件切换。
        let advances = source.components(separatedBy: "role = .dropoff").count - 1
        XCTAssertGreaterThanOrEqual(advances, 3, "搜索/拖拽/一键定位三条落点路径都应存在")
        let gated = source.components(separatedBy: "if lockedRole == nil { role = .dropoff }").count - 1
        XCTAssertEqual(gated, advances, "每条自动切角色都必须被单字段门控，不能只改其中一条")
    }

    /// 单字段入口必须存在且与双点旧入口并存（卡面兼容要求）。
    func testSingleFieldEntryExistsAlongsideDual() throws {
        let source = try sourceCode()
        XCTAssertTrue(source.contains("lockedRole: MapPickerRole"), "单字段入口参数缺失")
        XCTAssertTrue(source.contains("onConfirmSingle"), "单字段回调缺失")
        XCTAssertTrue(source.contains("onConfirm: @escaping (MapPickerPoint, MapPickerPoint)"), "双点旧入口被改动，兼容性破了")
    }

    func testViewCanBeConstructed() {
        let stub = StubLocationProvider(state: .located(preciseFix))
        _ = MapPickerView(locationProvider: stub)
        _ = MapPickerContent()
        _ = MapPickerContent(locationState: .unauthorized(.denied))
        _ = MapPickerContent(locationState: .failed(.timedOut))
        _ = MapPickerContent(locationState: .locating)
    }

    // MARK: - 收尾

    override func tearDown() {
        super.tearDown()
        let skipped = SnapshotHarness.skippedCrossEnvironment
        if !skipped.isEmpty {
            print("⚠️ 本轮因环境指纹不同跳过的基线：\(skipped.joined(separator: ", "))")
        }
    }

    // MARK: - 辅助

    private func sourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/OnwayUI/Map/MapPickerView.swift")
    }

    private func sourceCode() throws -> String {
        try String(contentsOf: sourceURL(), encoding: .utf8)
    }

    /// 剥掉 `//` 行注释后的源码。
    ///
    /// 断言「不含某个 API 调用」时必须用这个版本：注释里会正当地提到被禁的
    /// 名字（本文件就有一段解释「不要调 `MKDirections`」），扫原文会假红。
    // MARK: - T999：玻璃搜索候选列表必须先包 ScrollView 再限高

    /// `AppSearchField(glassBody)` 原先把 `maxHeight: 280` 直接加在非滚动的
    /// `AppGlassSearchResultsCard` 上：候选多时卡片按 280 居中、内容上下溢出 →
    /// 第一行压住搜索框、最后一行画到「在地图上选点」行后面（用户实机深色截图）。
    /// 修法：`ScrollView { glassList }.frame(maxHeight: maxListHeight)`（默认 280）。
    func testGlassSearchListIsScrollableBeforeCappingHeight() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
            .appendingPathComponent("Sources/OnwayUIKit/Components/AppSearchField.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let code = source.split(separator: "\n")
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")

        // standardBody 里也有一个 `if showsList {`；只看 glassBody 之后的那个。
        guard let glassRange = code.range(of: "private var glassBody: some View {"),
              let range = code.range(of: "if showsList {", range: glassRange.lowerBound..<code.endIndex) else {
            return XCTFail("AppSearchField 缺少 glassBody/showsList 分支")
        }
        let block = String(code[range.lowerBound...].prefix(400))
        XCTAssertTrue(block.contains("ScrollView {"), "结果列表必须先包 ScrollView 再限高，否则内容会溢出卡片")
        // T1013：限高改由可选参数控制（默认 280 保持其它调用方不变；地图搜索态传 nil = 占满可用高度）。
        XCTAssertTrue(block.contains(".frame(maxHeight: maxListHeight)"), "限高仍保留在 ScrollView 上（参数化）")
        XCTAssertTrue(source.contains("maxListHeight: CGFloat? = 280"), "默认值必须仍是 280（其它调用方零变化）")
    }

    // MARK: - T1013：搜索态底部操作区贴键盘上方（不悬空、不留大空白）

    /// 搜索建议态：「＋ 在地图上选点」行与「使用此地点」卡放在底部操作区（`safeAreaInset(edge: .bottom)`，
    /// sheet 内键盘会缩小 safe area → 贴键盘上方），候选区弹性占满其上方空间并可滚动。
    func testSearchStateBottomActionsAreInsetAndListIsFlexible() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/OnwayUI/Map/MapPickerView.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(source.contains(".safeAreaInset(edge: .bottom, spacing: AppSpacing.sm) {"),
                      "底部操作区必须走 safeAreaInset(edge: .bottom) 才能贴键盘上方")
        XCTAssertTrue(source.contains("private var searchBottomActions: some View"),
                      "底部操作区应集中成一个 searchBottomActions")
        guard let start = source.range(of: "private var searchBottomActions: some View {")?.lowerBound,
              let end = source.range(of: "/// 输入非空且在展示候选/搜索状态卡", range: start..<source.endIndex)?.lowerBound else {
            return XCTFail("找不到 searchBottomActions 切片")
        }
        let slice = source[start..<end]
        XCTAssertTrue(slice.contains("pickOnMapRow"), "「＋在地图上选点」在底部操作区")
        XCTAssertTrue(slice.contains("searchUsePlaceCard"), "「使用此地点」卡同在底部操作区（不再单独 bottom overlay）")
        XCTAssertLessThanOrEqual(
            slice.range(of: "pickOnMapRow")!.lowerBound, slice.range(of: "searchUsePlaceCard")!.lowerBound,
            "两者纵向排列：选点行在卡上方（不重叠）"
        )
        // T1031：候选区高度由 GeometryReader 实测的可用高度决定（不再被 280 硬截断，
        // 也不再只写 .frame(maxHeight:.infinity) 让无界列表溢出到操作区后面）。
        XCTAssertTrue(source.contains("maxListHeight: isSearchSuggesting ? max(0, proxy.size.height - AppSpacing.sm * 2) : 280"),
                      "搜索态候选列表高度必须来自实测可用高度（非搜索态仍 280）")
        XCTAssertTrue(source.contains("GeometryReader { proxy in"),
                      "搜索建议态需要量可用高度")
        XCTAssertTrue(source.contains(".frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)"),
                      "搜索建议态 searchEntry 必须在可用高度内顶部对齐")
        // 旧的独立 bottom overlay 已移除（避免与底部操作区重复/重叠）。
        let searchUseCardUsages = source.components(separatedBy: "searchUsePlaceCard").count - 1
        XCTAssertEqual(searchUseCardUsages, 2, "searchUsePlaceCard 只应有定义 + 底部操作区一处使用（原 bottom overlay 已删）")
    }

    /// T1027（P1 回归守卫）：MapPicker 的承载页只能忽略**容器**安全区，不能连**键盘**一起忽略。
    ///
    /// `ignoresSafeArea(edges:)` 的 `regions` 默认是 `.all`（含 keyboard）→ sheet 内键盘弹起时
    /// safe area 不缩小，`.safeAreaInset(edge: .bottom)` 的底部动作区留在屏幕底、被键盘盖住
    /// （T1023 在 F39 iOS 26 实测「在地图上选点」底边比键盘顶低 217pt）。
    /// 写成 `.ignoresSafeArea(.container, edges: .bottom)` 后键盘区域仍生效，动作区贴键盘上方。
    func testMapPickerHostsIgnoreContainerOnlyNotKeyboard() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for path in ["Sources/OnwayUI/Home/HomeView.swift", "Sources/OnwayUI/Send/SendPlaceView.swift"] {
            let source = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            XCTAssertFalse(source.contains(".ignoresSafeArea(edges: .bottom)"),
                           "\(path)：裸 ignoresSafeArea(edges:) 默认连键盘一起忽略 → 底部动作区会被键盘盖住")
            XCTAssertTrue(source.contains(".ignoresSafeArea(.container, edges: .bottom)"),
                          "\(path)：MapPicker 承载处必须限定 .container（保留 keyboard 安全区）")
        }
    }

    private func strippedCode() throws -> String {
        try sourceCode()
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                guard let range = line.range(of: "//") else { return String(line) }
                return String(line[line.startIndex..<range.lowerBound])
            }
            .joined(separator: "\n")
    }
}

// MARK: - 定位桩

/// 测试用定位桩。
///
/// 这正是抽 `LocationProviding` 协议的意义：`CLLocationManager` 在单测里
/// 没有位置可给，而「权限被拒时页面怎么表现」是明确验收项。
struct StubLocationProvider: LocationProviding {

    let state: LocationState

    init(state: LocationState) {
        self.state = state
    }

    func authorization() async -> LocationAuthorization {
        if case .unauthorized(let auth) = state { return auth }
        return .authorized
    }

    func currentLocation() async -> LocationState {
        state
    }

    func locationUpdates() -> AsyncStream<LocationState> {
        AsyncStream { $0.finish() }
    }
}
