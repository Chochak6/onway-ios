import SwiftUI

// C3 货物限制 —— `/carry/route/restrictions`
// 承运方声明「我不带什么」。这是一组开关，不是选择框。
// 关键：开关文案必须是**正向陈述**（「我接受」），避免双重否定误判

struct C3RestrictionsScreen: View {
    @State private var fragile = false
    @State private var food = true
    @State private var liquid = false
    @State private var chilled = false
    @State private var oversized = false

    var body: some View {
        DKPage(title: "What you carry", subtitle: "Step 3 of 3", showsBack: true) {
            Text("Turn on what you are willing to carry. Anything left off will never be matched to you.")
                .font(DK.Font2.sub)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            DKCard(padding: DK.Space.xs) {
                toggle(icon: DKIcon.Field.fragile, title: "Fragile items",
                       subtitle: "Glassware, electronics", isOn: $fragile)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                toggle(icon: "takeoutbag.and.cup.and.straw", title: "Food and drinks",
                       subtitle: "Sealed packaging only", isOn: $food)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                toggle(icon: "drop", title: "Liquids",
                       subtitle: "Bottled, under 5 litres", isOn: $liquid)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                toggle(icon: DKIcon.Field.temp, title: "Chilled goods",
                       subtitle: "Needs a cool box you provide", isOn: $chilled)
                Divider().overlay(DK.Color2.hairline).padding(.leading, 44)
                toggle(icon: DKIcon.Field.capacity, title: "Oversized items",
                       subtitle: "Longer than your vehicle", isOn: $oversized)
            }

            // 边界说明：不在开关里出现的东西，本期不支持
            VStack(alignment: .leading, spacing: DK.Space.xxs) {
                Text("Not supported in this version").font(DK.Font2.section)
                ForEach(["Live animals", "Hazardous or flammable goods",
                         "Items over 5 t", "Cross-border delivery"], id: \.self) { item in
                    HStack(spacing: 5) {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.quaternary)
                        Text(item).font(DK.Font2.meta).foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.horizontal, DK.Space.xxs)

            DKPrimaryButton(title: "Publish route", style: .filled)
                .padding(.top, DK.Space.xs)
        }
    }

    private func toggle(icon: String, title: String, subtitle: String,
                        isOn: Binding<Bool>) -> some View {
        HStack(spacing: DK.Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(DK.Color2.tileFill,
                            in: RoundedRectangle(cornerRadius: DK.Radius.tile, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(DK.Font2.body)
                Text(subtitle).font(DK.Font2.meta).foregroundStyle(.tertiary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(DK.Color2.accent)
        }
        .padding(.horizontal, DK.Space.xs)
        .padding(.vertical, 7)
    }
}
