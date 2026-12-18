// OnwayUI —— B1 包裹信息页（寄件流程第 1 步，`/send/parcel`）
//
// 来源：Sender v3 定稿（~/.dsh/evidence/T740/sender-v3/ 02/11 帧）+ T732 卡面。
// - 层次：大标题「Parcel」→ 副标 Step 1 of 3 → AppStepBar(total 3) → 说明句
//   （send.parcel.caption）→ Size* / Item type* / Weight* / Quantity / Note（optional）→ Next（外壳 footer）
// - 寄件人不再选车型（T732）：车型选择只属于 Carry 侧。
// - 三态落格 S3：前端校验（重量 ≤ 0、尺寸缺项）→ 字段行内 danger，**不发请求**。
// - 禁止项：负数不可提交；单位必须随数值出现，不允许裸数字。
//
// ─────────────────────────────────────────────────────────────────
// 为什么校验逻辑也在本文件里
// ─────────────────────────────────────────────────────────────────
//
// 校验本身是纯逻辑（不依赖 SwiftUI），分成独立文件更干净；但本卡 allowed_files
// 只给了 Send/ 下这几个文件，故 `ParcelDimensions` / `ParcelKind` / `ParcelValidation`
// / `ParcelStepBlocker` 四个纯类型沿用原位（将来可原样搬到独立文件，一行不用改）。
//
// 视觉细节全部走 token；文案全部走 L10n 键（SendParcelCopy 为唯一来源）。

import SwiftUI
import OnwayDomain
import OnwayUIKit
import Foundation

// MARK: - 包裹尺寸

/// 包裹三个边长（cm）。
///
/// 为什么三个边长各自独立而不是一个 `String`：
/// SCREENS B1 明确「三个 TextField（长/宽/高）」，且「尺寸用 30 × 20 × 10 cm 形态」。
/// 拆成三个字段才能在尺寸缺项时**指出缺哪一项**——合并成一个字符串，
/// 用户看到「尺寸不完整」还得自己猜是哪一个没填。
public struct ParcelDimensions: Equatable, Sendable {

    /// 长（cm）。空串表示未填。
    public var length: String
    /// 宽（cm）。空串表示未填。
    public var width: String
    /// 高（cm）。空串表示未填。
    public var height: String

    public init(length: String = "", width: String = "", height: String = "") {
        self.length = length
        self.width = width
        self.height = height
    }

    /// 三项是否都填了（不代表合法，只代表非空）。
    public var isFilled: Bool {
        !length.trimmingCharacters(in: .whitespaces).isEmpty
            && !width.trimmingCharacters(in: .whitespaces).isEmpty
            && !height.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// 三项都合法时给出整型三元组，否则 `nil`。
    ///
    /// 返回 `nil` 的理由不在这里区分——具体哪个字段错了由 `ParcelValidation` 逐字段报，
    /// 这个方法只回答「整体能不能用」。
    public var parsed: (length: Int, width: Int, height: Int)? {
        guard let l = ParcelValidation.positiveCentimetres(length),
              let w = ParcelValidation.positiveCentimetres(width),
              let h = ParcelValidation.positiveCentimetres(height)
        else { return nil }
        return (l, w, h)
    }

    /// 供展示的 `30 × 20 × 10 cm` 形态。任一项不合法时返回 `nil`
    /// （不拿非法值拼一个看起来正常的字符串骗人）。
    public var displayText: String? {
        guard let parsed else { return nil }
        return "\(parsed.length) × \(parsed.width) × \(parsed.height) cm"
    }
}

// MARK: - 包裹类型

/// 货物类型。SCREENS B1 的 Picker 选项。
///
/// 为什么是 enum 而不是自由文本：SCREENS 明确用 `Picker(.menu)`，
/// 且「选项 > 5 时用 .navigationLink」。枚举把「有哪些类型」收敛到一处，
/// 文案走 L10n key，将来加类型编译器会指向所有需要处理的地方。
public enum ParcelKind: String, CaseIterable, Sendable {

    case documents
    case parcel
    case box
    case fragile
    /// 其他（T423）：第五项瓷砖。选中后露出品名输入框（必填），品名进草稿
    /// `parcelName`，不自创 OTHER 提交枚举（契约 U-3 待核，只进草稿+复核回显）。
    case other

    /// 选项文案的 L10n key。
    public var titleKey: String { "send.parcel.kind.\(rawValue)" }
}

/// B1 的回传草稿（T423）：`onNext` 带回它，HomeView 存一份并在复核页 cargo 段回显。
///
/// 只有四项已有字段 + 品名。品名只在选「其他」时有意义（非 other 时为空串），
/// 进既有 `RequestDraft.parcelName` 域字段的口径，不新增提交枚举（U-3 待核）。
public struct SendParcelDraft: Equatable, Sendable {
    public var kind: ParcelKind
    /// 自定义品名（仅 `.other` 时非空）。
    public var parcelName: String
    /// 尺寸三维（T685 进契约）：新建链往返回填。默认全空 = 未填，
    /// 编辑链详情无结构化尺寸源时仍为空串（无源留空，不伪造）。
    public var dimensions: ParcelDimensions
    /// 重量文本（正整数 kg 字符串，校验口径不变）。默认空串 = 未填。
    public var weightText: String
    /// 数量（T732）：1...99，默认 1。复核页 Order details 的「× n」回显。
    public var quantity: Int
    /// 备注（T732，可选）：默认空串（未填）。复核页 Order details 的 Note 回显。
    public var note: String
    /// 尺寸档位（T763 进 draft）：S/M/L/XL；`nil` = 未选。
    ///
    /// 此前它是 `SendParcelContent.@State` —— 返回再进时 `dimensions` 在、
    /// 档位归 nil，行只能显示「Select」。放进草稿才能往返带回。
    /// 与 `dimensions` 同步：选 S/M/L 时把三维写进 `dimensions`；XL 只记档位，
    /// 三维由自定义三格填。
    public var sizePreset: ParcelSizePreset?
    /// 重量档位（T763 进 draft）：预设档之一；`nil` = 自定义或未选。
    ///
    /// `<1 kg` 与 `1 kg` 都写 `weightText = "1"`（整数契约），仅凭 weightText
    /// 无法区分用户选了哪一档 —— 只有这个字段能定回显与 sheet 高亮。
    public var weightPreset: ParcelWeightPreset?

