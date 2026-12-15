// OnwayUI —— M-03 地图与选点组件（定位是主功能）
//
// 规格来源：
// - docs/product/MODULES/M-03-地图与选点.md（M-03-01 ~ 12，M-03-02 已改为「定位是主功能」）
// - DesignPreview/DesignPreview/Screens/B2PlacesScreen.swift（寄件方选点）
// - DesignPreview/DesignPreview/Screens/C1RouteScreen.swift（承运方路线）
//
// ═══════════════════════════════════════════════════════════════════════════
// 定位为什么是主功能，而不是「拿得到就画个蓝点」的装饰
// ═══════════════════════════════════════════════════════════════════════════
// 用户明确纠正过上一版卡面：「定位是这一页的主功能，要做好」。
//
// 差别在于**用户能做什么**：如果定位只是装饰，那么拿不到就静默降级；
// 而作为主功能，「拿不到」是一个需要展示、需要恢复入口的状态 ——
// 用户要能知道为什么、并且一步就能去改。
//
// 所以本文件对定位做了五件事（对应卡面五条）：
//   ① 权限流程：首帧读授权状态；被拒时页顶给**可点的**「开启定位」，点了跳系统设置
//   ② 相机跟随：拿到首个定位后把地图**居中到当前位置**，不是停在吉隆坡市中心
//   ③ 蓝点：用系统 `UserAnnotation`，不自己画圆（自绘的圆不会随朝向/精度变化）
//   ④ 精度提示：`isPreciseEnoughToUse == false`（>100m）时提示可微调
//   ⑤ 一键设为取件点：「用我的当前位置」是**一等按钮**，不是藏在长按里
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么不自己 new CLLocationManager
// ═══════════════════════════════════════════════════════════════════════════
// 组件收 `LocationProviding`（`OnwayDomain/LocationProvider.swift`），
// 真实实现由数据层另一张卡做。理由见那个协议的文件头，这里只重复一条最实际的：
// **`CLLocationManager` 在单测里没有位置可给**，而「权限被拒时页面怎么表现」
// 是明确验收项 —— 不抽协议就测不了。
//
// 上一版我确实自己 new 了一个 CLLocationManager，那是错的：它既不可测，
// 又让 Domain 的 `LocationState` 四态白设计了（自己拼的状态表达不出 restricted）。
//
// ═══════════════════════════════════════════════════════════════════════════
// 快照：为什么不拍含地图的那一层
// ═══════════════════════════════════════════════════════════════════════════
// 实测过：`ImageRenderer` 渲染 `Map` 得到的不是「空白」，而是 MapKit 自己的
// **黄底红弧失败占位图**（358×500 渲染出 1110 种颜色）。给这种产物挂基线，
// 守的是 MapKit 占位图的像素，不是我们的界面 —— 那是假测试。
//
// 所以拆两层：
//   MapPickerContent  ← 定位提示条 + 距离胶囊 + 起终点行 + 确认卡（**不含 Map**）
//   MapPickerView     ← Map + 上面这一层，地图与蓝点靠模拟器截图证明
//
// **不画假地图让基线好看。** 那会让基线看起来对、真机是空的。
//
// 本文件**不得**出现：裸 Button、Color(...)、Font.system(size:)、裸数值间距。

import SwiftUI
import MapKit
import OnwayDomain
import OnwayUIKit

// MARK: - 选点角色

