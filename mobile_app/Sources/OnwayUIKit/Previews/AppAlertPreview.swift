// OnwayUIKit/Previews —— AppAlert 的演示数据（**不进产品 catalog**）
//
// 为什么单独一个目录：
// 演示文案既不是产品 UI 文案（不该进 Localizable.xcstrings），
// 也不该被「禁止中文用户可见字面量」的 lint 拦下——它永远不会出现在用户手机上。
//
// 为什么不干脆塞进 `#Preview { ... }` 闭包：**闭包里不能声明 struct**，
// 而 `AlertHost` 必须是个类型。所以只能放在文件作用域，靠目录级排除处理。
//
// 约定：本目录下的文件只允许放演示数据与演示宿主，不得被产品代码 import 使用。
// `scripts/lint-no-cjk-literals.py` 对 `Sources/**/Previews/` 整目录跳过。

import SwiftUI
import OnwayLocalization

// MARK: - 演示配置

let appAlertPreviewCancelConfig = AppAlertConfig(
    title: "Cancel this order?",
    message: "取消后承运方将看到该订单已取消，已产生的状态记录不会被删除。",
    confirmTitle: "Confirm",
    cancelTitle: "Keep it",
    isDestructive: true
)

// MARK: - 演示宿主

/// 系统 alert 是运行时弹层，静态 Preview 拍不到弹窗本体，
/// 所以这里展示「触发它的页面态」，用来证明 modifier 接线正确。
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
