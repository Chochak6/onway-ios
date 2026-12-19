// OnwayUI —— T830 Carrier 下单流程（Sender 同款三步）· 共享类型骨架
//
// ═══════════════════════════════════════════════════════════════════════════
// 这一层是什么
// ═══════════════════════════════════════════════════════════════════════════
//
// 用户 2026-12-19 拍板：Carrier 下单 = 「Sender 同款的同一台交互机走三步」：
//
//   承运主页 ──下一步──▶ Step 1 of 3 运力 ──下一步──▶ Step 2 of 3 时间
//            ──继续──▶ Step 3 of 3 核对 ──发布路线──▶ 回承运首页 + 悬浮卡「正在匹配订单」
//
// 本文件只放**跨三步共享的纯类型**（草稿 + 枚举 + 校验 + 文案入口）：
//   · 不 import SwiftUI、不画任何 View；页面由后续卡片各自实现；
//   · 不改任何既有 public 类型/签名：`SendTimeMode`、`CarryRestrictionsDraft`、
//     `GeoPoint` 原样复用；
//   · 校验是纯函数，只回答「能不能继续 / 哪一项不合法」，不读界面状态、不碰网络与本地化。
//     「点过按钮才露错误」的 hasAttemptedNext 样式由页面层持有（interaction-spec §4）。
//
// 依据：~/.dsh/evidence/T825/README.md 与 interaction-spec.md
//   （§3 按钮启用态 / §4 必填校验与错误态 / §6 提交 / §7.5 发布后悬浮卡）；
// 设计帧：~/.dsh/evidence/T825/{00-home,01-step1,02-step2,03-step3,04-result}-{light,dark}.png。
// 文案一律走 L10n：`carry.order.*` key 的唯一编辑源是 `localization/pieces/carry.xcstrings`。

import Foundation
import OnwayDomain
import OnwayUIKit

// MARK: - 发车方式（主页）

/// 承运主页「发车方式」分段：拼车 / 专车。
///
/// 对应 Sender 的寄送方式（拼单 / 独享）：语义相近但是另一套业务枚举，
/// 不复用 `SendServiceMode`（T825 README 产品裁决 3：Segmented 是寄件侧的）。
public enum CarryOrderDispatchMode: String, CaseIterable, Hashable, Sendable {
    /// 拼车（设计帧默认选中）。
    case pooled
    /// 专车。
    case charter

    /// 当前语言的展示名（拼车 / 专车）。
    public var title: String { L10n.text(titleKey) }

    /// 展示名的 L10n key。
    public var titleKey: String {
        switch self {
        case .pooled:  return "carry.order.dispatch.pooled"
        case .charter: return "carry.order.dispatch.charter"
        }
    }
}

// MARK: - 车型（Step 1 圆 chip）

/// Step 1「车型」四选一：小 / 中 / 大 / 厢。
///
/// 设计帧是圆 chip 两行字：大字（小 / 中 / 大 / 厢）+ 小字（小型 / 中型 / 大型 / 厢货）。
/// 两套展示名都在这里给出，页面只拼样式不拼文案。
public enum CarryOrderVehicleSize: String, CaseIterable, Hashable, Sendable {
    case small
    case medium
    case large
    case van

    /// 小字完整名（小型 / 中型 / 大型 / 厢货）：圆 chip 下行 + Step 3 摘要小标。
    public var title: String { L10n.text(titleKey) }
    /// 大字短名（小 / 中 / 大 / 厢）：圆 chip 上行。
    public var shortTitle: String { L10n.text(shortTitleKey) }

    /// 完整名的 L10n key。
    public var titleKey: String {
        switch self {
        case .small:  return "carry.order.vehicleSize.small"
        case .medium: return "carry.order.vehicleSize.medium"
        case .large:  return "carry.order.vehicleSize.large"
        case .van:    return "carry.order.vehicleSize.van"
        }
    }

    /// 短名的 L10n key。
    public var shortTitleKey: String {
        switch self {
        case .small:  return "carry.order.vehicleSize.small.short"
        case .medium: return "carry.order.vehicleSize.medium.short"
        case .large:  return "carry.order.vehicleSize.large.short"
        case .van:    return "carry.order.vehicleSize.van.short"
        }
    }
}

// MARK: - 车辆类型（Step 1 胶囊）

