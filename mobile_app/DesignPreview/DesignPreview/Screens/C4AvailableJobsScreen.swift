import SwiftUI

// C4 可接任务列表 —— `/carry/available`
// 承运方视角：只显示**顺路**的任务（绕行距离是核心指标）
// 关键：绕行距离必须显式给出，不能只说「顺路」

struct C4AvailableJobsScreen: View {
    var body: some View {
        DKPage(title: "Available", subtitle: "Along your route today", trailing: [DKBarAction(icon: DKIcon.Nav.filter)]) {
            // 当前路线卡（可换）
            HStack(spacing: DK.Space.sm) {
                Image(systemName: DKIcon.Field.route)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DK.Color2.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Pavilion KL → Mid Valley").font(DK.Font2.sub.weight(.medium))
                    Text("Departing 14:30 · Perodua Bezza").font(DK.Font2.meta).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Change").font(DK.Font2.meta).foregroundStyle(DK.Color2.accent)
            }
            .padding(DK.Space.sm)
            .background {
                RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous)
                    .fill(DK.Color2.accentSoft)
            }

            if DKData.availableJobs.isEmpty {
                DKStateView(icon: DKIcon.Field.empty, title: "Nothing along your route",
                            message: "New requests appear here as senders publish them.")
            } else {
                ForEach(DKData.availableJobs) { job in
                    DKCard {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(job.cargo).font(DK.Font2.body.weight(.medium))
                                Text(job.weight).font(DK.Font2.meta).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(job.payout).font(DK.Font2.numeric)
                                Text(job.posted).font(DK.Font2.meta).foregroundStyle(.tertiary)
                            }
                        }

                        HStack(spacing: 5) {
                            Image(systemName: DKIcon.Field.route)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DK.Color2.accent)
                            Text("Only " + job.detour + " off your route")
                                .font(DK.Font2.meta)
                                .foregroundStyle(DK.Color2.accent)
                        }

                        Divider().overlay(DK.Color2.hairline)

                        HStack(spacing: DK.Space.xs) {
                            Image(systemName: DKIcon.Field.pickup)
                                .font(.system(size: 10)).foregroundStyle(.tertiary)
                            Text(job.from).font(DK.Font2.meta).foregroundStyle(.secondary).lineLimit(1)
                            Image(systemName: DKIcon.Nav.forward)
                                .font(.system(size: 8)).foregroundStyle(.quaternary)
                            Text(job.to).font(DK.Font2.meta).foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                        }
                    }
                }
            }
        }
    }
}
