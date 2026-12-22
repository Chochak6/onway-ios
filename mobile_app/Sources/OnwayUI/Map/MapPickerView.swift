import SwiftUI
import MapKit
import OnwayDomain
import OnwayUIKit

// MARK: - 选点角色

/// 当前在选哪一类点。
public enum MapPickerRole: String, CaseIterable, Hashable, Sendable {

    /// 取件点 P。
    case pickup
    /// 卸货点 D。**与 P 颜色区分**（M-03-05）。
    case dropoff

    /// 图标。两个点的图标必须不同：只靠颜色区分对色觉障碍用户无效。
    public var symbol: String {
        switch self {
        case .pickup:  return AppIcon.Field.pickup
        case .dropoff: return AppIcon.Field.dropoff
        }
    }

    /// 标记颜色。
    public var tint: Color {
        switch self {
        case .pickup:  return AppGlassColor.teal
        case .dropoff: return AppGlassColor.danger
        }
    }

    /// 互换后的角色。
    public var swapped: MapPickerRole {
        switch self {
        case .pickup:  return .dropoff
        case .dropoff: return .pickup
        }
    }

    /// 文案（由 `MapPickerCopy` 提供）。
    var label: String {
        switch self {
        case .pickup:  return MapPickerCopy.pickup
        case .dropoff: return MapPickerCopy.dropoff
        }
    }
}

// MARK: - 选点结果

/// 一个已落下的点。
public struct MapPickerPoint: Equatable, Sendable {

    public let coordinate: GeoPoint
    /// 反查得到的地址。`nil` = 还没查到或查不到。
    public let address: String?
    /// 反查**失败**（服务/网络错误），区别于「查了但没有地址」（T1128 / 审计 P2-5）。
    /// 失败时保留坐标，展示层标注「未能解析地址」，不把失败当成正常空地址。
    public let resolveFailed: Bool

    public init(coordinate: GeoPoint, address: String? = nil, resolveFailed: Bool = false) {
        self.coordinate = coordinate
        self.address = address
        self.resolveFailed = resolveFailed
    }

    /// 展示文案：有地址用地址，没有退回坐标。
    public var displayText: String {
        if let address, !address.isEmpty { return address }
        return coordinateText
    }

    /// 纯坐标串（detail 行用）。
    public var coordinateText: String {
        String(
            format: "%.5f, %.5f",
            coordinate.latitude,
            coordinate.longitude
        )
    }

    /// 回填行主名（T636）：有地址用地址，没有退回占位语义（不编假地名、不拿坐标当名）。
    public var placeNameText: String {
        if let address, !address.isEmpty { return address }
        return MapPickerCopy.unresolvedPlace
    }
}

// MARK: - 文案

public enum MapPickerCopy {

    /// 顶部距离胶囊。两个参数由调用方给（M-03-07：组件不算距离）。
    public static func distance(_ distance: String, _ duration: String) -> String {
        L10n.text("map.picker.distance", [distance, duration])
    }

    public static var pickup: String { L10n.text("map.picker.pickup") }
    public static var dropoff: String { L10n.text("map.picker.dropoff") }

    /// 无地址时回填行的占位主名（T636）：不编假地名，坐标走 detail 行。
    public static var unresolvedPlace: String {
        L10n.text("map.picker.place.unresolved")
    }

    /// 空态提示：「长按地图落点」。
    public static var hint: String { L10n.text("map.picker.hint") }

    public static var swap: String { L10n.text("map.picker.swap") }
    public static var confirm: String { L10n.text("map.picker.confirm") }
    public static var back: String { L10n.text("map.picker.back") }
    public static var resolving: String { L10n.text("map.picker.resolving") }
    /// 反查地址失败（不是「此处无地址」）：保留坐标，明确告诉用户没解析出来（T1128）。
    /// 复用既有 `map.picker.location.unavailable`（「暂不可用…重试」语义已覆盖失败+可重试），
    /// 不新增 L10n key（避免动生成件/分片这些本卡 allowed 之外的文件）。
    public static var resolveFailed: String { L10n.text("map.picker.location.unavailable") }

