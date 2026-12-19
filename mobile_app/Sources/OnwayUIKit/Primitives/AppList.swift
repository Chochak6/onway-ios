import SwiftUI

public struct AppList<Item: Identifiable, Row: View, EmptyContent: View>: View {

    /// 列表态。empty 与 error 是两个不同 case，刻意分开。
    public enum State {
        case `default`
        case loading
        /// 业务结果为空。内容由调用方给（通常是 EmptyStateView）。
        case empty(EmptyContent)
        /// 算不出来，可重试。
        case error(message: String, retry: () -> Void)
    }

    private let items: [Item]
    private let state: State
    private let onRefresh: (() async -> Void)?
    private let glass: Bool
    private let row: (Item) -> Row

    public init(
        items: [Item],
        state: State = .default,
        onRefresh: (() async -> Void)? = nil,
        glass: Bool = false,
        @ViewBuilder row: @escaping (Item) -> Row
    ) {
        self.items = items
        self.state = state
        self.onRefresh = onRefresh
        self.glass = glass
        self.row = row
    }

    public var body: some View {
        content
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            ScrollView {
                LoadingIndicator(style: .skeleton)
                    .padding(AppSpacing.pageHorizontal)
            }

        case .empty(let emptyContent):
            ScrollView {
                emptyContent
                    .padding(AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.xxl)
            }

        case .error(let message, let retry):
            ScrollView {
                errorView(message: message, retry: retry)
                    .padding(AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.xxl)
            }

        case .default:
            listBody
        }
    }

    private var listBody: some View {
        List {
            ForEach(items) { item in
                row(item)
                    .listRowInsets(
                        EdgeInsets(
                            top: 6,
                            leading: AppSpacing.pageHorizontal,
                            bottom: 6,
                            trailing: AppSpacing.pageHorizontal
                        )
                    )
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background {
            if glass {
                AppGlassCanvas()
            } else {
                AppColor.background
            }
        }
        .refreshable {
            if let onRefresh {
                await onRefresh()
            }
        }
    }

    private func errorView(message: String, retry: @escaping () -> Void) -> some View {
        VStack(spacing: AppSpacing.md) {
            Image(systemName: "exclamationmark.triangle")
                .font(AppFont.titleLarge)
                .foregroundStyle(glass ? AppGlassColor.danger : AppColor.danger)
                .accessibilityHidden(true)

            Text(L10n.text("common.loadFailed"))
                .font(AppFont.headline)
                .foregroundStyle(glass ? AppGlassColor.ink : AppColor.textPrimary)

            Text(message)
                .font(AppFont.callout)
                .foregroundStyle(glass ? AppGlassColor.ink2 : AppColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            AppButton("Retry", style: .secondary, action: retry)
                .frame(maxWidth: AppSpacing.xxl * 6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 便捷构造（无空态内容的场景）

extension AppList where EmptyContent == EmptyView {
    /// 只关心 default / loading 的列表（无空态内容）。
    public init(
        items: [Item],
        state: State = .default,
        onRefresh: (() async -> Void)? = nil,
        glass: Bool = false,
        @ViewBuilder row: @escaping (Item) -> Row
    ) {
        self.init(items: items, state: state, onRefresh: onRefresh, glass: glass, row: row)
    }
}

// MARK: - Previews

struct DemoRow: Identifiable {
    let id: Int
    let title: String
    let subtitle: String
}

private let demoRows: [DemoRow] = [
    .init(id: 1, title: "Small Cargo · Express", subtitle: "SS2, Petaling Jaya"),
    .init(id: 2, title: "Medium Cargo · Scheduled", subtitle: "Subang Jaya"),
    .init(id: 3, title: "Light Cargo · Same Day", subtitle: "Bandar Sunway"),
]

private func demoRowView(_ item: DemoRow) -> some View {
    CardContainer {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(item.title).font(AppFont.subheadline)
            Text(item.subtitle)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
        }
    }
}

#Preview("Default") {
    AppList(items: demoRows, row: demoRowView)
}

#Preview("Loading Skeleton") {
    AppList<DemoRow, AnyView, EmptyView>(
        items: [],
        state: .loading,
        row: { AnyView(demoRowView($0)) }
    )
}

#Preview("Empty") {
    AppList<DemoRow, AnyView, AppListPreviewEmpty>(
        items: [],
        state: .empty(AppListPreviewEmpty()),
        row: { AnyView(demoRowView($0)) }
    )
}

#Preview("Error") {
    AppList<DemoRow, AnyView, EmptyView>(
        items: [],
        state: .error(message: "网络连接失败，请检查后重试。", retry: {}),
        row: { AnyView(demoRowView($0)) }
    )
}

#Preview("Dark") {
    AppList(items: demoRows, row: demoRowView)
        .preferredColorScheme(.dark)
}

#Preview("AX3") {
    AppList(items: demoRows, row: demoRowView)
        .environment(\.dynamicTypeSize, .accessibility3)
}