/// 当前在选哪一类点。
///
/// 用枚举而不是 Bool：`isPickingDropoff` 只有两个值，看起来够用，但
/// 「两个都不是」（还没开始选）表达不了 —— 而初始态正是那个。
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
    ///
    /// P 用品牌色，D 用危险色 —— 两者在色相与明度上都拉得开。
    /// 注意 D 的红色在这里**只承担「目的地」的区分职责**，
    /// 页面没有任何地方把它读成失败（那是 `danger` 这个 token 的另一种用法）。
    public var tint: Color {
        switch self {
        case .pickup:  return AppColor.primary
        case .dropoff: return AppColor.danger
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
///
/// `address` 是反查结果，可能为 `nil`（反查失败/还没查完）——
/// 那时**显示坐标而不是编一个假地名**。坐标是事实，假地名是谎话。
public struct MapPickerPoint: Equatable, Sendable {

    public let coordinate: GeoPoint
    /// 反查得到的地址。`nil` = 还没查到或查不到。
    public let address: String?

    public init(coordinate: GeoPoint, address: String? = nil) {
        self.coordinate = coordinate
        self.address = address
    }

    /// 展示文案：有地址用地址，没有退回坐标。
    ///
    /// 坐标保留 5 位小数（约 1.1 米精度）—— 再多是假精度，
    /// `CLLocationCoordinate2D` 本身也到不了那个量级。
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
    ///
    /// 与 `displayText` 分工：后者给地图页内部选点过程展示（坐标兜底可保留），
    /// 前者给「回填到表单行」的场景——行里只出现占位文案，坐标走 detail 行。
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
    ///
    /// 这是**操作指引**而不是错误：用户第一次打开时地图上什么都没有，
    /// 不告诉他怎么落点，他会以为组件坏了。
    public static var hint: String { L10n.text("map.picker.hint") }

    public static var swap: String { L10n.text("map.picker.swap") }
    public static var confirm: String { L10n.text("map.picker.confirm") }
    public static var back: String { L10n.text("map.picker.back") }
    public static var resolving: String { L10n.text("map.picker.resolving") }

    // 定位相关（本页主功能）
    public static var useCurrentLocation: String { L10n.text("map.picker.useCurrentLocation") }
    public static var locating: String { L10n.text("map.picker.locating") }
    public static var locatingHint: String { L10n.text("map.picker.locatingHint") }
    public static var enableLocation: String { L10n.text("map.picker.location.enable") }
    public static var deniedMessage: String { L10n.text("map.picker.location.denied") }
    public static var restrictedMessage: String { L10n.text("map.picker.location.restricted") }
    /// 超时 / 暂时拿不到 —— **可重试**，且不是「本机受限」。
    ///
    /// 与 `restrictedMessage` 必须分开：那句话会让用户去翻系统定位设置，
    /// 而超时的时候设置里一切正常。用户翻完发现没问题，只会更困惑。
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
    ///
    /// 为什么借 `a11y.close` 而不新造一个 `a11y.clear`：新 key 要动
    /// `localization/` 下的 catalog 与 7 个产物，而那些文件不在本卡边界内。
    /// 语义上也说得通 —— 这个按钮做的事就是「结束这段输入」，
    /// 与关闭一个临时面板同义。若以后有多个地方需要「清空」，再单独提 key。
    public static var searchClear: String { L10n.text("a11y.close") }

    /// 全部文案，供测试断言「无身份名词」「全部已解析」。
    public static var allStrings: [String] {
        [
            distance("12.4 km", "18 min"),
            pickup, dropoff, hint, swap, confirm, back, resolving,
            useCurrentLocation, locating, locatingHint, enableLocation,
            deniedMessage, restrictedMessage, unavailableMessage,
            servicesDisabledMessage, imprecise, retryLocation,
            searchPlaceholder, searchHint, searching, searchNoResult,
            searchFailed, searchRetry, searchUseTyped, searchClose, searchClear,
        ]
    }
}

// MARK: - 定位提示条

/// 页顶那条定位提示。
///
/// 五种形态，每种给**不同的动作**（这是卡面「五件事」里第一件）：
///
/// | 形态 | 动作 |
/// |---|---|
/// | 已授权且有精确位置 | 不显示 |
/// | 已授权但精度 >100m | 只提示，不拦 —— 位置仍可用，只是建议微调 |
/// | 定位中 | 不显示动作，只说正在定位 |
/// | 被拒（denied） | 「开启定位」→ 跳系统设置 |
/// | 受限（restricted）/ 服务关闭 | 只说明，**不给设置入口** —— 去了也改不了 |
/// | 失败且可重试 | 「重试」 |
///
/// 为什么 restricted 不给设置入口：`LocationAuthorization.shouldOfferSettingsShortcut`
/// 已经算好了这件事，本文件直接用它，不自己判 `== .denied`。
struct LocationBanner: View {

    let state: LocationState
    let isPreciseEnough: Bool
    let onOpenSettings: () -> Void
    let onRetry: () -> Void

    var body: some View {
        if let content = content {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                Image(systemName: content.symbol)
                    .font(AppFont.caption)
                    .foregroundStyle(content.tint)
                    .frame(width: AppSpacing.lg)
                    .accessibilityHidden(true)

                Text(content.message)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: AppSpacing.xs)

                if let action = content.action {
                    // 用 AppButton 而不是裸 Button（门禁 G-14）
                    AppButton(action.title, style: .text) {
                        action.handler()
                    }
                    .fixedSize()
                }
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(AppColor.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(content.tint, lineWidth: AppStroke.hairline)
            )
        }
    }

    /// 提示条的强调色用 `danger`。
    ///
    /// `AppColor` 里没有 `warning` 这个 token（只有 primary/onPrimary/surface/
    /// border/text*/tileFill/canvas/danger/primaryContainer/outline/success/
    /// progress/info/glassHairline）。这里要的是「需要你动手」的视觉优先级，
    /// 而 `danger` 是现有 token 里唯一具备该优先级的 —— 它在这条提示里的含义
    /// 是「这件事挡住了主功能」，不是「出错了」。
    ///
    /// 若将来补了正式 `warning` token，这里应换过去：两者语义本就不同。
    private struct Content {
        let symbol: String
        let tint: Color
        let message: String
        let action: Action?
    }

    private struct Action {
        let title: String
        let handler: () -> Void
    }

    /// 根据状态算提示条内容。返回 nil = 不显示。
    ///
    /// 用 `LocationState.fix` / `.canRetry` / `LocationAuthorization.shouldOfferSettingsShortcut`
    /// 这些**已经算好的属性**，不自己写 switch —— 自己写必然漏分支。
    private var content: Content? {
        switch state {
        case .idle:
            return nil

        case .locating:
            return Content(
                symbol: AppIcon.Field.clock,
                tint: AppColor.textSecondary,
                message: MapPickerCopy.locatingHint,
                action: nil
            )

        case .located:
            // 有位置就不需要「去开启」了；只在精度不够时给一句提示。
            guard !isPreciseEnough else { return nil }
            return Content(
                symbol: AppIcon.Field.warning,
                tint: AppColor.textSecondary,
                message: MapPickerCopy.imprecise,
                action: nil
            )

        case .unauthorized(let authorization):
            // 只有 denied 才给设置入口 —— restricted 去了也改不了，
            // 给了等于骗用户走一趟。这个判断由 Domain 提供，不在这里重写。
            if authorization.shouldOfferSettingsShortcut {
                return Content(
                    symbol: AppIcon.Field.warning,
                    tint: AppColor.danger,
                    message: MapPickerCopy.deniedMessage,
                    action: Action(title: MapPickerCopy.enableLocation) { onOpenSettings() }
                )
            }
            return Content(
                symbol: AppIcon.Field.info,
                tint: AppColor.textSecondary,
                message: MapPickerCopy.restrictedMessage,
                action: nil
            )

        case .failed(let failure):
            // ⚠️ 2026-12-13（T338）修一个**误报**，改之前这里对三种失败共用
            // `restrictedMessage`（「本机定位受限，请在地图上选点」）。
            //
            // 当时的理由是「文案差异只在技术原因，而技术原因对用户没有用」——
            // **这句话是错的**。「本机定位受限」不是技术原因，是一个**具体的因果判断**：
            // 它会让用户去系统设置里翻定位权限，然后发现一切正常，于是更困惑。
            // 而超时是暂时的，等一下就好的事被说成「受限」，会让人以为功能坏了。
            //
            // 更糟的是这个误报是**超时机制接进来之后才出现的**：T326 之前
            // `.failed(.timedOut)` 根本不会走到这里（永远转圈），加了超时之后
            // 每一次正常的慢定位都被报成「受限」。
            //
            // 所以现在按 failure 分三档，各有各的可操作结论：
            //   · .timedOut / .temporarilyUnavailable → 暂时拿不到，**可重试**
            //   · .servicesDisabled                 → 整机开关关了，去设置能改
            //   · .other                            → 兜底，同上（可重试那句）
            // 真·受限（`.restricted`）走上面的分支，仍然报「本机定位受限」——那条是对的，
            // 因为受限在系统设置里确实改不了，告诉用户去翻设置才是骗他。
            //
            // 谁要把这三档合并回一句，先看这段和 `map.picker.location.*` 的三条 key：
            // 合并的代价是「暂时不通」被说成「永久受限」。
            //
            // 分档**只用一次 switch 决定文案**，可重试与否仍旧交给 `failure.isRetryable`
            // —— 那个判断在 Domain 里，页面不重写（`LocationFailure` 新增 case 时
            // 只改一处）。`MapPickerSnapshotTests.testUsesProvidedStateHelpers` 守这条。
            let message: String
            switch failure {
            case .servicesDisabled:
                // 开关在用户手里，但重试一百次也不会打开它 —— 只说明不给重试。
                message = MapPickerCopy.servicesDisabledMessage
            case .timedOut, .temporarilyUnavailable:
                message = MapPickerCopy.unavailableMessage
            case .other:
                // 不认识的失败不假装「受限」——那是确定的错误结论；也不假装能好。
                message = MapPickerCopy.unavailableMessage
            }

            // 可重试 → 给「重试」；不可重试 → 不给按钮（给错按钮比不给更糟：
            // 用户点三次重试都失败，会以为 App 坏了）。
            if failure.isRetryable {
                return Content(
                    symbol: AppIcon.Field.warning,
                    tint: AppColor.danger,
                    message: message,
                    action: Action(title: MapPickerCopy.retryLocation) { onRetry() }
                )
            }
            return Content(
                symbol: AppIcon.Field.info,
                tint: AppColor.textSecondary,
                message: message,
                action: nil
            )
        }
    }
}

// MARK: - 内容层（可离屏渲染，不含地图）

/// 定位提示条 + 距离胶囊 + 起终点行 + 确认卡。**不含 `Map`**，所以能拍基线。
public struct MapPickerContent: View {

    private let pickup: MapPickerPoint?
    private let dropoff: MapPickerPoint?
    private let role: MapPickerRole
    /// 单字段模式（T410）：非 nil 时只渲染该字段那一行，另一字段不出现。
    /// nil = 双点旧行为（两行 + 互换 + 双点齐才可确认），既有基线据此不变。
    /// 用户定稿动线是「点哪行只改哪行」：另一字段在单字段页里出现本身就是错。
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
            LocationBanner(
                state: locationState,
                isPreciseEnough: locationState.fix?.isPreciseEnoughToUse ?? true,
                onOpenSettings: onOpenSettings,
                onRetry: onRetryLocation
            )

            if let distanceText, let durationText {
                distanceCapsule(distanceText, durationText)
            }

            useCurrentLocationButton
            pointsCard
            actions
        }
    }

    // MARK: - 一键设为取件点（卡面第 ⑤ 条）

    /// 「用我的当前位置」—— **一等按钮**，不是藏在长按里。
    ///
    /// 为什么它必须显眼：用户说定位是主功能。那么「把我现在的位置设为取件点」
    /// 就是这一页最高频的动作 —— 藏在长按或二级菜单里等于没有。
    ///
    /// 没有可用位置时**禁用而不是隐藏**：隐藏会让这个入口消失，
    /// 用户不知道本来有这个能力；禁用 + 上方提示条说明原因，他知道该怎么恢复。
    private var useCurrentLocationButton: some View {
        AppButton(
            MapPickerCopy.useCurrentLocation,
            style: .tinted,
            isEnabled: hasUsableFix
        ) {
            onUseCurrentLocation()
        }
    }

    /// 是否有可直接使用的定位。
    ///
    /// 只看「拿到了位置」，**不要求精度够** —— 精度不够时提示用户微调即可，
    /// 因为让用户先精确走一百米再点按钮是没有道理的。
    private var hasUsableFix: Bool {
        locationState.fix != nil
    }

    // MARK: - 距离胶囊（M-03-07）

    /// `12.4 km · 18 min`。两个值都由调用方给。
    ///
    /// **组件不调 `MKDirections` 自己算** —— 必须与真正下单时那套口径一致，
    /// 否则用户看到 12.4 km、下单后系统算 14 km。
    ///
    /// 任一值缺失时整块不显示：只显示「12.4 km」没有时长，
    /// 或「— · 18 min」，都比不显示更让人困惑。
    private func distanceCapsule(_ distance: String, _ duration: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: AppIcon.Field.distance)
                .font(AppFont.captionSmall)
                .accessibilityHidden(true)
            Text(MapPickerCopy.distance(distance, duration))
                .font(AppFont.subheadline)
                .monospacedDigit()
        }
        .foregroundStyle(AppColor.textPrimary)
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .background(Capsule(style: .continuous).fill(AppColor.surface))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(AppColor.border, lineWidth: AppStroke.hairline)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - 起终点两行 + 互换

    private var pointsCard: some View {
        CardContainer {
            VStack(spacing: 0) {
                if let singleFieldRole {
                    pointRow(role: singleFieldRole, point: point(for: singleFieldRole))
                } else {
                    pointRow(role: .pickup, point: pickup)

                    Rectangle()
                        .fill(AppColor.border)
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

    /// 单字段模式下确认只要求锁定字段那一点；双点模式仍要求两点齐。
    private var canConfirm: Bool {
        if let singleFieldRole {
            return point(for: singleFieldRole) != nil
        }
        return pickup != nil && dropoff != nil
    }

    /// 起终点互换（M-03-06）：**只在两点都已落下时出现**。
    ///
    /// 只选了一个点时「互换」没有意义（等于把唯一那个点挪到另一个槽），
    /// 画出来只会让人点一下发现没变化。
    private var canSwap: Bool {
        pickup != nil && dropoff != nil
    }

    private var swapButton: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: AppIcon.Field.route)
                .font(AppFont.caption)
                .accessibilityHidden(true)
            Text(MapPickerCopy.swap)
                .font(AppFont.caption)
        }
        .foregroundStyle(AppColor.primary)
        .frame(maxWidth: .infinity, minHeight: AppTouchTarget.minimum)
        .contentShape(Rectangle())
        .onTapGesture { onSwap() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MapPickerCopy.swap)
        .accessibilityAddTraits(.isButton)
    }

    /// 一行起终点。
    ///
    /// 未落点时显示操作指引而不是空白 —— 空白行看起来像加载失败。
    private func pointRow(role rowRole: MapPickerRole, point: MapPickerPoint?) -> some View {
        let isActive = rowRole == role

        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: rowRole.symbol)
                .font(AppFont.caption)
                .foregroundStyle(rowRole.tint)
                .frame(width: AppSpacing.xl, height: AppSpacing.xl)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(rowRole.label)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)

                if let point {
                    Text(point.displayText)
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(isActive ? MapPickerCopy.hint : MapPickerCopy.resolving)
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textDisabled)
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
                // 双点模式两个点都落下才能确认（只有一个点就下单等于把终点留空）；
                // 单字段模式只看锁定字段那一点（T410）。
                isEnabled: canConfirm
            ) {
                onConfirm()
            }

            AppButton(MapPickerCopy.back, style: .text) {
                onBack()
            }
        }
    }
}

