// OnwayUIKit —— 基础原语：提示横幅（T802，原生化重塑 ③）
//
// ## 从哪来
//
// 原来它是 `MapPickerView.swift` 里的 `struct LocationBanner` —— 一个只服务地图页的
// 定位提示条（167 行）。下沉为通用 `AppBanner` 后，任何页面都能用同一条横幅。
//
// ## 原生底座
//
// iOS/SwiftUI **没有** banner 这种控件（原生只有 Alert / ActionSheet / Toast），
// 所以这是「原生没有等价物 → 按原生风格组合」的那一类：
//   · 结构是纯 SwiftUI 的 HStack（图标 + 文字 + 可选动作按钮）；
//   · 动作按钮走 `AppButton`（原生 Button 基座），不裸写 Button；
//   · 圆角 / 描边 / 间距全走既有 token；
//   · 有 accessibilityLabel（整条读成一句话），图标对读屏隐藏。
//
// 提示条的强调色由调用方给的 `tint` 决定（地图页是 danger / textSecondary）——
// 本原语不认识「定位」这种业务语义，只管画一条横幅。
//
// ── T870（玻璃重设计 ②c，additive）────────────────────────────────────────
// 新增 `AppBannerStyle.glass`（14-feedback 板「Banner · 路线摘要」）：
//   青→蓝渐变玻璃底（teal2 .24 → blue .20 浅 / .12 深）+ 1pt glassBorder + 圆角 22，
//   teal 图标（`AppGlyphView`，默认 `.route`）+ 15/600 标题 + 13 ink2 副行 +
//   右侧 13/600 teal 文字动作。`model.subtitle` / `model.glyph` 只是**新增可选字段**
//   （默认 nil），旧 `AppBannerModel(symbol:message:tint:…)` 调用零改动。
//   默认 `.standard` 保留旧视图树 → 旧页面与旧快照 0 漂移。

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
    /// T870 新增（additive；旧 `AppBannerModel(symbol:message:tint:…)` 调用不受影响）。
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

/// 14-feedback `.banner` 的尺寸（`border-radius:22px` 在 `AppGlassRadius` 五档里没有对应值；
/// 不擅自改 T857 基座，先在原语内局部命名。`padding:14px 16px` / `.row{gap:10px}`）。
private enum AppBannerGlassMetrics {
    static let radius: CGFloat = 22
    static let verticalPadding: CGFloat = 14
    static let rowGap: CGFloat = 10
    static let titleGap: CGFloat = 2
}

/// 提示横幅：圆角表面底 + 描边 + 图标 + 文字 + 可选动作按钮。
///
/// 默认 `.standard`（旧外观）；`.glass` 是 T870 的玻璃皮肤（14-feedback 路线摘要横幅）。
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
        // 整条横幅读成一句：图标隐藏、文字 + 动作按钮合成一个元素。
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
                // 14-feedback `.plain`：13/600 teal 文字动作（不是旧 AppButton .text 的 17pt）。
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
        // 整条横幅读成一句：图标隐藏、文字 + 动作按钮合成一个元素。
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.message)
    }

    /// 14-feedback `.banner`：`linear-gradient(135deg, rgba(20,184,166,.24), rgba(125,211,252,.20))`；
    /// 深色：`rgba(20,184,166,.24) → rgba(56,189,248,.12)`。用 AppGlass 语义色（teal2 / blue）近似，
    /// 深色末端不透明度降到 .12（成对随 `colorScheme` 切换，深浅同源）。
    private var glassFill: LinearGradient {
        let endOpacity: Double = colorScheme == .dark ? 0.12 : 0.20
        return LinearGradient(
            colors: [AppGlassColor.teal2.opacity(0.24), AppGlassColor.blue.opacity(endOpacity)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