/// Step 1「车辆类型」：轿车 / 四轮 / 厢货 / 小厢货 / 摩托车 / 步行 / 骑行 / 面包车 / 依维柯。
///
/// T864（Carrier 改版）：恢复 **步行 / 骑行**（原 T849 要求），并补 **面包车 / 依维柯**
/// 让「车型 → 可选车辆类型」四档映射完整：
///   小 → 步行 / 骑行 / 摩托车；中 → 轿车 / 四轮；大 → 面包车 / 小厢货；厢 → 厢货 / 依维柯。
/// 映射唯一来源是 `options(for:)`；页面不得自己硬编码选项集。
public enum CarryOrderVehicleType: String, CaseIterable, Hashable, Sendable {
    case sedan
    case fourWheel
    case cargoVan
    case miniCargoVan
    case motorcycle
    /// 步行（T864 恢复）：小件档可选；选它时联系信息步不显示/不校验车牌。
    case walking
    /// 骑行（T864 恢复）：小件档可选。
    case cycling
    /// 面包车（T864 新增，大件档）。
    case van
    /// 依维柯（T864 新增，厢货档）。
    case iveco

    /// 展示名（轿车 / 四轮 / 厢货 / 小厢货 / 摩托车 / 步行 / 骑行 / 面包车 / 依维柯）。
    public var title: String { L10n.text(titleKey) }

    /// 展示名的 L10n key。
    public var titleKey: String {
        switch self {
        case .sedan:        return "carry.order.vehicleType.sedan"
        case .fourWheel:    return "carry.order.vehicleType.fourWheel"
        case .cargoVan:     return "carry.order.vehicleType.cargoVan"
        case .miniCargoVan: return "carry.order.vehicleType.miniCargoVan"
        case .motorcycle:   return "carry.order.vehicleType.motorcycle"
        case .walking:      return "carry.order.vehicleType.walking"
        case .cycling:      return "carry.order.vehicleType.cycling"
        case .van:          return "carry.order.vehicleType.van"
        case .iveco:        return "carry.order.vehicleType.iveco"
        }
    }

    /// 「车型（尺寸档）→ 可选车辆类型」唯一映射（T864 / README §5）。
    ///
    /// | 车型档 | 可选车辆类型 |
    /// |---|---|
    /// | 小 `.small`  | 步行 / 骑行 / 摩托车 |
    /// | 中 `.medium` | 轿车 / 四轮 |
    /// | 大 `.large`  | 面包车 / 小厢货 |
    /// | 厢 `.van`    | 厢货 / 依维柯 |
    ///
    /// 顺序即设计稿展示顺序。
    public static func options(for size: CarryOrderVehicleSize) -> [CarryOrderVehicleType] {
        switch size {
        case .small:  return [.walking, .cycling, .motorcycle]
        case .medium: return [.sedan, .fourWheel]
        case .large:  return [.van, .miniCargoVan]
        case .van:    return [.cargoVan, .iveco]
        }
    }

    /// 是否步行配送（联系信息步：不显示车牌、不校验车牌）。
    public var isWalkingDelivery: Bool { self == .walking }
}

// MARK: - 可载容量（Step 1 胶囊 + 自定义）

/// Step 1「可载容量」：三档预设 + 自定义输入。
///
/// `.custom(String)` 保留**用户原始输入**（未解析）：输入到一半、空串、非数字都要能显示与回填；
/// 解析只在 `customKilograms` / `isValid` 里做（与 `CarryRouteDraft` 的原始字符串同取舍）。
public enum CarryOrderCapacityOption: Hashable, Sendable {
    /// `<1 kg`
    case under1kg
    /// `5 kg`
    case kg5
    /// `20 kg`
    case kg20
    /// 自定义容量，关联值为输入框原文（kg 数值字符串）。
    case custom(String)

    /// 三档预设（不含自定义）。设计帧胶囊顺序：`<1 kg` → `5 kg` → `20 kg` → 自定义。
    public static let presets: [CarryOrderCapacityOption] = [.under1kg, .kg5, .kg20]

    /// 胶囊上的展示名：预设档为 `<1 kg` / `5 kg` / `20 kg`；自定义恒为「自定义」。
    public var title: String { L10n.text(titleKey) }

