import SwiftUI

/// 一条提示横幅的全部内容。`accessibilityLabel` 不传时用 `message`。
public struct AppBannerModel: Sendable, Equatable {
    public var symbol: String
    public var message: String
    /// 强调色（图标 + 描边）。用 `AppColor` 的 token 值。
    public var tint: Color
    /// 可选动作按钮（如「开启定位」「重试」）。nil = 只有文字。
    public var actionTitle: String?
    /// 动作回调；仅在 `actionTitle != nil` 时会被调用。
    public var onAction: (() -> Void)?
    /// 玻璃变体的副行（13pt `ink2`），如「今天 14:30 出发 · Perodua Bezza」。nil = 不渲染。
    public var subtitle: String?
    /// 玻璃变体的语义图标（走 `AppGlyphView`）。nil 时回退 `.route`（14-feedback 的路线图标）。
    public var glyph: AppGlyph?

    public init(
        symbol: String,
        message: String,
        tint: Color,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        self.symbol = symbol
        self.message = message
        self.tint = tint
        self.actionTitle = actionTitle
        self.onAction = onAction
        self.subtitle = nil
        self.glyph = nil
    }

    /// 玻璃变体便捷构造（additive）：标题 + 可选副行 + 语义图标。
    public init(
        glyph: AppGlyph,
        title: String,
        subtitle: String? = nil,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        self.symbol = glyph.symbolName
        self.message = title
        self.tint = AppGlassColor.teal
        self.actionTitle = actionTitle
        self.onAction = onAction
        self.subtitle = subtitle
        self.glyph = glyph
    }

    public static func == (lhs: AppBannerModel, rhs: AppBannerModel) -> Bool {
        lhs.symbol == rhs.symbol
            && lhs.message == rhs.message
            && lhs.tint == rhs.tint
            && lhs.actionTitle == rhs.actionTitle
            && lhs.subtitle == rhs.subtitle
            && lhs.glyph == rhs.glyph
    }
}

/// 提示横幅皮肤（T870 additive）。
public enum AppBannerStyle: Sendable {
    /// 旧默认：surface 底 + tint 描边（既有像素不变）。
    case standard
    /// 玻璃：青→蓝渐变玻璃底 + 1pt glassBorder + 圆角 22；15/600 标题 + 13 ink2 副行。
    case glass
}

private enum AppBannerGlassMetrics {
    static let radius: CGFloat = 22
    static let verticalPadding: CGFloat = 14
    static let rowGap: CGFloat = 10
    static let titleGap: CGFloat = 2
}

/// 提示横幅：圆角表面底 + 描边 + 图标 + 文字 + 可选动作按钮。
public struct AppBanner: View {

    @Environment(\.colorScheme) private var colorScheme

    private let model: AppBannerModel
    private let style: AppBannerStyle

    public init(model: AppBannerModel, style: AppBannerStyle = .standard) {
        self.model = model
        self.style = style
    }

    public var body: some View {
        switch style {
        case .standard:
            standardBody
        case .glass:
            glassBody
        }
    }

    // MARK: 旧默认（T870 未改一个修饰器：旧快照逐像素不变）

    private var standardBody: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: model.symbol)
                .font(AppFont.caption)
                .foregroundStyle(model.tint)
                .frame(width: AppSpacing.lg)
                .accessibilityHidden(true)

            Text(model.message)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: AppSpacing.xs)

            if let title = model.actionTitle, let onAction = model.onAction {
                AppButton(title, style: .text) {
                    onAction()
                }
                .fixedSize()
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                .fill(AppColor.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                .strokeBorder(model.tint, lineWidth: AppStroke.hairline)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.message)
    }

    // MARK: 玻璃（T870 新增；14-feedback `.banner`）

    private var glassBody: some View {
        HStack(alignment: .center, spacing: AppBannerGlassMetrics.rowGap) {
            AppGlyphView(model.glyph ?? .route, size: 20, weight: .regular)
                .foregroundStyle(AppGlassColor.teal)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppBannerGlassMetrics.titleGap) {
                Text(model.message)
                    .appGlassType(.t15)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if let subtitle = model.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let title = model.actionTitle, let onAction = model.onAction {
                Button {
                    onAction()
                } label: {
                    Text(title)
                        .appGlassType(.t13)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.teal)
                        .fixedSize(horizontal: true, vertical: false)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, AppBannerGlassMetrics.verticalPadding)
        .background(glassFill)
        .clipShape(RoundedRectangle(cornerRadius: AppBannerGlassMetrics.radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppBannerGlassMetrics.radius, style: .continuous)
                .strokeBorder(AppGlassColor.glassBorder, lineWidth: AppStroke.hairline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.message)
    }

    private var glassFill: LinearGradient {
        let endOpacity: Double = colorScheme == .dark ? 0.12 : 0.20
        return LinearGradient(
            colors: [AppGlassColor.teal2.opacity(0.24), AppGlassColor.blue.opacity(endOpacity)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
