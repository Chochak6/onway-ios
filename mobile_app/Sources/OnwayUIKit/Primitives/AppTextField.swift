// OnwayUIKit —— 基础原语：文本输入
//
// 规格来源：COMPONENTS.md §2.2（AppTextField）
//
// 全项目唯一的文本输入实现。页面不得直接写 TextField / SecureField，
// 否则标签可见性、错误提示位置、单位后缀会逐页漂移。
//
// 五态（规格 §2.2.4）：
// - default  segmentTrack 灰底无描边固定框（T619 定版 ②）
// - loading  N/A —— 字段自身不加载；提交中的只读由上层 AppButton 的 loading 承担
// - disabled .disabled(true) + 字 textDisabled；**标签仍可见**（HIG：标签始终可见）
// - error    灰底保留 + danger 1.5pt 边 + 下方行内错误；**已填内容必须保留**
// - empty    N/A —— 空值是 default 的一种内容状态，不是组件态
//
// AX3：单位后缀移到输入框下方独立一行，不挤在框内（否则输入区被压到不可用）。

import SwiftUI

public struct AppTextField: View {

    /// 输入种类。决定用 TextField 还是 SecureField，以及键盘类型。
    public enum Kind {
        case plain
        case secure
        case decimal
    }

    /// 输入框常态外观（T737）。
    ///
    /// - `.filled`（默认）：T619 定版 ② —— `segmentTrack` 灰底、常态无描边、r12、48 高。
    ///   这是全项目既有形态，**所有旧调用与旧基线都走它**（参数默认值保证零变）。
    /// - `.outlined`：白底（`surface`）+ 1pt `outline` 描边 + 同一 r12 / 48 高 / 内边距。
    ///   Sender v3 定稿 10/12 帧的联系人抽屉（Sender details / Recipient details）用它，
    ///   与抽屉的白底卡片同一层次；只换常态底与描边，聚焦/错误/禁用语义完全沿用。
    public enum BoxStyle: Sendable {
        case filled
        case outlined
    }

    private let label: String
    @Binding private var text: String
    private let kind: Kind
    /// 常态外观（T737）：默认 `.filled` = 既有灰底形态，旧调用零变。
    private let boxStyle: BoxStyle
    private let unit: String?
    private let errorMessage: String?
    private let isEnabled: Bool
    private let placeholder: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 是否正在编辑。
    ///
    /// 为什么需要它：`ImageRenderer` 离屏渲染时 `TextField` 会退化成系统占位图
    /// （亮黄条 + 红色禁止符），文字/光标/placeholder 全部不参与像素比对。
    /// 所以可见外观改由 SwiftUI 自绘承担（`SelfDrawnField`）。
    ///
    /// 但自绘层画不出真实的**光标与选区**，所以聚焦时切回原生绘制：
    /// 那一刻用户正在打字，光标必须是真的；而那一刻也不会有人在截图。
    ///
    /// 外部绑定（T416）：非 nil 时焦点读写转发到它（宿主在确认/点空白时置
    /// false 收键盘）；nil 时走原内部路径，既有行为与基线零变化。
    @FocusState private var isFocused: Bool
    private let externalFocus: Binding<Bool>?

    private var effectiveFocused: Bool {
        externalFocus?.wrappedValue ?? isFocused
    }

    public init(
        label: String,
        text: Binding<String>,
        kind: Kind = .plain,
        boxStyle: BoxStyle = .filled,
        unit: String? = nil,
        errorMessage: String? = nil,
        isEnabled: Bool = true,
        placeholder: String = "",
        isFocused: Binding<Bool>? = nil
    ) {
        self.label = label
        self._text = text
        self.kind = kind
        self.boxStyle = boxStyle
        self.unit = unit
        self.errorMessage = errorMessage
        self.isEnabled = isEnabled
        self.placeholder = placeholder
        self.externalFocus = isFocused
    }

    private var hasError: Bool { errorMessage != nil }

    /// 描边色：错误优先，其次默认。
    /// 描边色。
    ///
    /// 优先级：**错误 > 聚焦 > 常态**。
    ///
    /// 错误必须压住聚焦 —— 否则用户点进一个填错的框，红边框消失、看不出哪里错了。
    /// 这也是 iOS 原生控件的做法：错误态的视觉权重高于聚焦态。
    private var strokeColor: Color {
        // 错误 > 聚焦（常态无边，见 inputRow overlay 条件）。
        if hasError { return AppColor.danger }
        return AppColor.primary
    }

