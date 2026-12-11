import SwiftUI

// ═══════════════════════════════════════════════════════════════════════════
// D2 Track Order —— 订单追踪页（M-10-08 / M-10-09 / M-10-10）
// ═══════════════════════════════════════════════════════════════════════════
//
// 这页解决什么：货在路上时，承运方要知道「往哪开」，寄件方要知道「货到哪」。
// 两者共用同一套版式（只读地图 → 当前态一句话 → 4 步进度 → 对方 → 路线），
// 差别只有三处：
//
//   1. 地图胶囊文案  承运方 `Navigate to pickup · 9.4 km / 18 min`
//                    寄件方 `18 min to pickup · 9.4 km away`
//                    （M-10 §5.2 / §5.3：同一件事两种介词，不是笔误）
//   2. 底部主按钮    承运方有 `Start Navigation`，**寄件方没有**——寄件方不导航
//   3. 底部说明      承运方「会打开外部地图」；寄件方「只有承运方能改状态」
//
// 两个视角靠 `viewer` 参数切换，不做两个文件。两个文件迟早会漂：改了一边的
// 进度条、另一边忘改，评审时无法判断哪边是对的。
//
// ── 里程碑措辞：选了 DKStatus 这一套，理由 ────────────────────────────────
//
// 现状三处各写一套：
//   · C8ProgressScreen   用 DKStatus（accepted → pickedUp → inTransit → delivered），
//                        状态大字读 `status.label`
//                        → "Accepted / Picked up / In transit / Delivered"
//   · B9OrderDetailScreen 手写 ["Published", "Accepted", "Picked up", "Delivered"]
//   · M-10 §5.4 文档      追踪轴写 "Accepted / Pickup / Loaded|In transit / Drop-off"
//
// 本稿选 **DKStatus 这一套**，而且不是手抄：`Self.axis` 从枚举派生
// （`.map(\.label)`）。理由：
//   1. 三处里只有它是代码里的单一事实源，改枚举一处、三页同步；手抄字符串做不到。
//   2. B9 的 "Published" 是**接单前的订单轴**（订单被发布出去），而追踪页只在
//      ACCEPTED 之后才存在（M-10 §5.5：PENDING 不在推进轴上）。把它搬进追踪页
//      等于画了一个不存在的步骤。
//   3. 与卡面给的 Accepted → Picked up → In transit → Delivered 一致。
//
// ⚠️ 已知冲突，交产品确认（不在本稿擅自决定）：M-10 文档 AC-M10-10 要求承运方
//    追踪页第 3 步写 `Loaded`、寄件方写 `In transit`，第 4 步写 `Drop-off`。
//    本稿两视角共用 "In transit / Delivered"，**与那条 AC 不符**。
//    要改成文档口径，只需改 `Self.axis` 一处、再把 `ProgressStrip` 的标签
//    换成按 `viewer` 取的两组字符串，版式一行不用动——把它做成一处常量，
//    就是为了让这个决定足够便宜。
//
// ── 本期边界：不内嵌导航 ─────────────────────────────────────────────────
//
// `Start Navigation` 只做一件事：把取件点交给系统/外部地图 App 打开。
// 不接 MapKit 导航、不做 turn-by-turn、不显示车辆实时位置。所以地图是
// **占位矩形 + 路线示意**，只有 P / D 两个标记（M-10 §8.3：车辆位置图标不出现）。
//
// 按钮文案沿用 M-10-09 的 `Start Navigation`，但下面那句
// "Onway does not provide turn-by-turn guidance." 是对 M-10 §8.2 的回应：
// 不让用户以为这个 App 会带路。要彻底不暗示，可把按钮改成
// "Open in Maps"——那是产品口径决定，见交付说明。
//
// ── 四态 ───────────────────────────────────────────────────────────────
//
//   加载     `.loading`  骨架占位（地图块 + 两行条）。不用转圈：用户看得见在等什么
//   错误     `.error`    DKStateView + `Try again`；只在重试真的可能成功时给按钮
//   无数据/终态            status == .pending   → "Waiting for a carrier"
//                         status == .cancelled → "This order was cancelled"
//                         status == .delivered → 进度条满格 + 终态卡，无 Start Navigation
//   有数据   `.ready`    地图 → 当前态 + 4 步进度 → 对方 → 路线 → 底部
//
// ── 导航与返回 ──────────────────────────────────────────────────────────
//
// 进入：承运方从进行中任务（Carry Home / C8）进；寄件方从订单列表 O1 / 详情 B9 进。
//       ⚠️ 现在 B9 底部只有 "View timeline"、O1 行也没有追踪入口——入口归属待产品确认。
// 返回：DKPage 左上角返回，push 进入、不做模态；返回回来源页，保留来源页滚动位置。
// 下钻：本页不 push 任何页面。状态推进仍在 C8 推进页，本卡不画入口（见交付说明）。
//
// 按钮位置：主按钮在滚动内容末尾，与 C8 / B9 一致，不做固定底栏（DKPage 无此能力）。
// ═══════════════════════════════════════════════════════════════════════════