    public static var useCurrentLocation: String { L10n.text("map.picker.useCurrentLocation") }
    public static var locating: String { L10n.text("map.picker.locating") }
    public static var locatingHint: String { L10n.text("map.picker.locatingHint") }
    public static var enableLocation: String { L10n.text("map.picker.location.enable") }
    public static var deniedMessage: String { L10n.text("map.picker.location.denied") }
    public static var restrictedMessage: String { L10n.text("map.picker.location.restricted") }
    /// 超时 / 暂时拿不到 —— **可重试**，且不是「本机受限」。
    public static var unavailableMessage: String { L10n.text("map.picker.location.unavailable") }
    /// 整机定位服务被关掉。去设置能改，但「受限」是另一回事（受限改不了）。
    public static var servicesDisabledMessage: String {
        L10n.text("map.picker.location.servicesDisabled")
    }
    public static var imprecise: String { L10n.text("map.picker.location.imprecise") }
    public static var retryLocation: String { L10n.text("map.picker.location.retry") }

    // MARK: 搜索（T338）

    /// 顶部搜索入口的占位。也是面板标题。
    public static var searchPlaceholder: String { L10n.text("map.picker.search.placeholder") }
    /// 还没输入时的引导。
    public static var searchHint: String { L10n.text("map.picker.search.hint") }
    /// 搜索中。借通用 `common.loading`（与地址页同一个词）。
    public static var searching: String { L10n.text("common.loading") }
    /// 查无此地。借通用 `common.noOptions`。
    public static var searchNoResult: String { L10n.text("common.noOptions") }
    /// 搜索服务失败。借通用 `common.loadFailed`。
    public static var searchFailed: String { L10n.text("common.loadFailed") }
    /// 重试。借通用 `common.retry`。
    public static var searchRetry: String { L10n.text("common.retry") }
    /// 「照你写的这个用」的前半句。借 `carry.route.confirm`，与地址页一致。
    public static var searchUseTyped: String { L10n.text("carry.route.confirm") }
    /// 关闭按钮的无障碍标签。借 `a11y.close`。
    public static var searchClose: String { L10n.text("a11y.close") }
    /// 输入框清空按钮的无障碍标签（T389）。借 `a11y.close`。
    public static var searchClear: String { L10n.text("a11y.close") }
    /// T922（设计 12）：候选列表尾行「＋ 在地图上选点」。借既有 `send.place.pickOnMap`。
    public static var pickOnMap: String { L10n.text("send.place.pickOnMap") }
    /// T922（设计 12）：搜索态底部主按钮「使用此地点」。
    public static var usePlace: String { L10n.text("map.picker.usePlace") }

    /// 全部文案，供测试断言「无身份名词」「全部已解析」。
    public static var allStrings: [String] {
        [
            distance("12.4 km", "18 min"),
            pickup, dropoff, hint, swap, confirm, back, resolving, resolveFailed,
            useCurrentLocation, locating, locatingHint, enableLocation,
            deniedMessage, restrictedMessage, unavailableMessage,
            servicesDisabledMessage, imprecise, retryLocation,
            searchPlaceholder, searchHint, searching, searchNoResult,
            searchFailed, searchRetry, searchUseTyped, searchClose, searchClear,
            pickOnMap, usePlace,
        ]
    }
}

// MARK: - 内容层（可离屏渲染，不含地图）

/// 定位提示条 + 距离胶囊 + 起终点行 + 确认卡。**不含 `Map`**，所以能拍基线。
public struct MapPickerContent: View {

    private let pickup: MapPickerPoint?
    private let dropoff: MapPickerPoint?
    private let role: MapPickerRole
    private let singleFieldRole: MapPickerRole?
    private let locationState: LocationState
    private let distanceText: String?
    private let durationText: String?
    private let isResolving: Bool
    private let onUseCurrentLocation: () -> Void
    private let onOpenSettings: () -> Void
    private let onRetryLocation: () -> Void
    private let onSwap: () -> Void
    private let onConfirm: () -> Void
    private let onBack: () -> Void

