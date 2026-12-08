import SwiftUI

// C2 运输方式与可用容量 —— `/carry/route/capacity`
// 三维度：长度 m / 载重 t / 体积 m³（W14 裁定：区间不是单值，单位不用 kg / L）
// 关键：容量是「能带多少」，用滑块表达区间而不是输入框——承运人自己也不精确

struct C2CapacityScreen: View {
    @State private var mode = 0
    @State private var lengthLow = 3.8
    @State private var lengthHigh = 4.3
    @State private var loadLow = 1.5
    @State private var loadHigh = 2.0
    @State private var volumeLow = 12.3
    @State private var volumeHigh = 19.8

    // "suv" / "van" / "lorry" 都不是合法符号名（渲染成空白）。
    // 正确的是 .side 系列：suv.side / box.truck / truck.pickup.side。
    private let modes: [(String, String)] = [
        (DKIcon.Vehicle.car, "Car"),
        (DKIcon.Vehicle.suv, "SUV"),
        (DKIcon.Vehicle.van, "Van"),
        (DKIcon.Vehicle.lorry, "Lorry"),
    ]

    var body: some View {
        DKPage(title: "Your capacity", subtitle: "Step 2 of 3", showsBack: true) {
            VStack(alignment: .leading, spacing: DK.Space.xs) {
                Text("Vehicle").font(DK.Font2.section)
                HStack(spacing: DK.Space.xs) {
                    ForEach(0..<modes.count, id: \.self) { i in
                        Button { mode = i } label: {
                            VStack(spacing: 6) {
                                Image(systemName: modes[i].0)
                                    .font(.system(size: 19, weight: .light))
                                Text(modes[i].1).font(DK.Font2.tag)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, DK.Space.sm)
                            .foregroundStyle(mode == i ? DK.Color2.accent : Color.secondary)
                            .background {
                                RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous)
                                    .fill(mode == i ? DK.Color2.accentSoft : DK.Color2.tileFill)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            DKCard {
                Text("Model").font(DK.Font2.meta).foregroundStyle(.secondary)
                Text(DKData.vehicleModel).font(DK.Font2.body.weight(.medium))
                Divider().overlay(DK.Color2.hairline)
                DKKeyValue(label: "Plate", value: DKData.plateNumber, icon: "number")
            }

            // —— 三维区间 ——
            rangeCard(title: "Length", icon: DKIcon.Field.size,
                      low: $lengthLow, high: $lengthHigh,
                      lowVal: 2.0, highVal: 6.0,
                      display: DKData.lengthRange, unit: "m")

            rangeCard(title: "Load", icon: DKIcon.Field.weight,
                      low: $loadLow, high: $loadHigh,
                      lowVal: 0.5, highVal: 5.0,
                      display: DKData.loadRange, unit: "t")

            rangeCard(title: "Volume", icon: DKIcon.Field.capacity,
                      low: $volumeLow, high: $volumeHigh,
                      lowVal: 5.0, highVal: 40.0,
                      display: DKData.volumeRange, unit: "m³")

            HStack(spacing: 5) {
                Image(systemName: DKIcon.Field.info).font(.system(size: 10))
                Text("Carriers rarely know exact figures. Give a range you are confident in.")
                    .font(DK.Font2.meta)
            }
            .foregroundStyle(.tertiary)
            .padding(.horizontal, DK.Space.xxs)

            DKPrimaryButton(title: "Continue", style: .filled)
                .padding(.top, DK.Space.xs)
        }
    }

    private func rangeCard(title: String, icon: String,
                           low: Binding<Double>, high: Binding<Double>,
                           lowVal: Double, highVal: Double,
                           display: String, unit: String) -> some View {
        DKCard {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: icon).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Text(title).font(DK.Font2.section)
                }
                Spacer()
                Text(display)
                    .font(DK.Font2.sub.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(DK.Color2.accent)
            }
            HStack(spacing: DK.Space.xs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Min").font(DK.Font2.meta).foregroundStyle(.tertiary)
                    HStack(spacing: 2) {
                        Text(String(format: "%.1f", low.wrappedValue))
                            .font(DK.Font2.sub.weight(.medium)).monospacedDigit()
                        Text(unit).font(DK.Font2.meta).foregroundStyle(.secondary)
                    }
                }
                Slider(value: low, in: lowVal...highVal).tint(DK.Color2.accent)
            }
            HStack(spacing: DK.Space.xs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Max").font(DK.Font2.meta).foregroundStyle(.tertiary)
                    HStack(spacing: 2) {
                        Text(String(format: "%.1f", high.wrappedValue))
                            .font(DK.Font2.sub.weight(.medium)).monospacedDigit()
                        Text(unit).font(DK.Font2.meta).foregroundStyle(.secondary)
                    }
                }
                Slider(value: high, in: lowVal...highVal).tint(DK.Color2.accent)
            }
        }
    }
}
