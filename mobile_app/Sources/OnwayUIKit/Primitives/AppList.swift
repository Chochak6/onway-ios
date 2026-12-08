// OnwayUIKit —— 基础原语：列表
//
// 规格来源：COMPONENTS.md §2.7（AppList）
//
// 全项目唯一的列表实现。出现页面：O1 订单列表、B5 候选列表、C4 可接任务、D1 菜单。
//
// 五态（规格 §2.7.4）：
// - default  渲染 rows
// - loading  **骨架屏**（5 条卡片轮廓），**不是居中转圈**
// - disabled N/A —— 列表无禁用态
// - error    列表区故障 + Retry；**已加载内容不丢**
// - empty    交给 EmptyStateView，且**与 error 视觉必须不同**
//
// 四个态的关键区分（本项目最易写歪的地方）：
//   empty  = 业务结果为空（业务正常，只是没结果）
//   error  = 算不出来，可重试（故障）
// 两者视觉与操作都不同，本组件把两者分开呈现，绝不合并。
//
// 为什么 `empty` 用泛型 `EmptyContent` 而不是硬写 EmptyStateView：
// 1. 分层正确性——Primitives 层不应该 import Components 层的具体业务组件；
//    规格说「交给 EmptyStateView」，正确落地方式是**调用方把它传进来**。
// 2. EmptyStateView 属 Components/（另一任务范围），硬依赖会造成跨任务编译阻塞。
//
// AX3：行高随内容撑开，**禁止固定 rowHeight**（规格 §2.7.7）。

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
    private let row: (Item) -> Row

    public init(
        items: [Item],
        state: State = .default,
        onRefresh: (() async -> Void)? = nil,
        @ViewBuilder row: @escaping (Item) -> Row
    ) {
        self.items = items
        self.state = state
        self.onRefresh = onRefresh
        self.row = row
    }

    public var body: some View {
        content
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            // 骨架屏，不是居中转圈（规格 §2.7.4 明确）
            ScrollView {
                LoadingIndicator(style: .skeleton)
                    .padding(AppSpacing.pageHorizontal)
            }

        case .empty(let emptyContent):
            // 业务结果为空 → 调用方传入的空态视图（与 error 视觉不同）
            ScrollView {
                emptyContent
                    .padding(AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.xxl)
            }

        case .error(let message, let retry):
            // 算不出来 → 可重试错误视图。与 empty 刻意不同：
            // 警告图标 + Retry，而不是放大镜 + Widen conditions。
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
                            top: AppSpacing.xs,
                            leading: AppSpacing.pageHorizontal,
                            bottom: AppSpacing.xs,
                            trailing: AppSpacing.pageHorizontal
                        )
                    )
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppColor.background)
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
                .foregroundStyle(AppColor.danger)
                .accessibilityHidden(true)

            Text("加载失败")
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)

            Text(message)
                .font(AppFont.callout)
                .foregroundStyle(AppColor.textSecondary)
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
        @ViewBuilder row: @escaping (Item) -> Row
    ) {
        self.init(items: items, state: state, onRefresh: onRefresh, row: row)
    }
}

// MARK: - Previews
//
// 规格 §2.7.8 基线清单：default / loading_skeleton / empty / error / dark / ax3

/// 预览用的最小行数据。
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

/// 预览用的空态占位。
///
/// 注意：**不是** EmptyStateView 的复制品。EmptyStateView 属 Components 层（另一任务），
/// 这里只用一个极简占位证明 AppList 的 empty 分支能正确渲染外部传入的视图。
private struct PreviewEmpty: View {
    var body: some View {
        VStack(spacing: AppSpacing.md) {
            Image(systemName: "magnifyingglass")
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.primary)
            Text("No suitable trips yet")
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)
            Text("当前条件下没有匹配的顺路行程。")
                .font(AppFont.callout)
                .foregroundStyle(AppColor.textSecondary)
        }
        .frame(maxWidth: .infinity)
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
    AppList<DemoRow, AnyView, PreviewEmpty>(
        items: [],
        state: .empty(PreviewEmpty()),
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
