import SwiftUI

/// 空态集合 — 用原生 ContentUnavailableView。
/// 关键约束：noMatch 与 routeFailure 必须是两个不同形态（空结果 ≠ 算不出来）。
struct EmptyStatesScreen: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // 无数据
                    ContentUnavailableView {
                        Label("No orders yet", systemImage: "shippingbox")
                    } description: {
                        Text("Orders you send or carry will appear here.")
                    } actions: {
                        Button { } label: { Text("Create a request") }
                            .buttonStyle(.glassProminent)
                    }
                    .frame(height: 380)
                    .glassEffect(.regular, in: .rect(cornerRadius: 28))

                    // 无匹配：业务结果为空，出口是放宽条件
                    ContentUnavailableView {
                        Label("No suitable trips yet", systemImage: "magnifyingglass")
                    } description: {
                        Text("No carrier matches this route and time window. Try widening your conditions.")
                    } actions: {
                        Button { } label: { Text("Widen conditions") }
                            .buttonStyle(.glassProminent)
                    }
                    .frame(height: 380)
                    .glassEffect(.regular, in: .rect(cornerRadius: 28))

                    // 路线服务失败：算不出来，出口是重试
                    ContentUnavailableView {
                        Label("Route calculation failed", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text("This is not a match result. The route service timed out — please retry.")
                    } actions: {
                        Button { } label: { Text("Retry") }
                            .buttonStyle(.glass)
                    }
                    .frame(height: 380)
                    .glassEffect(.regular, in: .rect(cornerRadius: 28))
                }
                .padding(20)
            }
            .background(GlassBackdrop())
            .navigationTitle("Empty States")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
