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
    }

    public static func == (lhs: AppBannerModel, rhs: AppBannerModel) -> Bool {
        lhs.symbol == rhs.symbol
            && lhs.message == rhs.message
            && lhs.tint == rhs.tint
            && lhs.actionTitle == rhs.actionTitle
    }
}

/// 提示横幅：圆角 surface 底 + tint 细描边 + 图标 + 文字 + 可选动作按钮。
public struct AppBanner: View {

    private let model: AppBannerModel

    public init(model: AppBannerModel) {
        self.model = model
    }

    public var body: some View {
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
}