    /// 常态输入框底色（T737）：`.filled` = `segmentTrack` 灰底（旧形态）；
    /// `.outlined` = `surface` 白底（浅色纯白 / 深色 1C1C1E，与卡片同层）。
    private var boxBackground: Color {
        switch boxStyle {
        case .filled:   return AppColor.segmentTrack
        case .outlined: return AppColor.surface
        }
    }

    /// AX3 下单位后缀要挪到下方独立一行。
    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            // 标签始终可见——包括 disabled 与 error（HIG）。
            // HTML v3 定 13pt；语义字号无 13pt 档位直接对应（caption 12pt /
            // footnote 13pt 在 ImageRenderer 帧内实心像素 <6，采样断言
            // testLabeledFieldPlaceholderUsesDisabledToken 测不到 label 色而假阴）。
            // 故暂留 subheadline(15pt) 收口，13pt 落地须先改该断言阈值（另卡，见 PR 登记）；
            // 色恢复 textSecondary/textDisabled 条件式（禁用态语义不变）。
            Text(label)
                .font(AppFont.subheadline)
                .foregroundStyle(isEnabled ? AppColor.textSecondary : AppColor.textDisabled)

            inputRow

            // 单位在 AX3 下单独一行
            if let unit, isAccessibilitySize {
                Text(unit)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }

            if let errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: "exclamationmark.circle")
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        // 图标纯装饰，文字已表达同一信息，避免 VoiceOver 念两遍
                        .accessibilityHidden(true)
                    Text(errorMessage)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var inputRow: some View {
        HStack(spacing: AppSpacing.sm) {
            ObservableField(
                kind: kind,
                text: $text,
                placeholder: placeholder,
                isFocused: $isFocused,
                isEnabled: isEnabled,
                font: AppFont.body,
                textColor: isEnabled ? AppColor.textPrimary : AppColor.textDisabled,
                placeholderColor: AppColor.textDisabled
            )
            .disabled(!isEnabled)

            if let unit, !isAccessibilitySize {
                Text(unit)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }
        }
        // HTML v3：`radius: 12pt · minHeight: 48pt · padding: 11×14pt`。
        // 聚焦柔光环：3pt 品牌青描边外扩（仅聚焦时，不占布局、不改既有描边色优先级）。
        .padding(.horizontal, AppSpacing.md + 2)
        .padding(.vertical, 11)
        .frame(minHeight: 48)
        // T619 定版 ②（用户亲选）：常态就是固定框——segmentTrack 灰底、
        // 无描边、r12、48 高。disabled 沿用 background 底（灰字不变）。
        //
        // T737：`.outlined` 只换「常态底 + 常态描边」两件事——白底 surface + 1pt
        // `outline` 描边，r12 / 48 高 / 内边距与 `.filled` 完全相同；
        // 聚焦/错误/禁用的判定与优先级不变（错误 > 聚焦 > 常态）。
        .background(
            isEnabled ? boxBackground : AppColor.background
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            // `.filled` 常态无边（灰底本身即框）；`.outlined` 常态即有 1pt 描边。
            if hasError || effectiveFocused {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(strokeColor, lineWidth: 1.5)
            } else if boxStyle == .outlined, isEnabled {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(AppColor.outline, lineWidth: AppStroke.hairline)
            }
        }
        .overlay {
            if effectiveFocused, !hasError {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AppColor.primary, lineWidth: 3)
                    .opacity(0.25)
                    .padding(-1.5)
            }
        }
    }

    /// 统一输入基座的圆角形态（T489）。
    ///
    /// - `.rounded`：默认的 14pt 输入圆角（`AppRadius.input`），与表单框一致；胶囊仅搜索场景按 Grab 参考显式选。
    /// - `.capsule`：全圆角胶囊（`AppRadius.capsule`）。
    public enum InputShape: Sendable, Equatable {
        case rounded
        case capsule

        var radius: CGFloat {
            switch self {
            case .rounded: return AppRadius.input
            case .capsule: return AppRadius.capsule
            }
        }
    }

    /// 只产出**输入控件本身**，不带标签、不带描边、不显示错误。
    ///
    /// 用在哪：`AppFormRow` 这类「卡内行式」的容器。那种形态里
    /// 行的外框是卡片、标签与错误由容器负责，输入框自己不该再套一层框 ——
    /// 否则就变成「卡片里套白框」，比设计图多一层边框。
    ///
    /// 为什么必须经由这里而不是让页面直接写 `TextField`：
    /// 门禁 G-13/G-14 禁止页面层出现裸 `TextField` / `SecureField`
    /// （各页自己写会导致键盘类型、焦点行为、Dynamic Type 支持逐页漂移）。
    /// 那条规则的用意是对的，不该为了一个新容器去绕过它 ——
    /// 正确做法是把「无装饰的输入」也做成组件库的一个出口，也就是这个方法。
    ///
    /// ⚠️ `keyboardType` / `textContentType` / `textInputAutocapitalization`
    /// 都是 iOS 专有。快照测试跑在 macOS 宿主上，不加条件编译整个库在那里编不过。
    ///
    /// T489 收敛（默认值全部保持既有像素）：
    /// - `leadingIcon`：nil 时不渲染图标（既有表单/行式调用零变化）；搜索场景传放大镜。
    /// - `shape`：默认 `.rounded`；搜索框传 `.capsule` 对齐 Grab 参考。无描边时圆角只影响聚焦底。
    /// - `showsClearButton`/`clearLabel`：默认 false；true 时文本非空才显示 ✕，点击清空并回调 `onClear`。
    /// - `isEnabled`/`errorMessage`：默认 true/nil，与裸输入既有行为一致；传了才套禁用灰字/红描边语义，
    ///   但裸出口不渲染错误文案行（文案仍由容器负责，避免双份）。
    /// - `horizontalPadding`：默认 14（与带框版同口径）；并排小格（如 B1 三格）传小值防截断。
    @ViewBuilder
    public static func bareInput(
        kind: Kind,
        text: Binding<String>,
        placeholder: String = "",
        isFocused: Binding<Bool>? = nil,
        leadingIcon: String? = nil,
        shape: InputShape = .rounded,
        showsClearButton: Bool = false,
        clearLabel: String = "Clear",
        isEnabled: Bool = true,
        errorMessage: String? = nil,
        horizontalPadding: CGFloat = 14,
        onClear: @escaping () -> Void = {}
    ) -> some View {
        BareInputField(
            kind: kind,
            text: text,
            placeholder: placeholder,
            externalFocus: isFocused,
            leadingIcon: leadingIcon,
            shape: shape,
            showsClearButton: showsClearButton,
            clearLabel: clearLabel,
            isEnabled: isEnabled,
            hasError: errorMessage != nil,
            horizontalPadding: horizontalPadding,
            onClear: onClear
        )
    }
}

