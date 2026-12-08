import SwiftUI

// D1 个人中心 —— `/me`
// 层次：身份卡 → 数据（评分/完成数）→ 设置分组 → 退出
// 关键：本期没有「编辑资料」接口（W5 裁定），所以不画编辑入口

struct D1ProfileScreen: View {
    var body: some View {
        DKPage(title: "Me", subtitle: nil) {
            // —— 身份 ——
            DKCard {
                HStack(spacing: DK.Space.sm) {
                    Text("M")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 56, height: 56)
                        .background(DK.Color2.tileFill, in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(DKData.userName).font(DK.Font2.title)
                        Text(DKData.userEmail).font(DK.Font2.meta).foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                Divider().overlay(DK.Color2.hairline)

                HStack(spacing: 0) {
                    stat(DKData.userRating, "Rating")
                    Rectangle().fill(DK.Color2.hairline).frame(width: 0.5, height: 28)
                    stat("42", "Completed")
                    Rectangle().fill(DK.Color2.hairline).frame(width: 0.5, height: 28)
                    stat("18", "Sent")
                }
            }

            DKCard(padding: DK.Space.xs) {
                DKRow(icon: DKIcon.Field.timeline, title: "Order history",
                      value: "42", chevron: true)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                DKRow(icon: DKIcon.Field.money, title: "Payment method",
                      subtitle: "Cash only in this version", chevron: true)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                DKRow(icon: DKIcon.Field.notify, title: "Notifications", chevron: true)
            }

            DKCard(padding: DK.Space.xs) {
                DKRow(icon: DKIcon.Field.lock, title: "Privacy", chevron: true)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                DKRow(icon: DKIcon.Field.info, title: "About Onway",
                      subtitle: "Version 1.0 (preview)", chevron: true)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                DKRow(icon: DKIcon.Field.settings, title: "Help and support", chevron: true)
            }

            DKPrimaryButton(title: "Sign out", style: .plain)
                .foregroundStyle(DK.Color2.danger)
                .padding(.top, DK.Space.xs)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(DK.Font2.sub.weight(.semibold)).monospacedDigit()
            Text(label).font(DK.Font2.meta).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
