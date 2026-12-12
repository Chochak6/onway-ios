import SwiftUI

// ═══════════════════════════════════════════════════════════════════════════
// D2 Track Order —— 订单追踪页（M-10-08 / M-10-09 / M-10-10）
// ═══════════════════════════════════════════════════════════════════════════
//
// 这页解决什么：货在路上时，承运方要知道「往哪开」，寄件方要知道「货到哪」。
// 两层信息：
//   · 现在到哪了  —— 只读地图 + 当前态一句话 + 4 步里程碑
//   · 我是谁      —— 承运方是**操作者**（「我做到哪」，给按钮），
//                    寄件方是**观察者**（「货到哪」，只读）
//
// ── 一个组件，一个角色参数（团队规则）────────────────────────────────────
//
// 同一版式、同一信息层次、只有文案与主动作按角色分叉 → 一个组件 + 角色参数，
// 不拆两个文件。两个文件迟早会漂：改了一边忘另一边，评审时无法判断哪边对。
//
// 更关键的是**分叉不许散在 body 里**。上一版把角色分支写散在
// `mapCaption` / `headline` / `detail` / `footer` 四处，结果 `mapCaption`
// 只分了角色、漏了状态，承运方在途时同一屏出现：
//
//     标题  Heading to drop-off（该去卸货点）
//     胶囊  Navigate to pickup（却让它导航去取件点）
//
// 现在所有按 (角色 × 状态) 分叉的文案与动作都收在 `copy` 一处，
// 而且是**穷举 switch、没有 default** —— 以后新增一个状态却忘了给文案，
// 编译就报错，不会等到截图才发现。
//
// ── 里程碑词表：独立常量，不从 DKStatus.label 派生 ────────────────────────
//
// 承运方  Accepted · Pickup · Loaded     · Drop-off
// 寄件方  Accepted · Pickup · In transit · Drop-off
//
// 两侧**只差第 3 格**：那是两种语义唯一分岔的地方（装货完成 vs 已在路上）。
// 第 2、4 格是**地点**（Pickup / Drop-off），不是角色视角，两侧必须同词。
//
// 为什么不再用 `DKStatus.label` 当事实源：那个字符串是「当前状态名」
// （Accepted / Picked up / In transit / Delivered），不是「里程碑名」。
// 让同一串字符干两件事，必在其中一处说谎 —— 上一版就撞了：第 4 格写
// `Delivered`，而同一张卡的路线行写 `Drop-off`、地图 pin 写 `D`，
// 同一屏出现两套词。
//
// 与 `DKStatus.label` 的口径差别有 **3 处**（不是 1 处）：
//   第 2 格 `Picked up` → `Pickup`
//   第 3 格 `In transit` → 承运方 `Loaded`（寄件方仍 `In transit`）
//   第 4 格 `Delivered` → `Drop-off`
// 改动面仍只有 `Self.milestones` 一处常量。状态的**显示名**还是走
// `DKStatus.label`（大字标题用），两套词各管各的，不互相冒充。
//
// ── `PICKED_UP` 那句标题：取件口径，不是「装货完毕」─────────────────────
//
// 里程碑第 2 格是 `Pickup`，`PICKED_UP` 让光标停在第 2 格。所以这一格的标题
// 必须说**取件**的口径，否则同一张卡会出现两个互相矛盾的进度断言：
//
//     标题 `Goods loaded`（说装货完了）
//     光标 `Pickup`、`Loaded` 还空心（说装货没开始）
//
// 现在标题是 `Parcel collected`。依据：
//   · `DESIGN-BRIEF.md` 状态表：`PICKED_UP` = 已取件
//   · `SCREENS.md:526`：`PICKED_UP → Mark as in transit`，
//     即此刻货已到手、还没上路 —— 正是「已取件、待出发」
// 反过来说，`Goods loaded` 是 `SCREENS.md §4.15(f)` 点名要收敛掉的
// **旧五步词**（Accepted / Arrived at pickup / **Goods loaded** / Departed /
// Delivered），不能在四格模型里复活。
//
// 另一条路（把 `PICKED_UP` 的 index 改成 2，让光标落在 `Loaded`）已经否决：
// 那样 `pickedUp` 与 `inTransit` 两状态进度条**完全相同**，用户看不出推进；
// 且寄件方 `In transit` 会在「车还停在取件点」时提前点亮。
// 一句话：标题迁就光标，不是光标迁就标题。
//
// 顺带纠正上一版文件头里的错误依据：**C8 履约页没有里程碑条**（那里只有
// 状态大字 + 单个「下一步」按钮），所以「与 C8 的 4 个里程碑对齐」这个
// 说法本身不成立。B9 订单详情那 4 个点是 `Published / Accepted / Picked up /
// Delivered`，属**接单前**的订单轴，追踪页只在 `ACCEPTED` 之后存在
// （M-10 §5.5：PENDING 不在推进轴上），也不适用。
// 追踪页的里程碑口径只认 M-10 §5.4 / AC-M10-9 / AC-M10-10。
//
// ── 本期边界：不内嵌导航 ─────────────────────────────────────────────────
//
// 主按钮叫 **`Open in Maps`**，不是 `Start Navigation`。理由有两条：
//   1. M-10 §8.2 自己裁定「改为在外部地图中打开，不承诺导航」，改名才是落地；
//   2. `Start Navigation` 这个名字本身在暗示 turn-by-turn，而用来缓解的
//      那句小字落在折线以下 —— 首屏读不到的小字纠正不了按钮名。
// 所以：按钮名说真话，小字只做补充（`Your maps app handles the route.`）。
//
// 不接 MapKit、不做 turn-by-turn、不显示车辆实时位置：地图是**占位矩形 +
// 路线示意**，只有 P / D 两个标记（M-10 §8.3、AC-M10-13）。
//
// ── 四态 ───────────────────────────────────────────────────────────────
//
//   加载     `.loading`  骨架占位（地图块 / 当前态块 / 对方块三张），不转圈
//   错误     `.error`    DKStateView + `Try again`
//   无数据/终态            pending   → "Waiting for a carrier"
//                         cancelled → "This order was cancelled"
//                         delivered → 里程碑满格，底部留空（无可做的事）
//   有数据   `.ready`    地图 → 当前态 + 4 步里程碑 → 对方 → 路线 → 底部
//
// ── 导航与返回 ──────────────────────────────────────────────────────────
//
// 进入：承运方从进行中任务（Carry Home / C8）进；寄件方从订单列表 O1 / 详情 B9 进。
//       ⚠️ 现在 B9 底部只有 "View timeline"、O1 行也没有追踪入口 —— 入口归属
//       不在本卡范围，需另开卡，否则这页进不去。
// 返回：DKPage 左上角返回，push 进入、不做模态。
// 下钻：本页不 push 任何页面。状态推进仍在 C8 推进页，本卡不画入口。
//
// 按钮位置：主按钮在滚动内容末尾，与 C8 / B9 一致，不做固定底栏。
// ═══════════════════════════════════════════════════════════════════════════

