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
struct SendGlassScreen<Content: View, Footer: View>: View {

    private let title: String
    private let subtitle: String?
    private let step: AppGlassPageStep?
    private let backLabel: String
    private let showsHeader: Bool
    private let content: Content
    private let footer: Footer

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
        // T1011（用户指令）：推入页不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，
        // 不自绘圆钮。标题走 inline + 空标题，避免与页内大标题重复。
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { EmptyView() }
        }
        #endif
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if showsHeader {
                // T1011：不传 onBack —— 返回由系统导航栏承担（AppGlassPageHeader 不再画自绘圆钮）。
                AppGlassPageHeader(
                    title: title,
                    subtitle: subtitle,
                    step: step,
                    backLabel: backLabel
                )
                // 系统导航栏在顶部，页头不再需要原来的返回钮留白。
                .padding(.top, AppSpacing.xs)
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
    public var parsed: (length: Int, width: Int, height: Int)? {
        guard let l = ParcelValidation.positiveCentimetres(length),
              let w = ParcelValidation.positiveCentimetres(width),
              let h = ParcelValidation.positiveCentimetres(height)
        else { return nil }
        return (l, w, h)
    }

    /// 供展示的 `30 × 20 × 10 cm` 形态。任一项不合法时返回 `nil` （不拿非法值拼一个看起来正常的字符串骗人）。
    public var displayText: String? {
        guard let parsed else { return nil }
        return "\(parsed.length) × \(parsed.width) × \(parsed.height) cm"
    }
}

// MARK: - 包裹类型

/// 货物类型。SCREENS B1 的 Picker 选项。
public enum ParcelKind: String, CaseIterable, Sendable {

    case documents
    case parcel
    case box
    case fragile
    /// 其他（T423）：第五项瓷砖。选中后露出品名输入框（必填），品名进草稿 `parcelName`，不自创 OTHER 提交枚举（契约 U-3 待核，只进草稿+复核回显）。
    case other

    /// 选项文案的 L10n key。
    public var titleKey: String { "send.parcel.kind.\(rawValue)" }
}

/// B1 的回传草稿（T423）：`onNext` 带回它，HomeView 存一份并在复核页 cargo 段回显。
public struct SendParcelDraft: Equatable, Sendable {
    public var kind: ParcelKind
    /// 自定义品名（仅 `.other` 时非空）。
    public var parcelName: String
    /// 尺寸三维（T685 进契约）：新建链往返回填。默认全空 = 未填， 编辑链详情无结构化尺寸源时仍为空串（无源留空，不伪造）。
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
public enum ParcelValidation {

    // MARK: 边界常量

    /// 尺寸（每个边长）上限，cm。
    public static let dimensionMaxCentimetres = 3000

    /// 重量上限，kg。
    public static let weightMaxKilograms = 500

    // MARK: 解析

    /// 把一串输入解析成正整数（cm 或 kg 共用）。
    public static func positiveCentimetres(_ raw: String) -> Int? {
        guard let value = parseInt(raw), value > 0, value <= dimensionMaxCentimetres else {
            return nil
        }
        return value
    }

    /// 重量解析（同样的规则，只是上限不同）。
    /// T956：重量允许正小数（设计 07「自定义」+ 既有 `<1 kg` 档；1.5/2.5/3.0 合法，0/-1 非法；上限 500）。
    public static func positiveKilograms(_ raw: String) -> Double? {
        guard let value = parseDecimal(raw), value > 0, value <= Double(weightMaxKilograms) else {
            return nil
        }
        return value
    }

    /// 正小数解析（重量专用；尺寸仍是整数 `parseInt`，不混用）。
    /// T971：只接受十进制字面量——ASCII 数字 + 至多一个小数点，且小数点两侧都要有数字：
    /// `1.5` / `3.0` / `0.5` / `5` / ` 1.5 ` 合法；`1e2` / `+3` / `3.` / `.5` / `1,5` / 全角数字 / 非数字 → nil。
    private static func parseDecimal(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let digits = CharacterSet(charactersIn: "0123456789")
        for part in parts {
            guard !part.isEmpty, part.unicodeScalars.allSatisfy({ digits.contains($0) }) else { return nil }
        }
        guard let value = Double(trimmed), value.isFinite else { return nil }
        return value
    }

    private static func parseInt(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Int(trimmed)
    }

    // MARK: 逐字段错误