    public init(
        pickup: MapPickerPoint? = nil,
        dropoff: MapPickerPoint? = nil,
        role: MapPickerRole = .pickup,
        singleFieldRole: MapPickerRole? = nil,
        locationState: LocationState = .idle,
        distanceText: String? = nil,
        durationText: String? = nil,
        isResolving: Bool = false,
        onUseCurrentLocation: @escaping () -> Void = {},
        onOpenSettings: @escaping () -> Void = {},
        onRetryLocation: @escaping () -> Void = {},
        onSwap: @escaping () -> Void = {},
        onConfirm: @escaping () -> Void = {},
        onBack: @escaping () -> Void = {}
    ) {
        self.pickup = pickup
        self.dropoff = dropoff
        self.role = role
        self.singleFieldRole = singleFieldRole
        self.locationState = locationState
        self.distanceText = distanceText
        self.durationText = durationText
        self.isResolving = isResolving
        self.onUseCurrentLocation = onUseCurrentLocation
        self.onOpenSettings = onOpenSettings
        self.onRetryLocation = onRetryLocation
        self.onSwap = onSwap
        self.onConfirm = onConfirm
        self.onBack = onBack
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            if let banner = locationBannerModel {
                AppBanner(model: banner)
            }

            if let distanceText, let durationText {
                distanceCapsule(distanceText, durationText)
            }

            useCurrentLocationButton
            pointsCard
            actions
        }
    }

    // MARK: - 一键设为取件点（卡面第 ⑤ 条）

    private var locationBannerModel: AppBannerModel? {
        switch locationState {
        case .idle:
            return nil

        case .locating:
            return AppBannerModel(
                symbol: AppIcon.Field.clock,
                message: MapPickerCopy.locatingHint,
                tint: AppGlassColor.ink2
            )

        case .located:
            guard !(locationState.fix?.isPreciseEnoughToUse ?? true) else { return nil }
            return AppBannerModel(
                symbol: AppIcon.Field.warning,
                message: MapPickerCopy.imprecise,
                tint: AppGlassColor.ink2
            )

        case .unauthorized(let authorization):
            if authorization.shouldOfferSettingsShortcut {
                return AppBannerModel(
                    symbol: AppIcon.Field.warning,
                    message: MapPickerCopy.deniedMessage,
                    tint: AppGlassColor.danger,
                    actionTitle: MapPickerCopy.enableLocation,
                    onAction: onOpenSettings
                )
            }
            return AppBannerModel(
                symbol: AppIcon.Field.info,
                message: MapPickerCopy.restrictedMessage,
                tint: AppGlassColor.ink2
            )

        case .failed(let failure):
            let message: String
            switch failure {
            case .servicesDisabled:
                message = MapPickerCopy.servicesDisabledMessage
            case .timedOut, .temporarilyUnavailable:
                message = MapPickerCopy.unavailableMessage
            case .other:
                message = MapPickerCopy.unavailableMessage
            }

            if failure.isRetryable {
                return AppBannerModel(
                    symbol: AppIcon.Field.warning,
                    message: message,
                    tint: AppGlassColor.danger,
                    actionTitle: MapPickerCopy.retryLocation,
                    onAction: onRetryLocation
                )
            }
            return AppBannerModel(
                symbol: AppIcon.Field.info,
                message: message,
                tint: AppGlassColor.ink2
            )
        }
    }

    private var useCurrentLocationButton: some View {
        AppButton(
            MapPickerCopy.useCurrentLocation,
            style: .tinted,
            isEnabled: hasUsableFix,
            glass: true
        ) {
            onUseCurrentLocation()
        }
    }

    private var hasUsableFix: Bool {
        locationState.fix != nil
    }

    // MARK: - 距离胶囊（M-03-07）

    private func distanceCapsule(_ distance: String, _ duration: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            AppGlyphView(.distance, size: 13, weight: .regular)
                .accessibilityHidden(true)
            Text(MapPickerCopy.distance(distance, duration))
                .appGlassType(.t13)
                .monospacedDigit()
        }
        .foregroundStyle(AppGlassColor.ink)
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .glassSurface(.glass, radius: AppRadius.capsule)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 起终点两行 + 互换

    private var pointsCard: some View {
        CardContainer(glass: .glassStrong) {
            VStack(spacing: 0) {
                if let singleFieldRole {
                    pointRow(role: singleFieldRole, point: point(for: singleFieldRole))
                } else {
                    pointRow(role: .pickup, point: pickup)

                    Rectangle()
                        .fill(AppGlassColor.strip)
                        .frame(height: AppStroke.hairline)
                        .padding(.leading, AppSpacing.xl)

                    pointRow(role: .dropoff, point: dropoff)

                    if canSwap { swapButton }
                }
            }
        }
    }

    private func point(for role: MapPickerRole) -> MapPickerPoint? {
        switch role {
        case .pickup: return pickup
        case .dropoff: return dropoff
        }
    }

    private var canConfirm: Bool {
        if let singleFieldRole {
            return point(for: singleFieldRole) != nil
        }
        return pickup != nil && dropoff != nil
    }

    private var canSwap: Bool {
        pickup != nil && dropoff != nil
    }

    private var swapButton: some View {
        AppPlainButton(action: { onSwap() }) {
            HStack(spacing: AppSpacing.sm) {
                AppGlyphView(.route, size: 13, weight: .regular)
                    .accessibilityHidden(true)
                Text(MapPickerCopy.swap)
                    .appGlassType(.t13)
            }
            .foregroundStyle(AppGlassColor.teal)
            .frame(maxWidth: .infinity, minHeight: AppTouchTarget.minimum)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(MapPickerCopy.swap)
    }

    private func pointRow(role rowRole: MapPickerRole, point: MapPickerPoint?) -> some View {
        let isActive = rowRole == role

        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            AppGlyphView(rowRole == .pickup ? .pickup : .dropoff, size: 15, weight: .regular)
                .foregroundStyle(rowRole.tint)
                .frame(width: AppSpacing.xl, height: AppSpacing.xl)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(rowRole.label)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)

                if let point {
                    Text(point.displayText)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    if point.resolveFailed {
                        Text(MapPickerCopy.resolveFailed)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.prog)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(isActive ? MapPickerCopy.hint : MapPickerCopy.resolving)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AppSpacing.xs)

            if isActive && isResolving {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, AppSpacing.sm)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 底部动作（M-03-08）

    private var actions: some View {
        VStack(spacing: AppSpacing.sm) {
            AppButton(
                MapPickerCopy.confirm,
                style: .primary,
                isEnabled: canConfirm,
                glass: true
            ) {
                onConfirm()
            }

            AppButton(MapPickerCopy.back, style: .text, glass: true) {
                onBack()
            }
        }
    }
}

