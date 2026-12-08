import SwiftUI

// C9 承运完成 —— `/orders/:orderId` 的 DELIVERED 只读投影
// 关键：完成态**没有**可点的推进按钮。只读的意思就是真的只读。
// 这一页的价值是告诉承运方「钱怎么收」，而不是再给一次操作机会。

struct C9CompleteScreen: View {
    var body: some View {
        DKPage(title: "Delivered", subtitle: "GP-2571", showsBack: true) {
            DKCard {
                VStack(spacing: DK.Space.sm) {
                    Image(systemName: DKIcon.status(.delivered))
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(DK.Color2.success)
                    Text("Delivered").font(DK.Font2.title)
                    Text("Jun 27, 2026 at 16:22")
                        .font(DK.Font2.sub).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, DK.Space.sm)
            }

            // 钱怎么办：这是完成后用户唯一关心的事
            DKCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Collected in cash").font(DK.Font2.section)
                        Text("Onway never holds your money")
                            .font(DK.Font2.meta).foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Text("RM 26.00").font(DK.Font2.numeric)
                }
            }

            DKCard {
                DKKeyValue(label: "Pick up", value: DKData.pickupName, icon: DKIcon.Field.pickup)
                DKKeyValue(label: "Deliver", value: DKData.dropName, icon: DKIcon.Field.dropoff)
                DKKeyValue(label: "Parcel", value: "Fragile item · 1 kg", icon: DKIcon.Field.parcel)
                DKKeyValue(label: "Service", value: "Priority", icon: DKIcon.service(.priority))
            }

            // 只读：给的是查看与分享，不是再次操作
            DKPrimaryButton(title: "View timeline", icon: DKIcon.Field.timeline, style: .plain)
            DKPrimaryButton(title: "Share receipt", icon: DKIcon.Nav.share, style: .plain)

            Text("This order is closed. Nothing here can be changed.")
                .font(DK.Font2.meta)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
        }
    }
}