    /// 尺寸某一个边长的错误。
    public static func dimensionError(_ raw: String, label: String) -> FieldError? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return FieldError(field: "dimension.\(label)", code: .required)
        }
        guard let value = parseInt(trimmed) else {
            return FieldError(field: "dimension.\(label)", code: .invalidFormat)
        }
        if value <= 0 {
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
        guard let value = parseDecimal(trimmed) else {
            return FieldError(field: "weight", code: .invalidFormat)
        }
        if value <= 0 {
            return FieldError(field: "weight", code: .tooShort, arguments: ["1"])
        }
        if value > Double(weightMaxKilograms) {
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
    public static func isStepValid(
        dimensions: ParcelDimensions,
        weight: String
    ) -> Bool {
        guard dimensions.parsed != nil else { return false }
        guard positiveKilograms(weight) != nil else { return false }
        return true
    }

    /// 选「其他」时品名必填（M-04 `cargoInfo` ≤500 的口径收窄到本卡： 只校验非空，长度上限不在本卡）。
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

    /// 顶部说明句（T732 旧 07 帧）。T956：设计 07 进度条后直接「尺寸 *」→ 页面不再渲染此句；key 保留不删。
    public static var caption: String { L10n.text("send.parcel.caption") }

    /// T956（设计 07）：数量步进右侧说明「最少 1 件」。
    public static var quantityMinimum: String { L10n.text("send.parcel.quantity.minimum") }

    /// T971：重量 ≤0 的行内错误（0.5 kg 合法 → 不再复用通用的字符长度 `.tooShort` 文案或「至少 1 kg」）。
    public static var weightMustBePositive: String { L10n.text("send.parcel.weight.error.mustBePositive") }

    public static var lengthLabel: String { L10n.text("send.parcel.dimension.length") }
    public static var widthLabel: String { L10n.text("send.parcel.dimension.width") }
    public static var heightLabel: String { L10n.text("send.parcel.dimension.height") }

    public static var otherNameRequired: String { L10n.text("send.parcel.otherName.required") }

    public static var nextTitle: String { L10n.text("send.parcel.next") }
}

// MARK: - 内容层

/// B1 的全部视觉内容。**不含导航与滚动容器**（与本项目其他页面同一拆法）。
public struct SendParcelContent: View {

    // MARK: 状态

    @Binding private var kind: ParcelKind
    @Binding private var dimensions: ParcelDimensions
    @Binding private var weight: String
    @Binding private var otherName: String
    @Binding private var quantity: Int
    @Binding private var note: String
    private let onTapNote: (() -> Void)?
    @Binding private var hasAttemptedNext: Bool

    @State private var sizePreset: ParcelSizePreset?

    private var kindRawBinding: Binding<String> {
        Binding(
            get: { kind.rawValue },
            set: { kind = ParcelKind(rawValue: $0) ?? .parcel }
        )
    }

    // MARK: 依赖

    private let onNext: (SendParcelDraft) -> Void

    /// 尺寸/重量自 T685 进草稿契约：新建链经 HomeView 的 sendParcel 回填恢复（往返不丢）；编辑链详情只有标签级货物名、无结构化 尺寸重量源时 initial 里仍为空，无源留空重填（不伪造）。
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
            parcelOptions

            blockerHint
        }
    }

    // MARK: - 包裹选项三段（T956：Send 专用 SendParcelOptions —— 设计 07 纯文字物品胶囊 + 最少 1 件说明）

    private var parcelOptions: some View {
        SendParcelOptions(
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
            onTapNote: onTapNote,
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

    private var lengthFieldError: String? {
        dimensionErrorText(dimensions.length, label: SendParcelCopy.lengthLabel)
    }

    private var widthFieldError: String? {
        dimensionErrorText(dimensions.width, label: SendParcelCopy.widthLabel)
    }

    private var heightFieldError: String? {
        dimensionErrorText(dimensions.height, label: SendParcelCopy.heightLabel)
    }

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
        if error.code == .tooShort {
            // T971：`FieldErrorText` 的通用 `.tooShort` 是字符长度语义（「长度至少需要 %@ 个字符」），对重量（≤0）误导；
            // 且 T956 起 0.5 kg 合法，不能再提示「至少 1 kg」。重量专用：必须大于 0 kg。
            return SendParcelCopy.weightMustBePositive
        }
        return FieldErrorText.text(for: error)
    }

    /// 按钮不可点时的**非颜色提示**。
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
public struct SendParcelView: View {

    private let onNext: (SendParcelDraft) -> Void

    /// 尺寸/重量自 T685 进草稿契约：新建链经 HomeView 的 sendParcel 回填恢复（往返不丢）；编辑链详情只有标签级货物名、无结构化 尺寸重量源时 initial 里仍为空，无源留空重填（不伪造）。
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
        self._quantity = State(initialValue: min(max(initial.quantity, 1), 99))
        self._note = State(initialValue: initial.note)
    }

    private let initial: SendParcelDraft

    // MARK: 表单状态（T600：从 Content 提升到外壳）

    @State private var kind: ParcelKind
    @State private var dimensions = ParcelDimensions()
    @State private var weight = ""
    @State private var otherName = ""
    @State private var quantity = 1
    @State private var note = ""
    @State private var isNoteSheetPresented = false
    @State private var noteDraft = ""
    @State private var hasAttemptedNext = false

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
                AppButton(SendParcelCopy.nextTitle, isEnabled: isNextEnabled, glass: true) {
                    hasAttemptedNext = true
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
        .appSheet(
            isPresented: $isNoteSheetPresented,
            config: AppSheetConfig(
                title: L10n.text("send.parcel.note.sheetTitle"),
                detents: [.medium, .large],
                showsCloseButton: false
            ),
            onClose: {
                isNoteSheetPresented = false
            }
        ) {
            AppNoteSheet(
                copy: SendParcelNoteSheetCopy.value,
                note: $noteDraft,
                onSave: {
                    note = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    isNoteSheetPresented = false
                },
                onCancel: {
                    isNoteSheetPresented = false
                },
                // T1018：与承运 Step1 的调用一致 —— 玻璃弹层里的备注输入框/按钮走玻璃档。
                glass: true
            )
        }
        .modifier(HidesTabBarOnPush()) // T1109：出现即锁隐藏 / 消失即锁显示
    }
}


// MARK: - T802：备注弹层文案（下沉后的 AppNoteSheet 由本页注入）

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
