import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（单一来源）

/// 已保存路线页的全部可见文案。
enum SavedRoutesCopy {

    static var title: String { L10n.text("savedRoutes.title") }
    static var emptyTitle: String { L10n.text("savedRoutes.empty.title") }
    static var emptyBody: String { L10n.text("savedRoutes.empty.body") }
}

// MARK: - 页面

/// 「已保存路线」列表页（从首页快捷行 push 进来）。
public struct SavedRoutesView: View {

    private let routes: [RouteSummary]

    @Environment(\.dismiss) private var dismiss

    public init(routes: [RouteSummary]) {
        self.routes = routes
    }

    public var body: some View {
        ZStack(alignment: .top) {
            AppGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: SavedRoutesCopy.title,
                        backLabel: L10n.text("map.picker.back"),
                    )
                    SavedRoutesContent(routes: routes)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        // T1011（用户指令）：不再隐藏系统导航栏 —— 左上角用 iOS 原生返回按钮，不自绘圆钮。
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .modifier(HidesTabBarOnPush())
        // T918：推入页收起 MainTabView 的悬浮玻璃 TabBar（T747 口径）；返回根页自动恢复。
    }
}

/// 纯内容层（可离屏渲染，快照基线拍它）。
public struct SavedRoutesContent: View {

    let routes: [RouteSummary]

    public init(routes: [RouteSummary]) {
        self.routes = routes
    }

    public var body: some View {
        Group {
            if routes.isEmpty {
                emptyContent
            } else {
                listContent(routes: routes)
            }
        }
    }

    // MARK: 有数据态

    private func listContent(routes: [RouteSummary]) -> some View {
        CardContainer(padding: .compact, glass: .glass) {
            VStack(spacing: 0) {
                ForEach(Array(routes.enumerated()), id: \.offset) { index, route in
                    AppListRow(
                        glyph: .saved,
                        title: Self.routeName(for: route),
                        subtitle: Self.departureText(for: route)
                    )
                    .padding(.vertical, AppSpacing.sm)
                    .accessibilityElement(children: .combine)

                    if index < routes.count - 1 {
                        AppFormDivider(glass: true)
                    }
                }
            }
        }
    }

    // MARK: 空态

    private var emptyContent: some View {
        EmptyStateView(
            variant: .noData,
            title: SavedRoutesCopy.emptyTitle,
            message: SavedRoutesCopy.emptyBody,
            style: .glass
        )
        .frame(maxWidth: .infinity)
    }


    // MARK: - 格式化（纯函数，方便单测）

    /// 路线名：起终点坐标串。
    static func routeName(for route: RouteSummary) -> String {
        "\(coordinateText(route.origin)) → \(coordinateText(route.destination))"
    }

    /// 出发时间行：日期 + 时间，与全站时间行同一格式化口径。
    ///
    /// T1127：`DateFormatter` 建一次缓存复用 —— 原来在每行每帧新建（滚动掉帧）。
    /// `DateFormatter` 非 Sendable，因而限定在主线程；调用点是 SwiftUI body（主线程）。
    @MainActor
    private static let departureFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    @MainActor
    static func departureText(for route: RouteSummary) -> String {
        departureFormatter.string(from: route.departureTime)
    }

    /// 单个坐标点：`lat, lon`，四位小数（与样例种子坐标精度一致）。
    static func coordinateText(_ point: GeoPoint) -> String {
        String(format: "%.4f, %.4f", point.latitude, point.longitude)
    }
}