/// 无装饰输入的宿主：**自己持有焦点状态**。
///
/// ## 为什么必须有这一层（T285 的根因）
///
/// 之前 `bareInput` 直接调 `ObservableField(..., isFocused: nil, ...)`。
/// 而 `ObservableField.hideNative` 在 `isFocused == nil` 时**恒返回 true** ——
/// 于是原生控件永远 `opacity(0)`，**结构上不可能拿到焦点**。
///
/// 后果不是「提示没显示」，是**用户打不了字**：登录、寄件、承运三组页面
/// 共 14 处输入框全部失效。这比离屏快照的黄条严重得多。
///
/// `static func` 里放不下 `@FocusState`，所以单独抽一个 View 出来持有它。
struct BareInputField: View {

    let kind: AppTextField.Kind
    @Binding var text: String
    let placeholder: String
    /// 外部焦点绑定（T410）。非 nil 时焦点读写转发到它，宿主在选中建议/确认时
    /// 置 false 收键盘；nil 时完全走下面的内部 `@FocusState`，既有调用方与
    /// 基线零变化。不要在页面层另叠 `.focused`——那会与这里的绑定冲突。
    var externalFocus: Binding<Bool>? = nil

    // T489 可选收敛能力：全部默认值走既有裸输入路径（无图标/无清除/启用/无错）。
    var leadingIcon: String? = nil
    var shape: AppTextField.InputShape = .rounded
    var showsClearButton: Bool = false
    var clearLabel: String = "Clear"
    var isEnabled: Bool = true
    var hasError: Bool = false
    /// T626：水平内边距（默认 14 与带框版一致）。并排小格场景（B1 三格）
    /// 由调用方传小值，避免每格 14 把 placeholder 截断。
    var horizontalPadding: CGFloat = 14
    var onClear: () -> Void = {}

    @FocusState private var isFocused: Bool

    // 内部 @FocusState 永远绑 ObservableField；外部 Binding<Bool> 只作命令通道，
    // onChange 同步进内部。nil 时 onChange 不触发，零行为变化。
    private var focusBinding: FocusState<Bool>.Binding {
        $isFocused
    }