    public init(
        kind: ParcelKind = .parcel,
        parcelName: String = "",
        dimensions: ParcelDimensions = ParcelDimensions(),
        weightText: String = "",
        quantity: Int = 1,
        note: String = "",
        sizePreset: ParcelSizePreset? = nil,
        weightPreset: ParcelWeightPreset? = nil
    ) {
        self.kind = kind
        self.parcelName = parcelName
        self.dimensions = dimensions
        self.weightText = weightText
        // 数量合法区间 1...99（与 AppParcelOptions.Quantity 同口径），越界种入先夹回。
        self.quantity = min(max(quantity, 1), 99)
        self.note = note
        self.sizePreset = sizePreset
        self.weightPreset = weightPreset
    }

    /// 非 other 时一律不带品名：切回四项输入框隐藏，残值不进草稿。
    public var effectiveParcelName: String {
        kind == .other
            ? parcelName.trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
    }
}

extension SendParcelDraft {
    /// 编辑回填种子（T425）：从订单详情的货物名标签反推 B1 草稿。
    ///
    /// 详情数据源只有标签级文本（`OrderDetail.cargoName`，如 `Small parcel`），
    /// 没有结构化枚举，所以映射规则写死在这里、两栈共用一份：
    ///   · `Documents` → `.documents`，`Box` → `.box`，`Fragile` → `.fragile`，
    ///     `Parcel` → `.parcel`（大小写不敏感、去首尾空白后比对）；
    ///   · 其余非空文本（如 `Small parcel`）→ `.other` + `parcelName = 原文`，
    ///     让回填在 B1「其他」输入框里可见，用户可改；
    ///   · 空串 → 默认草稿（`.parcel`，无品名）。
    /// 这是标签→枚举的近似映射，不是真枚举对齐：后端编辑接口定稿（U-2）后
    /// 应改由服务端结构化字段回填。尺寸/重量不在草稿里（见 `SendParcelDraft`
    /// 定义），无源留空重填。
    public init(cargoName: String) {
        let name = cargoName.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name.lowercased() {
        case "documents": self.init(kind: .documents)
        case "box": self.init(kind: .box)
        case "fragile": self.init(kind: .fragile)
        case "parcel": self.init(kind: .parcel)
        case "": self.init()
        default: self.init(kind: .other, parcelName: name)
        }
    }
}

// MARK: - 校验

/// B1 三个字段的校验。
///
/// 设计取舍与 `AuthValidation` 一致：**每个字段返回各自的错误**，
/// 因为界面上每个字段下方都有独立的一行提示位置。
public enum ParcelValidation {

    // MARK: 边界常量
    //
    // 这些数字是**契约约束**，不是风格偏好。SCREENS B1 的禁止项写明
    // 「负数不可提交」，所以下限是 1；上限取一个现实可达的值，
    // 不设上限就等于允许用户填 999999 然后被服务端 400 拒掉。

    /// 尺寸（每个边长）上限，cm。
    ///
    /// 30 米已经远超任何「共享配送」场景能承载的东西。
    /// 设上限的理由不是真实性，而是挡住输入法误触（多按一个 0 就变成 10 倍）。
    public static let dimensionMaxCentimetres = 3000

    /// 重量上限，kg。
    ///
    /// 与 `PositiveInt` 的类型约束配合：重量必须是正整数。
    /// 500kg 已经超出普通家用车能顺路带的量级。
    public static let weightMaxKilograms = 500

    // MARK: 解析

    /// 把一串输入解析成正整数（cm 或 kg 共用）。
    ///
    /// 只接受**纯数字**且 > 0。刻意不接受：
    /// - 小数（`2.5`）：`PositiveInt` 是整型，`weightKg` 的契约也是整型
    /// - 负数与零：SCREENS B1 禁止项「负数不可提交」
    /// - 带单位的输入（`10cm`）：单位由组件另行显示，输入框里不该混进去
    /// - 全角数字与空格：先 trim，再要求 `Int(...)` 能整体解析
    ///
    /// 返回 `nil` 表示「不能用」，不区分原因——原因由各字段的 `xxxError` 给。
    public static func positiveCentimetres(_ raw: String) -> Int? {
        guard let value = parseInt(raw), value > 0, value <= dimensionMaxCentimetres else {
            return nil
        }
        return value
    }

    /// 重量解析（同样的规则，只是上限不同）。
    public static func positiveKilograms(_ raw: String) -> Int? {
        guard let value = parseInt(raw), value > 0, value <= weightMaxKilograms else {
            return nil
        }
        return value
    }

    /// 把输入严格解析成整数。失败返回 `nil`。
    ///
    /// `Int("010")` 是 10，`Int(" 10 ")` 是 nil，`Int("10cm")` 是 nil——
    /// 后者正是我们要的（带单位不接受），前者无害。所以先 trim 再 `Int(...)`。
    private static func parseInt(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Int(trimmed)
    }

    // MARK: 逐字段错误

