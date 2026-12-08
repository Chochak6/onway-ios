import SwiftUI

// Carry Tab 根页 —— 承运方首页
// 层次：路线状态卡 → 顺路任务数 → 快捷入口 → 本月收益

struct CarryHomeScreen: View {
    var body: some View {
        DKPage(title: "Carry", subtitle: "Your route is live") {
            // —— 路线状态 ——
            DKCard {
                HStack(spacing: DK.Space.sm) {
                    Image(systemName: DKIcon.Field.route)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(DK.Color2.accent)
                        .frame(width: 34, height: 34)
                        .background(DK.Color2.accentSoft,
                                    in: RoundedRectangle(cornerRadius: DK.Radius.tile,
                                                         style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pavilion KL → Mid Valley")
                            .font(DK.Font2.body.weight(.medium))
                        Text("Today 14:30 · Perodua Bezza")
                            .font(DK.Font2.meta).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("Edit").font(DK.Font2.meta).foregroundStyle(DK.Color2.accent)
                }
                Divider().overlay(DK.Color2.hairline)
                DKKeyValue(label: "Capacity", value: DKData.loadRange + " · " + DKData.volumeRange,
                           icon: DKIcon.Field.capacity)
                DKKeyValue(label: "Willing to carry",
                           value: "Food, liquids", icon: DKIcon.Field.parcel)
            }

            // —— 顺路任务 ——
            Button { } label: {
                HStack(spacing: DK.Space.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("3 jobs along your route")
                            .font(DK.Font2.body.weight(.semibold))
                        Text("Shortest detour +0.8 km")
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

            // —— 活跃任务 ——
            DKSectionHeader(title: "Active job")
            DKCard {
                HStack {
                    DKStatusPill(status: .inTransit)
                    Spacer()
                    Text("GP-2614").font(DK.Font2.meta).foregroundStyle(.tertiary).monospacedDigit()
                }
                HStack(spacing: 5) {
                    Image(systemName: DKIcon.Field.pickup)
                        .font(.system(size: 10)).foregroundStyle(.tertiary)
                    Text(DKData.pickupName).font(DK.Font2.meta).foregroundStyle(.secondary)
                    Image(systemName: DKIcon.Nav.forward)
                        .font(.system(size: 8)).foregroundStyle(.quaternary)
                    Text(DKData.dropName).font(DK.Font2.meta).foregroundStyle(.secondary)
                    Spacer()
                }
                DKPrimaryButton(title: "I have delivered it", style: .tinted)
            }

            // —— 收益 ——
            DKSectionHeader(title: "This month")
            DKCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("RM 486.00").font(DK.Font2.numeric)
                        Text("from 23 deliveries, all collected in cash")
                            .font(DK.Font2.meta).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: DKIcon.Field.money)
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}
