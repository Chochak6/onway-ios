import SwiftUI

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