    /// 尺寸某一个边长的错误。
    ///
    /// - Parameter label: 这一项叫什么（Length / Width / Height），用于拼错误文案。
    public static func dimensionError(_ raw: String, label: String) -> FieldError? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return FieldError(field: "dimension.\(label)", code: .required)
        }
        guard let value = parseInt(trimmed) else {
            return FieldError(field: "dimension.\(label)", code: .invalidFormat)
        }
        if value <= 0 {
            // 「负数不可提交」——0 与负数同属非法，合并成一条提示足够：
            // 用户看到「must be greater than 0」两种情况都能自救。
            return FieldError(field: "dimension.\(label)", code: .tooShort, arguments: ["1"])
        }
        if value > dimensionMaxCentimetres {
            return FieldError(
                field: "dimension.\(label)",
                code: .tooLong,
                arguments: ["\(dimensionMaxCentimetres)"]
            )
        }
        return nil
    }

    /// 重量的错误。
    public static func weightError(_ raw: String) -> FieldError? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return FieldError(field: "weight", code: .required)
        }
        guard let value = parseInt(trimmed) else {
            return FieldError(field: "weight", code: .invalidFormat)
        }
        if value <= 0 {
            return FieldError(field: "weight", code: .tooShort, arguments: ["1"])
        }
        if value > weightMaxKilograms {
            return FieldError(
                field: "weight",
                code: .tooLong,
                arguments: ["\(weightMaxKilograms)"]
            )
        }
        return nil
    }

    // MARK: 整体判断

    /// 当前步是否合法（决定「下一步」按钮是否可用）。
    ///
    /// **只校验尺寸与重量，不校验类型。** 依据是 SCREENS.md §B1 的 S3 落格原文：
    /// 「前端校验（重量 ≤ 0、尺寸缺项）→ 字段下行内，**不发请求**」——
    /// 枚举里只列了这两项，没有「类型未选」。
    ///
    /// 这与「Picker 没有空选项」是同一件事的两面：`Picker(.menu)` 永远有一项选中，
    /// 所以不存在「类型未选」这个状态。第一版把它也当阻塞条件，结果是
    /// **界面上明明显示已选 Parcel、下方却提示「请先选择包裹类型」**——
    /// 自相矛盾，用户会以为界面坏了。这条矛盾是快照比对时看出来的。
    public static func isStepValid(
        dimensions: ParcelDimensions,
        weight: String
    ) -> Bool {
        guard dimensions.parsed != nil else { return false }
        guard positiveKilograms(weight) != nil else { return false }
        return true
    }

    /// 选「其他」时品名必填（M-04 `cargoInfo` ≤500 的口径收窄到本卡：
    /// 只校验非空，长度上限不在本卡）。
    public static func otherNameError(_ raw: String, kind: ParcelKind) -> FieldError? {
        guard kind == .other else { return nil }
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return FieldError(field: "otherName", code: .required)
        }
        return nil
    }

    /// 含品名必填的整体判断（T423）。四项时与 `isStepValid` 等价。
    public static func isStepValid(
        dimensions: ParcelDimensions,
        weight: String,
        kind: ParcelKind,
        parcelName: String
    ) -> Bool {
        guard isStepValid(dimensions: dimensions, weight: weight) else { return false }
        return otherNameError(parcelName, kind: kind) == nil
    }
}

// MARK: - 按钮提示

/// 「下一步」按钮为什么不可点。
///
/// 为什么需要这个：SCREENS §2.6「组件 5 态样本」的 Disabled 一行明确要求
/// 「`.disabled(true)` + **必须有非颜色提示**（如"请先选择取件地"）」。
/// 只把按钮变灰等于让用户自己猜哪里没填——色觉障碍用户甚至看不出变灰了。
public enum ParcelStepBlocker: Equatable, Sendable {

    /// 尺寸有缺项或非法
    case dimensionsInvalid
    /// 重量缺失或非法
    case weightInvalid
    /// 选了「其他」但品名未填（T423）
    case otherNameMissing

    /// 对应的 L10n key。
    public var messageKey: String {
        switch self {
        case .dimensionsInvalid: return "send.parcel.blocker.dimensions"
        case .weightInvalid:     return "send.parcel.blocker.weight"
        case .otherNameMissing: return "send.parcel.blocker.otherName"
        }
    }

    /// 从当前输入推出「第一个」阻塞原因。全部合法时返回 `nil`（按钮可点）。
    ///
    /// 只报**一个**，按字段顺序取第一个：同时列出三条「你还没填完」的提示
    /// 等于把表单变成一张错误清单，用户反而不知道先改哪个。
    public static func first(
        dimensions: ParcelDimensions,
        weight: String,
        kind: ParcelKind = .parcel,
        parcelName: String = ""
    ) -> ParcelStepBlocker? {
        if dimensions.parsed == nil { return .dimensionsInvalid }
        if ParcelValidation.positiveKilograms(weight) == nil { return .weightInvalid }
        if ParcelValidation.otherNameError(parcelName, kind: kind) != nil {
            return .otherNameMissing
        }
        return nil
    }
}

// MARK: - 文案（唯一来源）

/// B1 页面全部可见文案。全部走 L10n 真源，本文件不写字面量。
public enum SendParcelCopy {

    public static var title: String { L10n.text("send.parcel.title") }
    /// 副标题「Step 1 of 3」（T732：三步流程，T731 已改文案键）。
    public static var subtitle: String { L10n.text("send.parcel.subtitle") }

    /// 顶部说明句（T732，定稿 02/11 帧）：`These details help us match the right vehicle for your parcel.`
    /// 无 carrier / sender 字样。
    public static var caption: String { L10n.text("send.parcel.caption") }

    public static var lengthLabel: String { L10n.text("send.parcel.dimension.length") }
    public static var widthLabel: String { L10n.text("send.parcel.dimension.width") }
    public static var heightLabel: String { L10n.text("send.parcel.dimension.height") }

    public static var otherNameRequired: String { L10n.text("send.parcel.otherName.required") }

    public static var nextTitle: String { L10n.text("send.parcel.next") }

    /// 行值未选占位（T763）：既有 L10n 表里没有裸的「Select」键，`send.xcstrings`
    /// 不在本卡 allowed 内 → 先用字面量与 T753 帧1/帧2 的 `Select` 一致；
    /// 补键是后续文案卡的事（届时只改这一处）。
    public static let selectPlaceholder = "Select"
}

// MARK: - 内容层

/// B1 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
///
/// 为什么拆：`AppScreen` 内部是 ScrollView 家族，`ImageRenderer` 没有滚动宿主，
/// 整页渲染只剩背景 → 拿不到像素基线（G-16 判 0 张）。内容层是普通 VStack，
/// 可以离屏渲染。
///
/// T763（T753 README 帧2）：主表改成 inset-grouped 分组语汇 —— 一个
/// `AppInsetGroupedSection` 五行（Size / Item type / Weight / Quantity / Note），
/// 说明句在分组下方（系统 Section footer 位）。三个「选值」行点开由外壳挂的三张
/// sheet（`SendParcelSizeSheet` / `SendParcelItemTypeSheet` /
/// `SendParcelWeightSheet`），Note 行点开既有 `SendParcelNoteSheet`。
///
/// 为什么不是系统 `List` / `Stepper` / `ProgressView`：`ImageRenderer` 离屏渲染下
/// `List` 整屏黄底占位、系统 `Stepper` 与 `ProgressView` 也各自退化成黄底占位符
/// （T760 / T763 探针实测）—— 挂基线等于假网。视觉语汇对齐设计稿、实现只用
/// 可渲染的既有原语：`AppInsetGroupedSection/Row`、`AppStepper`、`AppStepBar`。
public struct SendParcelContent: View {

    // MARK: 状态（全部由外壳持有：Next 在 footer，外壳要能读校验结果）