struct D2TrackOrderScreen: View {

    /// 谁在看这一页。决定说明文案、底部主按钮，其余版式完全相同。
    enum Viewer {
        case carrier
        case sender
    }

    /// 数据加载阶段。设计预览里由外部注入，方便逐态截图。
    enum Phase {
        case loading
        case error
        case ready
    }

    var viewer: Viewer
    /// 当前订单状态。默认取 DKData 里那笔在途订单，和 B9 详情页是同一单。
    var status: DKStatus = DKData.orders[0].status
    /// 服务端算出的 ETA。**拿不到时必须传 nil，不能传 "0 min"**（AC-M10-11）。
    var etaText: String? = DKData.duration
    var phase: Phase = .ready

    private let order = DKData.orders[0]

    // MARK: - 骨架

    var body: some View {
        DKPage(title: "Track Order", subtitle: "\(order.id) · \(order.cargo)", showsBack: true) {
            switch phase {
            case .loading:
                loadingState
            case .error:
                errorState
            case .ready:
                if status == .pending || status == .cancelled {
                    unavailableState
                } else {
                    readyState
                }
            }
        }
    }

    // MARK: - 有数据

    @ViewBuilder
    private var readyState: some View {
        mapCard
        statusCard
        counterpartCard
        routeCard
        footer
    }

    /// 只读地图。占位矩形 + 一条折线示意，**不是**真实路网、不接 MapKit。
    private var mapCard: some View {
        DKCard {
            HStack(spacing: DK.Space.xs) {
                Image(systemName: DKIcon.Field.route)
                    .font(.system(size: DK.Space.sm, weight: DKIcon.weightSmall))
                Text(mapCaption)
                    .font(DK.Font2.meta)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)

            MapTile()
        }
    }

