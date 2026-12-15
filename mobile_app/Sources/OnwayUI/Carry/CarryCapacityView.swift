// OnwayUI —— C2 承运：运输方式与可用容量
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一页做什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 承运流程第二步：告诉平台「我用什么运、能装多少」。
//
// ─────────────────────────────────────────────────────────────────
// 两级选车（PRODUCT.md M-06-03/04/05，T415 收口）
// ─────────────────────────────────────────────────────────────────
//   · 第一层 —— 10 大类芯片横向滚动（Motorcycle 起，至 Micro Cargo）
//   · 第二层 —— 具体型号下拉（AppPicker），如 Cold Van 4.2m
//   · 容量   —— 三维只读回显随型号刷新，不可手改
//
// 方式层已删（Car/Bicycle/Walk）：不在 10 大类封闭枚举内，步行/骑行无车型与
// 容量对应，删除不保留、不并入说明文字（主 Agent 产品口径，T419 附注）。
//
// ─────────────────────────────────────────────────────────────────
// 校验
// ─────────────────────────────────────────────────────────────────
//   · 未选具体型号    → 行内拦截（容量恒随型号，不存在手填校验）
//
// 视觉细节一律走 token；本文件不写裸数值与裸字符串。

import SwiftUI
import OnwayUIKit

// MARK: - 具体型号（第二层下拉）
//
// M-06-03/04：10 大类只是第一层，选中大类后下拉选具体型号，三维容量只读跟随。
// Bicycle / Walk 已删除不保留：不在 10 大类封闭枚举内（产品 M-06:34、字典枚举外拒绝），
// 步行/骑行无对应车型与容量区间，造假车型比缺失更误导——容量必须由型号决定。

/// 具体型号。容量区间为该型号的三维只读回显（长度/载重/体积），不可手改。
public enum CarrySpecificModel: String, CaseIterable, Hashable, Sendable {
    case motorcycleStandard
    case motorcycleLargeBox
    case carSedan
    case smallHatchback
    case fourWheelPickup
    case miniVanCity
    case vanStandard
    case coldVan42
    case mediumTruck
    case largeTruck
    case ivecoDaily

    /// 所属大类（第一层芯片）。
    public var vehicleClass: CarryVehicleClass {
        switch self {
        case .motorcycleStandard, .motorcycleLargeBox: return .motorcycle
        case .carSedan: return .car
        case .smallHatchback: return .small
        case .fourWheelPickup: return .fourWheel
        case .miniVanCity: return .miniVan
        case .vanStandard: return .van
        case .coldVan42: return .van
        case .mediumTruck: return .medium
        case .largeTruck: return .large
        case .ivecoDaily: return .iveco
        }
    }

    /// 该大类下的全部具体型号（下拉选项，顺序稳定）。
    public static func models(for vehicleClass: CarryVehicleClass) -> [CarrySpecificModel] {
        allCases.filter { $0.vehicleClass == vehicleClass }
    }

    public var title: String { L10n.text("carry.capacity.model.\(rawValue)") }

    /// 三维容量只读回显：(长度, 载重, 体积)。选 Motorcycle 即小区间，与大货车互不串扰。
    public var dimensions: (length: String, load: String, volume: String) {
        switch self {
        case .motorcycleStandard: return ("0.8–1.2m", "20–30kg", "0.05–0.10m³")
        case .motorcycleLargeBox: return ("1.0–1.4m", "30–50kg", "0.10–0.20m³")
        case .carSedan:           return ("1.2–1.6m", "80–120kg", "0.35–0.50m³")
        case .smallHatchback:     return ("1.0–1.4m", "150–250kg", "0.60–0.90m³")
        case .fourWheelPickup:    return ("2.0–2.5m", "500–800kg", "1.5–2.5m³")
        case .miniVanCity:        return ("2.2–2.8m", "600–900kg", "2.5–3.5m³")
        case .vanStandard:        return ("2.8–3.5m", "900–1,200kg", "4.0–6.0m³")
        case .coldVan42:          return ("3.8–4.3m", "1.5–2.0t", "12.3–19.8m³")
        case .mediumTruck:        return ("4.5–5.5m", "2.5–4.0t", "14–20m³")
        case .largeTruck:         return ("6.0–7.5m", "6–10t", "28–40m³")
        case .ivecoDaily:         return ("3.5–4.2m", "1.2–1.8t", "8–12m³")
        }
    }