    @Binding private var kind: ParcelKind
    @Binding private var dimensions: ParcelDimensions
    @Binding private var weight: String
    /// 自定义品名（仅选「其他」时采集）。切走后草稿不带残值，见 `SendParcelDraft.effectiveParcelName`。
    @Binding private var otherName: String
    @Binding private var quantity: Int
    @Binding private var note: String
    /// 尺寸档位（T763 进 draft）：行回显与 sheet 高亮都用它。
    @Binding private var sizePreset: ParcelSizePreset?
    /// 重量档位（T763 进 draft）：`<1 kg` 与 `1 kg` 都写 "1"，只有它能区分。
    @Binding private var weightPreset: ParcelWeightPreset?

    // MARK: 回调（点行 → 外壳弹对应 sheet）

    private let onTapSize: () -> Void
    private let onTapItemType: () -> Void
    private let onTapWeight: () -> Void
    private let onTapNote: () -> Void

    /// 还缺什么（非颜色提示，仅在外壳判定「用户已提交过至少一次选择」后传入）。
    private let blockerMessage: String?

    public init(
        kind: Binding<ParcelKind>,
        dimensions: Binding<ParcelDimensions>,
        weight: Binding<String>,
        otherName: Binding<String>,
        quantity: Binding<Int>,
        note: Binding<String>,
        sizePreset: Binding<ParcelSizePreset?> = .constant(nil),
        weightPreset: Binding<ParcelWeightPreset?> = .constant(nil),
        onTapSize: @escaping () -> Void = {},
        onTapItemType: @escaping () -> Void = {},
        onTapWeight: @escaping () -> Void = {},
        onTapNote: @escaping () -> Void = {},
        blockerMessage: String? = nil
    ) {
        self._kind = kind
        self._dimensions = dimensions
        self._weight = weight
        self._otherName = otherName
        self._quantity = quantity
        self._note = note
        self._sizePreset = sizePreset
        self._weightPreset = weightPreset
        self.onTapSize = onTapSize
        self.onTapItemType = onTapItemType
        self.onTapWeight = onTapWeight
        self.onTapNote = onTapNote
        self.blockerMessage = blockerMessage
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T763：步进指示沿用 `AppStepBar` —— T760 的 Review 仍是它（两步一致），
            // 且 `ProgressView(value:total:)` 在 ImageRenderer 下是黄底占位条（实测）。
            AppStepBar(current: 1, total: 3)

            AppInsetGroupedSection {
                AppInsetGroupedRow(isFirst: true) { sizeRow }
                AppInsetGroupedRow { itemTypeRow }
                AppInsetGroupedRow { weightRow }
                AppInsetGroupedRow { quantityRow }
                AppInsetGroupedRow { noteRow }
            }

            // T763：说明句放分组下方（系统 Section footer 位）—— T753 帧2。
            Text(SendParcelCopy.caption)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, AppSpacing.xs)

            if let blockerMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.info)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .accessibilityHidden(true)
                    Text(blockerMessage)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, AppSpacing.xs)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 行的通用形态（可点行 = LabeledContent + chevron）

    /// 行右值：文字 + chevron。未选占位走 tertiary 色（与已填值区分）。
    private func rowValue(_ text: String, isPlaceholder: Bool) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(text)
                .foregroundStyle(isPlaceholder ? AppColor.textTertiary : AppColor.textPrimary)
                .lineLimit(1)
            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.caption.weight(.semibold))
                .foregroundStyle(AppColor.textTertiary)
                .accessibilityHidden(true)
        }
    }

    /// 可点行：左标签 / 右值（摘要 + chevron），整行是一个按钮 → 弹对应 sheet。
    private func selectRow(
        label: String,
        value: String,
        isPlaceholder: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            LabeledContent {
                rowValue(value, isPlaceholder: isPlaceholder)
            } label: {
                Text(label).foregroundStyle(AppColor.textPrimary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 行下红字（T763 校验时机）：非法值存在时就地说明，不靠「点过 Next」。
    private func errorText(_ message: String) -> some View {
        Text(message)
            .font(AppFont.caption)
            .foregroundStyle(AppColor.danger)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - ① Size 行

    private var sizeRow: some View {
        selectRow(
            label: L10n.text("send.parcel.size.label"),
            value: sizeRowValue,
            isPlaceholder: sizePreset == nil,
            action: onTapSize
        )
    }

    /// Size 行右值：选中档回显（`M · 40 × 30 × 20 cm`）；XL 只显示 `XL`
    /// （三维由自定义三格填，行里放不下）；未选 `Select`。
    private var sizeRowValue: String {
        guard let sizePreset else { return SendParcelCopy.selectPlaceholder }
        if let dims = sizePreset.dimensions {
            return echoText(for: sizePreset, dimensions: dims)
        }
        return sizePreset.shortLabel
    }

    private func echoText(
        for preset: ParcelSizePreset,
        dimensions: (length: String, width: String, height: String)
    ) -> String {
        String(
            format: L10n.text("send.parcel.size.preset.echo"),
            preset.shortLabel,
            dimensions.length,
            dimensions.width,
            dimensions.height
        )
    }

    // MARK: - ② Item type 行

    private var itemTypeRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            selectRow(
                label: L10n.text("send.parcel.itemType.label"),
                value: L10n.text(kind.titleKey),
                isPlaceholder: false,
                action: onTapItemType
            )
            if let error = otherNameRowError { errorText(error) }
        }
    }

    /// 主表行错误（T763 校验时机）：**非法值确实存在**时才显示红字。
    ///
    /// 旧的 `hasAttemptedNext` 是死分支（`isNextEnabled=false` 时 AppButton 不可点、
    /// action 不触发，它永远 false）→ 已删。「选了 Other 却没填品名」在 sheet 里
    /// 就地拦；这里是极端残留态（如旧草稿只有 kind 没品名）的兜底。
    private var otherNameRowError: String? {
        guard kind == .other else { return nil }
        guard ParcelValidation.otherNameError(otherName, kind: kind) != nil else { return nil }
        return SendParcelCopy.otherNameRequired
    }

    // MARK: - ③ Weight 行

    private var weightRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            selectRow(
                label: L10n.text("send.parcel.weight.label"),
                value: weightRowValue,
                isPlaceholder: weightRowValue == SendParcelCopy.selectPlaceholder,
                action: onTapWeight
            )
            if let error = weightRowError { errorText(error) }
        }
    }

    /// Weight 行右值：预设档取档位文案（`<1 kg` / `1 kg` / `3 kg` …）；
    /// 非预设的已填值走自定义回显（`Custom 7 kg`）；未填 `Select`。
    private var weightRowValue: String {
        if let weightPreset { return L10n.text(weightPreset.titleKey) }
        let trimmed = weight.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return SendParcelCopy.selectPlaceholder }
        return L10n.text("send.parcel.weight.custom.echo", [trimmed])
    }

    private var weightRowError: String? {
        guard !weight.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard let error = ParcelValidation.weightError(weight) else { return nil }
        return FieldErrorText.text(for: error)
    }

    // MARK: - ④ Quantity 行

    /// Quantity：`LabeledContent` 形态 + 既有 `AppStepper`（T731 的「− 值 +」）。
    ///
    /// 为什么不直接用系统 `Stepper(value:in:)`：ImageRenderer 下它的
    /// 步进控件是黄底占位符（T763 探针实测），挂基线会是假网。
    /// 边界仍由回调夹在 1...99（`clampedQuantity`），不往组件加参数。
    private var quantityRow: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(L10n.text("send.parcel.quantity.label"))
                .foregroundStyle(AppColor.textPrimary)
            Spacer(minLength: AppSpacing.sm)
            AppStepper(
                valueText: "\(quantity)",
                decreaseLabel: L10n.text("send.parcel.quantity.decrease"),
                increaseLabel: L10n.text("send.parcel.quantity.increase"),
                onDecrease: { quantity = Self.clampedQuantity(quantity - 1) },
                onIncrease: { quantity = Self.clampedQuantity(quantity + 1) }
            )
            .font(AppFont.title.weight(.bold))
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    /// Quantity 的合法区间（1...99）—— 与旧 `AppParcelOptions` 同口径，随组件搬回页面。
    static let minQuantity = 1
    static let maxQuantity = 99

    /// 步进落值统一夹在 1...99：外部种入 0 / 150 这类越界值时，一次点按就回到合法区间，
    /// 不把越界值继续写回去。
    static func clampedQuantity(_ value: Int) -> Int {
        min(maxQuantity, max(minQuantity, value))
    }

    // MARK: - ⑤ Note 行（Button 行 → 既有 SendParcelNoteSheet）

    private var noteRow: some View {
        selectRow(
            label: L10n.text("send.parcel.note.label"),
            value: noteRowValue,
            isPlaceholder: noteTrimmed.isEmpty,
            action: onTapNote
        )
    }

    private var noteTrimmed: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var noteRowValue: String {
        noteTrimmed.isEmpty ? L10n.text("send.parcel.note.placeholder") : noteTrimmed
    }
}

