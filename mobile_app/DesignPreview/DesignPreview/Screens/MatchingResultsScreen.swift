import SwiftUI

/// 匹配结果页 — 结构照报告 p119，视觉用 iOS 26 原生玻璃。
/// 候选卡为玻璃底，价格/匹配度/请求按钮保持报告结构。
struct MatchingResultsScreen: View {
    private struct Candidate: Identifiable {
        let id = UUID()
        let initials: String
        let name: String
        let vehicle: String
        let plate: String
        let price: String
        let eta: String
        let match: Int
    }

    private let candidates: [Candidate] = [
        .init(initials: "AR", name: "Arif Rahman", vehicle: "Cold Van", plate: "WQK 8184",
              price: "RM 189", eta: "18 min away", match: 96),
        .init(initials: "DL", name: "Daniel Lee", vehicle: "Mini Van", plate: "VBL 2031",
              price: "RM 168", eta: "26 min away", match: 82),
        .init(initials: "MT", name: "Mira Tan", vehicle: "Medium Cargo", plate: "BKD 7120",
              price: "RM 205", eta: "35 min away", match: 78)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 路由摘要：玻璃卡
                    routeSummary

                    // 标题
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Matched carriers")
                            .font(.title2.bold())
                        Text("3 carriers match your route, time, parcel type, and vehicle needs.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    // 候选卡列表
                    ForEach(candidates) { c in
                        candidateCard(c)
                    }

                    // 底部操作：原生玻璃按钮并排
                    HStack(spacing: 12) {
                        Button { } label: {
                            Text("Back").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        Button { } label: {
                            Text("Confirm carrier").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .glassBackdrop()
            .navigationTitle("Matching Results")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - 路由摘要

    private var routeSummary: some View {
        HStack(spacing: 12) {
            VStack(spacing: 4) {
                Text("P")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Color.accentColor, in: .circle)
                Rectangle()
                    .fill(.quaternary)
                    .frame(width: 2, height: 20)
                Text("D")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Color.orange, in: .circle)
            }

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Subang Jaya")
                        .font(.subheadline.weight(.medium))
                    Text("Pickup · Today 15:30")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kuala Lumpur")
                        .font(.subheadline.weight(.medium))
                    Text("Cold Van 4.2m · Small cargo")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    // MARK: - 候选卡

    private func candidateCard(_ c: Candidate) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                // 头像
                Text(c.initials)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(.tint, in: .circle)

                VStack(alignment: .leading, spacing: 3) {
                    Text(c.name)
                        .font(.headline)
                    Text("\(c.vehicle) · \(c.plate)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    Text(c.price)
                        .font(.title3)
                        .monospacedDigit()
                    Text(c.eta)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 12) {
                // 匹配度胶囊
                Text("\(c.match)% match")
                    .font(.caption)
                    .monospacedDigit()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(.regular.tint(.accentColor.opacity(0.2)), in: .capsule)

                Spacer()

                Button("Request") { }
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }
}
