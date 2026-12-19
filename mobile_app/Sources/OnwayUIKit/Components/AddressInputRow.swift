import SwiftUI

// MARK: - 地址端点类型

/// P（取件）/ D（送达）。只决定圆标字母与底色，不携带业务语义。
public enum AddressKind: Sendable, Equatable, CaseIterable {
    case pickup
    case dropoff

    var letter: String {
        AddressKind.letter(for: self)
    }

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
    public enum Presentation: Sendable, Equatable {
        case standalone
        case embedded
    }

    private let kind: AddressKind
    private let title: String
    private let subtitle: String
    private let state: AddressRowState
    private let onTap: (() -> Void)?

    private let accessory: AnyView?
    private let presentation: Presentation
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
            .contentShape(Rectangle())
            .accessibilityElement(children: accessory == nil ? .ignore : .contain)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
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

    private var rowStack: some View {
        HStack(spacing: AppSpacing.sm) {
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

    private func accessorySlot(_ accessory: AnyView) -> some View {
        accessory
    }

    // MARK: - 圆形标记

    private var marker: some View {
        ZStack {
            Circle()
                .fill(markerFill)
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

    private var accessibilityLabel: String {
        let endpoint = kind == .pickup ? "Pickup" : "Drop-off"
        var text = "\(endpoint): \(title), \(subtitle)"
        if state == .error { text += ", error" }
        return text
    }
}

// MARK: - Previews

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
