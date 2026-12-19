// OnwayUIKit —— 复核区专用：价格 dock（标签在上、金额在下，水平居中）
//
// 职责（T631）：复核页底部价格行。用户亲选（T628）：
//   标签小字居中在上（caption 次级色）、金额大字居中在下（约 28pt semibold）。
// 整块水平居中，放进页面底栏（AppScreen footer）时与主按钮同区。
// 本组件只画价格两行，卡片/底栏外壳由页面给。
//
// ── T870（玻璃重设计 ②c，additive）────────────────────────────────────────
// 新增 `AppPriceDockStyle.glass`（玻璃价格条）：`glassStrong` 玻璃卡（28 圆角）+
// 标签 `t13` ink2 + 金额 `t34` ink 等宽数字（新字阶，对应新版核对页的大金额）。
// 默认 `.standard` 的视图树与旧值一字未动 → 旧快照 0 漂移。

import SwiftUI

/// 价格 dock 组件（复核区专用）。
///
/// - `label`：上方小字（caption、次级色），如「Total（cash on delivery）」。
/// - `amountText`：下方大字金额（约 28pt semibold，T628 亲选规格值；
///   现有字号档无 28pt 对应档，故按规格字号直写、不新造 token）。
public enum AppPriceDockStyle: Sendable {
    /// 旧默认：无外壳的两行文本（既有像素不变）。
    case standard
    /// 玻璃价格条：`glassStrong` 玻璃卡 + t13 ink2 标签 + t34 ink 等宽金额。
    case glass
}

public struct AppPriceDock: View {

    private let label: String
    private let amountText: String
    private let style: AppPriceDockStyle

    public init(label: String, amountText: String, style: AppPriceDockStyle = .standard) {
        self.label = label
        self.amountText = amountText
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

    // 旧默认（T870 未改一个修饰器：旧快照逐像素不变）
    private var standardBody: some View {
        VStack(alignment: .center, spacing: AppSpacing.xs) {
            Text(label)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)

            Text(amountText)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppColor.textPrimary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // 玻璃（T870 新增）
    private var glassBody: some View {
        VStack(alignment: .center, spacing: AppPriceDockGlassMetrics.labelAmountGap) {
            Text(label)
                .appGlassType(.t13)
                .foregroundStyle(AppGlassColor.ink2)
                .multilineTextAlignment(.center)

            Text(amountText)
                .appGlassType(.t34)
                .foregroundStyle(AppGlassColor.ink)
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, AppPriceDockGlassMetrics.verticalPadding)
        .frame(maxWidth: .infinity, alignment: .center)
        .glassSurface(.glassStrong, radius: AppGlassRadius.card)
    }
}

/// 玻璃价格条的内边距：新设计网格（16 横 / 14 纵、标签与金额 2pt）。
private enum AppPriceDockGlassMetrics {
    static let verticalPadding: CGFloat = 14
    static let labelAmountGap: CGFloat = 2
}
