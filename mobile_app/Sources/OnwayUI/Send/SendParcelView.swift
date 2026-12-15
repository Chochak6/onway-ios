// OnwayUI —— B1 包裹信息页（发布寄件请求第一步，`/send/parcel`）
//
// 来源：docs/design/SCREENS.md §B1 + docs/design/IA-FLOW.md §4.1
// - 层次：navigationTitle「Parcel」→ 三字段分组（类型 / 尺寸 / 重量）→ 底部 Next
// - 组件：Picker(.menu)（包裹类型）+ 三个 TextField（长/宽/高）+ TextField（重量）+ 主按钮
// - 三态落格 S3：前端校验（重量 ≤ 0、尺寸缺项）→ 字段行内 danger，**不发请求**
// - 禁止项：负数不可提交；单位必须随数值出现，不允许裸数字
//
// ─────────────────────────────────────────────────────────────────
// 为什么校验逻辑也在本文件里
// ─────────────────────────────────────────────────────────────────
//
// 它与视图放一起**不是因为省事**，而是因为本卡 `allowed_files` 只给了这一个源文件。
// 校验本身是纯逻辑（不依赖 SwiftUI），分成独立文件更干净；
// 将来扩卡时应当把下面的 `ParcelValidation` / `ParcelDimensions` / `ParcelKind`
// / `ParcelStepBlocker` 四个类型原样搬到 `SendParcelValidation.swift`，
// 一行代码都不用改——它们本来就不 import SwiftUI 之外的任何视图 API。
//
// ─────────────────────────────────────────────────────────────────
// 字段集合以 SCREENS.md 为准，不是任务卡
// ─────────────────────────────────────────────────────────────────
//
// 卡面写「包裹名称 / 重量 / 尺寸 / 货物类型」四字段；
// SCREENS.md §B1（282–284 行）只写「类型 / 尺寸 / 重量」三字段，**没有包裹名称**，
// 且明确「三个 TextField（长/宽/高）」——尺寸是三个独立输入，不是一个。
// 卡面自己授权「以文档为准并报告差异」，已按文档实现并开单 R-20261210-1207。
// Domain 的 `RequestDraft.parcelName` 仍在，但 B1 不采集它。

import SwiftUI
import OnwayDomain
import OnwayUIKit
import Foundation
import OnwayDomain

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

    /// 选项图标（T504 起走统一风格模板图，不再走 SF Symbols）。
    ///
    /// 取 `AppIcon.CargoCustom` 而不是在这里裸写资源名：登记只在一处，
    /// 写错在开发期由 `AppIcon.templateImage` 直接 `fatalError` 暴露，
    /// 不会出现「某一格空白、要靠截图才发现」（见 `AppIcon.swift` 头注释的两起事故）。
    ///
    /// 为什么这一格组换掉、而状态胶囊不换：四格是同族并排选类别，正是这套
    /// SVG（24 网格 / 1.8 线宽 / 同一引擎）的设计用途；用户真机反馈要求换进去
    /// （见 `ICON-SET-VEHICLE-CARGO.md` §4 更正）。`.other` 也一并换成
    /// `cargo-other`（开放板条箱）——原来借用的 `Nav.edit`（铅笔）表达的是
    /// 「可编辑」，不是货物类别，在这一排里是错位语义。
    ///
    /// `switch` 而不是字典：将来加类型时编译器会强制在这里补一行，
    /// 字典会静默返回 nil、那一格的图标变成空白。
    public var templateImageName: String {
        switch self {
        case .documents: return AppIcon.CargoCustom.documents
        case .parcel:    return AppIcon.CargoCustom.parcel
        case .box:       return AppIcon.CargoCustom.box
        case .fragile:   return AppIcon.CargoCustom.fragile
        case .other:     return AppIcon.CargoCustom.other
        }
    }
}

/// B1 的回传草稿（T423）：`onNext` 带回它，HomeView 存一份并在复核页 cargo 段回显。
///
/// 只有四项已有字段 + 品名。品名只在选「其他」时有意义（非 other 时为空串），
/// 进既有 `RequestDraft.parcelName` 域字段的口径，不新增提交枚举（U-3 待核）。
public struct SendParcelDraft: Equatable, Sendable {
    public var kind: ParcelKind
    /// 自定义品名（仅 `.other` 时非空）。回显到复核页 Cargo 段。
    public var parcelName: String
    /// 车型大类（T426）：引用共用车型目录真源 `CarryVehicleClass`（与 C2 同源，不复制）。
    public var vehicleClass: CarryVehicleClass?
    /// 具体型号（T426）。`microCargo` 无具体型号时恒为 `nil`（占位不可选，不自动落首）。
    public var specificModel: CarrySpecificModel?

