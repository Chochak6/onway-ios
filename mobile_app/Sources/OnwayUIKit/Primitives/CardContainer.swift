import SwiftUI

public struct CardContainer<Content: View>: View {

    /// 内边距档位。规格 §2.6.2 只给两档，不允许调用方传裸 CGFloat。
    public enum Padding {
        /// 16pt —— 标准卡片
        case standard
        /// 12pt —— 紧凑卡片（列表内嵌、信息密度高的场景）
        case compact

        var value: CGFloat {
            switch self {
            case .standard: return AppSpacing.cardPadding
            case .compact:  return AppSpacing.md
            }
        }
    }

    private let padding: Padding
    private let isInteractive: Bool
    private let showsOutline: Bool
    private let glass: AppGlassLevel?
    private let content: Content

    public init(
        padding: Padding = .standard,
        isInteractive: Bool = false,
        showsOutline: Bool = false,
        glass: AppGlassLevel? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.isInteractive = isInteractive
        self.showsOutline = showsOutline
        self.glass = glass
        self.content = content()
    }

    public var body: some View {
        if let glass {
            glassBody(glass)
        } else {
            classicBody
        }
    }

    // MARK: - T869 玻璃卡（additive）

    private func glassBody(_ level: AppGlassLevel) -> some View {
        content
            .padding(padding.value)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(level, radius: AppGlassRadius.card, showsOutline: true)
            .accessibilityElement(children: isInteractive ? .combine : .contain)
    }

    // MARK: - 旧外观（默认路径，一字未改）

    private var classicBody: some View {
        content
            .padding(padding.value)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.surface)
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(AppColor.glassHairline, lineWidth: 0.5)
            }
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
            .overlay {
                if showsOutline {
                    RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                        .stroke(AppColor.outline, lineWidth: 1)
                }
            }
            .accessibilityElement(children: isInteractive ? .combine : .contain)
    }
}

// MARK: - Previews

#Preview("Standard") {
    CardContainer {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("Small Cargo · Express").font(AppFont.subheadline)
            Text("卡片内容由内容撑开，禁止 frame(height:)").font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
        }
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Compact") {
    CardContainer(padding: .compact, showsOutline: true) {
        Text("紧凑内边距 12pt").font(AppFont.body)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("Dark") {
    CardContainer {
        Text("深色不加阴影").font(AppFont.body)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3") {
    CardContainer {
        Text("AX3 下高度由内容撑开，内边距不变").font(AppFont.body)
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}

// MARK: - 关于「玻璃」的一段历史（v2.0 起不再适用）
