// OnwayUIKit —— 基础原语：图标 + 标题 + 副标题 + 右侧值
//
// 列表页、设置页、详情页里的「一行」全用它。不允许各页自己拼 HStack——
// 拼出来的行会在这里差 2pt、那里少一个 chevron，25 页下来就是 25 种行。
//
// 图标统一套一个 28×28 的圆角底托（AppSpacing 的 tile 档），
// 这样行与行之间的视觉重量一致；没有底托的裸图标看起来会「飘」。
//
// T869（玻璃重设计 02b）：加 **additive** 玻璃档。
//   · 旧 `symbol:` 构造 + `glass: false`（默认）= 旧外观，**一字未改**；
//   · `glass: true` = 设计板 `components/08-rows.png` 的列表行：40×40 青调柔底图标托
//     （`AppGlassRadius.iconTile` 12 + `AppGlassColor.soft`）、`AppGlassType.t17/.t13`、
//     ink/ink2、`AppGlassColor.teal` 图标；新建的 `glyph:` 构造直接走 `AppGlyphView`。

import SwiftUI

public struct AppListRow: View {

    private let symbol: String
    private let title: String
    private let subtitle: String?
    private let value: String?
    private let valueSymbol: String?
    private let tint: Color
    private let showsChevron: Bool
    private let announcesAsButton: Bool?
    /// T869：玻璃档开关（默认 `false` = 旧外观零漂移）。
    private let glass: Bool
    /// T869：语义图标 key（`glyph:` 构造才非 nil → 走 `AppGlyphView`，为将来换图标做准备）。
    private let glyph: AppGlyph?

    /// - Parameter announcesAsButton: 是否向读屏声明「这是按钮」。
    ///
    ///   **`nil` = 沿用旧行为（跟随 `showsChevron`）**，所以既有调用方一个字都不用改。
    ///
    ///   为什么需要它：箭头是「视觉上有下一页」，**不等于「可点」**。
    ///   「我的」页那 6 行设置项目标页还没落地、故意不给 action，
    ///   但传了 `showsChevron: true` 就被念成按钮，双击却毫无反应 ——
    ///   读屏用户会以为是 App 坏了。那边显式传 `false`。
    ///
    ///   为什么默认值不是 `true`/`false` 而是 `nil`：这个原语已经被三处在用，
    ///   其中 `HomeContent` 那两行**真的带 `onTapGesture`**，语义是对的。
    ///   把默认值定死会二选一地弄坏一方；`nil` 让「没表态」的调用方保持原样。
    public init(
        symbol: String,
        title: String,
        subtitle: String? = nil,
        value: String? = nil,
        valueSymbol: String? = nil,
        tint: Color = AppColor.textPrimary,
        showsChevron: Bool = false,
        announcesAsButton: Bool? = nil,
        glass: Bool = false
    ) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.valueSymbol = valueSymbol
        self.tint = tint
        self.showsChevron = showsChevron
        self.announcesAsButton = announcesAsButton
        self.glass = glass
        self.glyph = nil
    }

    /// T869 玻璃档 + 语义图标（`AppGlyphView`）构造。
    ///
    /// 与 `symbol:` 构造的区别只在图标来源：这里传 `AppGlyph` 而不是 SF Symbol 裸字符串，
    /// 将来换整套图标只需换 imageset，不必改页面。默认就是玻璃外观（`glass: true`）。
    public init(
        glyph: AppGlyph,
        title: String,
        subtitle: String? = nil,
        value: String? = nil,
        valueSymbol: String? = nil,
        showsChevron: Bool = false,
        announcesAsButton: Bool? = nil,
        glass: Bool = true
    ) {
        self.symbol = glyph.symbolName
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.valueSymbol = valueSymbol
        self.tint = AppGlassColor.teal
        self.showsChevron = showsChevron
        self.announcesAsButton = announcesAsButton
        self.glass = glass
        self.glyph = glyph
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            legacyBody
        }
    }

    // MARK: - T869 玻璃行（additive）

    private var glassBody: some View {
        HStack(spacing: AppSpacing.md) {
            glassIconTile

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .appGlassType(.t17)
                    .foregroundStyle(AppGlassColor.ink)
                if let subtitle {
                    Text(subtitle)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                }
            }

            Spacer(minLength: AppSpacing.xs)

            if let value {
                HStack(spacing: AppSpacing.xs) {
                    if let valueSymbol {
                        Image(systemName: valueSymbol)
                            .font(.system(size: 12, weight: AppIcon.weightSmall))
                    }
                    Text(value)
                        .appGlassType(.t15)
                        .monospacedDigit()
                }
                .foregroundStyle(AppGlassColor.ink2)
            }

            if showsChevron {
                AppGlyphView(.chevronRight, size: 14, weight: .semibold)
                    .foregroundStyle(AppGlassColor.ink3)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(addsButtonTrait ? .isButton : [])
    }

    /// 40×40 青调柔底图标托（`AppGlassRadius.iconTile` 12 + `AppGlassColor.soft`）。
    private var glassIconTile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AppGlassRadius.iconTile, style: .continuous)
                .fill(AppGlassColor.soft)
            Group {
                if let glyph {
                    AppGlyphView(glyph, size: 20)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: AppIcon.weightSmall))
                }
            }
            .foregroundStyle(tint)
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }

    // MARK: - 旧外观（默认路径，一字未改）

    private var legacyBody: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: AppIcon.weightSmall))
                .foregroundStyle(tint)
                .frame(width: AppTile.size, height: AppTile.size)
                .background(
                    AppColor.tileFill,
                    in: RoundedRectangle(cornerRadius: AppTile.radius, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                // HTML v3：title 17pt（body）。
                Text(title)
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                }
            }

            Spacer(minLength: AppSpacing.xs)

            if let value {
                HStack(spacing: AppSpacing.xs) {
                    if let valueSymbol {
                        Image(systemName: valueSymbol)
                            .font(.system(size: 12, weight: AppIcon.weightSmall))
                    }
                    Text(value)
                        .font(AppFont.subheadline)
                        .monospacedDigit()
                }
                .foregroundStyle(AppColor.textSecondary)
            }

            if showsChevron {
                Image(systemName: AppIcon.Nav.forward)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
        }
        // HTML v3：`minHeight: 56pt`（图标托已 28×28 r8，title 17pt 不变）。
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        // 整行合成一个朗读单元：读屏只念「标题，副标题，值」，不逐个元素念
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(addsButtonTrait ? .isButton : [])
    }

    // MARK: - 读屏语义判定

    /// 是否加 `.isButton`。
    ///
    /// 抽成 `static` 纯函数而不是写在 `body` 里，是为了**能被单测钉住**：
    /// 这一行决定了「读屏会不会说这是按钮」，而它此前是错的（只看箭头），
    /// 错的表现是「念成按钮、双击没反应」—— 只有在读屏下才暴露，
    /// 视觉基线、编译、其余测试全绿。抽出来才有一条机器检查守着它。
    static func addsButtonTrait(showsChevron: Bool, announcesAsButton: Bool?) -> Bool {
        announcesAsButton ?? showsChevron
    }

    private var addsButtonTrait: Bool {
        Self.addsButtonTrait(showsChevron: showsChevron, announcesAsButton: announcesAsButton)
    }

    private var accessibilityText: String {
        [title, subtitle, value].compactMap { $0 }.joined(separator: ", ")
    }
}
