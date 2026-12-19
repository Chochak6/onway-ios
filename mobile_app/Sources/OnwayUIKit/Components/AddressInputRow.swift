// OnwayUIKit —— 业务组件：地址输入行
//
// T489 定性：本行**不是输入框**——它是只读跳转行（点整行进地址搜索页选点回填），
// 文案由调用方传入，没有 TextField/SecureField，也没有焦点/键盘状态。
// 统一输入基座（AppTextField.bareInput）收敛的是「真输入」三场景（表单/搜索/地址搜索面板）；
// 地址行只与基座共用同一套设计令牌（圆角 AppRadius.input、描边 outline/danger、
// 间距 AppSpacing.sm），不迁成输入框——硬塞输入控件会改掉「点行选点」的既有交互与基线。
//
// 规格来源：COMPONENTS.md §3.6（AddressInputRow）
// 截图依据：p113（B2 下单页）、p126（C1 发布路线页）
//
// 结构（§3.6.3）：
//   HStack
//    ├─ 圆形标记 P / D（24×24，@ScaledMetric）
//    ├─ VStack 主文案 .body + 副文案 .caption1
//    ├─ Spacer
//    └─ [onTap != nil] chevron.right
//   内边距 Spacing.sm，圆角 Radius.input，描边 outline / danger
//
// 五态（§3.6.4）：
// - default    .filled：黑/橙圆标 + 两行文案
// - loading    N/A —— 地址行无异步加载；地理编码中的等待由上层显示
// - disabled   onTap == nil（只读，OrderCard 内用）：无 chevron，文字仍完整
// - error      描边 danger（p113 右图实物：未填的送达地址红框）
// - empty      .placeholder：主文案为占位，副文案给提示

import SwiftUI

// MARK: - 地址端点类型

/// P（取件）/ D（送达）。只决定圆标字母与底色，不携带业务语义。
public enum AddressKind: Sendable, Equatable, CaseIterable {
    case pickup
    case dropoff

    /// 圆标字母。规格给的是**单字母**，不是单词——截图 p113 上就是 `P` 和 `D`。
    var letter: String {
        AddressKind.letter(for: self)
    }

    /// 可单测：整词 `Pickup` / `Drop-off` 出现在这个圆标里会撑破 24pt 圆形。
    /// 抽成 static 是为了让「字母不是单词」这条被断言钉住。
    static func letter(for kind: AddressKind) -> String {
        switch kind {
        case .pickup:  return "P"
        case .dropoff: return "D"
        }
    }
}

// MARK: - 行的展示状态

/// 三个值，与 §3.6.4 的五态表一一对应（loading 是 N/A，不在其中）。
public enum AddressRowState: Sendable, Equatable {
    /// 已填写：正常两行文案
    case filled
    /// 未填写：主文案是占位提示，副文案给输入引导
    case placeholder
    /// 校验失败 / 必填未填：描边转 danger
    case error
}

// MARK: - 组件

public struct AddressInputRow: View {

    /// 呈现形态（T422 V3）：`.standalone` 是现行独立描边卡（默认，旧调用方零变化）；
    /// `.embedded` 是放进外层单卡后的内嵌行——不自带底/clip/描边，error 改行内信号。
    public enum Presentation: Sendable, Equatable {
        case standalone
        case embedded
    }

    private let kind: AddressKind
    private let title: String
    private let subtitle: String
    private let state: AddressRowState
    /// nil 时只读（OrderCard 内用），不显示 chevron、不响应点击。
    private let onTap: (() -> Void)?

    /// 行尾的附加控件（T388）。`nil` 表示没有 —— 此时渲染路径与加槽前**完全一致**。
    ///
    /// 为什么用 `AnyView?` 而不是让整个 struct 变泛型：
    /// 变泛型会让 `AddressInputRow<EmptyView>` 泄漏到所有调用方的类型里，
    /// 以后想把实例存进数组或做 `some View` 返回值都会被迫标注。
    /// 存成 `AnyView?` 只付一次类型擦除的钱，调用方的写法一个字不变。
    ///
    /// 更关键的是 **`nil` 分支**：旧 init 不经过 `AnyView`、不经过任何额外容器，
    /// 直接走原来那棵视图树。「空槽零基线变化」靠的是这条，不是靠「看起来一样」。
    private let accessory: AnyView?
    private let presentation: Presentation
    /// T869：玻璃档（默认 `false` = 旧外观零漂移）。
    /// `true` 时 standalone 走 `glassSurface(.glass)` 圆角 28（地址 tile，设计页 05/25）；
    /// 文案 t17/t15（ink / ink2）；P = `soft` 柔底青字、D = `teal` 实底 `btnInk` 字。
    private let glass: Bool

