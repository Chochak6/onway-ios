import SwiftUI

// B6 候选详情 —— `/send/requests/:id/matches/:candidateId`
// 层次：承运人卡 → 路线与绕行 → 时间窗核对 → 车辆容量 → 底部固定 CTA

struct B6CandidateDetailScreen: View {
    private let c = DKData.candidates[0]

    var body: some View {
        DKPage(title: c.name, subtitle: nil, showsBack: true) {
            // 承运人
            DKCard {
                HStack(spacing: DK.Space.sm) {
                    Text(String(c.name.prefix(1)))
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 52, height: 52)
                        .background(DK.Color2.tileFill, in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.name).font(DK.Font2.title)
                        HStack(spacing: 5) {
                            Image(systemName: "star.fill").font(.system(size: 9))
                            Text(c.rating).font(DK.Font2.meta)
                            Text("·").foregroundStyle(.tertiary)
                            Text(c.trips).font(DK.Font2.meta)
                        }
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                HStack(spacing: 6) {
                    Image(systemName: DKIcon.Field.lock).font(.system(size: 10))
                    Text("Contact details are shared after the order is accepted.")
                        .font(DK.Font2.meta)
                }
                .foregroundStyle(.tertiary)
            }

            // 路线与绕行
            DKCard {
                HStack {
                    Text("Route").font(DK.Font2.section)
                    Spacer()
                    Text(c.detour).font(DK.Font2.sub.weight(.medium)).foregroundStyle(DK.Color2.accent)
                }
                DKKeyValue(label: "From", value: DKData.pickupName, icon: DKIcon.Field.pickup)
                DKKeyValue(label: "To", value: DKData.dropName, icon: DKIcon.Field.dropoff)
                DKKeyValue(label: "Trip distance", value: DKData.distance, icon: DKIcon.Field.distance)
                DKKeyValue(label: "Extra detour", value: "+1.2 km · 4 min", icon: DKIcon.Field.route)
            }

            // 时间窗核对
            DKCard {
                Text("Time window").font(DK.Font2.section)
                DKKeyValue(label: "Your window", value: "Today 14:00–18:00", icon: DKIcon.Field.clock)
                DKKeyValue(label: "Carrier's run", value: "14:30 departure", icon: DKIcon.Field.clock)
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle").font(.system(size: 11, weight: .medium))
                    Text("Fits inside your window with 1h 20m to spare.")
                        .font(DK.Font2.meta)
                }
                .foregroundStyle(DK.Color2.success)
            }

            // 车辆容量：三维度区间，单位 m / t / m³（W14 裁定，不用 kg / L）
            DKCard {
                Text("Vehicle capacity").font(DK.Font2.section)
                DKKeyValue(label: "Vehicle", value: "Perodua Bezza 1.3", icon: DKIcon.Field.truck)
                DKKeyValue(label: "Length", value: DKData.lengthRange, icon: DKIcon.Field.size)
                DKKeyValue(label: "Load", value: DKData.loadRange, icon: DKIcon.Field.weight)
                DKKeyValue(label: "Volume", value: DKData.volumeRange, icon: DKIcon.Field.capacity)
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle").font(.system(size: 11, weight: .medium))
                    Text("Your 2 kg parcel fits comfortably.").font(DK.Font2.meta)
                }
                .foregroundStyle(DK.Color2.success)
            }

            DKPrimaryButton(title: "Request " + c.name, style: .filled)
                .padding(.top, DK.Space.xs)
            Text("The carrier has 2 minutes to accept before it moves on.")
                .font(DK.Font2.meta)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
        }
    }
}