    /// 摘要容量数值（kg 近似，供上一步回显拼串；主展示走三维只读行）。
    var capacityKg: Int {
        switch self {
        case .motorcycleStandard: return 25
        case .motorcycleLargeBox: return 40
        case .carSedan: return 100
        case .smallHatchback: return 200
        case .fourWheelPickup: return 650
        case .miniVanCity: return 750
        case .vanStandard: return 1000
        case .coldVan42: return 1750
        case .mediumTruck: return 3200
        case .largeTruck: return 8000
        case .ivecoDaily: return 1500
        }
    }
}

/// @deprecated T415 已删方式层（Bicycle/Walk 不保留）。仅为边界外旧测试构造保留入参类型，
/// 新代码不得使用；测试文件扩界后随重载一并删除。
@available(*, deprecated, message: "removed in T415: use vehicle + specificModel")
public enum CarryVehicleMode: String, CaseIterable, Hashable, Sendable {
    case car
    case bicycle
    case walk
}

// MARK: - 车型

/// 十个车型芯片（PRODUCT.md M-06-03）。
public enum CarryVehicleClass: String, CaseIterable, Hashable, Sendable {
    case motorcycle
    case car
    case small
    case fourWheel
    case miniVan
    case van
    case medium
    case large
    case iveco
    case microCargo

    var titleKey: String {
        switch self {
        case .motorcycle: return "carry.capacity.vehicle.motorcycle"
        case .car:        return "carry.capacity.vehicle.car"
        case .small:      return "carry.capacity.vehicle.small"
        case .fourWheel:  return "carry.capacity.vehicle.fourWheel"
        case .miniVan:    return "carry.capacity.vehicle.miniVan"
        case .van:        return "carry.capacity.vehicle.van"
        case .medium:     return "carry.capacity.vehicle.medium"
        case .large:      return "carry.capacity.vehicle.large"
        case .iveco:      return "carry.capacity.vehicle.iveco"
        case .microCargo: return "carry.capacity.vehicle.microCargo"
        }
    }
}

// MARK: - 草稿

public struct CarryCapacityDraft: Equatable, Sendable {

    public var vehicle: CarryVehicleClass
    /// 具体型号（第二层）。nil = 还没选具体型号，提交时拦。
    public var specificModel: CarrySpecificModel?

    // T645 可带三组（承运方_declared 口径）：全部可选、填了才校验。
    // 与车型只读三维 `dimensions` 分开存：那组是车本身容量（随型号），
    // 这组是承运方声明「可带什么尺寸/重量/物品」。preset 档位由组件持有
    // 写回，草稿只存结果字符串（与寄件草稿 ParcelDimensions 同口径）。
    /// 可带尺寸预设档。nil = 未选（自定义整组留空）。
    public var carryPreset: ParcelSizePreset?
    /// 可带三维字符串（cm）。空串 = 未填。
    public var carryLength: String
    public var carryWidth: String
    public var carryHeight: String
    /// 可带重量字符串（kg）。空串 = 未填。
    public var carryWeight: String
    /// 可带物品类型 raw（documents/parcel/box/fragile/other）。空串 = 未选。
    public var carryKindRaw: String
    /// 选 Other 时的可带物品品名（仅 kindRaw == "other" 时采集）。
    public var carryOtherName: String

