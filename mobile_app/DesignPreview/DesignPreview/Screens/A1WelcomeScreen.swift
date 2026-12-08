import SwiftUI

// A1 欢迎 / 启动 —— `/welcome`
// 层次：品牌区（居中偏上）→ 两按钮纵向排列 → 底部登录入口
// 视觉要点：这是全 App 第一印象，背景玻璃斑必须最明显

struct A1WelcomeScreen: View {
    var body: some View {
        ZStack {
            DKBackdrop()

            VStack(spacing: 0) {
                Spacer()

                // —— 品牌区 ——
                VStack(spacing: DK.Space.md) {
                    // 图标托：单色相极淡填充，不用品牌色块
                    ZStack {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(DK.Color2.accentSoft)
                            .frame(width: 96, height: 96)
                        Image(systemName: "shippingbox.and.arrow.backward")
                            .font(.system(size: 42, weight: .light))
                            .foregroundStyle(DK.Color2.accent)
                    }

                    VStack(spacing: 6) {
                        Text("Onway")
                            .font(.system(size: 34, weight: .bold))
                            .tracking(-0.5)
                        Text("Shared delivery, on your way")
                            .font(DK.Font2.sub)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                // —— 操作区 ——
                VStack(spacing: DK.Space.sm) {
                    DKPrimaryButton(title: "Create an account", style: .filled)
                    DKPrimaryButton(title: "I already have one", style: .plain)

                    HStack(spacing: 4) {
                        Image(systemName: DKIcon.Field.lock)
                            .font(.system(size: 10))
                        Text("No payment goes through the app")
                            .font(DK.Font2.meta)
                    }
                    .foregroundStyle(.tertiary)
                    .padding(.top, DK.Space.md)
                }
                .padding(.horizontal, DK.Space.page)
                .padding(.bottom, DK.Space.xxl)
            }
        }
    }
}
