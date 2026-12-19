// OnwayUI —— 首页地址详情「内容层」（T796 · 方案 B 的底层内容）
//
// ## 方向纠正（用户硬要求，比原卡面优先）
//
// 用户原话：「最好所有弹窗都是基于 iOS 原生 Swift 原生去做的，而不是自己单独做一个新的组件。
// 我想要的是原生组件，然后基于原生组件添加新的东西。」
//
// 所以这个文件**只输出内容，不输出弹窗壳**：
//   · 没有 `.sheet` / `presentationDetents` / `.presentationCornerRadius`；
//   · 没有 grabber、没有自画的关闭按钮、没有抽屉圆角与背景；
//   · 承载它的壳由 Round 2 在 `HomeView` 用原生 `.sheet { NavigationStack { … } }` 挂，
//     标题与关闭走原生 `.toolbar`。
//
// 同理，「搜索」不再自造一层抽屉 —— 直接用既有、已在 `SendPlaceView` / `CarryRouteView`
// 里被原生 `.sheet` 用着的 `AddressSearchPanel`。本文件只提供「点 Address 行」的回调，
// 由调用方决定开哪个原生 sheet。
//
// ## 为什么状态和视图是两个类型
//
// 这一层最怕的事故是：改地址时把用户已填好的楼层 / 姓名 / 电话**顺手清空**。
// 方案 B 之所以安全，是因为底层视图没被销毁 —— 但「不销毁」只保证视图在，
// 不保证**回填的代码没碰别的字段**。所以真正要被守住的是
// `HomeAddressDetailDraft.applyAddressSelection`：它只写地址三字段，
// 另外三个字段连读都不读。这条规则用纯结构体表达，就能被单测逐字验证。
//
// ## 文案为什么注入
//
// 组件库不认任何页面的文案命名空间（与 `AddressSearchPanelCopy` 同一口径）。
// 本卡不改 `Localizable.xcstrings`，文案由调用方注入，于是这里既没有硬编码中文，
// 也不会因为「先占个 key」而污染 catalog。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 侧别

/// 地址属于哪一侧。用于区分「改取件地」与「改送达地」——
/// 两层 sheet 都要带这个，否则回填时不知道该写哪一行。
enum HomeAddressSide: String, Identifiable, Sendable {
    case pickup
    case dropoff

    var id: String { rawValue }
}

// MARK: - 子路由

/// 详情弹窗里能开出的两种子层。
///
/// 用枚举而不是两个 `Bool`：`isSearchPresented` + `isMapPresented` 会组合出
/// 「搜索和地图同时开着」这种非法态（两层 sheet 抢同一个 presentation 槽，
/// SwiftUI 会静默丢掉其中一个，表现为「点了没反应」）。
/// 枚举让「同时开两层」在类型上就构造不出来。
enum HomeAddressEditRoute: Identifiable, Equatable, Sendable {
    case search(HomeAddressSide)
    case map(HomeAddressSide)

    var id: String {
        switch self {
        case .search(let side): return "search-\(side.rawValue)"
        case .map(let side): return "map-\(side.rawValue)"
        }
    }

    var side: HomeAddressSide {
        switch self {
        case .search(let side), .map(let side): return side
        }
    }
}

// MARK: - 草稿

/// 详情弹窗里四个字段的草稿。
///
/// 纯值类型：不持有视图、不发起网络、不读全局状态 —— 所以它能在单测里被逐字验证。
/// `Equatable` 给「有没有改动」判断用，`Sendable` 给 Swift 6 并发检查用。
struct HomeAddressDetailDraft: Equatable, Sendable {

    /// 楼层/单元号上限。与 T791 设计稿的 `n/120` 计数一致。
    static let floorMaxLength = 120

    var addressName: String
    var addressRegion: String
    var coordinate: GeoPoint?
    var floorUnit: String
    var contactName: String
    var contactPhone: String

    init(
        addressName: String = "",
        addressRegion: String = "",
        coordinate: GeoPoint? = nil,
        floorUnit: String = "",
        contactName: String = "",
        contactPhone: String = ""
    ) {
        self.addressName = addressName
        self.addressRegion = addressRegion
        self.coordinate = coordinate
        self.floorUnit = floorUnit
        self.contactName = contactName
        self.contactPhone = contactPhone
    }

