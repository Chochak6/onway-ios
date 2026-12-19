import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 侧别

/// 地址属于哪一侧。用于区分「改取件地」与「改送达地」—— 两层 sheet 都要带这个，否则回填时不知道该写哪一行。
enum HomeAddressSide: String, Identifiable, Sendable {
    case pickup
    case dropoff

    var id: String { rawValue }
}

// MARK: - 子路由

/// 详情弹窗里能开出的两种子层。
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
    mutating func applyAddressSelection(name: String, region: String, coordinate: GeoPoint?) {
        self.addressName = name
        self.addressRegion = region
        self.coordinate = coordinate
    }

    /// 写楼层/单元号，超长自动截断。
    mutating func updateFloorUnit(_ raw: String) {
        floorUnit = String(raw.prefix(Self.floorMaxLength))
    }

    /// 能否确认：地址、姓名、电话去空白后都非空。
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

    private var addressRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(copy.addressLabel)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)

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
            .frame(height: AppGlassControlMetrics.controlHeight)
            .glassSurface(.glassStrong, radius: AppGlassRadius.field)
        }
    }

    private var displayAddress: String {
        let name = draft.addressName.trimmingCharacters(in: .whitespacesAndNewlines)
        let region = draft.addressRegion.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return copy.addressPlaceholder }
        return region.isEmpty ? name : "\(name) · \(region)"
    }

    // MARK: 楼层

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
