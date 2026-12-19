// OnwayUI —— 已保存路线页（T479）
//
// ═══════════════════════════════════════════════════════════════════════════
// 本页做什么
// ═══════════════════════════════════════════════════════════════════════════
// 首页快捷行「已保存路线」原来是 StaticText + Coming soon（点了没反应）。
// 本页把它落成真页面：列出自己发布过的承运路线。
//
// 数据走既有 Mock 仓储入口（`RouteRepository.fetchMyRoutes()`，
// `GET /routes/mine` 口径），页面里不硬编码数组。空态与有数据态同页分发。
//
// ─────────────────────────────────────────────────────────────────
// 列表项点击：诚实标注，不冒充可用
// ─────────────────────────────────────────────────────────────────
// 路线详情/编辑页**还没有落地**（C1 编辑走首页路线卡的 Edit，不在本页）。
// 所以本页的列表项**不可点**：不画 chevron、不挂空闭包冒充「能进」。
// 等详情页落地时，在这里给行加 `NavigationLink` 即可——那时删掉这段注释。
//
// ─────────────────────────────────────────────────────────────────
// 起终点显示：GeoPoint 只有经纬度，没有地址名
// ─────────────────────────────────────────────────────────────────
// `RouteSummary.origin/destination` 是 `GeoPoint`（只有经纬度）。
// 样例数据就是坐标点，此处如实格式化为经纬度串显示
// （如 `3.1390, 101.6869 → 3.0820, 101.6180`），
// 不编造「Pavilion KL」之类的地址名冒充真实数据。

// T479 运行验收证据见 PR 正文（首页点进 Saved routes 真机截图已存 evidence/T479）。
import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 文案（单一来源）

/// 已保存路线页的全部可见文案。
///
/// 与 `HomeCopy` 同一取舍：集中一处，视图只引用成员，全部走 L10n。
/// 标题复用首页快捷行已定稿的 `home.quick.savedRoutes`（同一行文字只有一个来源），
/// 空态两键在本页命名空间 `savedRoutes.*` 下新增。
enum SavedRoutesCopy {

    static var title: String { L10n.text("savedRoutes.title") }
    static var emptyTitle: String { L10n.text("savedRoutes.empty.title") }
    static var emptyBody: String { L10n.text("savedRoutes.empty.body") }
}

// MARK: - 页面

/// 「已保存路线」列表页（从首页快捷行 push 进来）。
///
/// 导航形态：被首页 `NavigationStack` push 的子页，只用内容层
/// （`AppScreen(showsBack: true)`），**不自带 `NavigationStack`** ——
/// 再套一层就是两个返回键（T180 实测过的缺陷）。
public struct SavedRoutesView: View {

    /// 路线数据。由 `HomeView` 的 `destination(for:)` 注入：
    /// 本期从 `RouteRepositoryMock.seeded()` 取样例（与订单历史页
    /// `OrdersListSampleData` 同一取舍）。协议补 `fetchMyRoutes()` 后这里换仓储取数。
    private let routes: [RouteSummary]

    /// T867 玻璃页头的返回圆钮动作（pop 当前页）。
    @Environment(\.dismiss) private var dismiss

    public init(routes: [RouteSummary]) {
        self.routes = routes
    }

    public var body: some View {
        // T867 玻璃外壳：AppGlassCanvas + ScrollView + AppGlassPageHeader（返回圆钮 → dismiss）。
        // 仍不自带 NavigationStack（宿主是首页的栈）；系统导航栏隐藏，避免与自绘页头叠两份。
        ZStack(alignment: .top) {
            AppGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    AppGlassPageHeader(
                        title: SavedRoutesCopy.title,
                        backLabel: L10n.text("map.picker.back"),
                        onBack: { dismiss() }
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
        .modifier(GlassNavBarHiddenModifier())
    }
}

/// 纯内容层（可离屏渲染，快照基线拍它）。
///
/// 与 `ProfileContent` / `OrdersListContent` 同一分拆约定：
/// 外壳 `SavedRoutesView` 只套 AppScreen 与导航，视觉全在这里。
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

    /// 路线列表：一张卡装多行（与个人页分组同一形态）。
    ///
    /// 每行：图标 + 路线名（起终点坐标）+ 出发时间。
    /// **不可点**（见文件头注释）：详情页未落地，不画 chevron、不挂动作。
    private func listContent(routes: [RouteSummary]) -> some View {
        CardContainer(padding: .compact, glass: .glass) {
            VStack(spacing: 0) {
                ForEach(Array(routes.enumerated()), id: \.offset) { index, route in
                    // T867 玻璃档行：AppListRow(glyph:) = 40×40 soft 图标托 + AppGlyphView + t17/ink 标题 + t13/ink2 副标。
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

    /// 暂无路线：复用既有空态组件（`noData` 插图 + 标题 + 说明），不自绘空态。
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
    ///
    /// `RouteSummary` 本身没有「路线名」字段，样例的第一条就是
    /// 「KL 市中心 → 雪兰莪方向」这样的坐标点对。用坐标如实显示，
    /// 接真接口拿到地址名后在这里换来源，视图不动。
    static func routeName(for route: RouteSummary) -> String {
        "\(coordinateText(route.origin)) → \(coordinateText(route.destination))"
    }

    /// 出发时间行：日期 + 时间，与全站时间行同一格式化口径。
    static func departureText(for route: RouteSummary) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: route.departureTime)
    }

    /// 单个坐标点：`lat, lon`，四位小数（与样例种子坐标精度一致）。
    static func coordinateText(_ point: GeoPoint) -> String {
        String(format: "%.4f, %.4f", point.latitude, point.longitude)
    }
}