// MARK: - 外壳（地图 + 内容层）

/// 完整的地图选点组件：`Map` + 上层内容 + 定位相机跟随。
///
/// 地图在 `ImageRenderer` 里是 MapKit 的黄底红弧占位图，所以基线由
/// `MapPickerContent` 承担，地图本身靠模拟器截图验收。
public struct MapPickerView: View {

    // MARK: 状态

    /// 相机位置。首帧是吉隆坡（M-03-01：打开即渲染底图）。
    @State private var camera: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 3.1333, longitude: 101.6952),
            span: MKCoordinateSpan(latitudeDelta: 0.055, longitudeDelta: 0.055)
        )
    )

    @State private var pickup: MapPickerPoint?
    @State private var dropoff: MapPickerPoint?
    @State private var role: MapPickerRole = .pickup

    /// 单字段模式锁定的字段（T410）。非 nil 时：只渲染该行、落点不切 role、
    /// 确认只要求该字段那一点并走 `onConfirmSingle`。
    /// 双点旧入口保持 nil，行为与加此字段前逐字一致。
    private let lockedRole: MapPickerRole?
    private let initialPoint: MapPickerPoint?
    @State private var locationState: LocationState = .idle
    @State private var isResolving = false

    /// 反查任务句柄。新一次拖动会取消上一次未完成的查询 ——
    /// 不取消的话，慢的那次后返回会覆盖新地址（用户看到旧位置的地名）。
    @State private var geocodeTask: Task<Void, Never>?

    /// 是否已经跟随过一次相机。
    ///
    /// **只跟随第一次**：之后用户可能自己拖过地图，再强行居中会把他
    /// 刚拖到的位置弹走。这个标志就是为了让「跟随」发生在该发生的那一次。
    @State private var hasFollowedCamera = false

    /// 拖动中的临时坐标（M-03-04 拖动微调）。
    @State private var draggingCoordinate: GeoPoint?

    /// 搜索输入框是否处于展开状态（T389）。
    ///
    /// 单独一个标志而不是看 `searchModel.phase`：选中一条之后输入框里还留着
    /// 那个地名，此时 `phase` 会回到 `.idle`，但列表必须已经收起 —— 用
    /// 「输入非空」判断会让列表在选中后重新弹出来。
    @State private var isSearchExpanded = false

    /// 上一次从建议里选中、并写回输入框的那个地名（T389）。
    ///
    /// 用来判断「输入框里的字是用户打的，还是我们替他填的」：
    /// 相等就说明这是选中结果，列表必须收起。
    ///
    /// ⚠️ 为什么不用「置位 → 写入 → 复位」的瞬时标志：`onChange` 不是同步触发的，
    /// 等它执行时标志已经复位了 —— 实测那样改完列表仍然会重新弹出。
    /// 必须用**状态**判断，不能用**时序**判断。
    @State private var lastSelectedName: String?

    /// 搜索状态机（T389）。
    ///
    /// 直接用 `AddressSearchPanel` 里那个 `AddressSearchModel`，**没有另写一套** ——
    /// 它的 `query` 可写、`didSet` 自动触发 `MKLocalSearchCompleter`，
    /// 正是原地打字需要的东西。本次改动只是把输入控件从 sheet 搬到页面上。
    @StateObject private var searchModel = AddressSearchModel()

    /// 搜索条焦点（T410 补正①）：经 AppSearchField 透传给 bareInput 的宿主绑定。
    /// 选中建议 / 点 Confirm 时置 false 收键盘（T408 走查实证）。不要页面层叠 `.focused`。
    @FocusState private var isSearchFocused: Bool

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
    ///
    /// - 选完不自动切到另一字段，另一字段在本页不出现；
    /// - 点地图 / 拖拽 / 搜索 / 一键定位都只落到锁定字段；
    /// - 确认只需该字段那一点，回调 `onConfirmSingle` 后由调用方关页回填，
    ///   不要求双点齐。本组件不自己关页（与双点契约一致，关页是调用方的事）。
    /// - `initialPoint`：进页时该字段已有值（用户改单字段）就带进来回显，
    ///   不预填等于每次改地址都要重选一遍。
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
                overlayContent
                // 搜索入口压在**地图顶部**（T338 建立，T389 改成真输入框）。
                //
                // 为什么放在 `ZStack(alignment: .top)` 而不是塞进底部面板：
                // 底部面板是「已选了什么」的汇总区，搜索是「还没选」时的入口，
                // 两者不该争同一块位置（键盘一弹，底部那块会被压掉）。
                //
                // ── T389：从「按钮」改成「就地输入」 ──
                //
                // 这里原来是个 `Button`，画成输入框的样子（圆角底 + 放大镜 +
                // 灰色占位文字），点下去跳到另一个整页面板。写它的理由当时是：
                //
                //   > 为什么不就地输入：地图只剩一半高度，建议列表会盖住地图，
                //   > 用户看不出「我选的这条在哪个位置」。
                //
                // **那个取舍有道理，但代价不对。** 用户看到输入框、手指点上去、
                // 结果跳走 —— 这不是不好看，是**不符合预期**。而且那个担心
                // 只在「打字时」成立：打字时用户还没选；一旦选中，列表收起、
                // 地图回来、图钉落在那个位置，看得见。
                //
                // 用「不能让列表盖地图」换「不能打字」不划算 —— 前者是一瞬间的
                // 观感问题，后者是「这个控件根本不工作」。
                searchEntry
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.sm)
            }
        }
        .task { await startLocation() }
        .onDisappear { geocodeTask?.cancel() }
        // 选中建议：先收列表，再把地名写回输入框，最后走与「点地图」同一条落点路径。
        .onChange(of: searchModel.query) { _, newValue in
            // 用户把内容删空了 → 列表收起，地图露出来。
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                isSearchExpanded = false
                return
            }
            // 打了字就展开。`.idle` 时 completer 还没回调，列表此刻是空的，
            // 但 `showsList` 在 `.idle` 返回 false，所以不会闪一个空框。
            //
            // 「选中后写回地名」那次也会走到这里，但 `showsSuggestions` 会用
            // `lastSelectedName` 把列表挡掉，所以不需要在这里判时序。
            isSearchExpanded = true
        }
    }

    // MARK: - 搜索（T338 建立 / T389 改成原地输入）

    /// 顶部的搜索条。**就地输入**，打字时建议列表向下展开并覆盖地图。
    ///
    /// 原来这里是个 `Button`（长得像输入框），T389 按用户实测反馈改成真 `TextField`。
    /// 搜索能力没有重写 —— 复用的是 `AddressSearchModel` 的
    /// `MKLocalSearchCompleter`，本页只负责把输入与建议画在正确的位置。
    ///
    /// 组件是 `AppSearchField`（`OnwayUIKit/Components`），不是本页私有：
    /// `MapPickerView` 在寄件侧与承运侧各被调用一次，这段 UI 天然共用。
    private var searchEntry: some View {
        AppSearchField(
            text: $searchModel.query,
            results: showsSuggestions ? searchModel.suggestions.map(\.title) : [],
            details: showsSuggestions ? searchModel.suggestions.map(\.subtitle) : [],
            status: fieldStatus,
            copy: searchFieldCopy,
            onSelect: { index in selectSuggestion(at: index) },
            onClear: {
                // `text` 已经被组件清空；这里只负责收起列表，
                // 并让 completer 停止上一次查询（`query` 的 didSet 会处理）。
                isSearchExpanded = false
            },
            onRetry: {
                // 重发同一次查询：把 query 原样写回，触发 `didSet` 里的 schedule。
                let current = searchModel.query
                searchModel.query = ""
                searchModel.query = current
            },
            isFocused: Binding(get: { isSearchFocused }, set: { isSearchFocused = $0 })
        )
    }

    /// 建议列表该不该展开。
    ///
    /// 两个条件都要满足：用户确实在打字（`isSearchExpanded`），
    /// 且输入框里的内容**不是**我们刚刚替他填进去的那个选中地名。
    ///
    /// 第二条是这个函数存在的理由：选中一条之后我们把 `query` 写成那个地名，
    /// 而地名本身又能搜出它自己（搜「Mid Valley Megamall」会出一串
    /// 「Mid Valley Megamall / BBQ Town Mid Valley Megamall / AEON ...」），
    /// 不挡就会「点了一条 → 收起 → 立刻又弹出来」，用户以为没选中。
    ///
    /// 用户接着打字时 `query` 就变了，第二条不成立，列表自然重新展开。
    private var showsSuggestions: Bool {
        guard isSearchExpanded else { return false }
        if let last = lastSelectedName, searchModel.query == last { return false }
        return true
    }

    /// `AddressSearchModel.Phase` → `AppSearchField` 的阶段。
    ///
    /// 为什么要转：`AppSearchField` 在 `OnwayUIKit`，不能依赖 `OnwayUI` 里的
    /// 搜索模型类型（反向依赖不成立）。两者语义一一对应。
    private var fieldStatus: AppSearchStatus {
        switch searchModel.phase {
        case .idle: return .idle
        case .searching: return .searching
        case .results: return .results
        case .noResult: return .noResult
        case .failed: return .failed
        }
    }

    /// 喂给 `AppSearchField` 的文案。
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

    /// 点某条建议 → 收起列表、写回地名、落点。
    private func selectSuggestion(at index: Int) {
        guard index < searchModel.suggestions.count else { return }
        let completion = searchModel.suggestions[index]

        // 先收列表：用户点了就是要看地图上的结果，不是继续看列表。
        isSearchExpanded = false

        // `resolve` 是回调式的，返回的是**已经带坐标的** `AddressSearchResult` ——
        // 不用自己拼，也不用手动发 `MKLocalSearch`。
        //
        // 注意它失败时会把 `coordinate` 留成 nil（地名可信、坐标缺了）。那种情况
        // 交给 `applySearchResult` 的 `guard let coordinate` 挡掉：地图页的价值是
        // 「这一点在地图上」，没有坐标就没有点可落。
        searchModel.resolve(completion) { result in
            // 输入框显示选中的地名（而不是用户打的那几个字）。
            //
            // 先记下这个名字再写：`showsSuggestions` 看到「输入内容 == 上次选中」
            // 就知道这是选中结果而不是新输入，于是不展开列表。
            lastSelectedName = result.name
            searchModel.query = result.name

            // 与「点地图」走同一条落点路径（marker + 反查 + 相机），
            // 所以两种方式的结果完全一致。
            applySearchResult(result)
            isSearchFocused = false
        }
    }

    /// 搜索选中一条 → 落到当前角色上。
    ///
    /// **拿不到坐标就不落点**：地图页的价值是「这一点在地图上」，没有坐标
    /// 就没有点可落。这与地址页不同（地址页只要有文字就能用），所以在函数
    /// 开头就挡掉，而不是让 marker 画在 (0,0)。
    ///
    /// （T389 之后本页不再有整页面板，`AddressSearchPanelCopy` 那份文案
    /// 也随之删掉了 —— 面板仍被地址页 `SendPlaceView` 使用，只是本页不用了。）
    private func applySearchResult(_ result: AddressSearchResult) {
        guard let coordinate = result.coordinate,
              let point = GeoPoint(
                  latitude: coordinate.latitude,
                  longitude: coordinate.longitude
              )
        else { return }

        let target = role
        // 地名已经有了，不必再反查一次 —— 反查只会拿回同一个名字，
        // 却要多等一次网络。直接带上搜索结果里的名字构造落点。
        let picked = MapPickerPoint(coordinate: point, address: result.name)

        switch target {
        case .pickup:
            pickup = picked
            // 与点地图落点一致：取件点定好后自动切到卸货点。
            // 单字段模式（T410）不切：另一字段在本页不存在，切过去只会落错槽。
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

    /// 首帧读授权 + 请求一次定位 + 订阅更新流。
    private func startLocation() async {
        // 先同步读一次授权：首帧就要知道该显示蓝点还是「开启定位」提示。
        let authorization = await locationProvider.authorization()
        locationState = .unauthorized(authorization)

        // 请求一次定位。未决定时实现层会先弹权限框（协议约定）。
        locationState = await locationProvider.currentLocation()

        // 再订阅更新流：拖动地图时蓝点要跟着动。
        // 用 `for await` 而不是回调 —— 页面消失时任务取消即停止监听，
        // 回调式写法漏移除监听会让已销毁的页面继续收更新。
        for await state in locationProvider.locationUpdates() {
            locationState = state
            followCameraIfNeeded(state)
        }
    }

    /// 相机跟随（卡面第 ② 条）。
    ///
    /// 拿到定位后把地图**居中到当前位置**，而不是停在吉隆坡市中心 ——
    /// 用户看到的应该是自己，不是一座他可能不在的城市。
    ///
    /// 只跟随一次：之后用户可能自己拖过地图，再强行居中是把他刚拖到的地方弹走。
    private func followCameraIfNeeded(_ state: LocationState) {
        guard !hasFollowedCamera, let fix = state.fix else { return }
        hasFollowedCamera = true

        // span 取「精度够用时近距离、不够用时更宽」：
        //   精度 50m → span 约 0.008（约 900m 视野），街区级
        //   精度 500m → span 约 0.02（约 2.2km 视野），城区级
        // 不做成固定 span：精度差时用街区级视野，用户会以为定位很准。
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

    /// 用当前位置设为取件点（卡面第 ⑤ 条）。
    ///
    /// 与长按落点是同一套后续动作：落点 + 反查地址。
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
            // 蓝点用系统 `UserAnnotation`，不自己画圆（卡面第 ③ 条）。
            // 自绘的圆不会随朝向、精度圈变化 —— 而用户认得的正是系统那个蓝点。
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
        // 点选（T319）：轻点地图任意位置即落点。
        //
        // 为什么必须加这一条 —— 实测（2026-12-13，iPhone 17 Pro Max / iOS 26）：
        //   · 轻点地图 → **完全没反应**，图钉不动、地址不变；
        //   · 长按 800ms → 能落点、能反查。
        //
        // 也就是说功能没坏，是**只有长按这一条路**。而「点哪里选哪里」是所有人
        // 对地图选点的第一直觉 —— 用户点了没反应，得到的信息就是「选不了地点」。
        // 空态提示写在底部小字里，第一眼看地图的人不会去读它。
        //
        // `SpatialTapGesture` 而非 `.onTapGesture {}`：要的是点击的**坐标**，
        // 后者只给「被点了」这件事。iOS 17+ 可用（本包 platforms: .iOS(.v17)）。
        .simultaneousGesture(
            SpatialTapGesture(coordinateSpace: .local)
                .onEnded { value in
                    drop(at: value.location, proxy: proxy)
                }
        )
        // 长按后拖动 = 微调（M-03-04）：实时显示将要落下的位置。
        //
        // ⚠️ 用 `simultaneousGesture` 而不是 `gesture`（T319 实测的第二个根因）：
        // 原来是 `.gesture(LongPress.sequenced(before: Drag))`，它会**抢走**
        // MapKit 自己的平移手势 —— 实测左右滑动 300pt 后，地图上所有地名标注的
        // 屏幕坐标一个都没变，说明地图根本没动。
        // 地图拖不动是比「点不了」更严重的问题：用户既选不了点，也挪不到想去的位置。
        //
        // `simultaneousGesture` 让两者共存：MapKit 正常平移缩放，长按拖动同时可用于微调。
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
                    // 拖动结束才落点 + 反查（拖动过程中每帧反查会被限流）
                    drop(at: drag.location, proxy: proxy)
                }
        )
    }

    /// 落点：屏幕坐标 → 地理坐标 → 写入当前角色 → 反查地址。
    private func drop(at point: CGPoint, proxy: MapProxy) {
        guard let location = proxy.convert(point, from: .local) else { return }
        guard let coordinate = GeoPoint(
            latitude: location.latitude,
            longitude: location.longitude
        ) else { return }

        // 先落点、后反查：反查可能失败或很慢，但点应该立刻出现在地图上。
        // 反过来的话（查完再落点）用户会看到长按后几百毫秒没反应。
        let placeholder = MapPickerPoint(coordinate: coordinate, address: nil)
        let target = role

        switch target {
        case .pickup:
            pickup = placeholder
            // 取件点落下后自动切到卸货点：用户的下一个动作必然是选终点。
            // 单字段模式（T410）不切：锁定的就是这一个字段，没有「下一个」。
            if lockedRole == nil { role = .dropoff }
        case .dropoff:
            dropoff = placeholder
        }

        reverseGeocode(coordinate: coordinate, for: target)
    }

    /// 反查地址（技术点 ②：debounce，不每帧调）。
    ///
    /// `CLGeocoder` 有速率限制，拖动过程中每帧调用会被限流并返回 nil。
    /// 这里等 400ms 稳定后再查一次，且**取消上一次未完成的查询**。
    private func reverseGeocode(coordinate: GeoPoint, for target: MapPickerRole) {
        geocodeTask?.cancel()
        isResolving = true

        geocodeTask = Task {
            // debounce 窗口。400ms 是卡面给的区间（300–500ms）中值：
            // 太短盖不住抖动，太长用户会觉得点了没反应。
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }

            let address = await Geocoder.shared.address(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
            guard !Task.isCancelled else { return }

            isResolving = false
            guard let address else { return }  // 反查失败保持坐标显示，不编地名

            let updated = MapPickerPoint(coordinate: coordinate, address: address)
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
            .background(
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(AppColor.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(AppColor.border, lineWidth: AppStroke.hairline)
            )
            .padding(AppSpacing.md)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    // MARK: - 动作

    /// 起终点互换（M-03-06）：**不重新选点**，只是两个槽的内容对调。
    ///
    /// 「我起终点填反了」是最常见的一次性错误，重新选点会让用户白丢一次操作。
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

    /// 跳系统设置里本 App 的定位页。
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

    /// 重试定位。
    private func retryLocation() {
        Task {
            locationState = await locationProvider.currentLocation()
        }
    }

    // MARK: - 标记

    /// 地图标记。P 与 D 颜色不同（M-03-05），当前选中那一个放大。
    private func marker(role markerRole: MapPickerRole, isActive: Bool) -> some View {
        Image(systemName: markerRole.symbol)
            .font(AppFont.caption)
            .foregroundStyle(AppColor.onPrimary)
            .frame(
                width: isActive ? AppTouchTarget.minimum : AppSpacing.xl,
                height: isActive ? AppTouchTarget.minimum : AppSpacing.xl
            )
            .background(Circle().fill(markerRole.tint))
            .overlay(Circle().strokeBorder(AppColor.surface, lineWidth: AppStroke.hairline))
            .accessibilityHidden(true)
    }
}

// MARK: - 坐标桥接

extension GeoPoint {
    /// 转成 MapKit 的坐标类型。
    ///
    /// 放在本文件而不是 `OnwayDomain`：领域层不 import MapKit
    /// （分层铁律：Domain 不知道地图存在），桥接属于 UI 层的事。
    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

// MARK: - 反查

/// 地址反查的单例封装。
///
/// `CLGeocoder` 有速率限制（同一实例短时间内多次调用会返回 nil），
/// 所以**全进程只用一个实例**排队，而不是每次新建一个 ——
/// 新建的实例会绕过限流计数。
actor Geocoder {

    static let shared = Geocoder()

    private let geocoder = CLGeocoder()

    /// 反查一次地址。失败返回 `nil`（调用方退回显示坐标，不编地名）。
    func address(latitude: Double, longitude: Double) async -> String? {
        // 上一次还在跑就先取消：并发查询会直接失败，
        // 而拖动场景必然连续产生查询。
        if geocoder.isGeocoding {
            geocoder.cancelGeocode()
        }

        let location = CLLocation(latitude: latitude, longitude: longitude)
        let placemarks = try? await geocoder.reverseGeocodeLocation(location)
        guard let placemark = placemarks?.first else { return nil }

        // 拼成一行可读地址，顺序从细节到整体 —— 与设计稿
        // `Pavilion KL, Bukit Bintang, 55100 Kuala Lumpur` 同一形态。
        let parts = [placemark.name, placemark.locality, placemark.administrativeArea]
            .compactMap { $0 }
            .filter { !$0.isEmpty }

        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: ", ")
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