// MARK: - 外壳

/// B1 页面外壳。只套 `AppScreen` 与导航，视觉全在 `SendParcelContent`。
///
/// 内容永远可滚（AppScreen 默认滚动槽），Next 固定在 footer 底栏（T600）。
/// T763：外壳额外挂四张 sheet（Size / Item type / Weight / Note）。
public struct SendParcelView: View {

    private let onNext: (SendParcelDraft) -> Void

    /// - Parameter initial: 编辑回填种子（T425）。默认空草稿 = 新建寄件的原行为。
    ///   尺寸/重量自 T685 进草稿契约：新建链经 HomeView 的 sendParcel
    ///   回填恢复（往返不丢）；编辑链详情只有标签级货物名、无结构化
    ///   尺寸重量源时 initial 里仍为空，无源留空重填（不伪造）。
    ///   T763：`sizePreset` / `weightPreset` 也进草稿并从 initial 回填
    ///   （此前是页面/组件 @State，返回再进或 sheet 重开会丢）。
    public init(
        initial: SendParcelDraft = SendParcelDraft(),
        onNext: @escaping (SendParcelDraft) -> Void = { _ in }
    ) {
        self.onNext = onNext
        self.initial = initial
        self._dimensions = State(initialValue: initial.dimensions)
        self._weight = State(initialValue: initial.weightText)
        self._kind = State(initialValue: initial.kind)
        self._otherName = State(initialValue: initial.effectiveParcelName)
        // T732：数量越界种子先夹回 1...99；备注原样回填。
        self._quantity = State(initialValue: min(max(initial.quantity, 1), 99))
        self._note = State(initialValue: initial.note)
        self._sizePreset = State(initialValue: initial.sizePreset)
        self._weightPreset = State(initialValue: initial.weightPreset)
    }

    private let initial: SendParcelDraft

    // MARK: 表单状态（T600：从 Content 提升到外壳）
    //
    // Next 要进 AppScreen 的 footer 底栏（键盘顶起恒定），外壳必须能读到
    // 校验结果。状态在这里持有一份，Content 收 Binding，不另存副本——
    // 两处各存一份的话，footer 的按钮启用态与内容层的行内错误会互相矛盾。

    @State private var kind: ParcelKind
    @State private var dimensions = ParcelDimensions()
    @State private var weight = ""
    @State private var otherName = ""
    /// 数量（T732）：默认 1，1...99；复核页 Order details 的「× n」来源。
    @State private var quantity = 1
    /// 备注（T732，可选）：默认空串；复核页 Order details 的 Note 行来源。
    @State private var note = ""
    /// 尺寸/重量档位（T763）：进 draft，返回再进/重开 sheet 不丢。
    @State private var sizePreset: ParcelSizePreset?
    @State private var weightPreset: ParcelWeightPreset?

    // MARK: Sheet 展示状态（T763）

    @State private var isSizeSheetPresented = false
    @State private var isItemTypeSheetPresented = false
    @State private var isWeightSheetPresented = false
    /// 备注 sheet 是否打开（T745）。
    @State private var isNoteSheetPresented = false
    /// 备注 sheet 内的编辑副本：只有 Save 才写回 `note`，Cancel/下滑丢弃（T745）。
    @State private var noteDraft = ""

    /// T763：`hasAttemptedNext` 的替代语义 —— 「用户已经从某个 sheet 提交过一次选择」。
    ///
    /// 旧的那枚只在 Next 的 action 里置 true，而 `isNextEnabled == false` 时 AppButton
    /// 不可点、action 不触发 → 永远 false（死分支），`blockerHint` 因此常驻。
    /// 现在改由 sheet 的 Save/Done 置位：一次都没提交前不弹笼统提示（行内 `Select`
    /// 占位已说明没选）；提交过后若还缺必填，才显示一条 blockerHint 指路。
    @State private var hasCommittedSelection = false