    /// 展示名的 L10n key。
    public var titleKey: String {
        switch self {
        case .under1kg: return "carry.order.capacity.under1kg"
        case .kg5:      return "carry.order.capacity.kg5"
        case .kg20:     return "carry.order.capacity.kg20"
        case .custom:   return "carry.order.capacity.custom"
        }
    }

    /// 自定义输入的原文（非 `.custom` 为 nil）。**不 trim**：回填输入框时保留用户原样。
    public var customInput: String? {
        if case .custom(let raw) = self { return raw }
        return nil
    }

    /// 自定义输入解析成 kg 数值：trim 后必须是**有限正数**；否则 nil。
    ///
    /// 预设档没有数值（它们是展示档位，不参与容量合法性计算）。
    /// 空串 / 非数字 / 0 / 负数 / `nan` / `inf` 一律 nil ——
    /// 由 `CarryOrderDraft.capacityFieldError` 映射为「容量必须大于 0」。
    public var customKilograms: Double? {
        guard case .custom(let raw) = self else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let value = Double(trimmed),
              value.isFinite,
              value > 0 else { return nil }
        return value
    }

    /// 是否合法：预设档恒合法；自定义必须解析成有限正数。
    public var isValid: Bool {
        switch self {
        case .custom: return customKilograms != nil
        default:      return true
        }
    }

    /// Step 3 摘要 / 后续悬浮卡用的文本：预设档回 `title`；
    /// 自定义**合法**时回显用户输入（trim 后），不合法时回显「自定义」。
    ///
    /// 只回数字本身（如 `12`），不自行拼 `kg` 后缀 —— 单位写法留给页面层按设计帧处理。
    public var summaryText: String {
        if case .custom(let raw) = self, customKilograms != nil {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return title
    }
}

// MARK: - 主按钮置灰原因（interaction-spec §3）

/// 各步主按钮「为什么不可点」。
///
/// 按步骤只报**一个**原因（同 `ParcelStepBlocker` / `CarryRouteBlocker` 口径）。
/// 每个 case 对应设计帧里的置灰说明句（`messageKey` → L10n）：
///
/// | case | 画面 | 文案 |
/// |---|---|---|
/// | `homeRouteIncomplete` | 承运主页「下一步」置灰 | 设置好路线与运力后即可发布 |
/// | `capacityIncomplete` | Step 1「下一步」置灰 | 请填写车型与可载容量后继续 |
/// | `timeIncomplete` | Step 2「继续」置灰 | 请选择出发时间后继续 |
/// | `prerequisitesIncomplete` | Step 3「发布路线」置灰 | 请返回检查未填的信息 |
public enum CarryOrderBlocker: Equatable, Sendable, CaseIterable {
    /// 主页：起点或终点还没在地图/搜索落点。
    case homeRouteIncomplete
    /// Step 1：车型 / 车辆类型 / 可载容量未选齐，或自定义容量非法、备注超长、件数非法。
    case capacityIncomplete
    /// Step 2：当前时间模式（`.exact` / `.window`）必填未齐，或时间窗口顺序非法。
    case timeIncomplete
    /// Step 3（联系信息）：姓名 / 手机号 / 车牌（步行免车牌）未填或格式不合法。
    case contactIncomplete
    /// Step 4：前置（主页 + Step 1 + Step 2 + 联系信息）未全部通过校验。
    case prerequisitesIncomplete

    /// 置灰说明句的 L10n key。
    public var messageKey: String {
        switch self {
        case .homeRouteIncomplete:     return "carry.order.home.hint"
        case .capacityIncomplete:      return "carry.order.capacity.hint"
        case .timeIncomplete:          return "carry.order.time.hint"
        case .contactIncomplete:       return "carry.order.contact.incompleteHint"
        case .prerequisitesIncomplete: return "carry.order.review.hint"
        }
    }
}

// MARK: - 字段行内错误（interaction-spec §4）

/// 字段级行内错误：留在字段下、不弹窗；已填内容保留。
///
/// 什么时候把它画出来由页面层决定（Sender `hasAttemptedNext` 口径：点过按钮才露）。
public enum CarryOrderFieldError: Equatable, Sendable {
    /// 自定义容量空 / 非数字 / ≤0（统一说法：「容量必须大于 0」）。
    case capacityMustBePositive
    /// 备注 trim 后超过 500 字（「备注太长（最多 500 字）」）。
    case noteTooLong
    /// `.window` 模式下最晚时刻 ≤ 最早时刻（「最晚时间不能早于最早时间」）。
    case latestBeforeEarliest
    // T864（联系信息步 Step 3）：姓名 / 手机号 / 车牌（步行免车牌）的行内错误。
    /// 姓名 trim 后为空。
    case contactNameRequired
    /// 手机号 trim 后为空。
    case contactPhoneRequired
    /// 手机号格式不合法（允许 `+` / 空格 / `-` / 括号，数字 8–15 位）。
    case contactPhoneInvalid
    /// 非步行车辆类型下车牌号 trim 后为空。
    case plateNumberRequired