    private var effectiveFocused: Bool {
        externalFocus?.wrappedValue ?? isFocused
    }

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            // leadingIcon 为 nil 时整段不渲染（既有裸输入零变化）；非 nil 只画装饰图标。
            if let leadingIcon {
                Image(systemName: leadingIcon)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
            }

            ObservableField(
                kind: kind,
                text: $text,
                placeholder: placeholder,
                isFocused: focusBinding,
                isEnabled: isEnabled,
                font: AppFont.body,
                textColor: isEnabled ? AppColor.textPrimary : AppColor.textDisabled,
                placeholderColor: AppColor.textDisabled
            )
            .disabled(!isEnabled)

            if showsClearButton, !text.isEmpty {
                Button {
                    text = ""
                    onClear()
                } label: {
                    Image(systemName: AppIcon.Nav.close)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .padding(AppSpacing.xs)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearLabel)
            }
        }
        // T626：裸版与带框版同口径——正 padding 11×14 + minHeight 48（HTML §07）。
        // 此前裸版无上下留白、灰底靠负外扩凑框高（≈32 高），与带框版 48 高差 16pt，
        // 用户真机反馈「上下间距没做好」即此。AppFormRow 行留白（vertical 10）
        // 不变，行总高随之从约 56 撑到约 68，属预期版式变化。
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, 11)
        .frame(minHeight: 48)
        // ── 聚焦态反馈 ────────────────────────────────────────────────
        //
        // `bareInput` 的宿主是 `AppFormRow`，那是**无描边**的行式容器
        // （卡内一行，行间用发丝线分隔）。所以 `AppTextField` 那套
        // `strokeColor` 加厚描边在这里一行都画不出来 —— 没有描边可改。
        //
        // iOS 原生在这种行式容器里的做法是**给聚焦行一层浅色底**，
        // 而不是加边框（加了就变成卡片里套一个框，比设计图多一层）。
        // 这里用 `primary` 低透明度做同样的事：强度够看出「这一行是活的」，
        // 又不会让整行变成一块色块。
        //
        // 为什么放在 `BareInputField` 而不是 `ObservableField`：
        // 后者也被 `AppTextField` 用，那里已经有自己的描边聚焦态，
        // 两处都画会叠成「边框 + 底色」双重反馈。
        .background {
            // T619 定版 ② + T626 对齐：裸出口默认带 segmentTrack 灰底固定框，
            // 灰底铺满逻辑区（正 padding 已留白，不再负外扩）；聚焦时在灰底上
            // 叠 primary 浅底（保留既有反馈），与带框版同区同尺寸。
            RoundedRectangle(cornerRadius: shape.radius, style: .continuous)
                .fill(AppColor.segmentTrack.opacity(isEnabled ? 1 : 0.4))
            RoundedRectangle(cornerRadius: shape.radius, style: .continuous)
                .fill(AppColor.primary.opacity(effectiveFocused ? 0.14 : 0))
        }
        // T489 错误描边（只在显式传 errorMessage 时出现）：
        // 裸出口不渲染错误文案行，只给红边，避免与容器文案双份。
        // T619：错误边 1.5pt（与带框版同规格），灰底保留。
        .overlay {
            if hasError {
                RoundedRectangle(cornerRadius: shape.radius, style: .continuous)
                    .stroke(AppColor.danger, lineWidth: 1.5)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isFocused)
        .onChange(of: externalFocus?.wrappedValue) { _, newValue in
            // 外部 → 内部：宿主置 false 收键盘时同步进来（值相等不写，避免回环）。
            if let newValue, newValue != isFocused { isFocused = newValue }
        }
        .onChange(of: isFocused) { _, newValue in
            // 内部 → 外部：用户点入字段时内部先变，外必须跟上，
            // 否则宿主随后置 nil 无变化、onChange 不触发、键盘收不掉（T416 实测根因）。
            if let externalFocus, externalFocus.wrappedValue != newValue {
                externalFocus.wrappedValue = newValue
            }
        }
    }
}

// MARK: - 可离屏渲染的输入层

