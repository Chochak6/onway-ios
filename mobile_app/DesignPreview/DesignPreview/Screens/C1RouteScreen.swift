import SwiftUI
import MapKit

// C1 路线起终点与出行时间 —— `/carry/route/places`
// 承运方发布自己要走的路线。与 B2 结构相似但语义相反：
// B2 是「我要送什么去哪」，C1 是「我本来要去哪，能顺路带什么」

struct C1RouteScreen: View {
    @State private var camera = MapCameraPosition.region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 3.1333, longitude: 101.6952),
            span: MKCoordinateSpan(latitudeDelta: 0.055, longitudeDelta: 0.055)
        )
    )

    var body: some View {
        VStack(spacing: 0) {
            Map(position: $camera) {
                Annotation("Start", coordinate: .init(latitude: 3.1489, longitude: 101.7132)) {
                    Image(systemName: DKIcon.Field.pickup)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DK.Color2.accent)
                        .frame(width: 30, height: 30)
                        .background { Circle().fill(Color(.systemBackground)) }
                }
                Annotation("End", coordinate: .init(latitude: 3.1177, longitude: 101.6772)) {
                    Image(systemName: DKIcon.Field.dropoff)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(.systemBackground))
                        .frame(width: 30, height: 30)
                        .background { Circle().fill(Color.secondary) }
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))

            VStack(spacing: DK.Space.md) {
                VStack(spacing: 0) {
                    row(icon: DKIcon.Field.pickup, label: "Leaving from",
                        name: "Pavilion KL", detail: "Bukit Bintang", tint: DK.Color2.accent)
                    Divider().overlay(DK.Color2.hairline).padding(.leading, 34)
                    row(icon: DKIcon.Field.dropoff, label: "Heading to",
                        name: "Mid Valley Megamall", detail: "Lingkaran Syed Putra", tint: .secondary)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Departure").font(DK.Font2.meta).foregroundStyle(.secondary)
                        Text("Today, 14:30").font(DK.Font2.body.weight(.medium))
                    }
                    Spacer()
                    Image(systemName: DKIcon.Field.clock)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, DK.Space.xs)

                DKPrimaryButton(title: "Continue", style: .filled)
            }
            .padding(DK.Space.md)
            .background {
                RoundedRectangle(cornerRadius: DK.Radius.sheet, style: .continuous)
                    .fill(.clear)
                    .glassEffect(.regular.tint(Color(.systemBackground).opacity(0.72)),
                                 in: .rect(cornerRadius: DK.Radius.sheet))
            }
            .padding(.horizontal, DK.Space.sm)
            .padding(.bottom, DK.Space.xs)
            .background(DK.Color2.canvas)
        }
        .navigationTitle("Your route")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text("2 of 3").font(DK.Font2.meta).foregroundStyle(.secondary)
            }
        }
    }

    private func row(icon: String, label: String, name: String,
                     detail: String, tint: Color) -> some View {
        HStack(spacing: DK.Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(DK.Font2.meta).foregroundStyle(.secondary)
                Text(name).font(DK.Font2.body.weight(.medium))
                Text(detail).font(DK.Font2.meta).foregroundStyle(.tertiary)
            }
            Spacer()
            Image(systemName: DKIcon.Nav.forward)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, DK.Space.xs)
    }
}