    /// 与按钮启用态同源（SCREENS B1 S3）：校验不过直接禁用，不点了才报错。
    private var isNextEnabled: Bool {
        ParcelValidation.isStepValid(
            dimensions: dimensions, weight: weight, kind: kind, parcelName: otherName
        )
    }

    /// 还需补齐什么（非颜色提示）。只在这位用户提交过一次选择之后才给（T763）。
    private var blockerMessage: String? {
        guard hasCommittedSelection else { return nil }
        guard let blocker = ParcelStepBlocker.first(
            dimensions: dimensions,
            weight: weight,
            kind: kind,
            parcelName: otherName
        ) else { return nil }
        return L10n.text(blocker.messageKey)
    }

    private var nextButton: some View {
        // ── 主按钮固定在底栏，不在内容流里（T600，照 LoginView 范例）──
        //
        // 旧位置：按钮在滚动内容里。键盘弹起时内容被挤压，
        // Weight 行被压半、Next 被键盘完全盖住（T596 03 图实证）。
        //
        // 新位置：`AppScreen` 的 `safeAreaInset(edge: .bottom)`。
        // 键盘弹出时系统把整条底栏顶到键盘上方，按钮与键盘距离恒定；
        // 键盘收起时回到底部安全区。平台行为，不靠手算补偿量。
        AppButton(SendParcelCopy.nextTitle, isEnabled: isNextEnabled) {
            // 双保险：即使有人把按钮的 isEnabled 接错，这里也不会在非法状态下前进。
            guard isNextEnabled else { return }
            onNext(SendParcelDraft(
                kind: kind,
                parcelName: otherName,
                dimensions: dimensions,
                weightText: weight,
                quantity: quantity,
                note: note,
                sizePreset: sizePreset,
                weightPreset: weightPreset
            ))
        }
    }

    public var body: some View {
        AppScreen(
            title: SendParcelCopy.title,
            subtitle: SendParcelCopy.subtitle,
            content: {
                SendParcelContent(
                    kind: $kind,
                    dimensions: $dimensions,
                    weight: $weight,
                    otherName: $otherName,
                    quantity: $quantity,
                    note: $note,
                    sizePreset: $sizePreset,
                    weightPreset: $weightPreset,
                    onTapSize: { isSizeSheetPresented = true },
                    onTapItemType: { isItemTypeSheetPresented = true },
                    onTapWeight: { isWeightSheetPresented = true },
                    onTapNote: {
                        // 打开时把当前备注带进编辑副本（Cancel 不写回，所以不能直接编辑 note）。
                        noteDraft = note
                        isNoteSheetPresented = true
                    },
                    blockerMessage: blockerMessage
                )
            },
            footer: {
                nextButton
            }
        )
        // T745：备注弹窗（与 Home 的 Sender/Recipient details 同一 AppSheet 体验）。
        // 下滑/关闭 = Cancel（不写回）；Save 才把 trim 后的文本写回 `note`。
        .appSheet(
            isPresented: $isNoteSheetPresented,
            config: AppSheetConfig(
                title: L10n.text("send.parcel.note.sheetTitle"),
                detents: [.medium, .large],
                showsCloseButton: false
            ),
            onClose: {
                // 下滑关闭等同取消：丢弃编辑副本，不动 note。
                isNoteSheetPresented = false
            }
        ) {
            SendParcelNoteSheet(
                note: $noteDraft,
                onSave: {
                    // 空串保存 = 清空备注（回到占位态）；两侧空白不保留。
                    note = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    isNoteSheetPresented = false
                    hasCommittedSelection = true
                },
                onCancel: {
                    isNoteSheetPresented = false
                }
            )
        }
        // T763：三张选择 sheet —— 编辑副本 + Save(Done) 写回 / Cancel 丢弃，
        // 与 T745 备注 sheet 同一语义。
        .appSheet(
            isPresented: $isSizeSheetPresented,
            config: AppSheetConfig(
                title: L10n.text("send.parcel.size.label"),
                detents: [.medium, .large],
                showsCloseButton: false
            ),
            onClose: { isSizeSheetPresented = false }
        ) {
            SendParcelSizeSheet(
                initialPreset: sizePreset,
                initialDimensions: dimensions,
                onDone: { preset, dims in
                    sizePreset = preset
                    dimensions = dims
                    hasCommittedSelection = true
                    isSizeSheetPresented = false
                },
                onCancel: { isSizeSheetPresented = false }
            )
        }
        .appSheet(
            isPresented: $isItemTypeSheetPresented,
            config: AppSheetConfig(
                title: L10n.text("send.parcel.itemType.label"),
                detents: [.medium, .large],
                showsCloseButton: false
            ),
            onClose: { isItemTypeSheetPresented = false }
        ) {
            SendParcelItemTypeSheet(
                initialKind: kind,
                initialName: otherName,
                onDone: { newKind, newName in
                    kind = newKind
                    otherName = newName
                    hasCommittedSelection = true
                    isItemTypeSheetPresented = false
                },
                onCancel: { isItemTypeSheetPresented = false }
            )
        }
        .appSheet(
            isPresented: $isWeightSheetPresented,
            config: AppSheetConfig(
                title: L10n.text("send.parcel.weight.label"),
                detents: [.medium, .large],
                showsCloseButton: false
            ),
            onClose: { isWeightSheetPresented = false }
        ) {
            SendParcelWeightSheet(
                initialWeight: weight,
                initialPreset: weightPreset,
                onDone: { newWeight, newPreset in
                    weight = newWeight
                    weightPreset = newPreset
                    hasCommittedSelection = true
                    isWeightSheetPresented = false
                },
                onCancel: { isWeightSheetPresented = false }
            )
        }
    }
}

// MARK: - T763 · Size sheet

/// Size 选择 sheet：S / M / L / XL 单选行 + 选中 XL 时展开自定义三维三格。
///
/// 编辑副本 + Save 写回 / Cancel 丢弃（与 T745 备注 sheet 同语义）。
/// 不用系统 `List` / `Picker`（ImageRenderer 黄条）——单选行是
/// `AppInsetGroupedRow` + 自绘 checkmark。
struct SendParcelSizeSheet: View {

    private let onDone: (ParcelSizePreset, ParcelDimensions) -> Void
    private let onCancel: () -> Void