// MARK: - 外壳（地图 + 内容层）

/// 完整的地图选点组件：`Map` + 上层内容 + 定位相机跟随。
public struct MapPickerView: View {

    // MARK: 状态

    @State private var camera: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 3.1333, longitude: 101.6952),
            span: MKCoordinateSpan(latitudeDelta: 0.055, longitudeDelta: 0.055)
        )
    )

    @State private var pickup: MapPickerPoint?
    @State private var dropoff: MapPickerPoint?
    @State private var role: MapPickerRole = .pickup

    private let lockedRole: MapPickerRole?
    private let initialPoint: MapPickerPoint?
    @State private var locationState: LocationState = .idle
    @State private var isResolving = false

    @State private var geocodeTask: Task<Void, Never>?

    @State private var hasFollowedCamera = false

    @State private var draggingCoordinate: GeoPoint?

    @State private var isSearchExpanded = false

    @State private var lastSelectedName: String?

    @StateObject private var searchModel = AddressSearchModel()

    /// T922：纯状态标记（不是 `.focused` 绑定的 FocusState —— 那个改值不会触发子视图 onChange，
    /// 选完候选键盘不收起，底部确认一直被挡）。`AppSearchField` 的 `isFocused` Binding 读写它。
    @State private var isSearchFocused = false

    // MARK: 依赖

    private let locationProvider: LocationProviding
    private let distanceText: String?
    private let durationText: String?
    private let onConfirm: (MapPickerPoint, MapPickerPoint) -> Void
    private let onConfirmSingle: (MapPickerPoint) -> Void
    private let onBack: () -> Void

    // MARK: 初始化

    /// 双点入口（旧契约，保持兼容）：两个点都落下才能确认，取件定好后自动切送达。
    public init(
        locationProvider: LocationProviding,
        distanceText: String? = nil,
        durationText: String? = nil,
        onConfirm: @escaping (MapPickerPoint, MapPickerPoint) -> Void = { _, _ in },
        onBack: @escaping () -> Void = {}
    ) {
        self.locationProvider = locationProvider
        self.distanceText = distanceText
        self.durationText = durationText
        self.onConfirm = onConfirm
        self.onConfirmSingle = { _ in }
        self.onBack = onBack
        self.lockedRole = nil
        self.initialPoint = nil
    }

    /// 单字段入口（T410）：只选 `lockedRole` 那一个字段。
    public init(
        locationProvider: LocationProviding,
        lockedRole: MapPickerRole,
        initialPoint: MapPickerPoint? = nil,
        onConfirmSingle: @escaping (MapPickerPoint) -> Void = { _ in },
        onBack: @escaping () -> Void = {}
    ) {
        self.locationProvider = locationProvider
        self.distanceText = nil
        self.durationText = nil
        self.onConfirm = { _, _ in }
        self.onConfirmSingle = onConfirmSingle
        self.onBack = onBack
        self.lockedRole = lockedRole
        self.initialPoint = initialPoint
        self._role = State(initialValue: lockedRole)
        if let initialPoint {
            switch lockedRole {
            case .pickup: self._pickup = State(initialValue: initialPoint)
            case .dropoff: self._dropoff = State(initialValue: initialPoint)
            }
        }
    }

    // MARK: - Body

    public var body: some View {
        MapReader { proxy in
            ZStack(alignment: .top) {
                map(proxy: proxy)
                if isSearchSuggesting {
                    // T922（设计 12）：搜索态 = 全屏玻璃底 + 搜索框 + 候选列表 + 「使用此地点」。
                    // 地图（含定位提示/选点卡）让位，不压过候选列表；「在地图上选点」可回到地图态。
                    AppGlassCanvas()
                }
                if !isSearchSuggesting {
                    overlayContent
                }
                // T1031：搜索建议态用 GeometryReader 量出「搜索框下方 → 底部操作区上方」的真实可用高度，
                // 传给 AppSearchField 的 maxListHeight，让候选 ScrollView 在这个高度内收缩并裁剪。
                // 之前只写 `.frame(maxHeight: .infinity)`：AppSearchField 的 ScrollView 仍按内容理想高度
                // （10 行 ≈580pt）撑开、溢出容器，画到底部操作区/「使用此地点」卡后面。
                GeometryReader { proxy in
                    // 减去页头留白（top sm 8）与 VStack 间距（sm 8），给列表留出搜索框自身高度之后的空间。
                    searchEntry(maxListHeight: isSearchSuggesting ? max(0, proxy.size.height - AppSpacing.sm * 2) : 280)
                        .padding(.horizontal, AppSpacing.pageHorizontal)
                        .padding(.top, AppSpacing.sm)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
        }
        // T1013：底部操作区固定在键盘上方（sheet 内键盘会缩小 safe area）：
        //   「＋ 在地图上选点」行 + 「使用此地点」卡纵向排列，都完整可见可点、不重叠、不悬空。
        .safeAreaInset(edge: .bottom, spacing: AppSpacing.sm) {
            if isSearchSuggesting {
                searchBottomActions
            }
        }
        .task { await startLocation() }
        .onDisappear { geocodeTask?.cancel() }
        .onChange(of: searchModel.query) { _, newValue in
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                isSearchExpanded = false
                return
            }
            isSearchExpanded = true
        }
    }

    // MARK: - 搜索（T338 建立 / T389 改成原地输入）

    private func searchEntry(maxListHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            AppSearchField(
                text: $searchModel.query,
                results: showsSuggestions ? searchModel.suggestions.map(\.title) : [],
                details: showsSuggestions ? searchModel.suggestions.map(\.subtitle) : [],
                status: fieldStatus,
                copy: searchFieldCopy,
                onSelect: { index in selectSuggestion(at: index) },
                onClear: {
                    isSearchExpanded = false
                },
                onRetry: {
                    let current = searchModel.query
                    searchModel.query = ""
                    searchModel.query = current
                },
                isFocused: Binding(get: { isSearchFocused }, set: { isSearchFocused = $0 }),
                style: .glass,
                maxListHeight: maxListHeight
            )
        }
    }

    /// T1013：搜索建议态的底部操作区（键盘上方）：先「＋ 在地图上选点」行，再「使用此地点」卡。
    @ViewBuilder
    private var searchBottomActions: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            pickOnMapRow
            if !searchModel.suggestions.isEmpty {
                searchUsePlaceCard
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
    }

    /// T922（设计 12）：候选卡下方「＋ 在地图上选点」行。
    private var pickOnMapRow: some View {
        AppPlainButton(action: dismissSearchToMap) {
            HStack(spacing: AppSpacing.sm) {
                AppGlyphView(.plus, size: 14, weight: .semibold)
                    .foregroundStyle(AppGlassColor.teal)
                    .accessibilityHidden(true)
                Text(MapPickerCopy.pickOnMap)
                    .appGlassType(.t15)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.teal)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppSpacing.md)
            .frame(maxWidth: .infinity, minHeight: AppTouchTarget.minimum, alignment: .leading)
            .glassSurface(.glass, radius: AppGlassRadius.card)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(MapPickerCopy.pickOnMap)
    }

    /// T922（设计 12）：搜索态底部「使用此地点」悬浮卡 —— 显示首条候选 + 主按钮，
    /// 点按走与点列表首行相同的 resolve→apply（地图移过去、落 pin、回填地址）。
    private var searchUsePlaceCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            if let first = searchModel.suggestions.first {
                VStack(alignment: .leading, spacing: 2) {
                    Text(first.title)
                        .appGlassType(.t17)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.ink)
                        .lineLimit(1)
                    Text(first.subtitle)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .lineLimit(1)
                }
                AppButton(MapPickerCopy.usePlace, style: .primary, glass: true) {
                    selectSuggestion(at: 0)
                }
            }
        }
        .padding(AppSpacing.md)
        .glassSurface(.floating, radius: AppGlassRadius.card)
    }

    /// 输入非空且在展示候选/搜索状态卡：此时隐藏底部选点卡（T922·设计 12）。
    private var isSearchSuggesting: Bool {
        showsSuggestions && !searchModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 收起搜索、收键盘、清掉候选，回到地图选点。
    private func dismissSearchToMap() {
        isSearchExpanded = false
        isSearchFocused = false
        searchModel.query = ""
        lastSelectedName = nil
    }

    private var showsSuggestions: Bool {
        guard isSearchExpanded else { return false }
        if let last = lastSelectedName, searchModel.query == last { return false }
        return true
    }

    private var fieldStatus: AppSearchStatus {
        switch searchModel.phase {
        case .idle: return .idle
        case .searching: return .searching
        case .results: return .results
        case .noResult: return .noResult
        case .failed: return .failed
        }
    }

    private var searchFieldCopy: AppSearchFieldCopy {
        AppSearchFieldCopy(
            placeholder: MapPickerCopy.searchPlaceholder,
            searching: MapPickerCopy.searching,
            noResult: MapPickerCopy.searchNoResult,
            failed: MapPickerCopy.searchFailed,
            retry: MapPickerCopy.searchRetry,
            clear: MapPickerCopy.searchClear
        )
    }

    private func selectSuggestion(at index: Int) {
        guard index < searchModel.suggestions.count else { return }
        let completion = searchModel.suggestions[index]

        isSearchExpanded = false
        // T922：点了候选立刻收键盘（等 resolve 回来再收会一直挡住底部确认）。
        isSearchFocused = false

        searchModel.resolve(completion) { result in
            lastSelectedName = result.name
            searchModel.query = result.name

            applySearchResult(result)
            isSearchFocused = false
        }
    }

    private func applySearchResult(_ result: AddressSearchResult) {
        guard let coordinate = result.coordinate,
              let point = GeoPoint(
                  latitude: coordinate.latitude,
                  longitude: coordinate.longitude
              )
        else { return }

        let target = role
        let picked = MapPickerPoint(coordinate: point, address: result.name)

        switch target {
        case .pickup:
            pickup = picked
            if lockedRole == nil { role = .dropoff }
        case .dropoff:
            dropoff = picked
        }

        // 地图要跟着动过去，否则用户看不到刚选的那个点在哪。
        camera = .region(
            MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
            )
        )
    }

    // MARK: - 定位（卡面五件事 ①②③④）

    private func startLocation() async {
        // 先同步读一次授权：首帧就要知道该显示蓝点还是「开启定位」提示。
        let authorization = await locationProvider.authorization()
        locationState = .unauthorized(authorization)

        locationState = await locationProvider.currentLocation()

        for await state in locationProvider.locationUpdates() {
            locationState = state
            followCameraIfNeeded(state)
        }
    }

    private func followCameraIfNeeded(_ state: LocationState) {
        guard !hasFollowedCamera, let fix = state.fix else { return }
        hasFollowedCamera = true

        let accuracy = max(fix.horizontalAccuracyMeters, 30)
        let spanDelta = min(max(accuracy / 6500, 0.006), 0.04)

        withAnimation {
            camera = .region(
                MKCoordinateRegion(
                    center: fix.point.clCoordinate,
                    span: MKCoordinateSpan(
                        latitudeDelta: spanDelta,
                        longitudeDelta: spanDelta
                    )
                )
            )
        }
    }

    private func useCurrentLocation() {
        guard let fix = locationState.fix else { return }
        let point = MapPickerPoint(coordinate: fix.point, address: nil)

        let target = role
        switch target {
        case .pickup:
            pickup = point
            if lockedRole == nil { role = .dropoff }
        case .dropoff:
            dropoff = point
        }

        reverseGeocode(coordinate: fix.point, for: target)
    }

    // MARK: - 地图

    private func map(proxy: MapProxy) -> some View {
        Map(position: $camera) {
            UserAnnotation()

            if lockedRole != .dropoff, let pickup {
                Annotation("", coordinate: pickup.coordinate.clCoordinate) {
                    marker(role: .pickup, isActive: role == .pickup)
                }
                .annotationTitles(.hidden)
            }

            if lockedRole != .pickup, let dropoff {
                Annotation("", coordinate: dropoff.coordinate.clCoordinate) {
                    marker(role: .dropoff, isActive: role == .dropoff)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .simultaneousGesture(
            SpatialTapGesture(coordinateSpace: .local)
                .onEnded { value in
                    drop(at: value.location, proxy: proxy)
                }
        )
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.35)
                .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
                .onChanged { value in
                    if case .second(true, let drag?) = value {
                        draggingCoordinate = proxy.convert(drag.location, from: .local)
                            .flatMap { GeoPoint(latitude: $0.latitude, longitude: $0.longitude) }
                    }
                }
                .onEnded { value in
                    defer { draggingCoordinate = nil }
                    guard case .second(true, let drag?) = value else { return }
                    drop(at: drag.location, proxy: proxy)
                }
        )
    }

    private func drop(at point: CGPoint, proxy: MapProxy) {
        guard let location = proxy.convert(point, from: .local) else { return }
        guard let coordinate = GeoPoint(
            latitude: location.latitude,
            longitude: location.longitude
        ) else { return }

        let placeholder = MapPickerPoint(coordinate: coordinate, address: nil)
        let target = role

        switch target {
        case .pickup:
            pickup = placeholder
            if lockedRole == nil { role = .dropoff }
        case .dropoff:
            dropoff = placeholder
        }

        reverseGeocode(coordinate: coordinate, for: target)
    }

    private func reverseGeocode(coordinate: GeoPoint, for target: MapPickerRole) {
        geocodeTask?.cancel()
        isResolving = true

        geocodeTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }

            let outcome = await Geocoder.shared.address(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
            guard !Task.isCancelled else { return }

            isResolving = false

            let updated: MapPickerPoint
            switch outcome {
            case .resolved(let address):
                updated = MapPickerPoint(coordinate: coordinate, address: address)
            case .noAddress:
                // 真的是「此处没有地址」：留坐标为 nil 地址，正常展示。
                updated = MapPickerPoint(coordinate: coordinate, address: nil)
            case .failed:
                // 反查失败 ≠ 无地址：保留坐标并标记，让用户知道可重试（移动地图即重查）。
                updated = MapPickerPoint(coordinate: coordinate, address: nil, resolveFailed: true)
            }
            switch target {
            case .pickup:  pickup = updated
            case .dropoff: dropoff = updated
            }
        }
    }

    // MARK: - 覆盖层

    private var overlayContent: some View {
        VStack(spacing: 0) {
            MapPickerContent(
                pickup: pickup,
                dropoff: dropoff,
                role: role,
                singleFieldRole: lockedRole,
                locationState: locationState,
                distanceText: distanceText,
                durationText: durationText,
                isResolving: isResolving,
                onUseCurrentLocation: useCurrentLocation,
                onOpenSettings: openSettings,
                onRetryLocation: retryLocation,
                onSwap: swapPoints,
                onConfirm: confirm,
                onBack: onBack
            )
            .padding(AppSpacing.md)
            .glassSurface(.floating, radius: AppGlassRadius.card)
            .padding(AppSpacing.md)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    // MARK: - 动作

    private func swapPoints() {
        guard pickup != nil, dropoff != nil else { return }
        let oldPickup = pickup
        pickup = dropoff
        dropoff = oldPickup
    }

    private func confirm() {
        isSearchFocused = false
        if let lockedRole {
            let point = lockedRole == .pickup ? pickup : dropoff
            guard let point else { return }
            onConfirmSingle(point)
            return
        }
        guard let pickup, let dropoff else { return }
        onConfirm(pickup, dropoff)
    }

    private func openSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #else
        if let url = URL(string: "x-apple.systempreferences:com.apple.LocationPrivacy-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    private func retryLocation() {
        Task {
            locationState = await locationProvider.currentLocation()
        }
    }

    // MARK: - 标记

    private func marker(role markerRole: MapPickerRole, isActive: Bool) -> some View {
        AppGlyphView(markerRole == .pickup ? .pickup : .dropoff, size: 13, weight: .regular)
            .foregroundStyle(AppGlassColor.btnInk)
            .frame(
                width: isActive ? AppTouchTarget.minimum : AppSpacing.xl,
                height: isActive ? AppTouchTarget.minimum : AppSpacing.xl
            )
            .background(Circle().fill(markerRole.tint))
            .overlay(Circle().strokeBorder(AppGlassColor.glassBorder, lineWidth: AppStroke.hairline))
            .accessibilityHidden(true)
    }
}

// MARK: - 坐标桥接

extension GeoPoint {
    /// 转成 MapKit 的坐标类型。
    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

// MARK: - 反查

/// 地址反查的单例封装。
actor Geocoder {

    static let shared = Geocoder()

    private let geocoder = CLGeocoder()

    /// 反查的结果：**失败**与「查了没有地址」必须分开（T1128 / 审计 P2-5）。
    enum Outcome: Equatable, Sendable {
        /// 查到地址。
        case resolved(String)
        /// 查过但没有可用地址（无结果 / 地名为空）—— 正常情况，显示坐标即可。
        case noAddress
        /// 反查本身失败（服务不可用、网络、取消以外的问题）—— 可重试，必须标出来。
        case failed
    }

    /// 反查一次地址。失败返回 `.failed`（调用方保留坐标并标注），不编地名。
    func address(latitude: Double, longitude: Double) async -> Outcome {
        if geocoder.isGeocoding {
            geocoder.cancelGeocode()
        }

        let location = CLLocation(latitude: latitude, longitude: longitude)
        let placemarks: [CLPlacemark]
        do {
            placemarks = try await geocoder.reverseGeocodeLocation(location)
        } catch {
            // 取消是正常路径（新点覆盖旧点），不当失败。
            if (error as NSError).code == CLError.geocodeCanceled.rawValue { return .noAddress }
            return .failed
        }
        guard let placemark = placemarks.first else { return .noAddress }

        let parts = [placemark.name, placemark.locality, placemark.administrativeArea]
            .compactMap { $0 }
            .filter { !$0.isEmpty }

        guard !parts.isEmpty else { return .noAddress }
        return .resolved(parts.joined(separator: ", "))
    }
}

// MARK: - Previews

#Preview("Map picker · 已定位") {
    MapPickerContent(
        pickup: MapPickerPoint(
            coordinate: GeoPoint(latitude: 3.1489, longitude: 101.7132)!,
            address: "Pavilion KL, Bukit Bintang, Kuala Lumpur"
        ),
        dropoff: MapPickerPoint(
            coordinate: GeoPoint(latitude: 3.1177, longitude: 101.6772)!,
            address: "Mid Valley Megamall, Kuala Lumpur"
        ),
        role: .dropoff,
        locationState: .located(
            LocationFix(
                point: GeoPoint(latitude: 3.1390, longitude: 101.6869)!,
                horizontalAccuracyMeters: 45
            )
        ),
        distanceText: "12.4 km",
        durationText: "18 min"
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Map picker · 权限被拒") {
    MapPickerContent(locationState: .unauthorized(.denied))
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}