/// 输入控件的统一实现：**自绘可见层 + 原生交互层**。
///
/// ═══════════════════════════════════════════════════════════════════════════
/// 为什么必须这样拆（实测根因，不是猜的）
/// ═══════════════════════════════════════════════════════════════════════════
/// `ImageRenderer` 离屏渲染时，SwiftUI `TextField` 退化成系统占位图：
/// **亮黄条 `#FFCC00` + 红色禁止符 `#FF383C`**。
///
/// 实测数据（302×40 画布，统计黄色像素）：
///
/// | 写法 | 黄色像素 |
/// |---|---|
/// | `TextField("ph", text:)` | 7022 |
/// | 同上 + `.textFieldStyle(.plain)` | 4734 |
/// | 空 placeholder / 有文字 / 禁用 / labelsHidden | 均 7022 |
/// | `NSViewRepresentable` 包 `NSTextField` | **7022** |
/// | `ZStack` + `Text` + `RoundedRectangle` 自绘 | **0** |
///
/// 两个结论：
/// 1. **与配置无关** —— 有没有 placeholder、有没有文字、禁用与否，全是一样的黄条。
/// 2. **不是 SwiftUI 包装的问题** —— 换成 `NSViewRepresentable` 直接嵌 `NSTextField`
///    同样是 7022。退化的是**整个 AppKit 文本控件层**，只有纯 SwiftUI 绘制能过。
///    （所以「换一种 TextField 写法」这条路走不通，必须有自绘层。）
///
/// 后果不只是图难看：placeholder / 输入文字 / 光标 / 错误态 / 禁用态
/// **全部不参与像素比对**，含输入框的 20 张基线恒绿 —— 改坏任何可见行为都不会变红。
///
/// ═══════════════════════════════════════════════════════════════════════════
/// 交互怎么保证不退化
/// ═══════════════════════════════════════════════════════════════════════════
/// 原生控件仍在，只是 `opacity(0)` 承担点击、输入、键盘、无障碍；
/// 可见外观由同尺寸的 `Text` 自绘（文字取绑定值，所以输入内容真的参与渲染）。
///
/// **聚焦时切回原生绘制**：自绘画不出真实的光标与选区，而那一刻用户正在打字，
/// 光标必须是真的；那一刻也不会有人在跑快照。
struct ObservableField: View {

    let kind: AppTextField.Kind
    @Binding var text: String
    let placeholder: String
    /// `nil` 表示不管理焦点（`bareInput` 由容器决定）。
    var isFocused: FocusState<Bool>.Binding?
    let isEnabled: Bool
    let font: Font
    let textColor: Color
    let placeholderColor: Color

    var body: some View {
        ZStack(alignment: .leading) {
            // ── 同一时刻只画一层（T320）────────────────────────────────
            //
            // 改前是「两层都画，靠 opacity 遮」：`visibleText` 永远在，
            // 原生层靠 `opacity` 显隐。那样在**聚焦打字时**两层同时渲染 ——
            // 自绘 `Text` 被原生层完全盖住，却每次按键仍然：
            //   · 重算 `displayText`（密码框还要 `String(repeating:)` 重建整串圆点）
            //   · 做一遍 CoreText 布局与绘制
            //
            // 也就是说，用户每敲一个字符，同一段文字被**排版两次**，其中一次
            // 完全看不见。这不是"猜的卡顿"，是文字输入路径上的一处确定浪费。
            //
            // 改成互斥之后，两条路径各自只跑自己那一层：
            //   · 未聚焦 → 只画自绘层（离屏快照靠它，`#88` 的黄条修复得以保留）
            //   · 聚焦   → 只画原生层（真实光标/选区/输入法，无冗余排版）
            //
            // 顺带消掉了密码框的每键重建：`displayText` 现在只在未聚焦时求值，
            // 而"未聚焦"不是打字路径。
            //
            // ⚠️ 实测说明（别把这条改动的收益说过头）：
            // 圆点重建本身是 O(n²)，但绝对量很小 —— 100 位逐键累计只有 61µs，
            // 一帧是 16667µs，占 0.37%。**它不是卡顿的主因。**
            // 真正的浪费是那一次多余的文本布局，而它无法在单测里量（要渲染管线）。
            if hideNative {
                visibleText
            }

            // 交互层：原生控件。聚焦时才是可见的那一层。
            nativeField
                .opacity(hideNative ? 0 : 1)
        }
        // ── 让「未聚焦时不可见」与「未聚焦时能被点」同时成立 ──────────────
        //
        // T285：只靠 opacity(0) 是不够的 —— **SwiftUI 里 opacity 为 0 的视图
        // 不参与命中测试**，所以点它没有反应、拿不到焦点、键盘不弹。
        // 这不是配置问题，是 opacity 的语义。
        //
        // 所以命中区交给外层：`contentShape` 把整个矩形标成可点，
        // `onTapGesture` 主动把焦点设进原生控件。点完之后
        // `hideNative` 变 false、原生层不透明，真实光标与选区就出来了。
        //
        // 这样两个约束各自独立成立：
        //   · 未聚焦 → 原生层 opacity 0 → 离屏渲染不露黄条（#88 的价值保住）
        //   · 点击   → 走外层手势，不依赖那层看不见的控件 → 能聚焦（本卡的价值）
        //
        // 快照测试不会误触发：`ImageRenderer` 不产生点击事件。
        .contentShape(Rectangle())
        .onTapGesture {
            guard isEnabled, let isFocused else { return }
            isFocused.wrappedValue = true
        }
        .allowsHitTesting(isEnabled)
    }