    @State private var presetDraft: ParcelSizePreset?
    @State private var lengthDraft: String
    @State private var widthDraft: String
    @State private var heightDraft: String
    /// 点过 Save 才显示「必填」这类空值错误（填了非法值则即时显示）。
    @State private var didAttemptSave = false

    init(
        initialPreset: ParcelSizePreset?,
        initialDimensions: ParcelDimensions,
        onDone: @escaping (ParcelSizePreset, ParcelDimensions) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onDone = onDone
        self.onCancel = onCancel
        _presetDraft = State(initialValue: initialPreset)
        _lengthDraft = State(initialValue: initialDimensions.length)
        _widthDraft = State(initialValue: initialDimensions.width)
        _heightDraft = State(initialValue: initialDimensions.height)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppInsetGroupedSection {
                ForEach(Array(ParcelSizePreset.allCases.enumerated()), id: \.element) { index, item in
                    AppInsetGroupedRow(isFirst: index == 0) {
                        presetRow(item)
                    }
                }
                if presetDraft == .extraLarge {
                    AppInsetGroupedRow {
                        customDimensionsFields
                    }
                }
            }

            AppButton(L10n.text("send.contact.save"), style: .primary, isEnabled: presetDraft != nil) {
                tapSave()
            }
            AppButton(L10n.text("send.parcel.note.cancel"), style: .secondary) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 单选行

    private func presetRow(_ item: ParcelSizePreset) -> some View {
        Button {
            presetDraft = item
            if let dims = item.dimensions {
                lengthDraft = dims.length
                widthDraft = dims.width
                heightDraft = dims.height
            }
        } label: {
            HStack(spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(item.shortLabel)
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.textPrimary)
                    Text(L10n.text(item.captionKey))
                        .font(AppFont.captionSmall)
                        .foregroundStyle(AppColor.textSecondary)
                }
                Spacer(minLength: AppSpacing.sm)
                if presetDraft == item {
                    Image(systemName: "checkmark")
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.primary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(presetDraft == item ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: XL 自定义三维三格

    private var customDimensionsFields: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.sm) {
                dimensionField(
                    text: $lengthDraft,
                    label: SendParcelCopy.lengthLabel,
                    errorMessage: dimensionFieldError(lengthDraft, label: SendParcelCopy.lengthLabel)
                )
                dimensionField(
                    text: $widthDraft,
                    label: SendParcelCopy.widthLabel,
                    errorMessage: dimensionFieldError(widthDraft, label: SendParcelCopy.widthLabel)
                )
                dimensionField(
                    text: $heightDraft,
                    label: SendParcelCopy.heightLabel,
                    errorMessage: dimensionFieldError(heightDraft, label: SendParcelCopy.heightLabel)
                )
            }

            let messages = [
                dimensionFieldError(lengthDraft, label: SendParcelCopy.lengthLabel),
                dimensionFieldError(widthDraft, label: SendParcelCopy.widthLabel),
                dimensionFieldError(heightDraft, label: SendParcelCopy.heightLabel),
            ].compactMap { $0 }
            if !messages.isEmpty {
                Text(messages.joined(separator: " · "))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dimensionField(
        text: Binding<String>,
        label: String,
        errorMessage: String?
    ) -> some View {
        HStack(spacing: AppSpacing.xs) {
            AppTextField.bareInput(
                kind: .decimal,
                text: text,
                placeholder: label,
                errorMessage: errorMessage,
                horizontalPadding: 8
            )
            .monospacedDigit()
            .accessibilityLabel(label)

            Text(L10n.text("send.parcel.unit.cm"))
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    /// 单格错误：填了非法 → 即时红；空着 → 点过 Save 之后才报必填。
    private func dimensionFieldError(_ raw: String, label: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            guard didAttemptSave else { return nil }
        }
        guard let error = ParcelValidation.dimensionError(raw, label: label) else { return nil }
        return FieldErrorText.text(for: error)
    }

    // MARK: Save

    private func tapSave() {
        guard let presetDraft else { return }
        if presetDraft == .extraLarge {
            // 三格必须各自合法（空串在 dimensionError 里也是 .required → 不放行）。
            let dimsOk = ParcelValidation.dimensionError(lengthDraft, label: SendParcelCopy.lengthLabel) == nil
                && ParcelValidation.dimensionError(widthDraft, label: SendParcelCopy.widthLabel) == nil
                && ParcelValidation.dimensionError(heightDraft, label: SendParcelCopy.heightLabel) == nil
            if !dimsOk { didAttemptSave = true; return }
            onDone(presetDraft, ParcelDimensions(length: lengthDraft, width: widthDraft, height: heightDraft))
            return
        }
        guard let dims = presetDraft.dimensions else { return }
        onDone(presetDraft, ParcelDimensions(length: dims.length, width: dims.width, height: dims.height))
    }
}

// MARK: - T763 · Item type sheet

/// Item type 选择 sheet：documents / parcel / fragile / box / other 单选行；
/// 选中 Other 时同一 sheet 内展开品名输入（必填，错误就地显示）。
struct SendParcelItemTypeSheet: View {

    private let onDone: (ParcelKind, String) -> Void
    private let onCancel: () -> Void

    @State private var kindDraft: ParcelKind
    @State private var nameDraft: String
    @State private var didAttemptSave = false

    /// 选项顺序沿用 T732 定稿（documents / parcel / fragile / box / other）——
    /// 原来是 `AppParcelOptions.kindOrder` 的 Sender 专用覆盖值；kindOrder 删了，顺序搬这里。
    static let optionOrder: [ParcelKind] = [.documents, .parcel, .fragile, .box, .other]

    init(
        initialKind: ParcelKind,
        initialName: String,
        onDone: @escaping (ParcelKind, String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onDone = onDone
        self.onCancel = onCancel
        _kindDraft = State(initialValue: initialKind)
        _nameDraft = State(initialValue: initialName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppInsetGroupedSection {
                ForEach(Array(Self.optionOrder.enumerated()), id: \.element) { index, item in
                    AppInsetGroupedRow(isFirst: index == 0) {
                        kindRow(item)
                    }
                }
                if kindDraft == .other {
                    AppInsetGroupedRow {
                        otherNameField
                    }
                }
            }

            AppButton(L10n.text("send.contact.save"), style: .primary) {
                tapSave()
            }
            AppButton(L10n.text("send.parcel.note.cancel"), style: .secondary) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func kindRow(_ item: ParcelKind) -> some View {
        Button {
            kindDraft = item
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Text(L10n.text(item.titleKey))
                    .foregroundStyle(AppColor.textPrimary)
                Spacer(minLength: AppSpacing.sm)
                if kindDraft == item {
                    Image(systemName: "checkmark")
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.primary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(kindDraft == item ? [.isButton, .isSelected] : .isButton)
    }

    private var otherNameField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            AppTextField(
                label: L10n.text("send.parcel.otherName.label"),
                text: $nameDraft,
                kind: .plain,
                placeholder: L10n.text("send.parcel.otherName.placeholder")
            )
            if didAttemptSave, otherNameInvalid {
                Text(SendParcelCopy.otherNameRequired)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var otherNameInvalid: Bool {
        ParcelValidation.otherNameError(nameDraft, kind: kindDraft) != nil
    }

    private func tapSave() {
        if otherNameInvalid {
            didAttemptSave = true
            return
        }
        onDone(kindDraft, nameDraft)
    }
}

// MARK: - T763 · Weight sheet

/// Weight 选择 sheet：5 个预设行 + Custom 行（选中展开数值输入 + kg）。
struct SendParcelWeightSheet: View {

    /// 选中项：预设档之一，或自定义（nil 预设）。`nil` = 还没选（weight 为空时）。
    enum Selection: Equatable {
        case preset(ParcelWeightPreset)
        case custom
    }

    private let onDone: (String, ParcelWeightPreset?) -> Void
    private let onCancel: () -> Void

    @State private var selection: Selection?
    @State private var textDraft: String
    @State private var didAttemptSave = false

    init(
        initialWeight: String,
        initialPreset: ParcelWeightPreset?,
        onDone: @escaping (String, ParcelWeightPreset?) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onDone = onDone
        self.onCancel = onCancel
        _textDraft = State(initialValue: initialWeight)
        if let initialPreset {
            _selection = State(initialValue: .preset(initialPreset))
        } else if !initialWeight.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            _selection = State(initialValue: .custom)
        } else {
            _selection = State(initialValue: nil)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppInsetGroupedSection {
                ForEach(Array(ParcelWeightPreset.allCases.enumerated()), id: \.element) { index, item in
                    AppInsetGroupedRow(isFirst: index == 0) {
                        optionRow(
                            title: L10n.text(item.titleKey),
                            isSelected: selection == .preset(item)
                        ) {
                            selection = .preset(item)
                            textDraft = item.kilogramsText
                        }
                    }
                }
                AppInsetGroupedRow {
                    optionRow(
                        title: L10n.text("send.parcel.weight.custom"),
                        isSelected: selection == .custom
                    ) {
                        selection = .custom
                    }
                }
                if selection == .custom {
                    AppInsetGroupedRow {
                        customWeightField
                    }
                }
            }

            AppButton(L10n.text("send.contact.save"), style: .primary, isEnabled: selection != nil) {
                tapSave()
            }
            AppButton(L10n.text("send.parcel.note.cancel"), style: .secondary) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func optionRow(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Text(title)
                    .foregroundStyle(AppColor.textPrimary)
                Spacer(minLength: AppSpacing.sm)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.primary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var customWeightField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.xs) {
                AppTextField.bareInput(
                    kind: .decimal,
                    text: $textDraft,
                    placeholder: L10n.text("send.parcel.weight.custom.placeholder"),
                    errorMessage: weightFieldError,
                    horizontalPadding: 8
                )
                .monospacedDigit()
                .accessibilityLabel(L10n.text("send.parcel.weight.label"))

                Text(L10n.text("send.parcel.unit.kg"))
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
            }

            if let weightFieldError {
                Text(weightFieldError)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(L10n.text("send.parcel.weight.custom.help"))
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 自定义重量错误：填了非法 → 即时红；空着 → 点过 Save 之后才报必填。
    private var weightFieldError: String? {
        let trimmed = textDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            guard didAttemptSave else { return nil }
        }
        guard let error = ParcelValidation.weightError(textDraft) else { return nil }
        return FieldErrorText.text(for: error)
    }

    private func tapSave() {
        switch selection {
        case .preset(let item):
            onDone(item.kilogramsText, item)
        case .custom:
            // 直接用校验函数判定（`weightFieldError` 被 didAttemptSave 门控，空值首点时是 nil）。
            if ParcelValidation.weightError(textDraft) != nil { didAttemptSave = true; return }
            onDone(textDraft.trimmingCharacters(in: .whitespacesAndNewlines), nil)
        case nil:
            didAttemptSave = true
        }
    }
}

/// 备注 sheet 内容（T745）。
///
/// 复用既有 `AppTextField` + 系统 `.textFieldStyle(.roundedBorder)`（与 Home 联系人 sheet 同款白底描边）
/// + `AppButton`：不自造输入框、不自造按钮。上限 500 字符与后端 `otherNote` 同口径
/// （本地拦，超限时禁用 Save 并给可读提示，不发非法数据）。
private struct SendParcelNoteSheet: View {
    @Binding var note: String
    let onSave: () -> Void
    let onCancel: () -> Void

    /// 备注上限：与 `docs/backend/02-delivery-create.md` 的 `otherNote` ≤500 同口径
    /// （备注是自由文本，服务端没有更严的约束）。
    private static let maxLength = 500

    private var trimmed: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var isTooLong: Bool { trimmed.count > Self.maxLength }
    private var canSave: Bool { !isTooLong }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            Text(L10n.text("send.parcel.note.sheetSubtitle"))
                .font(AppFont.body)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            // T758：`boxStyle` 已删（README #15）。sheet 内原本要的白底描边形态
            // 改由系统 `.textFieldStyle(.roundedBorder)` 表达。
            AppTextField(
                label: L10n.text("send.parcel.note.label"),
                text: $note,
                kind: .plain,
                placeholder: L10n.text("send.parcel.note.placeholder")
            )
            .textFieldStyle(.roundedBorder)

            if isTooLong {
                Text(L10n.text("send.parcel.note.tooLong"))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            AppButton(L10n.text("send.contact.save"), style: .primary, isEnabled: canSave) {
                onSave()
            }

            AppButton(L10n.text("send.parcel.note.cancel"), style: .secondary) {
                onCancel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Previews

#Preview("B1 Parcel") {
    SendParcelView()
}
