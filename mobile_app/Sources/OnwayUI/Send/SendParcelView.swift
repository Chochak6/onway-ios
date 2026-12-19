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
#if canImport(UIKit)
import UIKit
#endif
#if canImport(Combine)
import Combine
#endif

// MARK: - T861：寄件三步玻璃页共用外壳

/// 玻璃页外壳：`AppGlassCanvas` 底 + `ScrollView` + `AppGlassPageHeader`（T869 玻璃页头）
/// + `AppFooterBar` footer。替代旧 `AppScreen` 的系统导航栏 chrome；内容层与 footer 之间的
/// 交互/校验/回调全部由各页原样传入。
///
/// 键盘口径与 `AppScreen` 的 T840 修复一致：根尊重键盘（ScrollView 自动缩/滚聚焦框），
/// footer 仍留在 `safeAreaInset`，键盘可见时用同一套纯函数把 footer 钉回物理屏底
///（T640/T655：不随键盘上浮），收起归 0。macOS 测试宿主无键盘 → offset 恒 0。
struct SendGlassScreen<Content: View, Footer: View>: View {

    private let title: String
    private let subtitle: String?
    private let step: AppGlassPageStep?
    private let backLabel: String
    /// false = 不画 `AppGlassPageHeader`（核对页用居中 inline 标题 + 返回圆钮，自绘在 content 顶部）。
    private let showsHeader: Bool
    private let content: Content
    private let footer: Footer

    @Environment(\.dismiss) private var dismiss
    @State private var footerKeyboardOffset: CGFloat = 0

    init(
        title: String,
        subtitle: String? = nil,
        step: AppGlassPageStep? = nil,
        backLabel: String,
        showsHeader: Bool = true,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.step = step
        self.backLabel = backLabel
        self.showsHeader = showsHeader
        self.content = content()
        self.footer = footer()
    }

    private var hasFooter: Bool { Footer.self != EmptyView.self }

