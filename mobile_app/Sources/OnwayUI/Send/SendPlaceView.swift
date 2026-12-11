// OnwayUI —— B2 寄件：取件地与送达地
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页做什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 寄件流程第二步：告诉平台「从哪取、送到哪」。
//
// ⚠ 本期**不做地图选点** —— M-03（地图与选点）尚未实现，这里只有手输。
//    占位文案与 SCREENS B2 一致，等 M-03 落地后再把输入框换成选点器。
//
// ─────────────────────────────────────────────────────────────────
// 三个交互点
// ─────────────────────────────────────────────────────────────────
//   1. 取件地输入 —— 必填
//   2. 送达地输入 —— 必填；未填时**红框高亮**（SCREENS B2 的 S3 落格）
//   3. 对调按钮   —— 两个都有值时才可用（都为空时对调没有意义）
//
// ─────────────────────────────────────────────────────────────────
// 本文件只做三件事
// ─────────────────────────────────────────────────────────────────
//   1. 定义 `SendPlaceDraft`（两个地址，值语义）
//   2. 校验函数 `validate()`（纯函数，可单测）
//   3. 渲染 `SendPlaceContent` + 外壳 `SendPlaceView`
//
// 视觉细节一律走 token；本文件不写裸数值与裸字符串。

import SwiftUI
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

    /// 空串（含全空白）视为未填。
    private func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 提交前的拦截项。返回 nil = 可以往下走。
    ///
    /// 两个字段同时为空时只报一次，不重复刷两条错误 —— 用户看到的第一条
    /// 才是他要处理的；两条并排会让人以为要分别改。
    public func validate() -> String? {
        let p = trimmed(pickup)
        let d = trimmed(dropoff)
        if p.isEmpty { return SendPlaceCopy.errorRequired }
        if d.isEmpty { return SendPlaceCopy.errorRequired }
        return nil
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
}

// MARK: - 内容层

/// B2 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
///
/// 为什么拆：`AppScreen` 内部是 ScrollView 家族，`ImageRenderer` 没有滚动宿主，
/// 整页渲染只剩背景 → 拿不到像素基线（G-16 判 0 张）。内容层是普通 VStack，
/// 可以离屏渲染。
public struct SendPlaceContent: View {

    // MARK: 状态

    @Binding private var draft: SendPlaceDraft

    /// 提交过一次之后才显示行内错误。
    ///
    /// 为什么不一进来就报红：用户还没填就看到「必填」，是在指责他。
    /// SCREENS B2 的 S3 落格写的是「未填时红框高亮」，那个时刻是**尝试提交后**。
    @State private var didAttemptSubmit = false

    private let onNext: (SendPlaceDraft) -> Void

    /// 定位能力。地图选点要把当前位置变成取件点，所以页面必须拿到它。
    private let locationProvider: LocationProviding

    /// 地图选点面板是否展开。
    @State private var isMapPresented = false

    // MARK: 初始化

    public init(
        draft: Binding<SendPlaceDraft>,
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (SendPlaceDraft) -> Void = { _ in }
    ) {
        self._draft = draft
        self.locationProvider = locationProvider
        self.onNext = onNext
    }

    /// 无状态版本，给快照与 Preview 用。
    public init(
        initial: SendPlaceDraft = SendPlaceDraft(),
        locationProvider: LocationProviding = PreviewLocationProvider(),
        onNext: @escaping (SendPlaceDraft) -> Void = { _ in }
    ) {
        self.init(
            draft: .constant(initial),
            locationProvider: locationProvider,
            onNext: onNext
        )
    }

    // MARK: 派生

    private var blocker: String? {
        didAttemptSubmit ? draft.validate() : nil
    }

    private var pickupError: String? {
        blocker != nil && draft.pickup.trimmingCharacters(in: .whitespaces).isEmpty
            ? blocker : nil
    }