    public init(
        kind: ParcelKind = .parcel,
        parcelName: String = "",
        vehicleClass: CarryVehicleClass? = nil,
        specificModel: CarrySpecificModel? = nil
    ) {
        self.kind = kind
        self.parcelName = parcelName
        self.vehicleClass = vehicleClass
        // 型号必须属于大类；错配或空型号大类（microCargo）一律归 `nil`，不造假型号。
        if let specificModel, specificModel.vehicleClass == vehicleClass {
            self.specificModel = specificModel
        } else {
            self.specificModel = nil
        }
    }

    /// 当前所选型号的三维容量只读区间字符串（与 C2 同源）。未选型号（含 microCargo 占位）时为 `nil`。
    public var vehicleDimensions: (length: String, load: String, volume: String)? {
        specificModel?.dimensions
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

    /// 尺寸超所选型号区间提示（T426）：**只提示、允许提交**，绝不拦截。
    ///
    /// 区间是真源里的字符串（如 `0.8–1.2m`），只在三填与区间都能数值解析时判定；
    /// 任一边解析不出（如重量带 `t` 单位的区间 `1.5–2.0t`、体积 `m³`）一律不提示。
    /// 结构化数值区间表待字典定版另卡，本卡不自创解析表。
    ///
    /// - Returns: `true` = 任一边超过对应区间上限（仅长度 m 轴能解析时可比）。
    public static func exceedsVehicleReference(
        dimensions: ParcelDimensions,
        model: CarrySpecificModel?
    ) -> Bool {
        guard let model else { return false }
        guard let lengthCmRange = metreRange(model.dimensions.length) else { return false }
        // 单边已填即可比：只填了长就拿长比，不等三维齐（提示是即时对照，不是提交拦截）。
        guard let lengthCmValue = positiveCentimetres(dimensions.length) else { return false }
        let lengthCm = Double(lengthCmValue)
        return lengthCm > lengthCmRange.upperBound * 100
    }

    /// 把形如 `0.8–1.2m` 的长度区间字符串解析成米数双数。解析不出返回 `nil`。
    /// 只认目录现有格式：数字 + `–` + 数字 + `m`，不猜单位、不做换算表。
    private static func metreRange(_ raw: String) -> (lowerBound: Double, upperBound: Double)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasSuffix("m"), !trimmed.hasSuffix("m³") else { return nil }
        let parts = trimmed.dropLast().split(separator: "–", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let low = Double(parts[0].trimmingCharacters(in: .whitespaces)),
              let high = Double(parts[1].trimmingCharacters(in: .whitespaces)),
              high >= low else { return nil }
        return (low, high)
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
    /// 副标题里的「Step 1 of 4」。步数由 AppStepBar 视觉呈现，
    /// 但读屏用户看不到那三根细条，所以标题下方必须有一句文字说明。
    public static var subtitle: String { L10n.text("send.parcel.subtitle") }

    /// 「你要寄什么？」—— 设计稿 `What are you sending?`（问句，不是表单标签）。
    ///
    /// key 沿用 `send.parcel.kind.label`（T322 只改了它的译文，没有新增 key）：
    /// 同一个 key 在改版前是 `Parcel type` / `包裹类型`，现在是问句。
    /// 语义从「字段名」变成「一段的标题」，但指向的仍然是「货物的种类」这一件事，
    /// 新建 key 会让旧 key 变成无用残留（G-27 只增不减，删不掉）。
    public static var kindLabel: String { L10n.text("send.parcel.kind.label") }

    public static var dimensionsLabel: String { L10n.text("send.parcel.dimensions.label") }
    public static var lengthLabel: String { L10n.text("send.parcel.dimension.length") }
    public static var widthLabel: String { L10n.text("send.parcel.dimension.width") }
    public static var heightLabel: String { L10n.text("send.parcel.dimension.height") }

    public static var weightLabel: String { L10n.text("send.parcel.weight.label") }

    public static var otherNameLabel: String { L10n.text("send.parcel.otherName.label") }
    public static var otherNamePlaceholder: String { L10n.text("send.parcel.otherName.placeholder") }
    public static var otherNameRequired: String { L10n.text("send.parcel.otherName.required") }

    /// 车型两层（T426）：大类芯片 + 具体型号下拉，引用 C2 共用目录文案口径。
    public static var vehicleLabel: String { L10n.text("send.parcel.vehicle.label") }
    public static var vehicleModelLabel: String { L10n.text("send.parcel.vehicle.modelLabel") }
    /// microCargo 无型号时的占位提示（下拉禁用 + 行内提示，不造型号）。
    public static var vehicleNoModel: String { L10n.text("send.parcel.vehicle.noModel") }
    /// 尺寸行下参考区间标签（字符串对照，只提示不拦截）。
    public static var vehicleSizeHint: String { L10n.text("send.parcel.vehicle.sizeHint") }
    /// 超所选型号参考区间时的行内提示（允许提交）。
    public static var vehicleSizeWarning: String { L10n.text("send.parcel.vehicle.sizeWarning") }

    /// 单位后缀。SCREENS B1 禁止项：「单位必须随数值出现，不允许裸数字」，
    /// 所以每个数字输入框的值区域都要把单位排在右侧（T178 起由 `AppFormRow`
    /// 的 field 闭包自己排，`bareInput` 不带单位参数）。
    public static var centimetreUnit: String { L10n.text("send.parcel.unit.cm") }
    public static var kilogramUnit: String { L10n.text("send.parcel.unit.kg") }

    public static var nextTitle: String { L10n.text("send.parcel.next") }
}

// MARK: - 内容层

/// B1 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
///
/// 为什么拆：`AppScreen` 内部是 ScrollView 家族，`ImageRenderer` 没有滚动宿主，
/// 整页渲染只剩背景 → 拿不到像素基线（G-16 判 0 张）。内容层是普通 VStack，
/// 可以离屏渲染。
public struct SendParcelContent: View {

    // MARK: 状态

    /// 包裹类型。**非可选，默认 `.parcel`。**
    ///
    /// 为什么不是 `ParcelKind?`：改版前 `AppPicker` 的 selection 是 `Value` 不是 `Value?`，
    /// 表达不了「未选」；改版后 `AppChoiceGrid` 同样是单选、恒有一项选中。
    ///
    /// 第一版为了保住「未选」语义，让控件显示 `.parcel` 而状态仍是 `nil` ——
    /// 结果界面上写着已选 Parcel、提示却说「请先选择包裹类型」，自相矛盾
    /// （快照比对时看出来的）。这条约束在改成四格后依然成立。
    ///
    /// 表单本来就该有一个合理默认值：这页叫「包裹信息」、发的是寄件请求，
    /// 默认 `Parcel` 是安全的；用户要改就点一下。这也与 SCREENS B1 的
    /// 校验清单一致——它只要求校验重量与尺寸，没要求校验类型。
    // 状态由外壳持有（T600）：Next 要进 AppScreen 的 footer 底栏，
    // 外壳必须能读到校验结果，所以状态从这里提到外壳，本层只收 Binding。
    // blockerHint 留在本层（与 footer 按钮同屏时不要重复提示）。
    @Binding private var kind: ParcelKind
    @Binding private var dimensions: ParcelDimensions
    @Binding private var weight: String
    /// 自定义品名（仅选「其他」时采集）。切走后草稿不带残值，见 `SendParcelDraft.effectiveParcelName`。
    @Binding private var otherName: String
    /// 车型大类（T426）：默认不选（寄件人不必先选车）；选了才显示型号与参考区间。
    @Binding private var vehicleClass: CarryVehicleClass?
    /// 具体型号（T426）：仅当属于所选大类且该大类有型号时有值；microCargo 恒为 `nil`。
    @Binding private var specificModel: CarrySpecificModel?
    /// 是否已经尝试点过「下一步」。
    ///
    /// 用途：必填提示不能一进页面就红一片——用户还没动手，先被指责一遍。
    /// 点了按钮之后才展示行内错误。
    @Binding private var hasAttemptedNext: Bool

    // MARK: 依赖

    /// 带回 B1 草稿（T423）：HomeView 存一份并在复核页回显品名。
    /// 默认值保持旧无参闭包的调用点可编译（预览/测试不传也能走通）。
    private let onRepeatPastRequest: () -> Void
    /// 三行入口透传（T516）：已保存路线/历史。nil 时该行保持 Coming soon 只读行，
    /// 由 HomeQuickEntries 的既有双态处理，本文件不感知路由。
    private let onSavedRoutes: (() -> Void)?
    private let onHistory: (() -> Void)?
    private let onNext: (SendParcelDraft) -> Void

    /// - Parameter initial: 编辑回填种子（T425）。默认空草稿 = 新建寄件的原行为。
    ///   只种 kind / 品名 / 车型三项；尺寸与重量不在 `SendParcelDraft` 里，
    ///   无源留空由用户重填（重量文本如 `1.2 kg` 也补不进：B1 校验是正整数 kg）。
    ///
    /// 只在 init 时种一次：压栈时机的正确性由调用方保证（编辑链在
    /// destination 里按单号现算 initial，不读点击瞬间的 @State 快照；
    /// 见 `OrdersListView` / `HomeView` 的 `.editParcel` 装配）。
    public init(
        kind: Binding<ParcelKind>,
        dimensions: Binding<ParcelDimensions>,
        weight: Binding<String>,
        otherName: Binding<String>,
        vehicleClass: Binding<CarryVehicleClass?>,
        specificModel: Binding<CarrySpecificModel?>,
        hasAttemptedNext: Binding<Bool>,
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil,
        onNext: @escaping (SendParcelDraft) -> Void = { _ in }
    ) {
        self._kind = kind
        self._dimensions = dimensions
        self._weight = weight
        self._otherName = otherName
        self._vehicleClass = vehicleClass
        self._specificModel = specificModel
        self._hasAttemptedNext = hasAttemptedNext
        self.onRepeatPastRequest = onRepeatPastRequest
        self.onSavedRoutes = onSavedRoutes
        self.onHistory = onHistory
        self.onNext = onNext
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppStepBar(current: 1, total: 4)

            // 货物类型**独立成段**，在卡片之外（2026-12-13，T322）。
            //
            // 改之前它是卡片里的第一行（`AppPicker(.menu)` 下拉菜单）。
            // 下拉菜单不像真实商用 App：不知道有什么、选一次两步、纯文字无图标，
            // 而 4 个选项一行放得下。设计稿 `05-send-parcel.png` 也是独立一段：
            // 「What are you sending?」+ 四格等宽图标卡。
            //
            // 为什么它不该待在卡片里：卡片里的是**表单字段**（尺寸、重量 ——
            // 「填什么值」）；货物类型是**主分类选择**（「这是哪一类」），
            // 层级本来就不同。T178 的「卡内行式」约束继续管尺寸/重量那几行。
            kindSection

            // 卡内是**行式**（2026-12-11，T178）：每行 = 图标 + 标签 + 值，
            // 行间一条发丝线，行内不再套描边。
            //
            // 旧形态是「标签在上 + 外面再套一个 1pt 描边白框」，与登录/注册页
            // 改完之后的形态不是同一种 —— 同一个 app 两种输入框，用户要重新学。
            // 现在三行统一走 `AppFormRow` + `AppFormDivider`，那正是设计图
            // `B1ParcelScreen.swift` 里 `fieldRow(icon:label:)` 的形状。
            CardContainer {
                VStack(alignment: .leading, spacing: 0) {
                    dimensionsField
                    AppFormDivider()
                    weightField
                }
            }

            vehicleReferenceHint

            blockerHint

            // T481：三行入口搬到寄件第 1 步底部（与承运第 1 步同一份复用件）。
            HomeQuickEntries(onRepeat: onRepeatPastRequest, onSavedRoutes: onSavedRoutes, onHistory: onHistory)
        }
    }

    // MARK: - 包裹类型（独立一段：标题 + 四格）

    /// 「你要寄什么？」+ 四格等宽图标选择。
    ///
    /// 形态来自设计稿 `B1ParcelScreen.swift` 的「货物类型：4 格等宽图标选择」
    /// 与 `05-send-parcel.png`；绘制细节（圆角、选中态、AX 换行）在
    /// `AppChoiceGrid` 里 —— 页面层不画圆角，这是 G-13/G-14 的既定分工。
    private var kindSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            // 问句，不是表单标签：设计稿原文是 `What are you sending?`，
            // 语气是「问用户要寄什么」。用 `SectionHeader` 而不是裸 `Text`：
            // 分组标题的行高与 AX 换行行为由组件统一，25 个页面才不会各写一套。
            SectionHeader(SendParcelCopy.kindLabel)

            AppChoiceGrid(
                tiles: ParcelKind.allCases.map {
                    AppChoiceTile(
                        value: $0,
                        // symbol 在这里只是类型占位：templateImageName 非 nil 时
                        // 组件优先走模板图路径、压根不读 symbol（见 AppChoiceGrid）。
                        // 传空串而不是任一 SF Symbol 名 —— 万一将来有人把
                        // templateImageName 改回 nil，空串会渲染成空白格立刻被发现，
                        // 而传个真实符号名会让「以为走模板图、其实走符号」静默通过。
                        symbol: "",
                        label: L10n.text($0.titleKey),
                        templateImageName: $0.templateImageName
                    )
                },
                selection: $kind
            )

            vehicleSection

            // 品名输入（T423）：只在选「其他」时露出，不选不占行。
            // 进表单卡里走 AppFormRow（与尺寸/重量同规），错误同行内提示口径。
            if kind == .other {
                CardContainer {
                    AppFormRow(
                        icon: AppIcon.Nav.edit,
                        label: SendParcelCopy.otherNameLabel,
                        errorMessage: otherNameErrorText
                    ) {
                        AppTextField.bareInput(
                            kind: .plain,
                            text: $otherName,
                            placeholder: SendParcelCopy.otherNamePlaceholder
                        )
                        .accessibilityLabel(SendParcelCopy.otherNameLabel)
                    }
                }
            }
        }
    }

    private var otherNameErrorText: String? {
        guard hasAttemptedNext || !otherName.trimmingCharacters(in: .whitespaces).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.otherNameError(otherName, kind: kind) else { return nil }
        return SendParcelCopy.otherNameRequired
    }

    // MARK: - 车型层（T426：引用 C2 共用目录真源，不复制）

    /// 车型两层选车：大类芯片（10）→ 具体型号下拉（11）。
    ///
    /// 引用同一真源 `CarryVehicleClass` / `CarrySpecificModel`（定义在 C2 的
    /// `CarryCapacityView.swift`），只读引用、不得复制一份目录。
    /// 寄件人不选车也能提交：大类默认未选，选了大类后有型号才落具体型号；
    /// `microCargo` 无具体型号时显示占位不可选态（下拉禁用 + 行内提示），不造型号。
    @ViewBuilder
    private var vehicleSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(SendParcelCopy.vehicleLabel)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)

            vehicleClassChips

            if let vehicleClass {
                let models = CarrySpecificModel.models(for: vehicleClass)
                if models.isEmpty {
                    // microCargo 大类无具体型号（真源为空）：占位不可选态，不自动落首个型号。
                    AppPicker(
                        label: SendParcelCopy.vehicleModelLabel,
                        selection: Binding<CarrySpecificModel>(
                            get: { specificModel ?? .vanStandard },
                            set: { _ in }
                        ),
                        options: [],
                        errorMessage: SendParcelCopy.vehicleNoModel,
                        isEnabled: false
                    )
                } else {
                    AppPicker(
                        label: SendParcelCopy.vehicleModelLabel,
                        selection: Binding<CarrySpecificModel>(
                            get: { specificModel ?? models[0] },
                            set: { specificModel = $0 }
                        ),
                        options: models.map { AppPicker<CarrySpecificModel>.Option($0, label: $0.title) }
                    )
                }
            }
        }
    }

    /// 大类芯片行：横向滚动单选，选中高亮。文案走真源 `titleKey` 既有 key，不新造。
    private var vehicleClassChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(CarryVehicleClass.allCases, id: \.self) { vehicleClass in
                    Button {
                        selectVehicle(vehicleClass)
                    } label: {
                        Text(L10n.text(vehicleClass.titleKey))
                            .font(AppFont.subheadline)
                            .padding(.horizontal, AppSpacing.md)
                            .padding(.vertical, AppSpacing.sm)
                            // 底形照 C2 chips 同款（Capsule），页面层禁手搓 RoundedRectangle。
                            .background {
                                Capsule(style: .continuous)
                                    .fill(
                                        self.vehicleClass == vehicleClass
                                            ? AppColor.primaryContainer
                                            : AppColor.tileFill
                                    )
                            }
                            .foregroundStyle(
                                self.vehicleClass == vehicleClass
                                    ? AppColor.primary
                                    : AppColor.textSecondary
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(
                        self.vehicleClass == vehicleClass ? [.isButton, .isSelected] : .isButton
                    )
                }
            }
        }
        // 右缘渐隐（T569，与承运侧 T560 同口径）：十个车型芯片总宽超屏，
        // 静止态最右一项被硬截看不出「还有下一项」。在右缘加一条渐隐遮罩，
        // 让可滚动性在静止态也可见。mask 只作用于绘制，不改命中区，
        // 故横滑与点选行为不变。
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

    /// 切大类时同步型号：该大类有型号且当前型号不属于它才落首个；空型号大类（microCargo）恒清除不落首。
    private func selectVehicle(_ newClass: CarryVehicleClass) {
        vehicleClass = newClass
        let models = CarrySpecificModel.models(for: newClass)
        if models.isEmpty {
            specificModel = nil
        } else if specificModel?.vehicleClass != newClass {
            specificModel = models[0]
        }
    }

    /// 尺寸行下的参考区间与超区间提示（T426）：字符串对照，能解析（长度 m 轴）才判，解析不出不提示。
    /// 只提示、允许提交，绝不加入 `isNextEnabled` 拦截。
    @ViewBuilder
    private var vehicleReferenceHint: some View {
        if let specificModel {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text("\(SendParcelCopy.vehicleSizeHint): \(specificModel.dimensions.length) / \(specificModel.dimensions.load) / \(specificModel.dimensions.volume)")
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if ParcelValidation.exceedsVehicleReference(dimensions: dimensions, model: specificModel) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                        Image(systemName: AppIcon.Field.info)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .accessibilityHidden(true)
                        Text(SendParcelCopy.vehicleSizeWarning)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
        }
    }

    // MARK: - 尺寸（三个边长）

    private var dimensionsField: some View {
        // 一行「Size」，值区域是三个数字 + `×` 分隔 + 单位 + 箭头。
        //
        // 为什么三个数字仍在同一行：SCREENS B1 规定的形态就是 `30 × 20 × 10 cm` ——
        // 它是一个尺寸（长×宽×高），不是三个独立字段。拆成三行会让「这是同一个
        // 物体的三个边长」这个语义消失，也正是设计图 `B1ParcelScreen.swift` 里
        // `fieldRow(icon: DKIcon.Field.size, label: "Size")` 只占一行的原因。
        //
        // 每格仍带 placeholder（长/宽/高，取自既有 key）：三个紧挨的数字框若
        // 全无标注，用户无法判断哪个是长。单位 `cm` 排在最后，满足 SCREENS B1
        // 的「单位必须随数值出现，不允许裸数字」。
        // T608：错误不再整行红字——三格各自独立判定，出错格描红边，
        // 行级 errorMessage 不再传（整行红字不指字段，正是 T596 P2 的问题）。
        AppFormRow(
            icon: AppIcon.Field.size,
            label: SendParcelCopy.dimensionsLabel
        ) {
            HStack(spacing: AppSpacing.xs) {
                // 三个输入**逐个写开**，不抽一个 `dimensionInput(...)` 辅助函数：
                // 抽出去之后源码里只剩一处 `AppTextField.bareInput(`，
                // `SendParcelStructureTests` 的「三个边长各自一个输入框」就数不出来了
                // —— 那条断言正是挡住「两个边长被合并成一个」的唯一机器检查，
                // 为了少写三行重复而让它瞎掉不值得。
                //
                // `accessibilityLabel` 每格都给一遍：placeholder 在用户输入后就消失，
                // 读屏用户不能靠它知道这是长还是宽。
                AppTextField.bareInput(
                    kind: .decimal,
                    text: $dimensions.length,
                    placeholder: SendParcelCopy.lengthLabel,
                    errorMessage: lengthFieldError,
                    horizontalPadding: 8
                )
                .monospacedDigit()
                .accessibilityLabel(SendParcelCopy.lengthLabel)

                dimensionSeparator

                AppTextField.bareInput(
                    kind: .decimal,
                    text: $dimensions.width,
                    placeholder: SendParcelCopy.widthLabel,
                    errorMessage: widthFieldError,
                    horizontalPadding: 8
                )
                .monospacedDigit()
                .accessibilityLabel(SendParcelCopy.widthLabel)

                dimensionSeparator

                AppTextField.bareInput(
                    kind: .decimal,
                    text: $dimensions.height,
                    placeholder: SendParcelCopy.heightLabel,
                    errorMessage: heightFieldError,
                    horizontalPadding: 8
                )
                .monospacedDigit()
                .accessibilityLabel(SendParcelCopy.heightLabel)

                // 单位**一个**，管这一行的三个数字（设计图的形态就是 `30 × 20 × 10 cm`）。
                // 不是每个数字后面各跟一个 cm —— 那会变成 `30 cm × 20 cm × 10 cm`。
                Text(SendParcelCopy.centimetreUnit)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)

                Spacer(minLength: 0)

                // 设计图这一行右侧有一个箭头（`DKIcon.Nav.forward`），暗示「可点开选择」。
                //
                // ⚠️ 这里是**纯装饰**：不加 Button、不加 onTapGesture、读屏隐藏。
                //    本卡不做 Size 选择器（那是另一张卡），而一个看起来能点、
                //    点了没反应的死按钮比没有箭头更糟 —— 那是可访问性缺陷，
                //    不只是观感问题。箭头只是把设计图的视觉占位补上。
                Image(systemName: AppIcon.Nav.forward)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
        }
    }

    /// 三个边长之间的 `×`。纯排版符号，读屏跳过（数字之间的乘号没有信息量）。
    private var dimensionSeparator: some View {
        Text("×")
            .font(AppFont.subheadline)
            .foregroundStyle(AppColor.textDisabled)
            .accessibilityHidden(true)
    }

    // MARK: - 重量

    private var weightField: some View {
        // 单值一行：值 + 单位（单位排右侧，`AppColor.textSecondary`）。
        AppFormRow(
            icon: AppIcon.Field.weight,
            label: SendParcelCopy.weightLabel,
            errorMessage: weightErrorText
        ) {
            HStack(spacing: AppSpacing.xs) {
                AppTextField.bareInput(
                    kind: .decimal,
                    text: $weight,
                    placeholder: "0.0"
                )
                .monospacedDigit()
                .accessibilityLabel(SendParcelCopy.weightLabel)

                Text(SendParcelCopy.kilogramUnit)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: - 行内错误

    // T608：三格各自独立的字段错误（字段级定位，照登录页 FieldErrorText 模式）。
    // 没点过「下一步」且该格为空 → 不标红（与既有行级口径一致）；填了但非法 → 该格红边。
    // 无错的格子不描边，三字段错时各自标。
    private var lengthFieldError: String? {
        dimensionErrorText(dimensions.length, label: SendParcelCopy.lengthLabel)
    }

    private var widthFieldError: String? {
        dimensionErrorText(dimensions.width, label: SendParcelCopy.widthLabel)
    }

    private var heightFieldError: String? {
        dimensionErrorText(dimensions.height, label: SendParcelCopy.heightLabel)
    }

    /// 单格尺寸的错误文案。没点过「下一步」且这一格还是空的 → 不显示。
    private func dimensionErrorText(_ raw: String, label: String) -> String? {
        guard hasAttemptedNext || !raw.trimmingCharacters(in: .whitespaces).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.dimensionError(raw, label: label) else { return nil }
        return FieldErrorText.text(for: error)
    }

    private var weightErrorText: String? {
        guard hasAttemptedNext || !weight.trimmingCharacters(in: .whitespaces).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.weightError(weight) else { return nil }
        return FieldErrorText.text(for: error)
    }

    /// 按钮不可点时的**非颜色提示**。
    ///
    /// SCREENS §2.6 Disabled 一行明确要求「`.disabled(true)` + 必须有非颜色提示
    /// （如"请先选择取件地"）」。只把按钮变灰等于让用户自己猜哪里没填，
    /// 色觉障碍用户甚至看不出变灰了。
    ///
    /// 只在**还没点过**按钮时显示：点过之后行内错误已经把每一项都说清了，
    /// 再挂一条笼统提示是重复噪音。
    @ViewBuilder
    private var blockerHint: some View {
        if !hasAttemptedNext,
           let blocker = ParcelStepBlocker.first(
               dimensions: dimensions,
               weight: weight,
               kind: kind,
               parcelName: otherName
           ) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Image(systemName: AppIcon.Field.info)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
                Text(L10n.text(blocker.messageKey))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 外壳

/// B1 页面外壳。只套 `AppScreen` 与导航，视觉全在 `SendParcelContent`。
///
/// `scrolls: false`：SCREENS B1 是三字段 + 一个按钮，iPhone 一屏放得下；
/// 且不滚动才能离屏渲染出基线（与 HomeView / LoginStepView 同一理由）。
public struct SendParcelView: View {

    private let onNext: (SendParcelDraft) -> Void
    private let onRepeatPastRequest: () -> Void
    private let onSavedRoutes: (() -> Void)?
    private let onHistory: (() -> Void)?

    /// - Parameter initial: 编辑回填种子（T425）。默认空草稿 = 新建寄件的原行为。
    ///   只种 kind / 品名 / 车型三项；尺寸与重量不在 `SendParcelDraft` 里，
    ///   无源留空由用户重填（重量文本如 `1.2 kg` 也补不进：B1 校验是正整数 kg）。
    public init(
        initial: SendParcelDraft = SendParcelDraft(),
        onRepeatPastRequest: @escaping () -> Void = {},
        onSavedRoutes: (() -> Void)? = nil,
        onHistory: (() -> Void)? = nil,
        onNext: @escaping (SendParcelDraft) -> Void = { _ in }
    ) {
        self.onNext = onNext
        self.onRepeatPastRequest = onRepeatPastRequest
        self.onSavedRoutes = onSavedRoutes
        self.onHistory = onHistory
        self.initial = initial
        self._kind = State(initialValue: initial.kind)
        self._otherName = State(initialValue: initial.effectiveParcelName)
        self._vehicleClass = State(initialValue: initial.vehicleClass)
        self._specificModel = State(initialValue: initial.specificModel)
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
    @State private var vehicleClass: CarryVehicleClass?
    @State private var specificModel: CarrySpecificModel?
    @State private var hasAttemptedNext = false

    /// 与按钮启用态同源（SCREENS B1 S3）：校验不过直接禁用，不点了才报错。
    private var isNextEnabled: Bool {
        ParcelValidation.isStepValid(
            dimensions: dimensions, weight: weight, kind: kind, parcelName: otherName
        )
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
                    vehicleClass: $vehicleClass,
                    specificModel: $specificModel,
                    hasAttemptedNext: $hasAttemptedNext,
                    onRepeatPastRequest: onRepeatPastRequest,
                    onSavedRoutes: onSavedRoutes,
                    onHistory: onHistory,
                    onNext: onNext
                )
            },
            footer: {
                // ── 主按钮固定在底栏，不在内容流里（T600，照 LoginView 范例）──
                //
                // 旧位置：按钮在滚动内容里。键盘弹起时内容被挤压，
                // Weight 行被压半、Next 被键盘完全盖住（T596 03 图实证）。
                //
                // 新位置：`AppScreen` 的 `safeAreaInset(edge: .bottom)`。
                // 键盘弹出时系统把整条底栏顶到键盘上方，按钮与键盘距离恒定；
                // 键盘收起时回到底部安全区。平台行为，不靠手算补偿量。
                AppButton(SendParcelCopy.nextTitle, isEnabled: isNextEnabled) {
                    hasAttemptedNext = true
                    // 双保险：即使有人把按钮的 isEnabled 接错，这里也不会在非法状态下前进。
                    guard isNextEnabled else { return }
                    onNext(SendParcelDraft(
                        kind: kind,
                        parcelName: otherName,
                        vehicleClass: vehicleClass,
                        specificModel: specificModel
                    ))
                }
            }
        )
    }
}


// MARK: - Previews

#Preview("B1 Parcel") {
    SendParcelView()
}
