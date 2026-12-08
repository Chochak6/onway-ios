// OnwayUIKit —— 业务组件：地址输入行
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

    private let kind: AddressKind
    private let title: String
    private let subtitle: String
    private let state: AddressRowState
    /// nil 时只读（OrderCard 内用），不显示 chevron、不响应点击。
    private let onTap: (() -> Void)?

    /// 圆标基准 24pt。必须 `@ScaledMetric`——写死会让大字号下圆标相对文案过小（§3.6.7）。
    @ScaledMetric(relativeTo: .body) private var markerSize: CGFloat = 24

    public init(
        kind: AddressKind,
        title: String,
        subtitle: String,
        state: AddressRowState = .filled,
        onTap: (() -> Void)? = nil
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.state = state
        self.onTap = onTap
    }

    public var body: some View {
        rowContent
            // 为什么不用 `Button(action:)` 包整行：
            // 1. 这一行视觉上不是按钮（无高亮底、无边框），用 Button 会把系统按钮的
            //    按下反馈风格套上来，与截图 p113/p126 不符；
            // 2. 按钮会把整行包成系统控件，`ImageRenderer` 在离屏渲染时画不出它，
            //    快照基线拍到的是系统占位符而不是组件外观——G-15 的快照基线因此失效。
            // 用 onTapGesture 保留点击能力，再用 accessibilityAddTraits(.isButton)
            // 让 VoiceOver 仍然把它当按钮朗读，能力不丢。
            .contentShape(Rectangle())
            .onTapGesture { onTap?() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
            // 只读态（onTap == nil）不提供编辑动作，VoiceOver 也不会念「可编辑」（§3.6.4 disabled）
            .accessibilityAction(named: "Edit address") {
                if let onTap { onTap() }
            }
    }

    // MARK: - 行内容

    private var rowContent: some View {
        HStack(spacing: AppSpacing.sm) {
            marker

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(title)
                    .font(AppFont.body)
                    .foregroundStyle(titleColor)
                    // 主文案绝不截断（§1.2），多行时纵向撑开
                    .fixedSize(horizontal: false, vertical: true)

                Text(subtitle)
                    .font(AppFont.caption)
                    .foregroundStyle(subtitleColor)
                    // 副文案允许单行（§1.2），但 AX 下要能换行撑开
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AppSpacing.xs)

            // chevron 固定在右，不参与换行（§3.6.7）
            if onTap != nil {
                Image(systemName: "chevron.right")
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(AppSpacing.sm)
        .background(AppColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.input, style: .continuous)
                .stroke(borderColor, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }

    // MARK: - 圆形标记

    private var marker: some View {
        ZStack {
            Circle()
                .fill(markerFill)
            Text(kind.letter)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.onPrimary)
        }
        .frame(width: markerSize, height: markerSize)
        .accessibilityHidden(true)
    }

    // MARK: - 取色（§3.6.5）

    /// P 用 `textPrimary`（黑/浅灰），D 用 `progress`（橙/琥珀）。
    ///
    /// 深色下 `textPrimary` 反成浅灰、`onPrimary` 变深色字（DESIGN-SYSTEM §1.3），
    /// 两个色本身都是动态 token，同一份实现自动适配，不写第二套。
    private var markerFill: Color {
        switch kind {
        case .pickup:  return AppColor.textPrimary
        case .dropoff: return AppColor.progress
        }
    }

    private var borderColor: Color {
        switch state {
        case .error: return AppColor.danger
        case .filled, .placeholder: return AppColor.outline
        }
    }

    /// 占位态主文案用 `textDisabled`——它表示「这里还没有值」，
    /// 与 `.filled` 的 `textPrimary` 形成明显反差；但**颜色不是唯一信号**，
    /// 文案本身就是 `Tap to edit pickup` / `Enter unloading address` 这类引导语（§1.6）。
    private var titleColor: Color {
        switch state {
        case .filled: return AppColor.textPrimary
        case .placeholder: return AppColor.textDisabled
        case .error: return AppColor.textPrimary
        }
    }

    /// 错误态副文案承载具体说明（如「Required」「Paste recognition supported」），
    /// 用 `danger`——因为此时副文案就是错误内容本身。
    private var subtitleColor: Color {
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
