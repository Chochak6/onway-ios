import SwiftUI

// O1 统一订单列表 —— `/orders`
// 承载 PENDING / ACCEPTED / PICKED_UP / IN_TRANSIT / DELIVERED / CANCELLED 六态
// 分组：Active（进行中）/ Completed（终态）——「Completed」是分组名，不是状态名

struct O1OrderListScreen: View {
    @State private var tab: Tab = .active

    enum Tab: String, CaseIterable {
        case active = "Active"
        case completed = "Completed"
    }

    private var shown: [DKData.Order] {
        switch tab {
        case .active:
            DKData.orders.filter { [.pending, .accepted, .pickedUp, .inTransit].contains($0.status) }
        case .completed:
            DKData.orders.filter { [.delivered, .cancelled].contains($0.status) }
        }
    }

    var body: some View {
        DKPage(title: "Orders", subtitle: "\(shown.count) orders", trailing: [DKBarAction(icon: DKIcon.Nav.search)]) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { t in
                    Text(t.rawValue).tag(t)
                }
            }
            .pickerStyle(.segmented)
            .padding(.bottom, DK.Space.xxs)

            if shown.isEmpty {
                DKStateView(
                    icon: DKIcon.Field.empty,
                    title: "No orders yet",
                    message: "Orders you send or carry will show up here."
                )
            } else {
                ForEach(shown) { order in
                    orderCard(order)
                }
            }
        }
    }

    private func orderCard(_ o: DKData.Order) -> some View {
        DKCard {
            // 第一行：状态 + 订单号
            HStack {
                DKStatusPill(status: o.status, hasCandidates: o.hasCandidates)
                Spacer()
                Text(o.id)
                    .font(DK.Font2.meta)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }

            // 第二行：货物 · 重量 · 服务
            HStack(spacing: 6) {
                Text(o.cargo).font(DK.Font2.body.weight(.medium))
                Text("·").foregroundStyle(.tertiary)
                Text(o.weight).font(DK.Font2.sub).foregroundStyle(.secondary)
                Spacer()
                DKServiceTag(service: o.service)
            }

            // 第三行：路线
            HStack(spacing: DK.Space.xs) {
                Image(systemName: DKIcon.Field.pickup)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(width: 14)
                Text(o.pickup)
                    .font(DK.Font2.sub)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: DKIcon.Nav.forward)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.quaternary)
                Text(o.drop)
                    .font(DK.Font2.sub)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Divider().overlay(DK.Color2.hairline)

            // 第四行：时间 + 价格
            HStack {
                Text(o.meta)
                    .font(DK.Font2.meta)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(o.price)
                    .font(DK.Font2.sub.weight(.semibold))
                    .monospacedDigit()
            }
        }
    }
}