    /// 行内错误文案的 L10n key。
    public var messageKey: String {
        switch self {
        case .capacityMustBePositive: return "carry.order.capacity.mustBePositive"
        case .noteTooLong:            return "carry.order.note.tooLong"
        case .latestBeforeEarliest:   return "carry.order.time.latestBeforeEarliest"
        case .contactNameRequired:    return "carry.order.contact.nameRequired"
        case .contactPhoneRequired:   return "carry.order.contact.phoneRequired"
        case .contactPhoneInvalid:    return "carry.order.contact.phoneInvalid"
        case .plateNumberRequired:    return "carry.order.contact.plateRequired"
        }
    }
}

// MARK: - 草稿

/// Carrier 三步下单流程的共享草稿（T830 类型骨架）。
///
/// 所有字段都是**可变的原始输入**（`Optional` 表示「还没选」，不用默认日期/默认档位冒充已填）。
/// 主页、Step 1 运力、Step 2 时间、Step 3 核对四个页面读写同一个值；校验一律走本类型的
/// 计算属性（见下方「校验」），页面不重复判断。
///
/// 默认值（`CarryOrderDraft()` 对应设计帧的空态起点）：
///   · 主页：无地址、`dispatchMode = .pooled`（拼车）；
///   · Step 1：三必选均为 nil、`parcelCount = 1`、备注空；
///   · Step 2：`timeMode = .exact`，exact / earliest / latest 全 nil（未选）；
///   · Step 3：可带限制默认「不限制」（复用 `CarryRestrictionsDraft` 的既有口径）、
///     推荐收益 `offeredPriceRM = 20`（设计帧 RM 20）。
public struct CarryOrderDraft: Equatable, Sendable {

    // MARK: 上限 / 固定值

    /// 备注上限（字）：trim 后计数，与 `AppNoteSheet.maxLength`（备注弹层）同口径。
    public static let noteMaxLength = 500
    /// 推荐收益默认值（整数 RM，设计帧 RM 20；真实收益应由服务端给，T825 产品裁决 2）。
    public static let recommendedOfferedPriceRM = 20
    /// 件数下限（stepper ≥1）。
    public static let minimumParcelCount = 1

    // MARK: 主页

    /// 起点地址展示名。空串表示未填。
    public var origin: String
    /// 起点坐标。地图/搜索落点回填时才有值；`nil` = 未落点（手打文本不算）。
    public var originPoint: GeoPoint?
    /// 终点地址展示名。空串表示未填。
    public var destination: String
    /// 终点坐标，口径同 `originPoint`。
    public var destinationPoint: GeoPoint?
    /// 发车方式（拼车 / 专车）。主页分段默认 `.pooled`。
    public var dispatchMode: CarryOrderDispatchMode

    // MARK: Step 1 运力

    /// 车型（4 选 1）。`nil` = 未选。
    public var vehicleSize: CarryOrderVehicleSize?
    /// 车辆类型（5 选 1）。`nil` = 未选。
    public var vehicleType: CarryOrderVehicleType?
    /// 可载容量（预设 / 自定义）。`nil` = 未选。
    public var capacity: CarryOrderCapacityOption?
    /// 件数（stepper，下限 1）。
    public var parcelCount: Int
    /// 备注（可选，上限 500 字）。空串表示未填。
    public var note: String

    // MARK: Step 2 时间

    /// 时间表达方式，复用既有 `SendTimeMode`（`.exact` 出发预约时间 / `.window` 出发时间段）。
    /// 两种模式字段互斥：校验与渲染都只认 `timeMode` 对应的那组字段。
    public var timeMode: SendTimeMode
    /// `.exact` 模式用的出发预约时刻。`nil` = 未选。
    public var exact: Date?
    /// `.window` 模式用的最早可出发时刻。`nil` = 未选。
    public var earliest: Date?
    /// `.window` 模式用的最晚可出发时刻。`nil` = 未选。
    public var latest: Date?

