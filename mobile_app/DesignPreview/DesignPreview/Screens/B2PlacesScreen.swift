import SwiftUI
import MapKit

// B2 取件地与目的地 —— `/send/places`
//
// 布局决策（第二版，改掉了两处问题）：
//
// 1. **不再全屏地图 + 浮动面板**。之前面板压住半个地图，Mid Valley 的针
//    被挡在面板底下看不见——一张「两点都看不到」的选点页是没意义的。
//    改成分区：地图占上方弹性区，面板占下方固定区，两者不重叠。
//
// 2. **玻璃面板加同色 tint**。纯 `.glassEffect(.regular)` 放在密集地图
//    标注上方时，「Kampung」「Jalan」这些字会透过来和正文叠在一起。
//    tint 0.72 后既能看出是玻璃，文字又稳。

struct B2PlacesScreen: View {
    @State private var camera = MapCameraPosition.region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 3.1333, longitude: 101.6952),
            span: MKCoordinateSpan(latitudeDelta: 0.055, longitudeDelta: 0.055)
        )
    )

    var body: some View {
        VStack(spacing: 0) {
            // ── 地图区：占满剩余空间 ──
            Map(position: $camera) {
                Annotation("Pavilion KL",
                           coordinate: .init(latitude: 3.1489, longitude: 101.7132)) {
                    pin(icon: DKIcon.Field.pickup, active: true)
                }
                Annotation("Mid Valley",
                           coordinate: .init(latitude: 3.1177, longitude: 101.6772)) {
                    pin(icon: DKIcon.Field.dropoff, active: false)
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .overlay(alignment: .topTrailing) {
                Image(systemName: DKIcon.Field.pickup)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 42, height: 42)
                    .glassEffect(.regular, in: .circle)
                    .padding(DK.Space.md)
            }

            // ── 面板区 ──
            VStack(spacing: DK.Space.md) {
                VStack(spacing: 0) {
                    placeRow(icon: DKIcon.Field.pickup, label: "Pick up from",
                             name: DKData.pickupName, detail: DKData.pickupDetail, isFirst: true)
                    Divider().overlay(DK.Color2.hairline).padding(.leading, 34)
                    placeRow(icon: DKIcon.Field.dropoff, label: "Deliver to",
                             name: DKData.dropName, detail: DKData.dropDetail, isFirst: false)
                }

                HStack(spacing: DK.Space.sm) {
                    HStack(spacing: 4) {
                        Image(systemName: DKIcon.Field.distance)
                            .font(.system(size: 11, weight: .medium))
                        Text(DKData.distance).font(DK.Font2.sub.weight(.medium))
                    }
                    Text("·").foregroundStyle(.tertiary)
                    HStack(spacing: 4) {
                        Image(systemName: DKIcon.Field.clock)
                            .font(.system(size: 11, weight: .medium))
                        Text(DKData.duration).font(DK.Font2.sub.weight(.medium))
                    }
                    Spacer()
                }
                .foregroundStyle(.secondary)

                DKPrimaryButton(title: "Continue", style: .filled)
            }
            .padding(DK.Space.md)
            // 只让「背景层」是玻璃，内容层照常渲染。
            // 直接对整块 VStack 用 .glassEffect 会把里面的黑色主按钮一起冲淡
            // 成灰色——按钮看起来像禁用，这是第一版踩到的坑。
            .background {
                RoundedRectangle(cornerRadius: DK.Radius.sheet, style: .continuous)
                    .fill(.clear)
                    .glassEffect(
                        .regular.tint(Color(.systemBackground).opacity(0.72)),
                        in: .rect(cornerRadius: DK.Radius.sheet)
                    )
            }
            .padding(.horizontal, DK.Space.sm)
            .padding(.bottom, DK.Space.xs)
            .background(DK.Color2.canvas)
        }
        .navigationTitle("Places")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pin(icon: String, active: Bool) -> some View {
        Image(systemName: icon)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(active ? DK.Color2.accent : Color(.systemBackground))
            .frame(width: 30, height: 30)
            .background { Circle().fill(active ? Color(.systemBackground) : Color.secondary) }
            .overlay { Circle().strokeBorder(DK.Color2.hairline, lineWidth: 0.5) }
    }

    private func placeRow(icon: String, label: String, name: String,
                          detail: String, isFirst: Bool) -> some View {
        HStack(spacing: DK.Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isFirst ? DK.Color2.accent : Color.secondary)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(DK.Font2.meta).foregroundStyle(.secondary)
                Text(name).font(DK.Font2.body.weight(.medium))
                Text(detail).font(DK.Font2.meta).foregroundStyle(.tertiary).lineLimit(1)
            }

            Spacer(minLength: DK.Space.xs)

            Image(systemName: DKIcon.Nav.forward)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, DK.Space.xs)
    }
}
