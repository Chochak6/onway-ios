import Foundation

/// 本 Tab 内可压栈的页面。
enum HomeRoute: Hashable {
    /// `/send/parcel` —— B1 包裹信息（T163）
    case sendParcel
    /// `/send/time` —— B3 取件时间
    case sendTime
    /// `/send/review` —— B4 核对与提交
    case sendReview
    /// `/carry/order/capacity` —— Carrier 三步 ① 运力（Step 1 of 3，T832）
    case carryOrderCapacity
    /// `/carry/order/time` —— Carrier 4 步 ② 时间（Step 2 of 4，T832/T865）
    case carryOrderTime
    /// `/carry/order/contact` —— Carrier 4 步 ③ 联系信息（Step 3 of 4，T865）
    case carryOrderContact
    /// `/carry/order/review` —— Carrier 4 步 ④ 核对与发布（Step 4 of 4，T832/T865）
    case carryOrderReview
    /// `/carry/jobs` —— C4 可接任务列表（T585 接线）
    case carryAvailable
    /// `/carry/task/<请求号>` —— 16 任务详情（T347）
    case carryTaskDetail(String)
    /// `/carry/progress/<单号>` —— 送达确认 / 订单推进（T347）
    case carryOrderProgress(String)
    /// `/orders/<单号>` —— B9 订单详情（T345）
    case orderDetail(String)
    /// `/orders/<单号>/timeline` —— B11 状态时间线（T345）
    case orderTimeline(String)

    /// `/send/matches` —— B5 匹配候选列表（M-08-07/08）
    case matches
    /// `/send/matches/<carrierId>` —— B6 候选人详情（M-08 的展开视图）
    case candidateDetail(carrierId: String)
    /// `/orders/<单号>/matches` —— 从订单详情进的匹配列表（T424 订单链）。
    case orderMatches(orderId: String)
    /// 全部订单（T382）—— 首页「In progress · See all」的落点。
    case allOrders
    /// 历史（T480 页，T516 接线；运行验收证据见 PR 正文四张真机截图）—— 首页快捷行「历史」的落点（只看已完成订单）。
    case history
    /// `/orders/<单号>/edit/parcel` —— 编辑寄件单 B1（T425）。
    case editParcel(orderId: String)
    /// 已保存路线（T479）—— 首页快捷行「已保存路线」的落点。
    case savedRoutes
    /// `/orders/<单号>/edit/place` —— 编辑寄件单 B2（T425）
    case editPlace(orderId: String)
    /// `/orders/<单号>/edit/time` —— 编辑寄件单 B3（T425）
    case editTime(orderId: String)
    /// `/orders/<单号>/edit/review` —— 编辑寄件单 B4（T425，Save changes）
    case editReview(orderId: String)
}