    // MARK: Step 3 联系信息（T864 新增）

    /// 联系人姓名（必填）。空串表示未填。
    public var contactName: String
    /// 联系人手机号（必填 + 格式校验）。保留用户原始输入，校验时 trim。
    public var contactPhone: String
    /// 车牌号码（非步行必填；步行不显示、不校验）。保留用户原始输入。
    public var plateNumber: String

    // MARK: Step 4 核对

    /// 可带限制（复用既有 `CarryRestrictionsDraft`：含「不限制」互斥规则与容量摘要）。
    /// 默认「不限制」（与 T824 页面默认一致）。
    public var restrictions: CarryRestrictionsDraft
    /// 推荐收益（整数 RM）。默认设计值 RM 20，可在 Step 3 用 − / + 调整。
    public var offeredPriceRM: Int

    public init(
        origin: String = "",
        originPoint: GeoPoint? = nil,
        destination: String = "",
        destinationPoint: GeoPoint? = nil,
        dispatchMode: CarryOrderDispatchMode = .pooled,
        vehicleSize: CarryOrderVehicleSize? = nil,
        vehicleType: CarryOrderVehicleType? = nil,
        capacity: CarryOrderCapacityOption? = nil,
        parcelCount: Int = CarryOrderDraft.minimumParcelCount,
        note: String = "",
        timeMode: SendTimeMode = .exact,
        exact: Date? = nil,
        earliest: Date? = nil,
        latest: Date? = nil,
        contactName: String = "",
        contactPhone: String = "",
        plateNumber: String = "",
        restrictions: CarryRestrictionsDraft = CarryRestrictionsDraft(selected: [.noLimit]),
        offeredPriceRM: Int = CarryOrderDraft.recommendedOfferedPriceRM
    ) {
        self.origin = origin
        self.originPoint = originPoint
        self.destination = destination
        self.destinationPoint = destinationPoint
        self.dispatchMode = dispatchMode
        self.vehicleSize = vehicleSize
        self.vehicleType = vehicleType
        self.capacity = capacity
        self.parcelCount = parcelCount
        self.note = note
        self.timeMode = timeMode
        self.exact = exact
        self.earliest = earliest
        self.latest = latest
        self.contactName = contactName
        self.contactPhone = contactPhone
        self.plateNumber = plateNumber
        self.restrictions = restrictions
        self.offeredPriceRM = offeredPriceRM
    }
}

// MARK: - 车型切换（T864：size → 车辆类型 联动）

extension CarryOrderDraft {

    /// 选车型（小/中/大/厢）：若当前车辆类型不在新车型的可选集里 → 清空为 `nil`。
    ///
    /// 例：已选「中 · 四轮」→ 切到「大」→ 四轮不在 面包车/小厢货 里 → `vehicleType = nil`，
    /// 页面必须让用户重选车辆类型（不会偷偷替用户选一个）。
    public mutating func selectVehicleSize(_ size: CarryOrderVehicleSize) {
        vehicleSize = size
        if let type = vehicleType, !CarryOrderVehicleType.options(for: size).contains(type) {
            vehicleType = nil
        }
    }
}

// MARK: - 校验（interaction-spec §3 / §4）

extension CarryOrderDraft {

    // MARK: 主页

    public var hasOriginPin: Bool { originPoint != nil }
    public var hasDestinationPin: Bool { destinationPoint != nil }

    /// 主页「下一步」可点：起终点都已在地图/搜索落点（不是手打文本）。
    public var isHomeValid: Bool { hasOriginPin && hasDestinationPin }

    /// 主页置灰原因；`nil` = 可继续进入 Step 1。
    public var homeBlocker: CarryOrderBlocker? {
        isHomeValid ? nil : .homeRouteIncomplete
    }

    // MARK: Step 1 运力

    /// 三个必选项（车型 / 车辆类型 / 可载容量）是否都已选——不含合法性判断。
    public var isCapacitySelectionComplete: Bool {
        vehicleSize != nil && vehicleType != nil && capacity != nil
    }

    /// 自定义容量行内错误：仅 `.custom` 且不是有限正数时非 nil；预设档永不报错。
    public var capacityFieldError: CarryOrderFieldError? {
        guard let capacity else { return nil }
        return capacity.isValid ? nil : .capacityMustBePositive
    }

