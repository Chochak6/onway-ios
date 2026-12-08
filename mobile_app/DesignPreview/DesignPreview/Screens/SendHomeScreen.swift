import SwiftUI

// Send Tab 根页 —— 寄件方首页
// 层次：问候 → 主操作卡（发新请求）→ 进行中的寄件 → 快捷入口
// 这一页不存在于 SCREENS.md 的 25 页里，但四个根 Tab 必须有落地页，
// 否则整条寄件路径在预览里没有入口。

struct SendHomeScreen: View {
    private var activeOrders: [DKData.Order] {
        DKData.orders.filter { [.pending, .accepted, .pickedUp, .inTransit].contains($0.status) }
    }

    var body: some View {
        DKPage(title: "Send", subtitle: "Good afternoon, Meng") {
            // —— 主操作 ——
            Button { } label: {
                HStack(spacing: DK.Space.sm) {
                    Image(systemName: "shippingbox.and.arrow.backward")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(DK.Color2.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Send something").font(DK.Font2.body.weight(.semibold))
                        Text("Find a carrier already heading that way")
                            .font(DK.Font2.meta).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: DKIcon.Nav.forward)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(DK.Space.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous)
                        .fill(.clear)
                        .glassEffect(.regular.tint(DK.Color2.accent.opacity(0.10)),
                                     in: .rect(cornerRadius: DK.Radius.card))
                }
            }
            .buttonStyle(.plain)

            // —— 进行中 ——
            if !activeOrders.isEmpty {
                DKSectionHeader(title: "In progress", action: "See all")
                ForEach(activeOrders.prefix(2)) { o in
                    DKCard {
                        HStack {
                            DKStatusPill(status: o.status, hasCandidates: o.hasCandidates)
                            Spacer()
                            Text(o.id).font(DK.Font2.meta).foregroundStyle(.tertiary).monospacedDigit()
                        }
                        HStack(spacing: 6) {
                            Text(o.cargo).font(DK.Font2.body.weight(.medium))
                            Text("·").foregroundStyle(.tertiary)
                            Text(o.weight).font(DK.Font2.sub).foregroundStyle(.secondary)
                            Spacer()
                            Text(o.price).font(DK.Font2.sub.weight(.semibold)).monospacedDigit()
                        }
                        HStack(spacing: 5) {
                            Image(systemName: DKIcon.Field.pickup)
                                .font(.system(size: 10)).foregroundStyle(.tertiary)
                            Text(o.pickup).font(DK.Font2.meta).foregroundStyle(.secondary).lineLimit(1)
                            Image(systemName: DKIcon.Nav.forward)
                                .font(.system(size: 8)).foregroundStyle(.quaternary)
                            Text(o.drop).font(DK.Font2.meta).foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                        }
                    }
                }
            }

            // —— 快捷 ——
            DKSectionHeader(title: "Quick actions")
            DKCard(padding: DK.Space.xs) {
                DKRow(icon: DKIcon.Field.retry, title: "Repeat a past request",
                      subtitle: "Pavilion KL → Mid Valley", chevron: true)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                DKRow(icon: "mappin.circle", title: "Saved addresses", chevron: true)
            }

            // 边界：本期只有现金
            HStack(spacing: 5) {
                Image(systemName: DKIcon.Field.info).font(.system(size: 10))
                Text("Payment is cash on delivery. Onway does not process payments.")
                    .font(DK.Font2.meta)
            }
            .foregroundStyle(.tertiary)
            .padding(.horizontal, DK.Space.xxs)
        }
    }
}
