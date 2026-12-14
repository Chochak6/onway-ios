// OnwayUIKit —— 基础原语：图标 + 标题 + 副标题 + 右侧值
//
// 列表页、设置页、详情页里的「一行」全用它。不允许各页自己拼 HStack——
// 拼出来的行会在这里差 2pt、那里少一个 chevron，25 页下来就是 25 种行。
//
// 图标统一套一个 28×28 的圆角底托（AppSpacing 的 tile 档），
// 这样行与行之间的视觉重量一致；没有底托的裸图标看起来会「飘」。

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
        announcesAsButton: Bool? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.valueSymbol = valueSymbol
        self.tint = tint
        self.showsChevron = showsChevron
        self.announcesAsButton = announcesAsButton
    }

    public var body: some View {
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