struct D2TrackOrderScreen: View {

    /// 谁在看这一页。承运方 = 操作者，寄件方 = 观察者。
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

    /// 只读地图。上方的胶囊说「这段路往哪个方向」，随状态走。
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

    /// 当前态一句话 + 4 步里程碑。放同一张卡：它们是同一件事的「现在」与「到哪了」。
    private var statusCard: some View {
        DKCard {
            HStack(spacing: DK.Space.sm) {
                Image(systemName: DKIcon.status(status))
                    .font(.system(size: DK.Space.xl, weight: DKIcon.weightLarge))
                    .foregroundStyle(DKIcon.statusTint(status))

                VStack(alignment: .leading, spacing: DK.Space.xxs) {
                    Text(copy.headline)
                        .font(DK.Font2.title)
                    Text(copy.detail)
                        .font(DK.Font2.sub)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            ProgressStrip(current: currentIndex, labels: milestoneLabels)
                .padding(.top, DK.Space.xxs)
        }
    }

    /// 对方是谁。承运方看到寄件方，寄件方看到承运方 + 车牌车型（M-10-11）。
    private var counterpartCard: some View {
        let party = counterpart
        return DKCard {
            DKRow(icon: party.icon,
                  title: party.name,
                  subtitle: party.subtitle,
                  value: "Call",
                  chevron: true)
        }
    }

    /// 对方卡的三行数据。角色分叉收在这一处，body 里不出现 `if viewer`。
    struct Counterpart {
        let icon: String
        let name: String
        let subtitle: String
    }

    private var counterpart: Counterpart {
        switch viewer {
        case .carrier:
            Counterpart(icon: DKIcon.Nav.me, name: "Nadia Azman", subtitle: "Sender")
        case .sender:
            Counterpart(icon: DKIcon.Nav.carry, name: "Arif Rahman",
                        subtitle: "WQK 8184 · Cold Van")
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

    /// 底部只有两种形态：主按钮 + 一行说明，或者终态什么都不放。
    ///
    /// 终态**不另放一张「Delivered」卡**：状态卡上已经有同样的图标、同样的
    /// 一句话、同样满格的里程碑条，再来一张就是把同一句话在一屏里说两遍。
    /// 没有「下一步」可点的时候，底部保持安静比补一张卡更准确。
    @ViewBuilder
    private var footer: some View {
        if status != .delivered {
            if let action = copy.primaryAction {
                DKPrimaryButton(title: action, icon: DKIcon.Field.route, style: .filled)
            }
            if !copy.footer.isEmpty {
                note(copy.footer, icon: copy.footerIcon)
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
    /// 地图块 / 当前态块 / 对方块三张，用户能看出「等的是什么」。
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
        .accessibilityLabel("Loading counterpart details")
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
                            title: copy.headline,
                            message: "Tracking has stopped. The order is closed.",
                            tint: DK.Color2.danger)
            } else {
                DKStateView(icon: DKIcon.status(.pending),
                            title: copy.headline,
                            message: "Tracking starts as soon as a carrier accepts your order.")
            }
        }
        routeCard
    }

    // MARK: - 里程碑

    /// 里程碑：每条带两个角色标签。两侧**只差第 3 格**，第 2、4 格是地点、必须同词。
    /// 权威出处：M-10 §5.4 / AC-M10-9 / AC-M10-10。
    struct Milestone {
        let carrier: String
        let sender: String

        func label(for viewer: Viewer) -> String {
            switch viewer {
            case .carrier: carrier
            case .sender:  sender
            }
        }
    }

    private static let milestones: [Milestone] = [
        Milestone(carrier: "Accepted", sender: "Accepted"),
        Milestone(carrier: "Pickup",   sender: "Pickup"),
        Milestone(carrier: "Loaded",   sender: "In transit"),
        Milestone(carrier: "Drop-off", sender: "Drop-off"),
    ]

    private var milestoneLabels: [String] {
        Self.milestones.map { $0.label(for: viewer) }
    }

    /// 已走到第几格。穷举 switch（无 default）：新增状态必须在这里表态。
    ///
    /// `pickedUp = 1`（光标落在 `Pickup`）是刻意的：此刻货刚到手、还没上路，
    /// 所以标题写 `Parcel collected` 而不是装货口径。改这个数字就必须同步改标题，
    /// 否则同一张卡会出现「标题说装货完了、光标说装货没开始」。
    private var currentIndex: Int {
        switch status {
        case .accepted:  0
        case .pickedUp:  1
        case .inTransit: 2
        case .delivered: 3
        // 下面两个不会渲染里程碑条（走 unavailableState），给安全值
        case .pending, .cancelled: 0
        }
    }

    // MARK: - 按 (角色 × 状态) 分叉的文案与动作 —— 全页唯一一处

    /// 地图胶囊指向哪一段路。`nil` = 不承诺方向（已送达），只留距离。
    enum MapLeg {
        case pickup
        case dropOff

        var name: String {
            switch self {
            case .pickup:  "pickup"
            case .dropOff: "drop-off"
            }
        }
    }

    struct PageCopy {
        let headline: String
        var detail: String = ""
        /// 地图胶囊的导航短语指向；nil = 只显示距离。
        var mapLeg: MapLeg?
        /// 主按钮标题；nil = 本视角/本状态没有主按钮。
        var primaryAction: String?
        var footer: String = ""
        var footerIcon: String = DKIcon.Field.info
    }

    /// **穷举 switch（没有 default）**。少写一格编译就报错 —— 这是上一版
    /// 「胶囊漏了状态维度」那类缺陷唯一能靠机器防住的做法。
    private var copy: PageCopy {
        switch (viewer, status) {
        // ── 承运方：操作者，语言是「我做到哪」，有主按钮 ──
        case (.carrier, .accepted):
            PageCopy(headline: "Heading to pickup",
                     detail: "Navigate to \(DKData.pickupName) and collect the parcel.",
                     mapLeg: .pickup,
                     primaryAction: "Open in Maps",
                     footer: "Your maps app handles the route.")
        case (.carrier, .pickedUp):
            PageCopy(headline: "Parcel collected",
                     detail: "Photos checked. Depart to the drop-off point when ready.",
                     mapLeg: .dropOff,
                     primaryAction: "Open in Maps",
                     footer: "Your maps app handles the route.")
        case (.carrier, .inTransit):
            PageCopy(headline: "Heading to drop-off",
                     detail: "Deliver to \(DKData.dropName).",
                     mapLeg: .dropOff,
                     primaryAction: "Open in Maps",
                     footer: "Your maps app handles the route.")
        case (.carrier, .delivered):
            PageCopy(headline: "Delivered",
                     detail: "This job is complete.")
        case (.carrier, .pending):
            PageCopy(headline: "Waiting for a carrier")
        case (.carrier, .cancelled):
            PageCopy(headline: "Order cancelled")

        // ── 寄件方：观察者，语言是「货到哪」，没有主按钮 ──
        case (.sender, .accepted):
            PageCopy(headline: "Carrier is heading to pickup",
                     detail: "Roadside pickup. Keep your phone available and prepare the goods at the loading bay.",
                     mapLeg: .pickup,
                     footer: "Only the carrier can update the status.",
                     footerIcon: DKIcon.Field.lock)
        case (.sender, .pickedUp):
            PageCopy(headline: "Carrier has picked up your parcel",
                     detail: "The parcel is with the carrier. Updates appear as it moves.",
                     mapLeg: .dropOff,
                     footer: "Only the carrier can update the status.",
                     footerIcon: DKIcon.Field.lock)
        case (.sender, .inTransit):
            PageCopy(headline: "Your parcel is on the way",
                     detail: "Heading to \(DKData.dropName).",
                     mapLeg: .dropOff,
                     footer: "Only the carrier can update the status.",
                     footerIcon: DKIcon.Field.lock)
        case (.sender, .delivered):
            PageCopy(headline: "Delivered",
                     detail: "Handed over at the drop-off point.")
        case (.sender, .pending):
            PageCopy(headline: "Waiting for a carrier")
        case (.sender, .cancelled):
            PageCopy(headline: "This order was cancelled")
        }
    }

    /// 地图胶囊。**方向**由 `copy.mapLeg`（角色 × 状态）给，**说法**由角色给。
    private var mapCaption: String {
        viewer.mapCaption(leg: copy.mapLeg, distance: DKData.distance, eta: etaText)
    }
}

// 「同一段路，两个角色怎么说」是角色属性，挂在 Viewer 上，不散在页面里。
extension D2TrackOrderScreen.Viewer {

    /// 承运方 `Navigate to drop-off · 9.4 km / 18 min`
    /// 寄件方 `18 min to drop-off · 9.4 km away`
    ///
    /// `leg == nil` 表示已送达：不再承诺方向，只留距离。
    /// `eta == nil` 时退化为不含时间的说法，**绝不渲染 `0 min`**（AC-M10-11）。
    func mapCaption(leg: D2TrackOrderScreen.MapLeg?,
                    distance: String,
                    eta: String?) -> String {
        switch self {
        case .carrier:
            guard let leg else { return distance }
            guard let eta else { return "Navigate to \(leg.name) · \(distance)" }
            return "Navigate to \(leg.name) · \(distance) / \(eta)"

        case .sender:
            guard let leg else { return "\(distance) away" }
            guard let eta else { return "\(distance) to \(leg.name)" }
            return "\(eta) to \(leg.name) · \(distance) away"
        }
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
// 折线是装饰，不代表真实路网；两点之间的关系（左下到右上）才是要传达的。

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
// 4 步里程碑条
// ═══════════════════════════════════════════════════════════════════════════
//
// 这**不是** B9 那条点线的翻版，画法有两处必须改：
//
//   1. **连接线不能当并列子视图**。B9 里连接段和步骤列都是弹性的，两者一起
//      分宽度，列宽被吞到 60pt 上下，标签只能截断成 "Accep…"；而且线段与圆点
//      之间会留出空档，看着像没接上。这里只留 4 个等宽步骤列，整条轨道按列宽
//      算坐标铺在底层（见 `track`），线段精确落在各圆心的连线上。
//   2. **三种状态用形状区分，不只靠颜色**（DKTheme 的规矩：颜色不承担区分
//      职责，色盲用户也要分得出）：已完成是实心点、当前是实心点外加一圈淡色
//      光环、未到是空心圈。只靠「点的大小差 4pt」在真机上分不出来。
//
// 标签用 `DK.Font2.tag` 并在必要时缩一点，不写死 9pt：写死字号会断开
// Dynamic Type，用户放大字号后这一行不变，是无障碍硬伤。
//
// 组件只吃 `labels: [String]`，不认识 DKStatus —— 里程碑词由页面给，
// 这样「状态名」与「里程碑名」两套词不会在组件里混成一个。

private enum TrackBar {
    /// 节点占位高度（含当前步的光环）。
    static let node: CGFloat = DK.Space.md
    /// 圆点直径。
    static let dot: CGFloat = DK.Space.xs
    /// 描边与连接线粗细。
    static let lineWidth: CGFloat = DK.Space.xxs / 2
    /// 标签在极端字号下最多缩到原来的多少。
    static let minScale: CGFloat = 0.8
}

private struct ProgressStrip: View {
    let current: Int
    let labels: [String]

    /// 收进合法范围的当前步。轨道按这个值算坐标，越界会把线画到容器外面去。
    private var safeCurrent: Int {
        min(max(current, 0), max(labels.count - 1, 0))
    }

    /// 无障碍朗读用。
    private var progressText: String {
        let name = labels.indices.contains(safeCurrent) ? labels[safeCurrent] : ""
        return "\(safeCurrent + 1) of \(labels.count): \(name)"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(labels.enumerated()), id: \.offset) { stepIndex, label in
                VStack(spacing: DK.Space.xxs) {
                    node(stepIndex)

                    Text(label)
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
            let column = width / CGFloat(max(labels.count, 1))
            let y = TrackBar.node / 2

            ZStack {
                // 全程：淡色，表示还没走到
                Path { path in
                    path.move(to: CGPoint(x: column / 2, y: y))
                    path.addLine(to: CGPoint(x: width - column / 2, y: y))
                }
                .stroke(DK.Color2.hairline, lineWidth: TrackBar.lineWidth)

                // 已走过的那一段：实色，从第一格圆心画到当前格圆心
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
