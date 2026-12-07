import SwiftUI

/// 订单列表 — 结构照报告 p122/p133，视觉用 iOS 26 原生 List + 玻璃卡片。
/// 状态统一用已裁定的 6 值词表（DELIVERED 而非 Completed）。
struct OrderListScreen: View {
    private enum OrderStatus: String {
        case pending, accepted, pickedUp, inTransit, delivered, cancelled

        var label: String {
            switch self {
            case .pending:    "Pending"
            case .accepted:   "Accepted"
            case .pickedUp:   "Picked up"
            case .inTransit:  "In transit"
            case .delivered:  "Delivered"
            case .cancelled:  "Cancelled"
            }
        }

        var tint: Color {
            switch self {
            case .pending:    .secondary
            case .accepted:   .blue
            case .pickedUp:   .orange
            case .inTransit:  .orange
            case .delivered:  .green
            case .cancelled:  .secondary
            }
        }
    }

    private struct Order: Identifiable {
        let id = UUID()
        let cargo: String
        let service: String
        let status: OrderStatus
        let hasCandidates: Bool
        let subtitle: String
        let addressKind: String
        let addressTitle: String
        let addressDetail: String
        let amount: String
        let isCarrier: Bool
    }

    private let orders: [Order] = [
        .init(cargo: "Small Cargo", service: "Express", status: .delivered, hasCandidates: false,
              subtitle: "Delivered on Jun 27, 2026 16:22", addressKind: "D",
              addressTitle: "Pavilion KL, Bukit Bintang", addressDetail: "Kuala Lumpur",
              amount: "194.90", isCarrier: false),
        .init(cargo: "Cold Van 4.2m", service: "Express", status: .delivered, hasCandidates: false,
              subtitle: "Delivered on Jun 07, 2026 19:50", addressKind: "D",
              addressTitle: "SS2, Petaling Jaya", addressDetail: "Selangor",
              amount: "222.18", isCarrier: false),
        .init(cargo: "Medium Cargo", service: "Scheduled", status: .inTransit, hasCandidates: false,
              subtitle: "Driver en route · ETA 24 min", addressKind: "D",
              addressTitle: "Setia Alam, Shah Alam", addressDetail: "Selangor",
              amount: "138.60", isCarrier: false),
        .init(cargo: "Mini Van", service: "Same Day", status: .pending, hasCandidates: true,
              subtitle: "Waiting for carrier confirmation", addressKind: "D",
              addressTitle: "Taman Mount Austin", addressDetail: "Johor Bahru",
              amount: "86.40", isCarrier: false),
        .init(cargo: "Small Cargo", service: "Express", status: .delivered, hasCandidates: false,
              subtitle: "Earnings settled Jun 27, 2026 18:10", addressKind: "P",
              addressTitle: "TRX Exchange, Kuala Lumpur", addressDetail: "Kuala Lumpur",
              amount: "168.00", isCarrier: true)
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Relationship", selection: .constant("All")) {
                        Text("All").tag("All")
                        Text("Sent").tag("Sent")
                        Text("Carried").tag("Carried")
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(orders) { order in
                        orderCard(order)
                            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(GlassBackdrop())
            .navigationTitle("Orders")
            .searchable(text: .constant(""), prompt: "Search orders")
            .refreshable {
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: - 订单卡

    private func orderCard(_ o: Order) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // 标题行：货物·服务 + 状态 + chevron
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    titleText(o)
                    Spacer(minLength: 8)
                    statusChip(o.status)
                    chevron
                }
                VStack(alignment: .leading, spacing: 8) {
                    titleText(o)
                    HStack(spacing: 8) {
                        statusChip(o.status)
                        if o.hasCandidates { newMatchesTag }
                        Spacer()
                        chevron
                    }
                }
            }

            Text(o.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)

            // P/D 地址行
            HStack(spacing: 10) {
                Text(o.addressKind)
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(o.addressKind == "P" ? Color.accentColor : Color.orange, in: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text(o.addressTitle)
                        .font(.subheadline)
                        .lineLimit(1)
                    Text(o.addressDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            // 金额
            HStack {
                Spacer()
                Text(o.isCarrier ? "+ RM \(o.amount)" : "RM \(o.amount)")
                    .font(.headline)
                    .monospacedDigit()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func titleText(_ o: Order) -> some View {
        Text("\(o.cargo) · \(o.service)")
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.caption)
            .foregroundStyle(.tertiary)
    }

    private func statusChip(_ s: OrderStatus) -> some View {
        Text(s.label)
            .font(.caption2)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .glassEffect(.regular.tint(s.tint.opacity(0.22)), in: .capsule)
    }

    /// hasCandidates 是派生标志，不是第 7 个状态
    private var newMatchesTag: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(.blue)
                .frame(width: 8, height: 8)
            Text("New matches")
                .font(.caption2)
                .foregroundStyle(.blue)
        }
    }
}
