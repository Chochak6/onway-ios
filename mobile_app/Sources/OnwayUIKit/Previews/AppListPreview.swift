// OnwayUIKit/Previews —— AppList 的演示空态（**不进产品 catalog**）
//
// 同 AppAlertPreview.swift：演示数据放这里，由 lint 按目录排除。
// 产品代码不得引用本文件里的任何类型。

import SwiftUI
import OnwayLocalization

/// 预览用的空态占位。
///
/// 注意：**不是** `EmptyStateView` 的复制品。`EmptyStateView` 属 Components 层的正式组件，
/// 这里只用一个极简占位证明 AppList 的 empty 分支能正确渲染外部传入的视图。
struct AppListPreviewEmpty: View {
    var body: some View {
        VStack(spacing: AppSpacing.md) {
            Image(systemName: "magnifyingglass")
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.primary)
            Text("No suitable trips yet")
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)
            Text("当前条件下没有匹配的顺路行程。")
                .font(AppFont.callout)
                .foregroundStyle(AppColor.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }
}