    public init(
        vehicle: CarryVehicleClass = .van,
        specificModel: CarrySpecificModel? = nil,
        carryPreset: ParcelSizePreset? = nil,
        carryLength: String = "",
        carryWidth: String = "",
        carryHeight: String = "",
        carryWeight: String = "",
        carryKindRaw: String = "",
        carryOtherName: String = ""
    ) {
        self.vehicle = vehicle
        self.carryPreset = carryPreset
        self.carryLength = carryLength
        self.carryWidth = carryWidth
        self.carryHeight = carryHeight
        self.carryWeight = carryWeight
        self.carryKindRaw = carryKindRaw
        self.carryOtherName = carryOtherName
        // 型号必须属于所选大类（T577）：合法直传则保留；错配或未传（nil）都归一到
        // 该大类首个型号。这样默认草稿一出生就与下拉显示同源，不再出现
        // 「下拉显示首个型号已选、draft 仍是 nil、validate 却拦截」的矛盾。
        // validate() 的「必须选型号」语义不变：若将来出现无合法型号的大类，
        // models(for:) 为空时这里仍为 nil，并继续由 validate 拦截。
        if let specificModel, specificModel.vehicleClass == vehicle {
            self.specificModel = specificModel
        } else {
            self.specificModel = CarrySpecificModel.models(for: vehicle).first
        }
    }

    /// 兼容旧构造（快照测试在边界外暂存）：mode/capacityText 参数保留但语义映射到新模型选择，
    /// 容量文本只作摘要数值不再是可编辑入口。待测试文件扩界后删除此重载。
    public init(mode: CarryVehicleMode, vehicle: CarryVehicleClass, capacityText: String) {
        _ = mode
        _ = capacityText
        self.init(vehicle: vehicle, specificModel: CarrySpecificModel.models(for: vehicle).first)
    }

    /// 切换大类时同步具体型号到该类首个，保证容量行始终有值且不串扰。
    public mutating func selectVehicle(_ newVehicle: CarryVehicleClass) {
        vehicle = newVehicle
        if specificModel?.vehicleClass != newVehicle {
            specificModel = CarrySpecificModel.models(for: newVehicle).first
        }
    }

    /// 当前型号的三维容量只读回显。未选具体型号时为 nil（容量行显示占位，不造数）。
    public var dimensions: (length: String, load: String, volume: String)? {
        specificModel?.dimensions
    }

    /// 摘要数值文本（只读，供上一步 capacitySummary 拼串；HomeView 旧读法兼容）。
    public var capacityText: String {
        guard let specificModel else { return "" }
        return "\(specificModel.capacityKg)"
    }

    /// 提交前的拦截项。
    ///
    /// T645 口径「填了才校验」：车型型号仍必填（恒拦）；可带三组全部可选——
    /// 未填不挡 Next，已填则必须合法（尺寸 ≤0 或 >3000、重量 >500、
    /// Other 无品名时返回对应错误文案挡 Next，字段错误同口径由 Content
    /// 行内红边展示）。文案复用寄件校验真源 `ParcelValidation` + `FieldErrorText`。
    public func validate() -> String? {
        if specificModel == nil { return CarryCapacityCopy.errorModelRequired }

        let dimensionFields: [(String, String)] = [
            (carryLength, SendParcelCopy.lengthLabel),
            (carryWidth, SendParcelCopy.widthLabel),
            (carryHeight, SendParcelCopy.heightLabel),
        ]
        for (raw, label) in dimensionFields where !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let error = ParcelValidation.dimensionError(raw, label: label) {
                return FieldErrorText.text(for: error)
            }
        }
        if !carryWeight.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let error = ParcelValidation.weightError(carryWeight) {
            return FieldErrorText.text(for: error)
        }
        if carryKindRaw == ParcelKind.other.rawValue,
           let error = ParcelValidation.otherNameError(carryOtherName, kind: .other) {
            return FieldErrorText.text(for: error)
        }
        return nil
    }
}

// MARK: - 文案（唯一来源）

public enum CarryCapacityCopy {

    public static var title: String { L10n.text("carry.capacity.title") }

    public static var vehicleLabel: String { L10n.text("carry.capacity.vehicleLabel") }
    public static var valueLabel: String { L10n.text("carry.capacity.valueLabel") }
    public static var unit: String { L10n.text("carry.capacity.unit.kg") }