    /// 备注行内错误：trim 后超过 500 字时非 nil（与 `AppNoteSheet` 同一计数口径）。
    public var noteFieldError: CarryOrderFieldError? {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count > Self.noteMaxLength ? .noteTooLong : nil
    }

    /// 件数是否合法（stepper 下限 1；正常 UI 不会低于 1，这里防御性纳入校验）。
    public var isParcelCountValid: Bool {
        parcelCount >= Self.minimumParcelCount
    }

    /// Step 1「下一步」可点：三必选已选 + 自定义容量合法 + 备注不超长 + 件数 ≥ 1。
    public var isCapacityStepValid: Bool {
        isCapacitySelectionComplete
            && capacityFieldError == nil
            && noteFieldError == nil
            && isParcelCountValid
    }

    /// Step 1 置灰原因；`nil` = 可继续进入 Step 2。
    public var capacityBlocker: CarryOrderBlocker? {
        isCapacityStepValid ? nil : .capacityIncomplete
    }

    // MARK: Step 2 时间

    /// 当前模式的必填时间字段是否已选：
    /// `.exact` 只看 `exact`；`.window` 只看 `earliest` 与 `latest`（互斥，T826）。
    public var isTimeFilled: Bool {
        switch timeMode {
        case .exact:
            return exact != nil
        case .window:
            return earliest != nil && latest != nil
        }
    }

    /// 时间行内错误：`.window` 两时刻都已选且 `latest <= earliest` 时
    /// 为 `.latestBeforeEarliest`；其余（含 `.exact`、缺选）为 `nil`。
    public var timeFieldError: CarryOrderFieldError? {
        guard timeMode == .window,
              let earliest,
              let latest,
              latest <= earliest else { return nil }
        return .latestBeforeEarliest
    }

    /// Step 2「继续」可点：当前模式必填已选 + 窗口顺序合法（`latest > earliest`）。
    public var isTimeStepValid: Bool {
        isTimeFilled && timeFieldError == nil
    }

    /// Step 2 置灰原因；`nil` = 可继续进入 Step 3。
    public var timeBlocker: CarryOrderBlocker? {
        isTimeStepValid ? nil : .timeIncomplete
    }

    // MARK: Step 3 联系信息（T864 新增）

    /// 车牌是否必填：**步行配送免车牌**；其余（含尚未选类型，保守口径）都必填。
    public var requiresPlateNumber: Bool {
        vehicleType != .walking
    }

    /// 手机号格式：trim 后允许一个前导 `+`、数字、空格、`-`、括号；数字总数 8–15 位。
    ///
    /// 只做「可读的合理输入」校验，不绑定任何国家号段（样例 `+60 12-345 6789` 可过）。
    public static func isValidPhone(_ raw: String) -> Bool {
        var body = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return false }
        if body.hasPrefix("+") { body.removeFirst() }
        let allowed = CharacterSet(charactersIn: "0123456789 -()")
        guard body.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        let digits = body.filter { $0.isASCII && $0.isNumber }
        return (8...15).contains(digits.count)
    }

    /// 姓名行内错误：trim 后为空。
    public var contactNameError: CarryOrderFieldError? {
        contactName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .contactNameRequired : nil
    }

    /// 手机号行内错误：空 → 必填；有值但格式不合法 → 格式。
    public var contactPhoneError: CarryOrderFieldError? {
        let phone = contactPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        if phone.isEmpty { return .contactPhoneRequired }
        if !Self.isValidPhone(phone) { return .contactPhoneInvalid }
        return nil
    }

    /// 车牌行内错误：仅非步行且 trim 后为空时报（步行免车牌）。
    public var plateNumberError: CarryOrderFieldError? {
        guard requiresPlateNumber else { return nil }
        return plateNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .plateNumberRequired : nil
    }

    /// 联系信息的首要行内错误（顺序：姓名 → 手机号 → 车牌）；`nil` = 本步可继续。
    public var contactFieldError: CarryOrderFieldError? {
        contactNameError ?? contactPhoneError ?? plateNumberError
    }

    /// Step 3「下一步」可点：联系信息全部通过（步行不校验车牌）。
    public var isContactStepValid: Bool {
        contactFieldError == nil
    }

