import SwiftUI

// B5 候选列表 —— `/send/requests/:id/matches`
// 三态外壳共用（有候选 / 无候选 / 路线服务故障），这里画「有候选」主态
// 关键：点击候选**不改变订单归属**；候选不是「已接单」

struct B5MatchesScreen: View {
    @State private var sort: Sort = .best

    enum Sort: String, CaseIterable {
        case best = "Best match"
        case cheapest = "Cheapest"
        case fastest = "Fastest"
    }

    var body: some View {
        DKPage(title: "Matches", subtitle: "3 carriers can take this", showsBack: true) {
            // 顶部：订单摘要（这是哪个请求的候选）
            HStack(spacing: DK.Space.sm) {
                Image(systemName: DKIcon.Field.pickup)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
                Text(DKData.pickupName).font(DK.Font2.meta).foregroundStyle(.secondary).lineLimit(1)
                Image(systemName: DKIcon.Nav.forward).font(.system(size: 8)).foregroundStyle(.quaternary)
                Text(DKData.dropName).font(DK.Font2.meta).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, DK.Space.xxs)

            Picker("", selection: $sort) {
                ForEach(Sort.allCases, id: \.self) { s in
                    Text(s.rawValue).tag(s)
                }
            }
            .pickerStyle(.segmented)

            ForEach(DKData.candidates) { c in
                DKCard {
                    HStack(alignment: .top) {
                        // 头像位：首字母，不用彩色圆
                        Text(String(c.name.prefix(1)))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 40, height: 40)
                            .background(DK.Color2.tileFill, in: Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(c.name).font(DK.Font2.body.weight(.semibold))
                                Image(systemName: "star.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.tertiary)
                                Text(c.rating).font(DK.Font2.meta).foregroundStyle(.secondary)
                            }
                            Text(c.vehicle + " · " + c.trips)
                                .font(DK.Font2.meta)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(c.price)
                                .font(DK.Font2.numeric)
                            Text(c.detour)
                                .font(DK.Font2.meta)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // 时间窗是否吻合——这是硬过滤条件的结果，必须显式说出来
                    HStack(spacing: 5) {
                        Image(systemName: c.matchScore >= 85 ? "checkmark.circle" : DKIcon.Field.info)
                            .font(.system(size: 11, weight: .medium))
                        Text(c.window).font(DK.Font2.meta)
                    }
                    .foregroundStyle(c.matchScore >= 85 ? DK.Color2.success : Color.secondary)

                    Divider().overlay(DK.Color2.hairline)

                    HStack {
                        Text("Match " + String(c.matchScore) + "%")
                            .font(DK.Font2.tag)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Request")
                            .font(DK.Font2.sub.weight(.semibold))
                            .foregroundStyle(DK.Color2.accent)
                    }
                }
            }

            // 关键口径：点候选只是发请求，不改归属
            HStack(spacing: 5) {
                Image(systemName: DKIcon.Field.info).font(.system(size: 10))
                Text("Sending a request does not assign the order yet.")
                    .font(DK.Font2.meta)
            }
            .foregroundStyle(.tertiary)
            .padding(.horizontal, DK.Space.xxs)
        }
    }
}