    /// 圆标基准 24pt。必须 `@ScaledMetric`——写死会让大字号下圆标相对文案过小（§3.6.7）。
    @ScaledMetric(relativeTo: .body) private var markerSize: CGFloat = 24

    public init(
        kind: AddressKind,
        title: String,
        subtitle: String,
        state: AddressRowState = .filled,
        onTap: (() -> Void)? = nil,
        presentation: Presentation = .standalone,
        glass: Bool = false
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.state = state
        self.onTap = onTap
        self.presentation = presentation
        self.accessory = nil
        self.glass = glass
    }

    /// 带行尾附加控件的写法（T388）。
    ///
    /// `accessory` 渲染在 `chevron.right` **之前**：`[圆标] 文案 · accessory · chevron`。
    ///
    /// - Parameter accessory: 行尾控件（如「在地图上选点」按钮）。空实现等同不传。
    ///
    /// ⚠️ 传进来的控件**自己可点，且不会触发整行 `onTap`** ——
    /// 见 `accessorySlot` 里的 `.highPriorityGesture`。
    public init<Accessory: View>(
        kind: AddressKind,
        title: String,
        subtitle: String,
        state: AddressRowState = .filled,
        onTap: (() -> Void)? = nil,
        presentation: Presentation = .standalone,
        glass: Bool = false,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.state = state
        self.onTap = onTap
        self.presentation = presentation
        self.accessory = AnyView(accessory())
        self.glass = glass
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            legacyBody
        }
    }

    // MARK: - T869 玻璃档（additive）

    @ViewBuilder
    private var glassBody: some View {
        if onTap != nil {
            rowContent
                .contentShape(Rectangle())
                .accessibilityElement(children: accessory == nil ? .ignore : .contain)
                .accessibilityLabel(accessibilityLabel)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onTap?() }
        } else {
            rowContent
                .contentShape(Rectangle())
                .accessibilityElement(children: accessory == nil ? .ignore : .contain)
                .accessibilityLabel(accessibilityLabel)
        }
    }

    // MARK: - 旧外观（默认路径，一字未改）

    private var legacyBody: some View {
        rowContent
            // 为什么不用 `Button(action:)` 包整行：
            // 1. 这一行视觉上不是按钮（无高亮底、无边框），用 Button 会把系统按钮的
            //    按下反馈风格套上来，与截图 p113/p126 不符；
            // 2. 按钮会把整行包成系统控件，`ImageRenderer` 在离屏渲染时画不出它，
            //    快照基线拍到的是系统占位符而不是组件外观——G-15 的快照基线因此失效。
            // 用 onTapGesture 保留点击能力，再用 accessibilityAddTraits(.isButton)
            // 让 VoiceOver 仍然把它当按钮朗读，能力不丢。
            //
            // ⚠️ 点击手势只加在**主体区域**（见 `rowContent`），不加在整行：
            // accessory 在主体之外，点击 accessory 不会触发整行 onTap。
            // 若把手势加在整行再靠子控件优先抢点击，调用方用的 AppButton
            // （内部 simultaneousGesture，不消费点击）仍会冒泡；实测空
            // TapGesture 也会把 accessory 内部手势一起吞掉。
            .contentShape(Rectangle())
            // 有 accessory 时必须让它独立成元素：`.ignore` 会把槽里的按钮吞进整行，
            // VoiceOver 用户既找不到也点不到它（第三方的地图键于是不存在）。
            // 没有 accessory 时维持原来的 `.ignore`——整行一个朗读单元，行为不变。
            .accessibilityElement(children: accessory == nil ? .ignore : .contain)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
            // 只读态（onTap == nil）不提供编辑动作，VoiceOver 也不会念「可编辑」（§3.6.4 disabled）
            .accessibilityAction(named: "Edit address") {
                if let onTap { onTap() }
            }
    }

    // MARK: - 行内容

    @ViewBuilder
    private var rowContent: some View {
        if glass {
            if presentation == .standalone {
                rowStack
                    .glassSurface(.glass, radius: AppGlassRadius.card)
                    .overlay {
                        if state == .error {
                            RoundedRectangle(cornerRadius: AppGlassRadius.card, style: .continuous)
                                .strokeBorder(AppGlassColor.danger, lineWidth: 1.5)
                        }
                    }
                    .contentShape(Rectangle())
            } else {
                rowStack
                    .overlay {
                        if state == .error {
                            RoundedRectangle(cornerRadius: AppGlassRadius.card, style: .continuous)
                                .strokeBorder(AppGlassColor.danger, lineWidth: 1.5)
                        }
                    }
                    .contentShape(Rectangle())
            }
        } else {
            rowStack
                .background(presentation == .standalone ? AppColor.surface : Color.clear)
                // HTML v3：radius 12pt；error 1.5pt danger（其余描边 1pt outline）。
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    if presentation == .standalone {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(borderColor, lineWidth: state == .error ? 1.5 : 1)
                    }
                }
                .contentShape(Rectangle())
        }
    }

    /// 行的排版主体（玻璃档与旧档共用同一结构，只换 token：字阶/颜色/图标托）。
    private var rowStack: some View {
        HStack(spacing: AppSpacing.sm) {
            // 点击热区只覆盖主体（圆标 + 文案 + Spacer 到 accessory 左边缘）。
            // accessory 在此之外，点它不会触发整行 onTap；空槽时热区即整行，
            // 与加槽前一致。背景/描边仍在外层 HStack 上，视觉不变。
            Group {
                if onTap != nil {
                    HStack(spacing: AppSpacing.sm) {
                        marker
                        titleBlock
                        Spacer(minLength: AppSpacing.xs)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { onTap?() }
                } else {
                    HStack(spacing: AppSpacing.sm) {
                        marker
                        titleBlock
                        Spacer(minLength: AppSpacing.xs)
                    }
                }
            }

            if let accessory {
                accessorySlot(accessory)
            }

            // chevron 固定在右，不参与换行（§3.6.7）
            if onTap != nil {
                if glass {
                    AppGlyphView(.chevronRight, size: 14, weight: .semibold)
                        .foregroundStyle(AppGlassColor.ink3)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "chevron.right")
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(glass ? AppSpacing.md : AppSpacing.sm)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(title)
                .font(glass ? AppGlassType.t17.font : AppFont.body)
                .foregroundStyle(titleColor)
                .fixedSize(horizontal: false, vertical: true)

            Text(subtitle)
                .font(glass ? AppGlassType.t15.font : AppFont.caption)
                .foregroundStyle(subtitleColor)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 行尾附加控件（T388）。
    ///
    /// 不在此处加任何手势拦截：不冒泡靠的是**布局**——整行点击手势只加在主体
    /// 区域（见 `rowContent`），accessory 在主体之外。调用方在槽里放什么
    /// （AppButton / 系统 Button / 带手势的图标）都按它自己的方式响应点击，
    /// 不会被外层手势吞掉，也不会触发整行 `onTap`。
    ///
    /// 实测教训：曾在槽外包 `.highPriorityGesture(TapGesture())` 想靠优先级
    /// 抢点击，结果空手势胜出后把槽内点击一起吞了（accessory 无反应且整行
    /// 也不触发）——「不冒泡」要连「槽内可点」一起验，不能只看抽屉没弹。
    private func accessorySlot(_ accessory: AnyView) -> some View {
        accessory
    }

    // MARK: - 圆形标记

    private var marker: some View {
        ZStack {
            Circle()
                .fill(markerFill)
            // 内嵌错误态：圆标加 1.5pt danger 描边代替整行红框（HTML v3 error 1.5pt）。
            if presentation == .embedded, state == .error {
                Circle()
                    .strokeBorder(AppColor.danger, lineWidth: 1.5)
            }
            Text(kind.letter)
                .font(glass ? AppGlassType.t13.font.weight(.semibold) : AppFont.caption)
                .foregroundStyle(markerInk)
        }
        .frame(width: markerSize, height: markerSize)
        .accessibilityHidden(true)
    }

    // MARK: - 取色（§3.6.5）

    /// HTML v3：P 反相（textPrimary 黑/近白、深色自动反相），D 品牌青 primary。
    /// 旧口径 D 用 progress 琥珀已按 v3 改品牌青；marker 24pt 圆（@ScaledMetric）不变。
    private var markerFill: Color {
        if glass {
            switch kind {
            case .pickup:  return AppGlassColor.soft
            case .dropoff: return AppGlassColor.teal
            }
        }
        switch kind {
        case .pickup:  return AppColor.textPrimary
        case .dropoff: return AppColor.primary
        }
    }

    /// 圆标字母色：玻璃档 P = 青字配柔底，D = `btnInk` 配 teal 实底（深浅自适应）；旧档不变。
    private var markerInk: Color {
        if glass {
            switch kind {
            case .pickup:  return AppGlassColor.teal
            case .dropoff: return AppGlassColor.btnInk
            }
        }
        return AppColor.onPrimary
    }

    private var borderColor: Color {
        if glass {
            return state == .error ? AppGlassColor.danger : AppGlassColor.glassBorder
        }
        switch state {
        case .error: return AppColor.danger
        case .filled, .placeholder: return AppColor.outline
        }
    }

    /// 占位态主文案用 `textDisabled`——它表示「这里还没有值」，
    /// 与 `.filled` 的 `textPrimary` 形成明显反差；但**颜色不是唯一信号**，
    /// 文案本身就是 `Tap to edit pickup` / `Enter unloading address` 这类引导语（§1.6）。
    private var titleColor: Color {
        if glass {
            switch state {
            case .filled: return AppGlassColor.ink
            case .placeholder: return AppGlassColor.ink3
            case .error: return AppGlassColor.ink
            }
        }
        switch state {
        case .filled: return AppColor.textPrimary
        case .placeholder: return AppColor.textDisabled
        case .error: return AppColor.textPrimary
        }
    }

    /// 错误态副文案承载具体说明（如「Required」「Paste recognition supported」），
    /// 用 `danger`——因为此时副文案就是错误内容本身。
    private var subtitleColor: Color {
        if glass {
            return state == .error ? AppGlassColor.danger : AppGlassColor.ink2
        }
        switch state {
        case .error: return AppColor.danger
        case .filled, .placeholder: return AppColor.textSecondary
        }
    }

    // MARK: - 无障碍
    //
    // 整行合成一个朗读单元：先端点，再主文案，再副文案，
    // 让 VoiceOver 一句话说完「取件 Subang Jaya，取件地点，今天 15:30」。

    private var accessibilityLabel: String {
        let endpoint = kind == .pickup ? "Pickup" : "Drop-off"
        var text = "\(endpoint): \(title), \(subtitle)"
        if state == .error { text += ", error" }
        return text
    }
}

// MARK: - Previews
//
// 基线清单（§3.6.8）：
//   pickup_filled / dropoff_placeholder / dropoff_error / pickup_readonly
//   / pickup_filled_dark / pickup_filled_ax3
// Preview 只肉眼验，自动 snapshot 基线待 Tests/OnwayUIKitTests 有归属后补。

#Preview("Pickup · filled") {
    AddressInputRow(
        kind: .pickup,
        title: "Subang Jaya",
        subtitle: "Pickup · Today 15:30",
        onTap: {}
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Drop-off · placeholder") {
    AddressInputRow(
        kind: .dropoff,
        title: "Enter unloading address",
        subtitle: "Paste recognition supported",
        state: .placeholder,
        onTap: {}
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Drop-off · error") {
    // p113 右图：未填写的送达地址红框
    AddressInputRow(
        kind: .dropoff,
        title: "Enter unloading address",
        subtitle: "Required",
        state: .error,
        onTap: {}
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Pickup · readonly") {
    // OrderCard 内用：无 chevron，文字仍完整
    AddressInputRow(
        kind: .pickup,
        title: "Subang Jaya",
        subtitle: "Pickup · Today 15:30"
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Pickup · filled · dark") {
    AddressInputRow(
        kind: .pickup,
        title: "Subang Jaya",
        subtitle: "Pickup · Today 15:30",
        onTap: {}
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("Pickup · filled · AX3") {
    AddressInputRow(
        kind: .pickup,
        title: "Subang Jaya",
        subtitle: "Pickup · Today 15:30",
        onTap: {}
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

/// Preview / 基线用的哑 accessory：正式调用方会放真实地图按钮。
/// 这里故意不用系统 Button——ImageRenderer 画不出它（见文件头第 2 条）。
private var previewAccessory: some View {
    Image(systemName: "map")
        .font(AppFont.body)
        .foregroundStyle(AppColor.primary)
        .accessibilityLabel("Map")
}

#Preview("Pickup · filled · accessory") {
    AddressInputRow(
        kind: .pickup,
        title: "Subang Jaya",
        subtitle: "Pickup · Today 15:30",
        onTap: {},
        accessory: { previewAccessory }
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Pickup · filled · accessory · dark") {
    AddressInputRow(
        kind: .pickup,
        title: "Subang Jaya",
        subtitle: "Pickup · Today 15:30",
        onTap: {},
        accessory: { previewAccessory }
    )
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}