    private var dropoffError: String? {
        blocker != nil && draft.dropoff.trimmingCharacters(in: .whitespaces).isEmpty
            ? blocker : nil
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppStepBar(current: 2, total: 4)

            CardContainer {
                VStack(alignment: .leading, spacing: 0) {
                    pickupField
                    AppFormDivider()
                    swapRow
                    AppFormDivider()
                    dropoffField
                }
            }

            // 地图选点入口放在卡片下方、主按钮上方：
            // 它是「另一种填法」，不是下一步动作，所以不该抢主按钮的位置，
            // 也不该跑到卡片上方把两个输入框挤下去。
            mapEntry

            nextButton
            blockerHint
        }
    }

    // MARK: - 地图选点入口（M-03）

    /// 「在地图上选点」按钮。
    ///
    /// **与上面的两个输入框并存，不替换它们** —— 这是 M-03-12 的要求：
    /// 定位或地图不可用时（拒权、服务关闭、模拟器无定位）用户必须还能手打地址。
    /// 若把手工输入换成地图，那批用户就完全用不了这一页。
    private var mapEntry: some View {
        AppButton(SendPlaceCopy.pickOnMap, style: .secondary) {
            isMapPresented = true
        }
        .sheet(isPresented: $isMapPresented) {
            MapPickerView(locationProvider: locationProvider) { pickupPoint, dropoffPoint in
                // 选完自动填回原字段（卡面要求），然后关面板。
                // 用 displayText：有反查地址就用地址，没有就退回坐标 ——
                // 坐标虽然不好看，但它是事实，比留空或编地名诚实。
                draft.pickup = pickupPoint.displayText
                draft.dropoff = dropoffPoint.displayText
                isMapPresented = false
            } onBack: {
                isMapPresented = false
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: - 取件地

    private var pickupField: some View {
        AppFormRow(
            icon: AppIcon.Field.pickup,
            label: SendPlaceCopy.pickupLabel,
            errorMessage: pickupError
        ) {
            AppTextField.bareInput(
                kind: .plain,
                text: $draft.pickup,
                placeholder: SendPlaceCopy.pickupPlaceholder
            )
            .accessibilityLabel(SendPlaceCopy.pickupLabel)
        }
    }

    // MARK: - 送达地

    private var dropoffField: some View {
        AppFormRow(
            icon: AppIcon.Field.dropoff,
            label: SendPlaceCopy.dropoffLabel,
            errorMessage: dropoffError
        ) {
            AppTextField.bareInput(
                kind: .plain,
                text: $draft.dropoff,
                placeholder: SendPlaceCopy.dropoffPlaceholder
            )
            .accessibilityLabel(SendPlaceCopy.dropoffLabel)
        }
    }

    // MARK: - 对调

    /// 两行之间的一枚对调按钮。
    ///
    /// 禁用条件：任一方为空。两边都空时对调是空操作，一边空时对调会把
    /// 已填的那个挪到错误的位置 —— 两种都不该让用户点到。
    private var swapRow: some View {
        HStack {
            Spacer()
            Button {
                let p = draft.pickup
                draft.pickup = draft.dropoff
                draft.dropoff = p
            } label: {
                Image(systemName: AppIcon.Field.swap)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(
                        draft.canSwap ? AppColor.primary : AppColor.textDisabled
                    )
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!draft.canSwap)
            .accessibilityLabel(SendPlaceCopy.swap)
            Spacer()
        }
        .padding(.vertical, AppSpacing.xs)
    }

    // MARK: - 底部按钮

    private var nextButton: some View {
        AppButton(SendPlaceCopy.next, style: .primary) {
            didAttemptSubmit = true
            guard draft.validate() == nil else { return }
            onNext(draft)
        }
    }

    // MARK: - 行内拦截

    @ViewBuilder
    private var blockerHint: some View {
        if let blocker {
            Text(blocker)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.danger)
                .accessibilityLabel(blocker)
        }
    }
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

    public var body: some View {
        AppScreen(
            title: SendPlaceCopy.title,
            subtitle: SendPlaceCopy.subtitle
        ) {
            SendPlaceContent(
                draft: $draft,
                locationProvider: locationProvider,
                onNext: onNext
            )
        }
    }
}

// MARK: - Previews

#Preview("B2 Places") {
    SendPlaceView()
}

#Preview("B2 Places · 已填") {
    SendPlaceView(initial: SendPlaceDraft(pickup: "Subang Jaya", dropoff: "Kuala Lumpur"))
}

// MARK: - 演示用定位桩

/// OnwayUI 层的定位桩：固定吉隆坡市中心。
///
/// 为什么放在 OnwayUI 而不是 App 层：`SendPlaceView` / `CarryRouteView` 的
/// `locationProvider` 参数需要一个默认值，而默认值必须是 **OnwayUI 看得见的类型**。
/// App 层的 `LocationMock` 在另一个模块，这里引用不到。
///
/// 真实场景由 `AppDependencies` 注入（Live 用 `LocationServiceLive`，
/// Mock 用 App 层那个桩），这个只服务于 Preview 与页面的默认参数。
public struct PreviewLocationProvider: LocationProviding {

    /// 吉隆坡市中心，与 `MapPickerView` 默认相机一致。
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