    /// Step 3 置灰原因；`nil` = 可继续进入 Step 4。
    public var contactBlocker: CarryOrderBlocker? {
        isContactStepValid ? nil : .contactIncomplete
    }

    // MARK: Step 4 核对 / 发布

    /// 「发布路线」前置：主页 + Step 1 + Step 2 + **联系信息** 校验全部通过。
    public var isReadyToPublish: Bool {
        isHomeValid && isCapacityStepValid && isTimeStepValid && isContactStepValid
    }

    /// 「发布路线」置灰原因；`nil` = 可发布。
    public var publishBlocker: CarryOrderBlocker? {
        isReadyToPublish ? nil : .prerequisitesIncomplete
    }
}

// MARK: - 文案入口（唯一来源）

/// 新流程的文案常量：页面层只读这里的属性或 `L10n.text(key)`，
/// 本文件不写任何用户可见的中文/English 字面量。
///
/// `carry.order.*` 的 key 只存在于 `localization/pieces/carry.xcstrings`；
/// 时间步的日期/最早/最晚与两种模式名复用既有共享键（见下）。
public enum CarryOrderCopy {

    // MARK: 步骤标题 / 副标（统一「第 n 步，共 3 步」逗号写法，T826）

    public static var step1Title: String { L10n.text("carry.order.step1.title") }
    public static var step1Subtitle: String { L10n.text("carry.order.step1.subtitle") }
    public static var step2Title: String { L10n.text("carry.order.step2.title") }
    public static var step2Subtitle: String { L10n.text("carry.order.step2.subtitle") }
    public static var step3Title: String { L10n.text("carry.order.step3.title") }
    public static var step3Subtitle: String { L10n.text("carry.order.step3.subtitle") }

    // MARK: T864 · 4 步流程（运力 → 时间 → 联系信息 → 核对）

    /// Step 4「核对」（原 Step 3；T865 的核对页使用）。
    public static var step4Title: String { L10n.text("carry.order.step4.title") }
    public static var step4Subtitle: String { L10n.text("carry.order.step4.subtitle") }
    /// Step 3「联系信息」。
    public static var contactTitle: String { L10n.text("carry.order.contact.title") }
    public static var contactSubtitle: String { L10n.text("carry.order.contact.subtitle") }
    /// 返回圆钮读屏文案。
    public static var back: String { L10n.text("carry.order.back") }
    /// 核对页 Route thread 的「联系」节点。
    public static var threadContact: String { L10n.text("carry.order.thread.contact") }
    /// 时间页 `.window` 提示（设计页 22：「选『出发时间段』可填最早 / 最晚时间。」）。
    public static var timeWindowHint: String { L10n.text("carry.order.time.windowHint") }
    /// 车辆类型联动提示模板（两个 %@：车型全名 / 可选类型以 ` / ` 连接）。
    public static var vehicleTypeLinkedHint: String { L10n.text("carry.order.vehicleType.linkedHint") }
    /// 运力页分段「汽车」；「步行」「骑行」复用 `CarryOrderVehicleType.walking/cycling.title`。
    public static var vehicleKindCar: String { L10n.text("carry.order.vehicleKind.car") }

    // MARK: T864 · 联系信息步（Step 3）文案

    public static var contactKindCar: String { L10n.text("carry.order.vehicleKind.car") }
    public static var contactHint: String { L10n.text("carry.order.contact.hint") }
    public static var contactWalkHint: String { L10n.text("carry.order.contact.walkHint") }
    public static var contactWalkNotice: String { L10n.text("carry.order.contact.walkNotice") }
    public static var contactPlateHint: String { L10n.text("carry.order.contact.plateHint") }
    public static var contactNameLabel: String { L10n.text("carry.order.field.contactName") }
    public static var contactPhoneLabel: String { L10n.text("carry.order.field.contactPhone") }
    public static var plateNumberLabel: String { L10n.text("carry.order.field.plateNumber") }
    /// 核对页行标签：联系人 / 手机号 / 车牌。
    public static var contactPersonLabel: String { L10n.text("carry.order.field.contactPerson") }
    public static var plateShortLabel: String { L10n.text("carry.order.field.plateShort") }
    public static var contactNamePlaceholder: String { L10n.text("carry.order.contact.namePlaceholder") }
    public static var contactPhonePlaceholder: String { L10n.text("carry.order.contact.phonePlaceholder") }
    public static var plateNumberPlaceholder: String { L10n.text("carry.order.contact.platePlaceholder") }
    public static var contactIncompleteHint: String { L10n.text("carry.order.contact.incompleteHint") }