    /// 用搜索结果回填地址。
    ///
    /// **只写 `addressName` / `addressRegion` / `coordinate` 三个字段**，
    /// 楼层 / 姓名 / 电话一个都不碰 —— 连读都不读，所以「忘了保留」这种 bug
    /// 在结构上不可能出现（而不是靠调用方记得先备份再恢复）。
    ///
    /// `coordinate` 允许为 `nil`：解析失败时搜索仍会返回可信的地名文字
    /// （见 `AddressSearchResult` 的注释），此时只更新文字。
    mutating func applyAddressSelection(name: String, region: String, coordinate: GeoPoint?) {
        self.addressName = name
        self.addressRegion = region
        self.coordinate = coordinate
    }

    /// 写楼层/单元号，超长自动截断。
    ///
    /// 截断放在这里而不是只在输入框上挂 `onChange`：输入框可以被绕过
    /// （粘贴、程序赋值、未来换成别的控件），而「草稿里永远不超过 120」是数据契约。
    mutating func updateFloorUnit(_ raw: String) {
        floorUnit = String(raw.prefix(Self.floorMaxLength))
    }

    /// 能否确认：地址、姓名、电话去空白后都非空。
    ///
    /// 楼层是选填，不参与判定（T791 的空态设计：Confirm 禁用只是因为这四项没齐）。
    /// 用 `trimmingCharacters` 而不是 `isEmpty`：全空格对用户来说就是「没填」，
    /// 放过去会存进一条看不见的地址。
    var canConfirm: Bool {
        !addressName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !contactName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !contactPhone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - 与首页地址状态的转换（T842 接线）

extension HomeAddressDetailDraft {

    /// 从首页地址状态载入编辑草稿（打开详情弹窗前调用）。
    init(address: HomeSendAddress) {
        self.init(
            addressName: address.name,
            addressRegion: address.region,
            coordinate: address.coordinate,
            floorUnit: address.floorUnit,
            contactName: address.contactName ?? "",
            contactPhone: address.contactPhone ?? ""
        )
    }

    /// 把编辑后的草稿写回首页地址（详情弹窗 `Confirm`）。
    ///
    /// - 地址 / 区域 / 楼层去掉首尾空白后保存（楼层超 120 字已由 `updateFloorUnit` 截断）；
    /// - 联系人姓名与电话必须去空白后非空（`canConfirm` 已拦，这里保持值契约：空的存 `nil`）；
    /// - 坐标原样写回（搜索 / 地图回填时已更新；用户只改楼层联系人时坐标不丢）。
    func applyingToHomeAddress() -> HomeSendAddress {
        let trimmedName = addressName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedRegion = addressRegion.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFloor = floorUnit.trimmingCharacters(in: .whitespacesAndNewlines)
        let optional: (String) -> String? = { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return HomeSendAddress(
            name: trimmedName,
            region: trimmedRegion,
            contactName: optional(contactName),
            contactPhone: optional(contactPhone),
            coordinate: coordinate,
            floorUnit: trimmedFloor
        )
    }
}

// MARK: - 文案

/// 内容层全部可见文案。由调用方注入，组件不认页面文案命名空间。
struct HomeAddressDetailCopy: Sendable {
    /// 弹窗标题（原生 `.toolbar` 的 `navigationTitle`）：Pickup details / Dropoff details。
    var title: String
    var addressLabel: String
    var addressPlaceholder: String
    var floorLabel: String
    var floorPlaceholder: String
    var contactNameLabel: String
    var contactPhoneLabel: String
    var namePlaceholder: String
    var phonePlaceholder: String
    var confirmTitle: String
}

// MARK: - 内容层

/// 地址详情内容（T791 的四字段表单），**不含任何弹窗壳**。
///
/// 结构自上而下：`Address` 触发行 → 楼层 → 联系人姓名 → 联系人电话 → `Confirm`。
/// 承载方式由调用方决定（原生 `.sheet` + `NavigationStack` + `.toolbar`），
/// 所以这里既没有标题、也没有关闭钮、也没有抽屉圆角。
struct HomeAddressEditSheet: View {

    let copy: HomeAddressDetailCopy
    let side: HomeAddressSide
    @Binding var draft: HomeAddressDetailDraft
    /// 点 `Address` 文字行：由调用方开原生 `.sheet` 承载既有 `AddressSearchPanel`。
    let onTapAddress: () -> Void
    /// 点 `Address` 行右侧的地图小钮：由调用方直接开单点 `MapPickerView`（支线快路径）。
    let onTapMap: () -> Void
    /// 点 `Confirm`。
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            addressRow
            floorField
            requiredField(
                label: copy.contactNameLabel,
                text: $draft.contactName,
                placeholder: copy.namePlaceholder
            )
            requiredField(
                label: copy.contactPhoneLabel,
                text: $draft.contactPhone,
                placeholder: copy.phonePlaceholder
            )
            AppButton(copy.confirmTitle, style: .primary, isEnabled: draft.canConfirm, glass: true) {
                onConfirm()
            }
            .padding(.top, AppSpacing.xs)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Address 行

    /// `Address` 行：**文字区可点**（开搜索）+ **右侧地图小钮**（直接选点）。
    ///
    /// 两个入口并存是 T793 §「从主页的两个入口怎么衔接」的定案：
    /// 点文字 = 改地址（顺带能改联系人）；点地图钮 = 「我已经知道在哪，只想挪个点」的快路径。
    /// 两者最终都落到同一个选点/搜索闭环，区别只是少一层。
    private var addressRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(copy.addressLabel)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)

            // 两个入口都用 `onTapGesture` + `contentShape`，不用裸 `Button`：
            // 页面层禁原生 `Button`（G-14，与 HomeContent 的可点行同一做法），
            // 而 `AppButton` 只收 title + symbol，装不下「文字 + 箭头」这种自定义行。
            // T804：改走 `AppPlainButton`（原生 Button + `.plain`），按钮语义由系统给。
            HStack(spacing: AppSpacing.sm) {
                AppPlainButton(action: onTapAddress) {
                    HStack(spacing: AppSpacing.sm) {
                        Text(displayAddress)
                            .appGlassType(.t15)
                            .foregroundStyle(
                                draft.addressName.isEmpty ? AppGlassColor.ink3 : AppGlassColor.ink
                            )
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .layoutPriority(1)

                        AppGlyphView(.chevronRight, size: 13, weight: .semibold)
                            .foregroundStyle(AppGlassColor.ink3)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("\(copy.addressLabel), \(displayAddress)")

                // 右侧地图小钮：32pt 视觉 + 44pt 热区（与 HomeContent 的地图钮同一口径）。
                AppPlainButton(action: onTapMap) {
                    AppGlyphView(.map, size: 18, weight: .semibold)
                        .foregroundStyle(AppGlassColor.teal)
                        .frame(width: AppSpacing.xxl, height: AppSpacing.xxl)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(copy.addressLabel)
                .accessibilityHint(copy.addressPlaceholder)
            }
            .padding(.leading, AppSpacing.md)
            .padding(.trailing, AppSpacing.sm)
            // 行高取 `AppTouchTarget.minimum`（44pt）：T791 设计稿的 46pt 是由
            // 「12 + 22 行高 + 12」推出来的，但它不是 4pt 网格上的值、也没有对应 token；
            // 44 是 HIG 最小触控目标、同时是本仓既有 token，视觉差 2pt 不可辨。
            .frame(height: AppGlassControlMetrics.controlHeight)
            .glassSurface(.glassStrong, radius: AppGlassRadius.field)
        }
    }

    /// 有地名时显示「地名 · 区域」，否则显示占位。
    private var displayAddress: String {
        let name = draft.addressName.trimmingCharacters(in: .whitespacesAndNewlines)
        let region = draft.addressRegion.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return copy.addressPlaceholder }
        return region.isEmpty ? name : "\(name) · \(region)"
    }

    // MARK: 楼层

    /// 楼层/单元号：选填，带 `n/120` 等宽计数。
    private var floorField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            AppTextField(
                label: copy.floorLabel,
                text: Binding(
                    get: { draft.floorUnit },
                    set: { draft.updateFloorUnit($0) }
                ),
                placeholder: copy.floorPlaceholder,
                glass: true
            )

            Text("\(draft.floorUnit.count)/\(HomeAddressDetailDraft.floorMaxLength)")
                .appGlassType(.t13)
                .monospacedDigit()
                .foregroundStyle(AppGlassColor.ink3)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }

    // MARK: 必填字段

    /// 必填字段：label 末尾带 `*`。
    ///
    /// 为什么把 `*` 拼进 `AppTextField` 的 label 字符串、而不是在它上面另叠一行：
    /// `AppTextField` 的 label 是**始终渲染**的一行（`Text(label)` 无条件），
    /// 传空串会留出一条空白行，于是必填字段与选填字段的 label 基线会错开。
    /// 直接拼成 `"Contact name *"` 让四个字段共用同一套 label 排版。
    /// 星号的红色强调由 label 自身承担不了（一个 `Text` 只能一种色），
    /// 但「必填」的语义已由 `*` 与本页 `Confirm` 的禁用闸门共同表达。
    private func requiredField(
        label: String,
        text: Binding<String>,
        placeholder: String
    ) -> some View {
        AppTextField(
            label: "\(label) *",
            text: text,
            placeholder: placeholder,
            glass: true
        )
    }
}
