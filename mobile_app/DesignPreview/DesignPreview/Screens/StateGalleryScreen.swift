import SwiftUI

// 状态总览 —— 空态 / 加载 / 错误 / 离线 四种
// 这不是独立业务页，是「同一批组件在非正常状态下的样子」的对照组。
// 设计评审时它比任何一页都重要：正常态好画，异常态才暴露设计缺口。

struct StateGalleryScreen: View {
    var body: some View {
        DKPage(title: "States", subtitle: "How every screen behaves when things go wrong") {
            stateSection("Empty", note: "Always say why it is empty. A blank screen is not an answer.") {
                DKStateView(icon: DKIcon.Field.empty,
                            title: "No orders yet",
                            message: "Orders you send or carry will show up here.")
            }

            stateSection("Loading", note: "Skeleton placeholders, not a spinner — the user sees what is coming.") {
                VStack(spacing: DK.Space.xs) {
                    ForEach(0..<3, id: \.self) { i in
                        DKCard {
                            HStack(spacing: DK.Space.sm) {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(DK.Color2.tileFill)
                                    .frame(width: 30, height: 30)
                                VStack(alignment: .leading, spacing: 6) {
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(DK.Color2.tileFill)
                                        .frame(width: 120, height: 9)
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(DK.Color2.tileFill)
                                        .frame(width: 78, height: 9)
                                }
                                Spacer()
                            }
                        }
                        .opacity(1.0 - Double(i) * 0.25)
                    }
                }
            }

            stateSection("Error", note: "Only offer Try again when retrying can actually help.") {
                DKStateView(icon: "exclamationmark.triangle",
                            title: "Could not load your orders",
                            message: "The connection dropped. Your orders are safe.",
                            actionTitle: "Try again",
                            tint: DK.Color2.danger)
            }

            stateSection("Offline", note: "Offline and failure are different problems. Retrying offline is pointless.") {
                DKStateView(icon: "wifi.slash",
                            title: "You are offline",
                            message: "Onway will refresh as soon as you are back online.")
            }

            stateSection("No carrier found", note: "This is a normal business result, not an error. Never draw it as a red cross.") {
                DKStateView(icon: DKIcon.Field.match,
                            title: "No carrier matched",
                            message: "Nobody is heading that way in your time window. Try widening it or another service type.",
                            actionTitle: "Change time window")
            }
        }
    }

    private func stateSection<C: View>(_ title: String, note: String,
                                       @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: DK.Space.xs) {
            HStack(spacing: 6) {
                Text(title).font(DK.Font2.section)
                Spacer()
            }
            Text(note).font(DK.Font2.meta).foregroundStyle(.secondary)
            content()
        }
    }
}