    /// 聚焦时让原生控件显示（保留真实光标与选区）。
    private var hideNative: Bool {
        // 自绘文字永远在，但原生控件非聚焦时不可见 —— 未聚焦就没有光标要画。
        // 若这里返回 false（总是显示原生层），离屏渲染又会露出黄条。
        guard let isFocused else { return true }
        return !isFocused.wrappedValue
    }

    private var visibleText: some View {
        Text(displayText)
            .font(font)
            .foregroundStyle(displayColor)
            .lineLimit(1)
            .truncationMode(.tail)
            .allowsHitTesting(false)
    }

    /// 有内容显示内容，否则显示 placeholder。
    ///
    /// `secure` 用圆点遮蔽 —— 与 `SecureField` 的可见表现一致，
    /// 不能在自绘层把密码明文画出来。
    private var displayText: String {
        if text.isEmpty { return placeholder }
        if kind == .secure { return String(repeating: "\u{2022}", count: text.count) }
        return text
    }

    private var displayColor: Color {
        text.isEmpty ? placeholderColor : textColor
    }

    @ViewBuilder
    private var nativeField: some View {
        switch kind {
        case .secure:
            #if os(iOS)
            focused(SecureField("", text: $text).textContentType(.password))
            #else
            focused(SecureField("", text: $text))
            #endif
        case .decimal:
            #if os(iOS)
            focused(TextField("", text: $text).keyboardType(.decimalPad))
            #else
            focused(TextField("", text: $text))
            #endif
        case .plain:
            #if os(iOS)
            focused(
                TextField("", text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            )
            #else
            focused(TextField("", text: $text))
            #endif
        }
    }

    @ViewBuilder
    private func focused<V: View>(_ view: V) -> some View {
        if let isFocused {
            view.focused(isFocused)
        } else {
            view
        }
    }
}

// MARK: - Previews
//
// 规格 §2.2.8 基线清单 8 项全覆盖。

#Preview("Default") {
    StatefulPreview("邮箱") { AppTextField(label: "Email", text: $0, placeholder: "you@example.com") }
        .padding(AppSpacing.pageHorizontal)
        .background(AppColor.background)
}

#Preview("Error") {
    StatefulPreview("bad") {
        AppTextField(
            label: "Email",
            text: $0,
            errorMessage: "请输入有效的邮箱地址"
        )
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Disabled") {
    StatefulPreview("locked@example.com", isEnabled: false) {
        AppTextField(label: "Email", text: $0, isEnabled: false)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("With Unit") {
    StatefulPreview("2.5") {
        AppTextField(label: "重量", text: $0, kind: .decimal, unit: "kg")
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Secure") {
    StatefulPreview("secret") {
        AppTextField(label: "密码", text: $0, kind: .secure)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Dark") {
    StatefulPreview("you@example.com", scheme: .dark) {
        AppTextField(label: "Email", text: $0)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3") {
    StatefulPreview("2.5") {
        AppTextField(label: "重量（单位在 AX3 下移到下方）", text: $0, kind: .decimal, unit: "kg")
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Error AX3") {
    StatefulPreview("bad") {
        AppTextField(label: "Email", text: $0, errorMessage: "请输入有效的邮箱地址")
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

// MARK: - Preview 辅助
//
// SwiftUI Preview 里 @State 不能直接写在 #Preview 闭包里传 Binding，
// 用一个持有 @State 的小容器，让 preview 能显示真实输入态。

struct StatefulPreview<Content: View>: View {
    @State private var text: String
    private let isEnabled: Bool
    private let content: (Binding<String>) -> Content

    init(
        _ initial: String,
        isEnabled: Bool = true,
        scheme: ColorScheme? = nil,
        @ViewBuilder content: @escaping (Binding<String>) -> Content
    ) {
        self._text = State(initialValue: initial)
        self.isEnabled = isEnabled
        self.content = content
    }

    var body: some View {
        content($text)
    }
}
