// OnwayUI —— 首页路由表：本 Tab 内可压栈的页面
//
// 来源：自 `HomeView.swift` 抽出（T355）。抽出前它定义在 HomeView 内部，
// 每加一个页面都要改 HomeView.swift —— 那是所有人挤一个文件、互相挡 claim
// 的根源。抽到独立文件后：加页面的卡只改本文件（小文件、冲突面小），
// 改视图装配的卡只改 HomeView.swift，两者可以并行。
//
// 本文件只有类型定义，没有任何渲染逻辑：搬移不改变任何视觉路径，
// 因此快照基线应 0 改动（基线变了说明动错了地方）。

import Foundation

/// 本 Tab 内可压栈的页面。
///
/// 用 enum 而不是字符串：新增一个页面时 `destination(for:)` 的 switch
/// 会编译报错，逼着人把目标页补上。字符串路由漏一个只会静默什么都不发生。
///
/// ⚠ `carryRoute` 保留是有意的：首页承运段的 `Edit`（路线摘要卡右上，
///   修改现有 C1 路线）通过它进入 C1。T337 撤掉 Carry 独立 Tab 后，
///   首页承运段是 app 内进入 C1 的入口，
///   删掉这个 case 就等于关掉「修改路线」这条路。
enum HomeRoute: Hashable {
    /// `/send/parcel` —— B1 包裹信息（T163）
    ///
    /// T733 · Sender v3：新建寄件链的起终点/联系人/服务方式都在首页 Send 段地址卡，
    /// 旧 `.sendPlace`（B2 取件地与送达地）已从新建链移除；B1 的 Next 直接进 `.sendTime`。
    /// 编辑链的 `.editPlace` 仍保留（`SendPlaceView` 继续承载编辑页）。
    case sendParcel
    /// `/send/time` —— B3 取件时间
    case sendTime
    /// `/send/review` —— B4 核对与提交
    case sendReview
    /// `/carry/route/places` —— C1 路线起终点与出行时间（T164）
    ///
    /// 带草稿（T456）：从首页路线行进入时回填现有路线，从「发布路线」进入时为空。
    /// 草稿放进路由而**不放进 @State**：destination 与状态写在同一次更新里求值时，
    /// `@State` 的写入对 destination 不可见（T425 在同一栈上实测过），
    /// 路由关联值是求值入参本身，没有这个时序问题。
    case carryRoute(CarryRouteDraft?)
    /// `/carry/route/capacity` —— 承运① 运力（车类/型号/容量只读）
    case carryCapacity
    /// `/carry/route/cancarriage` —— 承运② 可带什么（可选，T658 五步化拆出）
    ///
    /// 不带参数：草稿经 HomeView 的 `carryCapacity` @State 透传（与
    /// `.carryCapacity` 同源一份），不新建第二份草稿类。
    case carryCanCarry
    /// `/carry/route/time` —— 承运③ 时间（T481，调 T478 TimeModeContent）
    ///
    /// 带草稿（T481）：第 2 步地址草稿（含回填的 departure/arrival）从这里传进来，
    /// 时间页按映射回填（departure→exact、arrival→latest），提交时写回。
    case carryTime(CarryRouteDraft)
    /// `/carry/route/restrictions` —— 承运④ 复核（货物限制与发布）
    case carryRestrictions