    var body: some View {
        ZStack {
            AppGlassCanvas()
            ScrollView { stack }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if hasFooter {
                        AppFooterBar { footer }
                            .offset(y: footerKeyboardOffset)
                    }
                }
                #if os(iOS)
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                    updateFooterKeyboardOffset(from: note)
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                    updateFooterKeyboardOffset(from: note)
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
                    resetFooterKeyboardOffset(from: note)
                }
                #endif
        }
        #if os(iOS)
        // 玻璃页自带 AppGlassPageHeader / 自绘 inline 页头（AppGlassBackButton），
        // 不再用系统导航栏：隐藏它（旧 AppScreen 用系统栏，所以旧页没有本行）。
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if showsHeader {
                AppGlassPageHeader(
                    title: title,
                    subtitle: subtitle,
                    step: step,
                    backLabel: backLabel,
                    onBack: { dismiss() }
                )
            }
            content
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    #if os(iOS)
    private static func keyboardAnimationDuration(from notification: Notification) -> Double {
        (notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
    }

    /// 与 `AppScreen.footerKeyboardOffset` 同一纯函数（footer 被键盘安全区顶到键盘顶后，回物理屏底）。
    private static func footerOffset(
        keyboardFrameInWindow: CGRect,
        windowBounds: CGRect,
        windowBottomSafeArea: CGFloat
    ) -> CGFloat {
        guard keyboardFrameInWindow.width >= windowBounds.width - 1 else { return 0 }
        let overlap = windowBounds.maxY - keyboardFrameInWindow.minY
        guard overlap > windowBottomSafeArea else { return 0 }
        return overlap - windowBottomSafeArea
    }

    private func updateFooterKeyboardOffset(from notification: Notification) {
        guard hasFooter,
              let window = UIApplication.shared.connectedScenes
                  .compactMap({ $0 as? UIWindowScene })
                  .flatMap(\.windows)
                  .first(where: { $0.isKeyWindow }),
              let screenFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }
        let duration = Self.keyboardAnimationDuration(from: notification)
        let frameInWindow = window.convert(screenFrame, from: nil)
        let target = Self.footerOffset(
            keyboardFrameInWindow: frameInWindow,
            windowBounds: window.bounds,
            windowBottomSafeArea: window.safeAreaInsets.bottom
        )
        guard target != footerKeyboardOffset else { return }
        withAnimation(.easeOut(duration: duration)) { footerKeyboardOffset = target }
    }

    private func resetFooterKeyboardOffset(from notification: Notification) {
        guard footerKeyboardOffset != 0 else { return }
        let duration = Self.keyboardAnimationDuration(from: notification)
        withAnimation(.easeOut(duration: duration)) { footerKeyboardOffset = 0 }
    }
    #endif
}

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

    public init(
        kind: ParcelKind = .parcel,
        parcelName: String = "",
        dimensions: ParcelDimensions = ParcelDimensions(),
        weightText: String = "",
        quantity: Int = 1,
        note: String = ""
    ) {
        self.kind = kind
        self.parcelName = parcelName
        self.dimensions = dimensions
        self.weightText = weightText
        // 数量合法区间 1...99（与 AppParcelOptions.Quantity 同口径），越界种入先夹回。
        self.quantity = min(max(quantity, 1), 99)
        self.note = note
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
    /// 数量（T732）：1...99，默认 1。走共用 `AppParcelOptions` 的 Quantity 段。
    @Binding private var quantity: Int
    /// 备注（T732，可选）：默认空串。走共用 `AppParcelOptions` 的 Note 虚线框段。
    @Binding private var note: String
    /// 点 Note 段 → 外壳弹备注 sheet（T745）。nil 时 Note 段保持内嵌输入（旧调用）。
    private let onTapNote: (() -> Void)?
    /// 是否已经尝试点过「下一步」。
    ///
    /// 用途：必填提示不能一进页面就红一片——用户还没动手，先被指责一遍。
    /// 点了按钮之后才展示行内错误。
    @Binding private var hasAttemptedNext: Bool

    /// 尺寸预设档（T645）：页面本地记忆，不进草稿契约——选 S/M/L 时组件把预设
    /// 三维写回 `dimensions` 三个字符串，草稿仍只存 ParcelDimensions。
    @State private var sizePreset: ParcelSizePreset?

    /// ParcelKind ↔ 组件 rawValue 适配（T645）：组件只认字符串（OnwayUIKit
    /// 不能反向依赖页面层），页面层负责双向转换；未知 rawValue 归 `.parcel`。
    private var kindRawBinding: Binding<String> {
        Binding(
            get: { kind.rawValue },
            set: { kind = ParcelKind(rawValue: $0) ?? .parcel }
        )
    }

    // MARK: 依赖

    private let onNext: (SendParcelDraft) -> Void

    /// - Parameter initial: 编辑回填种子（T425）。默认空草稿 = 新建寄件的原行为。
    ///   尺寸/重量自 T685 进草稿契约：新建链经 HomeView 的 sendParcel
    ///   回填恢复（往返不丢）；编辑链详情只有标签级货物名、无结构化
    ///   尺寸重量源时 initial 里仍为空，无源留空重填（不伪造）。
    ///
    /// 只在 init 时种一次：压栈时机的正确性由调用方保证（编辑链在
    /// destination 里按单号现算 initial，不读点击瞬间的 @State 快照；
    /// 见 `OrdersListView` / `HomeView` 的 `.editParcel` 装配）。
    public init(
        kind: Binding<ParcelKind>,
        dimensions: Binding<ParcelDimensions>,
        weight: Binding<String>,
        otherName: Binding<String>,
        quantity: Binding<Int>,
        note: Binding<String>,
        onTapNote: (() -> Void)? = nil,
        hasAttemptedNext: Binding<Bool>,
        onNext: @escaping (SendParcelDraft) -> Void = { _ in }
    ) {
        self._kind = kind
        self._dimensions = dimensions
        self._weight = weight
        self._otherName = otherName
        self._quantity = quantity
        self._note = note
        self.onTapNote = onTapNote
        self._hasAttemptedNext = hasAttemptedNext
        self.onNext = onNext
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // T861：三步进度条已移入玻璃页头（SendGlassScreen → AppGlassPageHeader → AppStepBar(glass: true)）。
            Text(SendParcelCopy.caption)
                .appGlassType(.t15)
                .foregroundStyle(AppGlassColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            // T645/T731/T732：Size / Item type / Weight / Quantity / Note 五段统一走
            // 共用组件 `AppParcelOptions`（定稿 02/11 帧序；寄件人不再选车型）。
            parcelOptions

            blockerHint
        }
    }

    // MARK: - 包裹选项三段（T645 共用组件）

    /// T645 + T731 + T732：Size / Item type / Weight / Quantity / Note 五段统一走
    /// 共用组件 `AppParcelOptions`。
    ///
    /// 错误文案由本层按既有口径生成（`dimensionErrorText` / `weightErrorText` /
    /// `otherNameErrorText`），组件只渲染红边/红字；summaryText 不传（页面 `blockerHint`
    /// 保留原样，避免双行重复）。选档写回 `dimensions` 三维字符串。
    /// 段序与 Item type 胶囊序按定稿 02/11 帧传入（组件默认仍为旧序，Carry 不受影响）。
    private var parcelOptions: some View {
        AppParcelOptions(
            preset: $sizePreset,
            lengthText: $dimensions.length,
            widthText: $dimensions.width,
            heightText: $dimensions.height,
            weightText: $weight,
            kindRaw: kindRawBinding,
            otherName: $otherName,
            lengthError: lengthFieldError,
            widthError: widthFieldError,
            heightError: heightFieldError,
            weightError: weightErrorText,
            otherNameError: otherNameErrorText,
            quantity: $quantity,
            note: $note,
            // T745：有回调时 Note 段渲染成只读可点（点开备注 sheet），
            // 不再内嵌输入框；不传则保持旧内嵌输入（其它调用零变）。
            onTapNote: onTapNote,
            // T732 定稿 02/11 帧：段序 Size → Item type → Weight → Quantity → Note；
            // Item type 胶囊 Documents / Parcel / Fragile / Box / Other。
            // 仅本页传覆盖值；Carry 等旧调用不传 → 组件默认旧序与旧基线零变化。
            sectionOrder: [.size, .kind, .weight],
            kindOrder: ["documents", "parcel", "fragile", "box", "other"],
            glass: true
        )
    }

    private var otherNameErrorText: String? {
        guard hasAttemptedNext || !otherName.trimmingCharacters(in: .whitespaces).isEmpty else {
            return nil
        }
        guard let error = ParcelValidation.otherNameError(otherName, kind: kind) else { return nil }
        return SendParcelCopy.otherNameRequired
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
                AppGlyphView(.info, size: 13, weight: .regular)
                    .foregroundStyle(AppGlassColor.ink2)
                    .accessibilityHidden(true)
                Text(L10n.text(blocker.messageKey))
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 外壳

/// B1 页面外壳。只套 `AppScreen` 与导航，视觉全在 `SendParcelContent`。
///
/// 内容永远可滚（AppScreen 默认滚动槽），Next 固定在 footer 底栏（T600）。
public struct SendParcelView: View {

    private let onNext: (SendParcelDraft) -> Void

    /// - Parameter initial: 编辑回填种子（T425）。默认空草稿 = 新建寄件的原行为。
    ///   尺寸/重量自 T685 进草稿契约：新建链经 HomeView 的 sendParcel
    ///   回填恢复（往返不丢）；编辑链详情只有标签级货物名、无结构化
    ///   尺寸重量源时 initial 里仍为空，无源留空重填（不伪造）。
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
    /// 备注 sheet 是否打开（T745）。Note 段现在只读可点，输入在 sheet 里。
    @State private var isNoteSheetPresented = false
    /// 备注 sheet 内的编辑副本：只有 Save 才写回 `note`，Cancel/下滑丢弃（T745）。
    @State private var noteDraft = ""
    @State private var hasAttemptedNext = false

    /// 与按钮启用态同源（SCREENS B1 S3）：校验不过直接禁用，不点了才报错。
    private var isNextEnabled: Bool {
        ParcelValidation.isStepValid(
            dimensions: dimensions, weight: weight, kind: kind, parcelName: otherName
        )
    }

    public var body: some View {
        SendGlassScreen(
            title: SendParcelCopy.title,
            subtitle: SendParcelCopy.subtitle,
            step: AppGlassPageStep(current: 1, total: 3),
            backLabel: L10n.text("map.picker.back"),
            content: {
                SendParcelContent(
                    kind: $kind,
                    dimensions: $dimensions,
                    weight: $weight,
                    otherName: $otherName,
                    quantity: $quantity,
                    note: $note,
                    onTapNote: {
                        // 打开时把当前备注带进编辑副本（Cancel 不写回，所以不能直接编辑 note）。
                        noteDraft = note
                        isNoteSheetPresented = true
                    },
                    hasAttemptedNext: $hasAttemptedNext,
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
                AppButton(SendParcelCopy.nextTitle, isEnabled: isNextEnabled, glass: true) {
                    hasAttemptedNext = true
                    // 双保险：即使有人把按钮的 isEnabled 接错，这里也不会在非法状态下前进。
                    guard isNextEnabled else { return }
                    onNext(SendParcelDraft(
                        kind: kind,
                        parcelName: otherName,
                        dimensions: dimensions,
                        weightText: weight,
                        quantity: quantity,
                        note: note
                    ))
                }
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
            AppNoteSheet(
                copy: SendParcelNoteSheetCopy.value,
                note: $noteDraft,
                onSave: {
                    // 空串保存 = 清空备注（回到占位态）；两侧空白不保留。
                    note = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    isNoteSheetPresented = false
                },
                onCancel: {
                    isNoteSheetPresented = false
                }
            )
        }
        // T774：推入页无底栏（T767 03 帧「进 Next 流程后 TabBar 消失」；与 Review T747 同一
        // `HidesTabBarOnPush`）。不隐藏时 TabBar 显示在 AppScreen footer（Next）之上——
        // iPhone 15 模拟器 393×852 截图可见 Next 被底栏压住。iOS 生效、macOS 宿主为 no-op（测试不变）。
        .modifier(HidesTabBarOnPush())
    }
}


// MARK: - T802：备注弹层文案（下沉后的 AppNoteSheet 由本页注入）

/// 备注弹层的全部文案。原 `SendParcelNoteSheet` 里直接写死 `L10n.text(...)`，
/// 下沉成 UIKit 原语后文案改由调用方注入（组件不认页面文案命名空间）。
private enum SendParcelNoteSheetCopy {
    static let value = AppNoteSheetCopy(
        subtitle: L10n.text("send.parcel.note.sheetSubtitle"),
        fieldLabel: L10n.text("send.parcel.note.label"),
        placeholder: L10n.text("send.parcel.note.placeholder"),
        tooLongText: L10n.text("send.parcel.note.tooLong"),
        saveTitle: L10n.text("send.contact.save"),
        cancelTitle: L10n.text("send.parcel.note.cancel")
    )
}

// MARK: - Previews

#Preview("B1 Parcel") {
    SendParcelView()
}
