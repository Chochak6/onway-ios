import SwiftUI

// B9 订单详情 —— `/orders/:orderId`
// 层次：状态头（大）→ 时间线摘要 → 路线 → 货物 → 承运人 → 价格 → 操作

struct B9OrderDetailScreen: View {
    private let o = DKData.orders[0]

    var body: some View {
        DKPage(title: o.id, subtitle: nil, showsBack: true) {
            // —— 状态头 ——
            DKCard {
                HStack(spacing: DK.Space.sm) {
                    Image(systemName: DKIcon.status(o.status))
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(DK.Color2.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("In transit").font(DK.Font2.title)
                        Text("Arriving today, 16:20")
                            .font(DK.Font2.sub)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                // 进度点：4 个里程碑，已完成的实心
                HStack(spacing: 0) {
                    ForEach(Array(milestones.enumerated()), id: \.offset) { idx, m in
                        VStack(spacing: 5) {
                            Circle()
                                .fill(idx < 3 ? DK.Color2.accent : DK.Color2.tileFill)
                                .frame(width: 7, height: 7)
                            Text(m)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(idx < 3 ? Color.primary : Color.secondary)
                        }
                        if idx < milestones.count - 1 {
                            Rectangle()
                                .fill(idx < 2 ? DK.Color2.accent : DK.Color2.hairline)
                                .frame(height: 1)
                                .offset(y: -8)
                        }
                    }
                }
                .padding(.top, DK.Space.xxs)
            }

            // —— 路线 ——
            DKCard {
                DKKeyValue(label: "Pick up", value: o.pickup, icon: DKIcon.Field.pickup)
                DKKeyValue(label: "Deliver", value: o.drop, icon: DKIcon.Field.dropoff)
                DKKeyValue(label: "Distance", value: DKData.distance, icon: DKIcon.Field.distance)
                DKKeyValue(label: "Window", value: "Today 14:00–18:00", icon: DKIcon.Field.clock)
            }

            // —— 货物 ——
            DKCard {
                HStack {
                    Text(o.cargo).font(DK.Font2.body.weight(.medium))
                    Spacer()
                    DKServiceTag(service: o.service)
                }
                DKKeyValue(label: "Weight", value: o.weight, icon: DKIcon.Field.weight)
                DKKeyValue(label: "Item", value: "Birthday gift", icon: DKIcon.Field.parcel)
            }

            // —— 承运人 ——
            DKCard {
                DKRow(icon: "person.crop.circle", title: "Aiman R.",
                      subtitle: "Perodua Bezza · 4.9 ★", value: "Call", chevron: true)
            }

            // —— 价格 ——
            DKCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cash on delivery").font(DK.Font2.section)
                        Text("Onway does not handle payment").font(DK.Font2.meta).foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Text(o.price).font(DK.Font2.numeric)
                }
            }

            // —— 操作 ——
            if o.status != .delivered && o.status != .cancelled {
                DKPrimaryButton(title: "View timeline", icon: DKIcon.Field.timeline, style: .plain)
                if o.status == .pending || o.status == .accepted {
                    // 只有寄件方在接单后、取件前能取消
                    DKPrimaryButton(title: "Cancel order", style: .plain)
                        .foregroundStyle(DK.Color2.danger)
                }
            }
        }
    }

    private let milestones = ["Published", "Accepted", "Picked up", "Delivered"]
}
