// OnwayUIKit —— 复核区专用：价格 dock（标签在上、金额在下，水平居中）
//
// 职责（T631）：复核页底部价格行。用户亲选（T628）：
//   标签小字居中在上（caption 次级色）、金额大字居中在下（约 28pt semibold）。
// 整块水平居中，放进页面底栏（AppScreen footer）时与主按钮同区。
// 本组件只画价格两行，卡片/底栏外壳由页面给。

import SwiftUI

/// 价格 dock 组件（复核区专用）。
///
/// - `label`：上方小字（caption、次级色），如「Total（cash on delivery）」。
/// - `amountText`：下方大字金额（约 28pt semibold，T628 亲选规格值；
///   现有字号档无 28pt 对应档，故按规格字号直写、不新造 token）。
public struct AppPriceDock: View {

    private let label: String
    private let amountText: String

    public init(label: String, amountText: String) {
        self.label = label
        self.amountText = amountText
    }

    public var body: some View {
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
}
