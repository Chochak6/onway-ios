import SwiftUI
import MapKit
import OnwayDomain
import OnwayUIKit

// MARK: - 草稿

/// B2 的输入状态。值语义，可整体传给下一页。
public struct SendPlaceDraft: Equatable, Sendable {

    public var pickup: String
    public var dropoff: String

    public init(pickup: String = "", dropoff: String = "") {
        self.pickup = pickup
        self.dropoff = dropoff
    }

    /// 两个地址都有值吗。对调按钮的启用条件。
    public var canSwap: Bool {
        !trimmed(pickup).isEmpty && !trimmed(dropoff).isEmpty
    }

    private func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 提交前的拦截项。返回 nil = 可以往下走。
    public func validate() -> String? {
        let p = trimmed(pickup)
        let d = trimmed(dropoff)
        if p.isEmpty { return SendPlaceCopy.errorRequired }
        if d.isEmpty { return SendPlaceCopy.errorRequired }
        return nil
    }
}

// MARK: - 选中的地点

/// 卡面上显示的一处**已选地点**。
struct SendPlaceSelection: Equatable {
    /// 主地名，如 `Pavilion KL`。
    var name: String
    /// 详细地址，如 `Bukit Bintang, 55100 Kuala Lumpur`。
    var detail: String?

    /// 从搜索建议解析出来的结果：`title` 是地名，`subtitle` 是详细地址。
    init(name: String, detail: String?) {
        self.name = name
        let d = detail?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.detail = (d?.isEmpty ?? true) ? nil : d
    }
}

// MARK: - 文案（唯一来源）

/// B2 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
public enum SendPlaceCopy {

    public static var title: String { L10n.text("send.place.title") }
    public static var subtitle: String { L10n.text("send.place.subtitle") }

    public static var pickupLabel: String { L10n.text("send.place.pickup.label") }
    public static var pickupPlaceholder: String { L10n.text("send.place.pickup.placeholder") }
    public static var pickupHint: String { L10n.text("send.place.pickup.hint") }
    public static var pickupEdit: String { L10n.text("send.place.pickup.edit") }

    public static var dropoffLabel: String { L10n.text("send.place.dropoff.label") }
    public static var dropoffPlaceholder: String { L10n.text("send.place.dropoff.placeholder") }
    public static var dropoffHint: String { L10n.text("send.place.dropoff.hint") }
    public static var dropoffPasteHint: String { L10n.text("send.place.dropoff.pasteHint") }

    /// 对调按钮的无障碍标签。图标按钮必须有可读名称 —— 读屏用户看不到箭头。
    public static var swap: String { L10n.text("send.place.swap") }

    /// 「在地图上选点」。M-03：地图是取送点的另一种填法。
    public static var pickOnMap: String { L10n.text("send.place.pickOnMap") }

    public static var next: String { L10n.text("send.place.next") }

    public static var errorRequired: String { L10n.text("send.place.error.required") }

    // MARK: 搜索面板（全部复用，未新增 key）

    /// 关闭搜索面板。借用通用无障碍文案 `a11y.close`（"Close"）。
    public static var closeSearch: String { L10n.text("a11y.close") }

    /// 搜索中。借用 `common.loading`（"Loading…"）。
    public static var searching: String { L10n.text("common.loading") }

    /// 查无结果。借用 `common.noOptions`（"No options available"）。
    public static var noResult: String { L10n.text("common.noOptions") }

    /// 搜索服务失败。借用 `common.loadFailed`（"Couldn't load"）。
    public static var searchFailed: String { L10n.text("common.loadFailed") }

    /// 重试。`common.retry`（"Retry"）。
    public static var retry: String { L10n.text("common.retry") }

    /// 「照你写的这个用」。借用 `carry.route.confirm`（"Confirm"）。
    public static var useTypedAddress: String { L10n.text("carry.route.confirm") }

    /// 取件地/送达地各自的搜索框占位。占位沿用两处 `placeholder`。
    public static func searchPlaceholder(for field: SendPlaceField) -> String {
        switch field {
        case .pickup: return pickupPlaceholder
        case .dropoff: return dropoffPlaceholder
        }
    }

    /// 搜索面板为空时的引导句（告诉用户该写什么，而不是留一个空列表）。
    public static func searchHint(for field: SendPlaceField) -> String {
        switch field {
        case .pickup: return pickupHint
        case .dropoff: return dropoffHint
        }
    }

    public static func label(for field: SendPlaceField) -> String {
        switch field {
        case .pickup: return pickupLabel
        case .dropoff: return dropoffLabel
        }
    }
}

// MARK: - 两个地址位

/// B2 的两个地址位。
public enum SendPlaceField: String, CaseIterable, Sendable {
    case pickup
    case dropoff

    /// 行首图标。取件是图钉、送达是终点旗 —— 设计稿 06 就是这两个。
    var icon: String {
        switch self {
        case .pickup: return AppIcon.Field.pickup
        case .dropoff: return AppIcon.Field.dropoff
        }
    }
}

