import SwiftUI

// C5 任务详情 —— `/carry/available/:requestId`
// 同一页承载两个分支：可接（主态）/ 已被别人接走（409 态）
// 关键：409 不是错误弹窗，是「这个任务没了」的独立界面，要引导回列表

struct C5TaskDetailScreen: View {
    @State private var taken = false

    var body: some View {
        DKPage(title: "GP-2614", subtitle: nil, showsBack: true) {
            if taken {
                // ── 409 态：任务已被接走 ──
                DKCard {
                    DKStateView(
                        icon: "person.fill.checkmark",
                        title: "Someone got there first",
                        message: "Another carrier accepted this request at 13:58. Nothing was charged.",
                        actionTitle: "Back to available jobs"
                    )
                }
                Text("Requests are first come, first served. New ones appear on your route all day.")
                    .font(DK.Font2.meta)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            } else {
                // ── 主态：可接 ──
                DKCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Small parcel").font(DK.Font2.title)
                            Text("Birthday gift · 2 kg · Medium")
                                .font(DK.Font2.sub).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("RM 18.00").font(DK.Font2.numeric)
                    }
                    Divider().overlay(DK.Color2.hairline)
                    HStack(spacing: 5) {
                        Image(systemName: DKIcon.Field.route)
                            .font(.system(size: 10, weight: .medium))
                        Text("+1.2 km · 4 min off your route")
                            .font(DK.Font2.meta)
                    }
                    .foregroundStyle(DK.Color2.accent)
                }

                DKCard {
                    DKKeyValue(label: "Pick up", value: DKData.pickupName, icon: DKIcon.Field.pickup)
                    DKKeyValue(label: "Deliver", value: DKData.dropName, icon: DKIcon.Field.dropoff)
                    DKKeyValue(label: "Window", value: "Today 14:00–18:00", icon: DKIcon.Field.clock)
                    DKKeyValue(label: "Fits your route", value: "Yes, +1.2 km", icon: DKIcon.Field.distance,
                               valueTint: DK.Color2.success)
                }

                // 硬过滤条件逐条列出——承运方要知道为什么这单匹配到自己
                DKCard {
                    Text("Why this matched you").font(DK.Font2.section)
                    ForEach(["Capacity: 2 kg fits your 1.5–2.0 t",
                             "Size: fits your 12.3–19.8 m³",
                             "Time: pickup inside your 14:00–18:00",
                             "Restriction: parcel, no temperature control needed"],
                            id: \.self) { line in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(DK.Color2.success)
                                .frame(width: 14)
                                .padding(.top, 2)
                            Text(line).font(DK.Font2.meta).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                DKPrimaryButton(title: "Accept this job", style: .filled)
                    .padding(.top, DK.Space.xs)
                Text("Accepting assigns this order to you. You cannot cancel after accepting.")
                    .font(DK.Font2.meta)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