    /// 当前态一句话 + 4 步进度条。两者放同一张卡：它们是同一件事的「现在」与「到哪了」。
    private var statusCard: some View {
        DKCard {
            HStack(spacing: DK.Space.sm) {
                Image(systemName: DKIcon.status(status))
                    .font(.system(size: DK.Space.xl, weight: DKIcon.weightLarge))
                    .foregroundStyle(DKIcon.statusTint(status))

                VStack(alignment: .leading, spacing: DK.Space.xxs) {
                    Text(headline)
                        .font(DK.Font2.title)
                    Text(detail)
                        .font(DK.Font2.sub)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            ProgressStrip(current: currentIndex, steps: trackingAxis)
                .padding(.top, DK.Space.xxs)
        }
    }

    /// 对方是谁。承运方看到寄件方，寄件方看到承运方 + 车牌车型（M-10-11）。
    private var counterpartCard: some View {
        DKCard {
            switch viewer {
            case .carrier:
                DKRow(icon: DKIcon.Nav.me,
                      title: "Nadia Azman",
                      subtitle: "Sender",
                      value: "Call",
                      chevron: true)
            case .sender:
                DKRow(icon: DKIcon.Nav.carry,
                      title: "Arif Rahman",
                      subtitle: "WQK 8184 · Cold Van",
                      value: "Call",
                      chevron: true)
            }
        }
    }

    private var routeCard: some View {
        DKCard {
            DKKeyValue(label: "Pick up", value: DKData.pickupName, icon: DKIcon.Field.pickup)
            DKKeyValue(label: "Drop-off", value: DKData.dropName, icon: DKIcon.Field.dropoff)
            DKKeyValue(label: "Distance", value: DKData.distance, icon: DKIcon.Field.distance)
        }
    }

    // MARK: - 底部

    @ViewBuilder
    private var footer: some View {
        if status == .delivered {
            DKCard {
                DKStateView(icon: DKIcon.status(.delivered),
                            title: "Delivered",
                            message: "Handed over at the drop-off point.",
                            tint: DK.Color2.success)
            }
        } else {
            switch viewer {
            case .carrier:
                DKPrimaryButton(title: "Start Navigation",
                                icon: DKIcon.Field.route,
                                style: .filled)
                note("Opens your maps app. Onway does not provide turn-by-turn guidance.",
                     icon: DKIcon.Field.info)
            case .sender:
                // 寄件方不导航：这里**不出现** Start Navigation，也不留空位。
                note("Only the carrier can update the status.", icon: DKIcon.Field.lock)
            }
        }
    }

    private func note(_ text: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: DK.Space.xxs) {
            Image(systemName: icon)
                .font(.system(size: DK.Space.sm, weight: DKIcon.weightSmall))
            Text(text)
                .font(DK.Font2.meta)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.tertiary)
        .padding(.horizontal, DK.Space.xxs)
    }

    // MARK: - 非正常态

    /// 加载：骨架，不转圈。形状照 StateGallery 的 Loading 段，而且**照应真实版式**：
    /// 地图块 / 当前态块 / 对方块三张，用户能看出「等的是什么」，不是一个转圈。
    @ViewBuilder
    private var loadingState: some View {
        DKCard {
            RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous)
                .fill(DK.Color2.tileFill)
                .frame(height: MapMetrics.height)
        }
        .accessibilityElement()
        .accessibilityLabel("Loading map")

        DKCard {
            HStack(spacing: DK.Space.sm) {
                skeletonTile
                VStack(alignment: .leading, spacing: DK.Space.xs) {
                    skeletonBar(width: DK.Space.xxl * 3)
                    skeletonBar(width: DK.Space.xxl * 2)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading status")

        DKCard {
            HStack(spacing: DK.Space.sm) {
                skeletonTile
                skeletonBar(width: DK.Space.xxl * 2)
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading carrier details")
    }

    private var skeletonTile: some View {
        RoundedRectangle(cornerRadius: DK.Radius.tile, style: .continuous)
            .fill(DK.Color2.tileFill)
            .frame(width: DK.Space.xl, height: DK.Space.xl)
    }

    private func skeletonBar(width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: DK.Radius.tile, style: .continuous)
            .fill(DK.Color2.tileFill)
            .frame(width: width, height: DK.Space.xs)
    }

    /// 错误：一句为什么 + 一个真的能重试的按钮。
    private var errorState: some View {
        DKCard {
            // 图标用字面量而不是 DKIcon：DKIcon 里没有「错误」这一项，
            // 借 Field.fragile（易碎）会把语义带歪。StateGallery 的 Error 段
            // 用的也是同一个字面量，两处一致。
            DKStateView(icon: "exclamationmark.triangle",
                        title: "Could not load this order",
                        message: "The connection dropped. Your order is safe.",
                        actionTitle: "Try again",
                        tint: DK.Color2.danger)
        }
    }

    /// 无数据 / 终态：PENDING 还没人接、CANCELLED 已经关闭，两种都不是「错误」。
    @ViewBuilder
    private var unavailableState: some View {
        DKCard {
            if status == .cancelled {
                DKStateView(icon: DKIcon.status(.cancelled),
                            title: "This order was cancelled",
                            message: "Tracking has stopped. The order is closed.",
                            tint: DK.Color2.danger)
            } else {
                DKStateView(icon: DKIcon.status(.pending),
                            title: "Waiting for a carrier",
                            message: "Tracking starts as soon as a carrier accepts your order.")
            }
        }
        routeCard
    }

    // MARK: - 4 步里程碑

    /// 追踪轴的 4 个里程碑。**从 DKStatus 派生，不手抄文案**——C8 的状态卡、
    /// 本页进度条、将来任何引用它的地方都读同一个 label。
    private static let axis: [DKStatus] = [.accepted, .pickedUp, .inTransit, .delivered]

    private var trackingAxis: [DKStatus] { Self.axis }

    /// 已走到第几步。未知状态归零，宁可显示「还没开始」也不显示错的进度。
    private var currentIndex: Int {
        Self.axis.firstIndex(of: status) ?? 0
    }

    // MARK: - 文案

    /// 当前态一句话。寄件方在 ACCEPTED 必须是 `Carrier is heading to pickup`（M-10-10）。
    private var headline: String {
        switch (viewer, status) {
        case (.carrier, .accepted):  "Heading to pickup"
        case (.carrier, .pickedUp):  "Goods loaded"
        case (.carrier, .inTransit): "Heading to drop-off"
        case (.carrier, .delivered): "Delivered"

        case (.sender, .accepted):   "Carrier is heading to pickup"
        case (.sender, .pickedUp):   "Carrier has picked up your parcel"
        case (.sender, .inTransit):  "Your parcel is on the way"
        case (.sender, .delivered):  "Delivered"

        default: viewer == .carrier ? "Tracking this job" : "Tracking your parcel"
        }
    }

    /// 一句话说明「所以我现在该做什么」。承运方给动作，寄件方给预期。
    private var detail: String {
        switch (viewer, status) {
        case (.carrier, .accepted):
            "Navigate to \(DKData.pickupName) and collect the parcel."
        case (.carrier, .pickedUp):
            "Photos checked. Depart to the drop-off point when ready."
        case (.carrier, .inTransit):
            "Deliver to \(DKData.dropName)."
        case (.carrier, .delivered):
            "This job is complete."

        case (.sender, .accepted):
            "Roadside pickup. Keep your phone available and prepare the goods at the loading bay."
        case (.sender, .pickedUp):
            "The parcel is with the carrier. Updates appear as it moves."
        case (.sender, .inTransit):
            "Heading to \(DKData.dropName)."
        case (.sender, .delivered):
            "Handed over at the drop-off point."

        default:
            ""
        }
    }

    /// 地图胶囊。ETA 缺失时只留距离——绝不渲染 `0 min`（AC-M10-11）。
    private var mapCaption: String {
        guard let eta = etaText else {
            return viewer == .carrier
                ? "Navigate to pickup · \(DKData.distance)"
                : "\(DKData.distance) away"
        }
        return viewer == .carrier
            ? "Navigate to pickup · \(DKData.distance) / \(eta)"
            : "\(eta) to pickup · \(DKData.distance) away"
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// 只读地图占位
// ═══════════════════════════════════════════════════════════════════════════
//
// 设计预览里地图只是**版式**：一块有质感的底 + 一条折线 + P / D 两个标记。
// 不接 MapKit：设计稿要能在模拟器里秒开，而且真实地图会把评审注意力引到
// 地图形状上，而不是「信息放得对不对」。
//
// 折线是装饰，不代表真实路网；两点之间的关系（左上到右下）才是要传达的。

private enum MapMetrics {
    /// 地图块高度。用 token 相乘，避免出现「160 这个数哪来的」。
    static let height: CGFloat = DK.Space.xxl * 4
    /// P / D 标记直径。
    static let pin: CGFloat = DK.Space.lg
    /// 折线与描边粗细。
    static let lineWidth: CGFloat = DK.Space.xxs / 2
    /// 虚线节奏：8 实 / 4 空。
    static let dash: [CGFloat] = [DK.Space.xs, DK.Space.xxs]
    /// 折线的起终点与两个折点，存的是**比例**不是像素：地图块宽度随屏幕变，
    /// 写死坐标会让折线在大屏上挤在左边。
    static let start: CGPoint = CGPoint(x: 0.16, y: 0.78)
    static let bendOne: CGPoint = CGPoint(x: 0.34, y: 0.44)
    static let bendTwo: CGPoint = CGPoint(x: 0.62, y: 0.56)
    static let end: CGPoint = CGPoint(x: 0.84, y: 0.22)
}

private struct MapTile: View {
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let start = point(MapMetrics.start, in: width, height)
            let end = point(MapMetrics.end, in: width, height)

            ZStack {
                RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous)
                    .fill(DK.Color2.tileFill)

                Path { path in
                    path.move(to: start)
                    path.addLine(to: point(MapMetrics.bendOne, in: width, height))
                    path.addLine(to: point(MapMetrics.bendTwo, in: width, height))
                    path.addLine(to: end)
                }
                .stroke(DK.Color2.accent.opacity(0.55),
                        style: StrokeStyle(lineWidth: MapMetrics.lineWidth,
                                           lineCap: .round,
                                           lineJoin: .round,
                                           dash: MapMetrics.dash))

                pin("P").position(start)
                pin("D").position(end)
            }
        }
        .frame(height: MapMetrics.height)
        .accessibilityElement()
        .accessibilityLabel("Map. Pickup and drop-off points only. No live vehicle position.")
    }

    /// 比例 → 实际坐标。
    private func point(_ ratio: CGPoint, in width: CGFloat, _ height: CGFloat) -> CGPoint {
        CGPoint(x: width * ratio.x, y: height * ratio.y)
    }

    private func pin(_ letter: String) -> some View {
        Text(letter)
            .font(DK.Font2.tag)
            .foregroundStyle(DK.Color2.accent)
            .frame(width: MapMetrics.pin, height: MapMetrics.pin)
            .background(DK.Color2.surface, in: Circle())
            .overlay {
                Circle().strokeBorder(DK.Color2.hairline, lineWidth: MapMetrics.lineWidth)
            }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// 4 步进度条
// ═══════════════════════════════════════════════════════════════════════════
//
// 画法照 B9 的点线（圆点 + 连接段），但改了三件事，每件都是截图暴露出来的：
//
//   1. **连接段不能当并列子视图**。B9 里连接段和步骤列都是弹性的，两者一起
//      分宽度，列宽被吞到 60pt 上下，标签只能截断成 "Accep…"；而且线段与圆点
//      之间会留出空档，看着像没接上。现在只留 4 个等宽步骤列，整条轨道按列宽
//      算坐标铺在底层（见 `track`），线段精确落在各圆心的连线上。
//   2. **三种状态用形状区分，不只靠颜色**（DKTheme 的规矩：颜色不承担区分
//      职责，色盲用户也要分得出）：已完成是实心点、当前是实心点外加一圈淡色
//      光环、未到是空心圈。只靠「点的大小差 4pt」在真机上分不出来。
//   3. **标签用 DK.Font2.tag 并在必要时缩一点**，不是 B9 的 9pt 硬编码：
//      写死字号会断开 Dynamic Type，用户在设置里放大字号后这一行不变，
//      是无障碍硬伤。缩放下限 0.8 只为防截断，不用于常态。

private enum TrackBar {
    /// 节点占位高度（含当前步的光环）。
    static let node: CGFloat = DK.Space.md
    /// 圆点直径。
    static let dot: CGFloat = DK.Space.xs
    /// 描边与连接段粗细。
    static let lineWidth: CGFloat = DK.Space.xxs / 2
    /// 标签在极端字号下最多缩到原来的多少。
    static let minScale: CGFloat = 0.8
}

private struct ProgressStrip: View {
    let current: Int
    let steps: [DKStatus]

    /// 收进合法范围的当前步。轨道按这个值算坐标，越界会把线画到容器外面去。
    private var safeCurrent: Int {
        min(max(current, 0), max(steps.count - 1, 0))
    }

    /// 无障碍朗读用。
    private var progressText: String {
        let name = steps.indices.contains(safeCurrent) ? steps[safeCurrent].label : ""
        return "\(safeCurrent + 1) of \(steps.count): \(name)"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { stepIndex, step in
                VStack(spacing: DK.Space.xxs) {
                    node(stepIndex)

                    Text(step.label)
                        .font(DK.Font2.tag)
                        .foregroundStyle(stepIndex <= safeCurrent ? Color.primary : Color.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(TrackBar.minScale)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .background(alignment: .top) { track }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue(progressText)
    }

    /// 整条轨道。**不能**把连接段当成并列子视图塞进 HStack——那样它会占走列宽，
    /// 标签被挤到截断，而且线段与圆点之间会留出空档。轨道要精确落在各圆点的
    /// 圆心连线上，所以按列宽算坐标铺在底层。
    private var track: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let column = width / CGFloat(max(steps.count, 1))
            let y = TrackBar.node / 2

            ZStack {
                // 全程：淡色，表示还没走到
                Path { path in
                    path.move(to: CGPoint(x: column / 2, y: y))
                    path.addLine(to: CGPoint(x: width - column / 2, y: y))
                }
                .stroke(DK.Color2.hairline, lineWidth: TrackBar.lineWidth)

                // 已走过的那一段：实色，从第一步圆心画到当前步圆心
                if safeCurrent > 0 {
                    Path { path in
                        path.move(to: CGPoint(x: column / 2, y: y))
                        path.addLine(to: CGPoint(x: column * (CGFloat(safeCurrent) + 0.5), y: y))
                    }
                    .stroke(DK.Color2.accent, lineWidth: TrackBar.lineWidth)
                }
            }
        }
    }

    /// 单个节点：已走过 = 实心；当前 = 实心 + 淡光环；未到 = 空心。
    @ViewBuilder
    private func node(_ stepIndex: Int) -> some View {
        ZStack {
            if stepIndex == safeCurrent {
                Circle()
                    .strokeBorder(DK.Color2.accent.opacity(0.3), lineWidth: TrackBar.lineWidth)
                    .frame(width: TrackBar.node, height: TrackBar.node)
            }

            if stepIndex <= safeCurrent {
                Circle()
                    .fill(DK.Color2.accent)
                    .frame(width: TrackBar.dot, height: TrackBar.dot)
            } else {
                Circle()
                    .strokeBorder(DK.Color2.hairline, lineWidth: TrackBar.lineWidth)
                    .frame(width: TrackBar.dot, height: TrackBar.dot)
            }
        }
        .frame(height: TrackBar.node)
    }
}