    // MARK: 主页

    public static var dispatchLabel: String { L10n.text("carry.order.dispatch.label") }
    public static var homeHint: String { L10n.text("carry.order.home.hint") }
    public static var next: String { L10n.text("carry.order.next") }

    // MARK: Step 1 运力

    public static var step1Caption: String { L10n.text("carry.order.step1.caption") }
    public static var vehicleSizeLabel: String { L10n.text("carry.order.field.vehicleSize") }
    public static var vehicleTypeLabel: String { L10n.text("carry.order.field.vehicleType") }
    public static var capacityLabel: String { L10n.text("carry.order.field.capacity") }
    public static var parcelCountLabel: String { L10n.text("carry.order.field.parcelCount") }
    public static var noteLabel: String { L10n.text("carry.order.field.note") }
    public static var notePlaceholder: String { L10n.text("carry.order.note.placeholder") }
    public static var noteTooLong: String { L10n.text("carry.order.note.tooLong") }
    public static var capacityMustBePositive: String { L10n.text("carry.order.capacity.mustBePositive") }
    public static var capacityHint: String { L10n.text("carry.order.capacity.hint") }
    public static var countDecrease: String { L10n.text("carry.order.count.decrease") }
    public static var countIncrease: String { L10n.text("carry.order.count.increase") }

    // MARK: Step 2 时间

    /// 两种模式名与日期/最早/最晚复用既有共享键（Carrier 角色已有 `carry.time.mode.*`）。
    public static var exactMode: String { L10n.text("carry.time.mode.exact") }
    public static var windowMode: String { L10n.text("carry.time.mode.window") }
    public static var dateLabel: String { L10n.text("send.time.date") }
    public static var earliestLabel: String { L10n.text("send.time.earliest") }
    public static var latestLabel: String { L10n.text("send.time.latest") }
    public static var timeHint: String { L10n.text("carry.order.time.hint") }
    public static var latestBeforeEarliest: String { L10n.text("carry.order.time.latestBeforeEarliest") }
    public static var `continue`: String { L10n.text("carry.order.continue") }

    // MARK: Step 3 核对

    public static var routeDetailsSection: String { L10n.text("carry.order.review.routeDetails") }
    public static var restrictionsLabel: String { L10n.text("carry.order.field.restrictions") }
    public static var departureTimeLabel: String { L10n.text("carry.order.field.departureTime") }
    public static var offeredPriceLabel: String { L10n.text("carry.order.field.offeredPrice") }
    public static var reviewHint: String { L10n.text("carry.order.review.hint") }
    public static var publish: String { L10n.text("carry.order.publish") }
    public static var publishing: String { L10n.text("carry.order.publishing") }
    public static var publishFailed: String { L10n.text("carry.order.publishFailed") }

    // MARK: 发布后悬浮卡

    /// 悬浮卡标题：固定文案「正在匹配订单」（T829：不得换成别的标题）。
    public static var matchingTitle: String { L10n.text("carry.order.matching.title") }

    // MARK: T864 · 承运主页玻璃快捷区（复用 home.quick.* 既有键，不新造同义文案）

    /// 快捷区第 1 行「改为发件」（`home.quick.repeatCarry`）。
    public static var shortcutSwitchToSend: String { L10n.text("home.quick.repeatCarry") }
    /// 快捷区第 1 行右侧说明「暂无历史订单」（`home.quick.repeatUnavailable`）。
    public static var shortcutNoHistory: String { L10n.text("home.quick.repeatUnavailable") }
    /// 快捷区第 2 行「已保存路线」（`home.quick.savedRoutes`）。
    public static var shortcutSavedRoutes: String { L10n.text("home.quick.savedRoutes") }
    /// 快捷区第 3 行「历史」（`home.quick.history`）。
    public static var shortcutHistory: String { L10n.text("home.quick.history") }
    /// 主页地址圆标：P / D（T864 玻璃设计稿；旧 `carry.order.home.originBadge` 起/终 留给未改的核对页）。
    public static var originMark: String { L10n.text("carry.order.home.originMark") }
    public static var destinationMark: String { L10n.text("carry.order.home.destinationMark") }
}
