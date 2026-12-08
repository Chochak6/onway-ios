import SwiftUI

// B11 状态事件时间线 —— `/orders/:orderId/timeline`
// 层次：订单头（小）→ 纵向时间线（最新在上）→ 每项：图标 + 标题 + 时间 + 备注
// 关键：这是**已发生的事实**，不是预测。没有「预计」文案。

struct B11TimelineScreen: View {
    var body: some View {
        DKPage(title: "Timeline", subtitle: "GP-2614 · Small parcel", showsBack: true) {
            VStack(spacing: 0) {
                ForEach(Array(DKData.timeline.enumerated()), id: \.element.id) { index, event in
                    HStack(alignment: .top, spacing: DK.Space.sm) {
                        // 图标 + 竖线
                        VStack(spacing: 0) {
                            Image(systemName: DKIcon.status(event.status))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(index == 0 ? DK.Color2.accent : Color.secondary)
                                .frame(width: 26, height: 26)
                                .background(DK.Color2.tileFill, in: Circle())

                            if index < DKData.timeline.count - 1 {
                                Rectangle()
                                    .fill(DK.Color2.hairline)
                                    .frame(width: 1)
                                    .frame(maxHeight: .infinity)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(event.title)
                                    .font(DK.Font2.body.weight(index == 0 ? .semibold : .regular))
                                Spacer()
                                Text(event.time)
                                    .font(DK.Font2.meta)
                                    .foregroundStyle(.tertiary)
                            }
                            if let note = event.note {
                                Text(note)
                                    .font(DK.Font2.meta)
                                    .foregroundStyle(.secondary)
                            }
                            // 底部预留，让竖线连得上
                            Spacer(minLength: index < DKData.timeline.count - 1 ? 20 : 0)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(DK.Space.md)
            .background {
                RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous)
                    .fill(.clear)
                    .glassEffect(.regular, in: .rect(cornerRadius: DK.Radius.card))
            }

            HStack(spacing: 5) {
                Image(systemName: DKIcon.Field.info).font(.system(size: 10))
                Text("Times are recorded when the event actually happened.")
                    .font(DK.Font2.meta)
            }
            .foregroundStyle(.tertiary)
            .padding(.horizontal, DK.Space.xxs)
        }
    }
}