    public static var next: String { L10n.text("carry.capacity.next") }

    public static var errorMustBePositive: String {
        L10n.text("carry.capacity.error.mustBePositive")
    }

    public static var specificModelLabel: String {
        L10n.text("carry.capacity.specificModelLabel")
    }
    public static var lengthLabel: String { L10n.text("carry.capacity.dimensions.length") }
    public static var loadLabel: String { L10n.text("carry.capacity.dimensions.load") }
    public static var volumeLabel: String { L10n.text("carry.capacity.dimensions.volume") }
    public static var dimensionsHint: String { L10n.text("carry.capacity.dimensionsHint") }
    public static var errorModelRequired: String {
        L10n.text("carry.capacity.error.modelRequired")
    }

    // T645 可带三组段标题（承运语境，与车型三维只读回显分开）。
    public static var carrySizeLabel: String { L10n.text("carry.capacity.sizeLabel") }
    public static var carryWeightLabel: String { L10n.text("carry.capacity.weightLabel") }
    public static var carryItemTypeLabel: String { L10n.text("carry.capacity.itemTypeLabel") }
}

// MARK: - 内容层

/// C2 的全部视觉内容。**不含导航与滚动容器**（同一拆法）。
public struct CarryCapacityContent: View {

    @Binding private var draft: CarryCapacityDraft
    /// 点过 Next 才露错误（外壳持有，T609）：footer 按钮写它、本层 blocker 读它。
    @Binding private var didAttemptSubmit: Bool
    private let onRepeatPastRequest: () -> Void
    /// 三行入口透传（T516）：已保存路线/历史。nil 时该行保持 Coming soon 只读行，
    /// 由 HomeQuickEntries 的既有双态处理，本文件不感知路由。
    private let onSavedRoutes: (() -> Void)?
    private let onHistory: (() -> Void)?
    // Next 与 onNext 不在本层（T609）：按钮进了外壳 footer，回调由外壳持有。

    public init(
        draft: Binding<CarryCapacityDraft>,
        didAttemptSubmit: Binding<Bool> = .constant(false),
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil
    ) {
        self._draft = draft
        self._didAttemptSubmit = didAttemptSubmit
        self.onRepeatPastRequest = onRepeatPastRequest
        self.onSavedRoutes = onSavedRoutes
        self.onHistory = onHistory
    }

    public init(
        initial: CarryCapacityDraft = CarryCapacityDraft(),
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil
    ) {
        self.init(draft: .constant(initial), onRepeatPastRequest: onRepeatPastRequest, onSavedRoutes: onSavedRoutes, onHistory: onHistory)
    }

