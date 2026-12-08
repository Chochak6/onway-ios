import SwiftUI

// B3 期望时间窗 —— `/send/time`
// 层次：日期选择（日历）→ 时间段（两个档位）→ 服务类型（5 选 1）→ 下一步
// 关键：服务类型影响时间窗严格度，选中时给出解释，而不是只换个标签

struct B3TimeScreen: View {
    @State private var date = Date()
    @State private var window = 0
    @State private var service = DKService.express

    private let windows = ["Today 14:00–18:00", "Tomorrow 09:00–13:00", "Pick a custom window"]

    var body: some View {
        DKPage(title: "When", subtitle: "Step 3 of 4", showsBack: true) {
            DKStepBar(current: 3)

            DatePicker("", selection: $date, in: Date()..., displayedComponents: .date)
                .datePickerStyle(.compact)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: DK.Space.xs) {
                Text("Time window").font(DK.Font2.section)
                ForEach(0..<windows.count, id: \.self) { i in
                    Button { window = i } label: {
                        HStack(spacing: DK.Space.sm) {
                            Image(systemName: window == i ? "largecircle.fill.circle" : "circle")
                                .font(.system(size: 16))
                                .foregroundStyle(window == i ? DK.Color2.accent : Color.secondary)
                            Text(windows[i])
                                .font(DK.Font2.body)
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                        .padding(.horizontal, DK.Space.md)
                        .padding(.vertical, DK.Space.sm)
                        .background {
                            RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous)
                                .fill(window == i ? DK.Color2.accentSoft : DK.Color2.tileFill)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: DK.Space.xs) {
                Text("Service type").font(DK.Font2.section)
                DKCard(padding: DK.Space.xs) {
                    ForEach(DKService.allCases, id: \.self) { s in
                        Button { service = s } label: {
                            HStack(spacing: DK.Space.sm) {
                                Image(systemName: DKIcon.service(s))
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(service == s ? DK.Color2.accent : Color.secondary)
                                    .frame(width: 22)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(s.label).font(DK.Font2.body)
                                        .foregroundStyle(.primary)
                                    Text(blurb(s)).font(DK.Font2.meta)
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()
                                if service == s {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(DK.Color2.accent)
                                }
                            }
                            .padding(.horizontal, DK.Space.xs)
                            .padding(.vertical, 7)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            DKPrimaryButton(title: "Continue", style: .filled)
                .padding(.top, DK.Space.xs)
        }
    }

    private func blurb(_ s: DKService) -> String {
        switch s {
        case .express:   "Fastest carrier, tightest time window"
        case .sameDay:   "Delivered before midnight today"
        case .scheduled: "Pick a day and a window that suits you"
        case .openBid:   "Carriers bid; you choose on price"
        case .priority:  "Jump the queue, one carrier dedicated"
        }
    }
}
