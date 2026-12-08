import SwiftUI

// B4 复核提交 —— `/send/review`
// 层次：汇总卡（唯一次要信息集中处）→ 建议价（AI 给区间，用户可改）→ 提交
// 关键：价格必须写清「系统建议」与「你出的价」，不能让用户以为改不了

struct B4ReviewScreen: View {
    @State private var price = "18.00"

    var body: some View {
        DKPage(title: "Review", subtitle: "Step 4 of 4", showsBack: true) {
            DKStepBar(current: 4)

            DKCard {
                HStack {
                    Text("Birthday gift").font(DK.Font2.body.weight(.medium))
                    Spacer()
                    DKServiceTag(service: .express)
                }
                DKKeyValue(label: "Weight", value: "2.0 kg", icon: DKIcon.Field.weight)
                DKKeyValue(label: "Size", value: "Medium", icon: DKIcon.Field.size)
                Divider().overlay(DK.Color2.hairline)
                DKKeyValue(label: "From", value: DKData.pickupName, icon: DKIcon.Field.pickup)
                DKKeyValue(label: "To", value: DKData.dropName, icon: DKIcon.Field.dropoff)
                Divider().overlay(DK.Color2.hairline)
                DKKeyValue(label: "Window", value: "Today 14:00–18:00", icon: DKIcon.Field.clock)
                DKKeyValue(label: "Distance", value: DKData.distance, icon: DKIcon.Field.distance)
            }

            // —— 建议价 ——
            DKCard {
                HStack(spacing: 6) {
                    Image(systemName: DKIcon.Field.match)
                        .font(.system(size: 12))
                        .foregroundStyle(DK.Color2.accent)
                    Text("Suggested for this route")
                        .font(DK.Font2.meta)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("RM 15 – 22")
                        .font(DK.Font2.meta.weight(.medium))
                        .foregroundStyle(DK.Color2.accent)
                }

                Divider().overlay(DK.Color2.hairline)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("RM")
                        .font(DK.Font2.sub.weight(.medium))
                        .foregroundStyle(.secondary)
                    TextField("", text: $price)
                        .font(.system(size: 30, weight: .semibold).monospacedDigit())
                        .keyboardType(.decimalPad)
                }
                Text("You pay cash on delivery. Onway does not handle payment.")
                    .font(DK.Font2.meta)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: DK.Space.sm)

            DKPrimaryButton(title: "Publish request", style: .filled)
        }
    }
}