    // ── Carrier 三步下单（T832 · Sender 同款；旧 C 链保留给其它入口）──
    /// `/carry/order/capacity` —— Carrier 三步 ① 运力（Step 1 of 3，T832）
    case carryOrderCapacity
    /// `/carry/order/time` —— Carrier 三步 ② 时间（Step 2 of 3，T832）
    case carryOrderTime
    /// `/carry/order/review` —— Carrier 三步 ③ 核对与发布（Step 3 of 3，T832）
    case carryOrderReview
    /// `/carry/jobs` —— C4 可接任务列表（T585 接线）
    ///
    /// 只存一个 case 不存参数：内容由 `HomeView` 按种子样例口径组装
    /// （后端接上时换 `fetchAvailableRequests`，路由不用改）。
    case carryAvailable
    /// `/carry/task/<请求号>` —— 16 任务详情（T347）
    ///
    /// 带请求号：详情页要按请求号取数据，不带参数就只能渲染「某一单」。
    case carryTaskDetail(String)
    /// `/carry/progress/<单号>` —— 送达确认 / 订单推进（T347）
    case carryOrderProgress(String)
    /// `/orders/<单号>` —— B9 订单详情（T345）
    ///
    /// 带单号而不是空 case：详情页要按单号取数据，
    /// 不带参数就只能渲染一份「某一单」的内容，点哪一行都一样。
    case orderDetail(String)
    /// `/orders/<单号>/timeline` —— B11 状态时间线（T345）
    case orderTimeline(String)

    // ── 匹配与候选（T346）──
    /// `/send/matches` —— B5 匹配候选列表（M-08-07/08）
    case matches
    /// `/send/matches/<carrierId>` —— B6 候选人详情（M-08 的展开视图）
    ///
    /// **带 `carrierId` 而不是 `MatchCandidate` 本身**：
    /// `path` 是 `[HomeRoute]`，元素必须 `Hashable`，而 `MatchCandidate`
    /// 只声明了 `Equatable, Sendable`（`MatchResult.swift:95`）。
    /// 给它补 `Hashable` 要动 `OnwayDomain` 的共享类型 —— 不在本卡边界，
    /// 而路由只需要一个能定位候选的键，`carrierId` 就够。
    ///
    /// 与 T345 的 `orderDetail(String)` / `orderTimeline(String)` 同一做法：
    /// 路由带 id，页面按 id 取数据。
    case candidateDetail(carrierId: String)
    /// `/orders/<单号>/matches` —— 从订单详情进的匹配列表（T424 订单链）。
    ///
    /// 带 `orderId` 而不是复用无参的 `.matches`：`.matches` 是「刚发单」那条链
    /// （摘要行取 `sendPlace` 草稿）；订单链的摘要行必须取**该单**的
    /// `pickupLabel`/`dropoffLabel`。混用会让「从另一单进匹配」显示错单的起终点。
    case orderMatches(orderId: String)
    /// 全部订单（T382）—— 首页「In progress · See all」的落点。
    ///
    /// 只存一个 case 不存参数：内容由 `OrdersListSampleData` 按分段取。
    case allOrders
    /// 历史（T480 页，T516 接线；运行验收证据见 PR 正文四张真机截图）—— 首页快捷行「历史」的落点（只看已完成订单）。
    ///
    /// 内容由 `OrdersListSampleData.orders(in: .completed)` 同口径取数，装配在
    /// `HomeView.destination(for:)`。只存 case 不存参（单段列表，无需定位键）。
    case history
    /// `/orders/<单号>/edit/parcel` —— 编辑寄件单 B1（T425）。
    ///
    /// 四个编辑 case 都带 `orderId`：与 `.orderMatches(orderId:)` 同一取舍——
    /// 复用新建链的无参 case 会让「编辑哪一单」只能靠外壳的草稿状态猜，
    /// 且 Save 退栈要知道回到哪一单的详情。页面本身仍是寄件四步，只是
    /// 草稿由详情回填、B4 走 `.edit` 模式（见 `SendReviewMode`）。
    case editParcel(orderId: String)
    /// 已保存路线（T479）—— 首页快捷行「已保存路线」的落点。
    ///
    /// 只存一个 case 不存参数：内容由 `RouteRepository.fetchMyRoutes()` 按当前账号取。
    case savedRoutes
    /// `/orders/<单号>/edit/place` —— 编辑寄件单 B2（T425）
    case editPlace(orderId: String)
    /// `/orders/<单号>/edit/time` —— 编辑寄件单 B3（T425）
    case editTime(orderId: String)
    /// `/orders/<单号>/edit/review` —— 编辑寄件单 B4（T425，Save changes）
    case editReview(orderId: String)
}
