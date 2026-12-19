import SwiftUI

/// 一个 inset-grouped 分组（圆角底 + 内边距 + 行间分隔线）。
public struct AppInsetGroupedSection<Content: View>: View {

    private let content: Content
    private let glass: Bool

    public init(glass: Bool = false, @ViewBuilder content: () -> Content) {
        self.glass = glass
        self.content = content()
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppSpacing.lg)
            .glassSurface(.glass, radius: AppGlassRadius.card)
        } else {
            classicBody
        }
    }

    private var classicBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.lg)
        .background {
            RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                .fill(AppColor.surface)
        }
    }
}

/// 分组里的一行：可选上分隔线（首行不画）。
public struct AppInsetGroupedRow<Content: View>: View {

    private let isFirst: Bool
    private let glass: Bool
    private let content: Content

    public init(isFirst: Bool = false, glass: Bool = false, @ViewBuilder content: () -> Content) {
        self.isFirst = isFirst
        self.glass = glass
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isFirst {
                Rectangle()
                    .fill(glass ? AppGlassColor.strip : AppColor.hairline)
                    .frame(height: AppStroke.hairline)
                    .padding(.leading, AppSpacing.lg)
            }
            content
                .padding(.vertical, AppSpacing.sm)
        }
    }
}