// MARK: - 内容层

/// B2 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
public struct SendPlaceContent: View {

    // MARK: 状态

    @Binding private var draft: SendPlaceDraft

    @State private var selections: [SendPlaceField: SendPlaceSelection] = [:]

    @State private var searchingField: SendPlaceField?


    private let locationProvider: LocationProviding

    @State private var mapField: SendPlaceField?

    public init(
        draft: Binding<SendPlaceDraft>,
        locationProvider: LocationProviding = PreviewLocationProvider()
    ) {
        self._draft = draft
        self.locationProvider = locationProvider
    }

    /// 无状态版本，给快照与 Preview 用。
    public init(
        initial: SendPlaceDraft = SendPlaceDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider()
    ) {
        self.init(
            draft: .constant(initial),
            locationProvider: locationProvider
        )
    }

    // MARK: 派生

    private var blocker: String? {
        draft.validate()
    }

    private func error(for field: SendPlaceField) -> String? {
        guard blocker != nil else { return nil }
        let firstEmpty: SendPlaceField? = SendPlaceField.allCases.first {
            text(for: $0).trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard firstEmpty == field else { return nil }
        switch field {
        case .pickup:  return L10n.text("send.place.error.pickup.required")
        case .dropoff: return L10n.text("send.place.error.dropoff.required")
        }
    }

    private func text(for field: SendPlaceField) -> String {
        switch field {
        case .pickup: return draft.pickup
        case .dropoff: return draft.dropoff
        }
    }

    private func setText(_ value: String, for field: SendPlaceField) {
        switch field {
        case .pickup: draft.pickup = value
        case .dropoff: draft.dropoff = value
        }
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppStepBar(current: 2, total: 4, glass: true)

            CardContainer(glass: .glassStrong) {
                VStack(alignment: .leading, spacing: 0) {
                    placeRow(.pickup)
                    AppFormDivider()
                    swapRow
                    AppFormDivider()
                    placeRow(.dropoff)
                }
            }
        }
        .sheet(item: $searchingField) { field in
            AddressSearchPanel(
                copy: searchPanelCopy(for: field),
                initialQuery: text(for: field),
                onPick: { result in
                    apply(
                        SendPlaceSelection(name: result.name, detail: result.detail),
                        to: field
                    )
                    searchingField = nil
                },
                onCancel: { searchingField = nil },
                style: .glass
            )
        }
        .presentationCornerRadius(AppRadius.sheet)
        .sheet(item: $mapField) { field in
            MapPickerView(
                locationProvider: locationProvider,
                lockedRole: field == .pickup ? .pickup : .dropoff,
                onConfirmSingle: { point in
                    applyMapPoint(point, to: field)
                    mapField = nil
                },
            )
            // T1027：只忽略容器（地图铺到底），不忽略 keyboard 区域 —— 否则搜索态
            // `.safeAreaInset(edge: .bottom)` 的底部动作区会被键盘盖住（T1023 实测低 217pt）。
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .presentationCornerRadius(AppRadius.sheet)
    }

    private func searchPanelCopy(for field: SendPlaceField) -> AddressSearchPanelCopy {
        AddressSearchPanelCopy(
            title: SendPlaceCopy.label(for: field),
            placeholder: SendPlaceCopy.searchPlaceholder(for: field),
            hint: SendPlaceCopy.searchHint(for: field),
            searching: SendPlaceCopy.searching,
            noResult: SendPlaceCopy.noResult,
            failed: SendPlaceCopy.searchFailed,
            retry: SendPlaceCopy.retry,
            useTypedPrefix: SendPlaceCopy.useTypedAddress,
            close: SendPlaceCopy.closeSearch
        )
    }

    // MARK: - 地址行

    private func placeRow(_ field: SendPlaceField) -> some View {
        AppFormRow(
            icon: field.icon,
            label: SendPlaceCopy.label(for: field),
            errorMessage: error(for: field),
            glass: true
        ) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                AppPlainButton(action: { searchingField = field }) {
                    rowContent(field)
                }
                .accessibilityLabel(accessibilityLabel(for: field))

                mapKey(for: field)
            }
        }
    }

    /// 行内内容：已选显示两行地点，未选显示「选择地点」提示。
    @ViewBuilder
    private func rowContent(_ field: SendPlaceField) -> some View {
        let value = text(for: field)
        // 逐字符 trim 判空：全空白等同未选 —— 否则会显示一个「已选但看不见」的卡片。
        let isSelected = !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                if isSelected {
                    Text(value)
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    if let detail = selections[field]?.detail {
                        Text(detail)
                            .appGlassType(.t13)
                            .foregroundStyle(AppGlassColor.ink2)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(SendPlaceCopy.searchPlaceholder(for: field))
                        .appGlassType(.t15)
                        .foregroundStyle(AppGlassColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(SendPlaceCopy.searchHint(for: field))
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AppSpacing.sm)

            AppGlyphView(.forward, size: 13, weight: .regular)
                .foregroundStyle(AppGlassColor.ink3)
                .accessibilityHidden(true)
        }
        // 撑满整行，让点击热区横跨卡片宽度（抠在文字上会让行尾一段点不到）
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func accessibilityLabel(for field: SendPlaceField) -> String {
        let value = text(for: field).trimmingCharacters(in: .whitespacesAndNewlines)
        let label = SendPlaceCopy.label(for: field)
        if value.isEmpty {
            return "\(label), \(SendPlaceCopy.searchPlaceholder(for: field))"
        }
        if let detail = selections[field]?.detail {
            return "\(label), \(value), \(detail)"
        }
        return "\(label), \(value)"
    }

    private func mapKey(for field: SendPlaceField) -> some View {
        AppPlainButton(action: { mapField = field }) {
            AppGlyphView(.map, size: 20, weight: .semibold)
                .foregroundStyle(AppGlassColor.teal)
                .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                .glassSurface(.glassStrong, radius: AppGlassRadius.iconButton)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(SendPlaceCopy.pickOnMap)
    }

    // MARK: - 应用选择

    private func apply(_ selection: SendPlaceSelection, to field: SendPlaceField) {
        setText(selection.name, for: field)
        selections[field] = selection
    }

    private func applyMapPoint(_ point: MapPickerPoint, to field: SendPlaceField) {
        let name = point.placeNameText
        let detail: String? = (point.address?.isEmpty == false && point.address != name)
            ? point.address
            : (point.address?.isEmpty == false ? nil : point.coordinateText)
        apply(SendPlaceSelection(name: name, detail: detail), to: field)
    }

    // MARK: - 对调

    private var swapRow: some View {
        HStack {
            Spacer()
            AppPlainButton(action: {
                let p = draft.pickup
                draft.pickup = draft.dropoff
                draft.dropoff = p
                let pickupSelection = selections[.pickup]
                selections[.pickup] = selections[.dropoff]
                selections[.dropoff] = pickupSelection
            }) {
                AppGlyphView(.swap, size: 16, weight: .medium)
                    .foregroundStyle(
                        draft.canSwap ? AppGlassColor.teal : AppGlassColor.ink3
                    )
                    .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                    .contentShape(Rectangle())
            }
            .disabled(!draft.canSwap)
            .accessibilityLabel(SendPlaceCopy.swap)
            Spacer()
        }
        .padding(.vertical, AppSpacing.xs)
    }


    // MARK: - 行内拦截

}

// MARK: - 让 sheet(item:) 可用

/// `sheet(item:)` 要求 `Identifiable`。
extension SendPlaceField: Identifiable {
    public var id: String { rawValue }
}


// MARK: - 外壳

/// B2 页面外壳。只套 `AppScreen` 与导航，视觉全在 `SendPlaceContent`。
public struct SendPlaceView: View {

    @State private var draft: SendPlaceDraft
    private let locationProvider: LocationProviding
    private let onNext: (SendPlaceDraft) -> Void

    public init(
        initial: SendPlaceDraft = SendPlaceDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (SendPlaceDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initial)
        self.locationProvider = locationProvider
        self.onNext = onNext
    }

    private var isNextEnabled: Bool {
        draft.validate() == nil
    }

    @Environment(\.dismiss) private var dismiss

    public var body: some View {
        ZStack {
            AppGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: SendPlaceCopy.title,
                        subtitle: SendPlaceCopy.subtitle,
                        backLabel: L10n.text("map.picker.back")
                    )
                    SendPlaceContent(
                        draft: $draft,
                        locationProvider: locationProvider
                    )
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xxl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AppFooterBar {
                AppButton(
                    SendPlaceCopy.next,
                    style: .primary,
                    isEnabled: isNextEnabled,
                    glass: true
                ) {
                    guard isNextEnabled else { return }
                    onNext(draft)
                }
            }
        }
        #if os(iOS)
        // T1011（用户指令）：不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，不自绘圆钮。
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: - Previews

#Preview("B2 Places") {
    SendPlaceView()
}

#Preview("B2 Places · 已填") {
    SendPlaceView(initial: SendPlaceDraft(pickup: "Pavilion KL", dropoff: "Mid Valley Megamall"))
}

// MARK: - 演示用定位桩

/// OnwayUI 层的定位桩：固定吉隆坡市中心。
public struct PreviewLocationProvider: LocationProviding {

    private static let center = GeoPoint(latitude: 3.1390, longitude: 101.6869)!

    public init() {}

    public func authorization() async -> LocationAuthorization { .authorized }

    public func currentLocation() async -> LocationState {
        .located(LocationFix(point: Self.center, horizontalAccuracyMeters: 45))
    }

    public func locationUpdates() -> AsyncStream<LocationState> {
        AsyncStream { continuation in
            continuation.yield(.located(LocationFix(
                point: Self.center,
                horizontalAccuracyMeters: 45
            )))
        }
    }
}
