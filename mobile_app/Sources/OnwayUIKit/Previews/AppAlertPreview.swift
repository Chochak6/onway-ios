import SwiftUI

// MARK: - 演示配置

let appAlertPreviewCancelConfig = AppAlertConfig(
    title: "Cancel this order?",
    message: "取消后承运方将看到该订单已取消，已产生的状态记录不会被删除。",
    confirmTitle: "Confirm",
    cancelTitle: "Keep it",
    isDestructive: true
)

// MARK: - 演示宿主

struct AppAlertPreviewHost: View {
    let config: AppAlertConfig
    let phase: AppAlert.Phase

    @State private var isPresented = false

    var body: some View {
        VStack(spacing: AppSpacing.md) {
            Text(config.title).font(AppFont.headline)
            Text("phase: \(String(describing: phase))")
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)

            AppButton("显示确认弹窗", style: .danger) {
                isPresented = true
            }
        }
        .padding(AppSpacing.pageHorizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.background)
        .appAlert(
            isPresented: $isPresented,
            config: config,
            phase: phase,
            onConfirm: {}
        )
    }
}