    private var blocker: String? {
        didAttemptSubmit ? draft.validate() : nil
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T481 四步化：第 1 步运力。
            AppStepBar(current: 1, total: 4)

            // 两级选车（M-06-03/04）：第一层大类芯片 → 第二层具体型号下拉。
            // 方式层已删（Car/Bicycle/Walk）：步行/骑行不在 10 大类枚举内，不并入说明、不造假车型。
            vehicleChips
            specificModelPicker
            dimensionsCard

            // T645：可带尺寸/重量/物品类型（承运方_declared，全部可选）。
            // 与车型只读三维（dimensionsCard）分开存：那组是选定型号的
            // 车本身容量，这组是承运方声明能带什么。文案走承运语境三键，
            // 校验口径复用寄件真源（填了才红、非法挡 Next，见 draft.validate）。
            carryOptions

            // T481：三行入口搬到第一步底部（与寄件第 1 步同一份复用件）。
            // T539：承运语境第一行换文案（改为发件、无副标题），动作不变仍进寄件 B1。
            HomeQuickEntries(onRepeat: onRepeatPastRequest, onSavedRoutes: onSavedRoutes, onHistory: onHistory, repeatTitle: HomeCopy.repeatCarryTitle, repeatSubtitle: nil)

            // Next 在外壳 footer（T609），不在内容流。
            blockerHint
        }
    }

    /// 第二层：具体型号下拉。选项随大类变化；容量只读跟随见 dimensionsCard。
    ///
    /// T577：显示与状态同源靠草稿构造同步（见 `CarryCapacityDraft.init`）：
    /// 合法大类下 init 已把型号落到首个，`selectVehicle` 切大类时同样同步，
    /// 所以这里读到的 `draft.specificModel` 就是下拉所示、也是
    /// `validate()` / `dimensions` 用的那个值。get 里保留的
    /// `models.first ?? .vanStandard` 只兜「大类下无型号」边缘
    /// （如 microCargo 无对应型号）：此时 options 为空、AppPicker 走占位态，
    /// 该回落值不实际显示，也不会让 validate 误放行。
    private var specificModelPicker: some View {
        let models = CarrySpecificModel.models(for: draft.vehicle)
        let selection = Binding<CarrySpecificModel>(
            get: { draft.specificModel ?? models.first ?? .vanStandard },
            set: { draft.specificModel = $0 }
        )
        return AppPicker(
            label: CarryCapacityCopy.specificModelLabel,
            selection: selection,
            options: models.map { AppPicker<CarrySpecificModel>.Option($0, label: $0.title) }
        )
    }

    /// 三维容量只读回显（M-06-05）：不可手改，未选具体型号时显示占位提示，不造数。
    @ViewBuilder
    private var dimensionsCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                if let dimensions = draft.dimensions {
                    dimensionRow(CarryCapacityCopy.lengthLabel, dimensions.length)
                    dimensionRow(CarryCapacityCopy.loadLabel, dimensions.load)
                    dimensionRow(CarryCapacityCopy.volumeLabel, dimensions.volume)
                    Text(CarryCapacityCopy.dimensionsHint)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                } else {
                    Text(CarryCapacityCopy.errorModelRequired)
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textSecondary)
                }
            }
        }
    }

    // MARK: - 可带三组（T645）

    /// 可带尺寸/重量/物品类型段（共用组件，承运语境文案）。
    ///
    /// 错误显式口径同寄件 B1：未点过 Next 且该格为空 → 不标红；填了且非法 →
    /// 红边（`didAttemptSubmit || 非空` 才生成）。validate() 的挡 Next 与这里
    /// 的红边同源（`ParcelValidation` 真源），只是文案粒度不同。
    private var carryOptions: some View {
        AppParcelOptions(
            preset: $draft.carryPreset,
            lengthText: $draft.carryLength,
            widthText: $draft.carryWidth,
            heightText: $draft.carryHeight,
            weightText: $draft.carryWeight,
            kindRaw: $draft.carryKindRaw,
            otherName: $draft.carryOtherName,
            lengthError: carryDimensionError(draft.carryLength, label: SendParcelCopy.lengthLabel),
            widthError: carryDimensionError(draft.carryWidth, label: SendParcelCopy.widthLabel),
            heightError: carryDimensionError(draft.carryHeight, label: SendParcelCopy.heightLabel),
            weightError: carryWeightError,
            otherNameError: carryOtherNameError,
            sizeLabel: CarryCapacityCopy.carrySizeLabel,
            weightLabel: CarryCapacityCopy.carryWeightLabel,
            kindLabel: CarryCapacityCopy.carryItemTypeLabel
        )
    }

    private func carryDimensionError(_ raw: String, label: String) -> String? {
        guard didAttemptSubmit || !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.dimensionError(raw, label: label) else { return nil }
        return FieldErrorText.text(for: error)
    }

    private var carryWeightError: String? {
        guard didAttemptSubmit || !draft.carryWeight.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.weightError(draft.carryWeight) else { return nil }
        return FieldErrorText.text(for: error)
    }

    private var carryOtherNameError: String? {
        guard draft.carryKindRaw == ParcelKind.other.rawValue else { return nil }
        guard didAttemptSubmit || !draft.carryOtherName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.otherNameError(draft.carryOtherName, kind: .other) else { return nil }
        return FieldErrorText.text(for: error)
    }

    private func dimensionRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(label)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
            Spacer()
            Text(value)
                .font(AppFont.body)
                .monospacedDigit()
                .foregroundStyle(AppColor.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }

    // MARK: - 车型芯片

    /// 十个芯片横向滚动。选中的那枚高亮。
    private var vehicleChips: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(CarryCapacityCopy.vehicleLabel)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.sm) {
                    ForEach(CarryVehicleClass.allCases, id: \.self) { item in
                        chip(item)
                    }
                }
            }
            // 右缘渐隐（T560 可发现性）：九个芯片总宽远超屏宽，单靠
            // 「第 5 项被切一半」不足以让人意识到右边还有内容。
            // 打开 `showsIndicators: true` 也治不了——滚动条只在滚动时出现，
            // 静止态仍无线索。所以在右缘加一条渐隐遮罩：内容永远在动，
            // 渐隐只落在最右一截，让「还有下一项」在静止态也可见。
            // 只淡右边一截，不加「更多」按钮，也不改芯片命中区
            //（mask 只作用于绘制，不改命中测试）。
            .mask {
                HStack(spacing: 0) {
                    Rectangle().fill(Color.black)
                    LinearGradient(
                        colors: [Color.black.opacity(0.99), Color.clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: AppSpacing.xxl)
                }
            }
        }
    }

    private func chip(_ item: CarryVehicleClass) -> some View {
        let selected = draft.vehicle == item
        return Button {
            draft.selectVehicle(item)
        } label: {
            Text(L10n.text(item.titleKey))
                .font(AppFont.caption)
                .foregroundStyle(selected ? AppColor.onPrimary : AppColor.textPrimary)
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, AppSpacing.sm)
                .background {
                    Capsule(style: .continuous)
                        .fill(selected ? AppColor.primary : AppColor.tileFill)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // 底部按钮已迁外壳 footer（T609，照 B1 #215：禁用 + 点后置 attempt + guard）。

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

public struct CarryCapacityView: View {

    @State private var draft: CarryCapacityDraft
    /// 点过 Next 才露错误。外壳持有（T609）：footer 按钮写它、内容层 blocker 读它。
    @State private var didAttemptSubmit = false
    private let onRepeatPastRequest: () -> Void
    private let onSavedRoutes: (() -> Void)?
    private let onHistory: (() -> Void)?
    private let onNext: (CarryCapacityDraft) -> Void

    public init(
        initial: CarryCapacityDraft = CarryCapacityDraft(),
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil,
        onNext: @escaping (CarryCapacityDraft) -> Void = { _ in }
    ) {
        self._draft = State(initialValue: initial)
        self.onRepeatPastRequest = onRepeatPastRequest
        self.onSavedRoutes = onSavedRoutes
        self.onHistory = onHistory
        self.onNext = onNext
    }

    /// 与按钮启用态同源（照 B1 #215 口径）：校验不过直接禁用。
    private var isNextEnabled: Bool {
        draft.validate() == nil
    }

    public var body: some View {
        AppScreen(
            title: CarryCapacityCopy.title,
            content: {
                CarryCapacityContent(draft: $draft, didAttemptSubmit: $didAttemptSubmit, onRepeatPastRequest: onRepeatPastRequest, onSavedRoutes: onSavedRoutes, onHistory: onHistory)
            },
            footer: {
                // ── 主按钮固定在底栏（T609，照 B1 #215 范例）──
                AppButton(CarryCapacityCopy.next, style: .primary, isEnabled: isNextEnabled) {
                    didAttemptSubmit = true
                    // 双保险：即使有人把按钮的 isEnabled 接错，也不会在非法状态下前进。
                    guard isNextEnabled else { return }
                    onNext(draft)
                }
            }
        )
    }
}

// MARK: - Previews

#Preview("C2 Capacity") {
    CarryCapacityView()
}
