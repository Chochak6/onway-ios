import SwiftUI

// ═══════════════════════════════════════════════════════════════════════════
// DKIcon —— 图标目录
// ═══════════════════════════════════════════════════════════════════════════
//
// 这是整套视觉的「区分引擎」。颜色被砍到 5 个色相之后，谁来告诉用户
// 「这单在哪一步」「这是什么服务」——靠图标形状。
//
// 三条硬规则：
//   1. 同一个概念在整个 App 里只用同一个图标（不许 A 页用 truck、B 页用 car）
//   2. 图标必须「形状可辨」而不是「颜色可辨」——色盲用户也得分得清
//   3. 只用 SF Symbols 里真实存在的名字（本文件全部经过 NSImage 存在性校验）

enum DKIcon {

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 线宽（T32 §9 第 3 条，由 Lead 裁定）
    // ─────────────────────────────────────────────────────────────────────
    //
    // 规则：**小尺寸用 .medium，大装饰用 .light**。
    //
    // 为什么不是全站 .regular：SF Symbols 在 12–18pt 这个区间用 .regular
    // 会偏细，Retina 上显得发灰、像没加载完。而 30pt 以上的装饰性大图标
    // 用 .medium 又太粗，失掉 iOS 26 的轻盈感。
    //
    // 所以按尺寸分两档，不留中间态——留了就会出现「这个 20 那个 22」的漂移。

    /// 行内小图标（10–20pt）
    static let weightSmall = Font.Weight.medium
    /// 装饰性大图标（30pt 以上）
    static let weightLarge = Font.Weight.light

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 六状态
    // ─────────────────────────────────────────────────────────────────────
    //
    // 选型依据：形状差异最大化，不依赖颜色。
    //
    //   PENDING     时钟       「还没发生」
    //   ACCEPTED    空心对勾   「有人接了」
    //   PICKED_UP   纸箱       「货在手上」——静止的箱子
    //   IN_TRANSIT  货车       「在路上」——用 box.truck 不用 truck.box：
    //               truck.box 是 iOS 17.0 引入，box.truck 是 iOS 16.0，
    //               语义等价，兼容更宽（T32 查系统符号库查出来的）
    //   DELIVERED   实心印章   「已交付」——实心代表终结
    //   CANCELLED   八角停止牌 「作废」——用八角是为了和 clock /
    //               checkmark.circle 的圆框拉开轮廓（三圆变两圆一八角）
    //
    // 关键改进：PICKED_UP 与 IN_TRANSIT 原来是两个琥珀色深浅，
    // 色盲用户完全分不出。现在是「箱」和「车」两个不同形状。

    static func status(_ s: DKStatus) -> String {
        switch s {
        case .pending:   "clock"
        case .accepted:  "checkmark.circle"
        case .pickedUp:  "shippingbox"
        case .inTransit: "box.truck"
        case .delivered: "checkmark.seal.fill"
        case .cancelled: "xmark.octagon"
        }
    }

    /// 状态图标的前景色。
    ///
    /// **只有三档**，不是六档：绝大多数状态是中性灰，只有「完成」和「作废」
    /// 才带色。理由见 DKTheme 顶部：颜色不承担区分职责。
    static func statusTint(_ s: DKStatus) -> Color {
        switch s {
        case .delivered:        DK.Color2.success
        case .cancelled:        .secondary
        case .pending, .accepted, .pickedUp, .inTransit: .secondary
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 五服务类型
    // ─────────────────────────────────────────────────────────────────────
    //
    // 服务类型只出现在「货物 · 服务」这一行，是小字辅助信息，
    // 所以图标要小、要弱。这里给的是可选强化版（列表卡片里用）。

    static func service(_ s: DKService) -> String {
        switch s {
        case .express:   "bolt.fill"          // 快
        case .sameDay:   "sun.max"            // 当日
        case .scheduled: "calendar"           // 预约
        case .openBid:   "tag"                // 竞价/协商
        case .priority:  "exclamationmark.2"  // 优先
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 角色与导航
    // ─────────────────────────────────────────────────────────────────────

    enum Nav {
        static let send    = "paperplane"                    // 寄件方
        static let carry   = "car"                           // 承运方
        static let orders  = "list.bullet.rectangle"         // 订单
        static let me      = "person.crop.circle"            // 我的
        static let back    = "chevron.left"
        static let forward = "chevron.right"
        static let close   = "xmark"
        static let more    = "ellipsis"
        static let filter  = "line.3.horizontal.decrease"
        static let search  = "magnifyingglass"
        static let add     = "plus"
        static let share   = "square.and.arrow.up"
        static let edit    = "pencil"
    }


    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 货物类型（B1 四格）
    // ─────────────────────────────────────────────────────────────────────
    //
    // 全部登记在这里而不是散在页面里。页面里写死的 `Image(systemName: "xxx")`
    // 没有任何检查机制：名字写错编译照样过，运行时渲染成空白。
    // 集中登记后，至少只需要在一处核对。

    enum Cargo {
        static let documents = "doc.text"
        static let parcel    = "cube.box"
        static let box       = "shippingbox"
        static let fragile   = "exclamationmark.triangle"
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 车辆类型（C2 四格）
    // ─────────────────────────────────────────────────────────────────────
    //
    // 注意：`suv` / `van` / `lorry` 都**不是**合法符号名。必须用 .side 系列。

    enum Vehicle {
        static let car   = "car.side"
        static let suv   = "suv.side"
        static let van   = "box.truck"
        static let lorry = "truck.pickup.side"
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 领域概念
    // ─────────────────────────────────────────────────────────────────────

    enum Field {
        static let parcel    = "cube.box"                    // 包裹
        static let weight    = "scalemass"                   // 重量
        static let size      = "ruler"                       // 尺寸
        static let pickup    = "mappin.and.ellipse"          // 取件地
        static let dropoff   = "flag.checkered"              // 目的地
        static let route     = "point.topleft.down.to.point.bottomright.curvepath"
        static let clock     = "clock"                       // 时间窗
        static let truck     = "truck.box"                   // 车辆
        static let fuel      = "fuelpump"                    // 油耗
        static let temp      = "thermometer.medium"          // 温控
        static let fragile   = "exclamationmark.triangle"    // 易碎
        static let money     = "banknote"                    // 价格
        static let match     = "arrow.triangle.branch"       // 匹配
        static let timeline  = "clock.arrow.circlepath"      // 时间线
        static let distance  = "road.lanes"                  // 里程
        static let capacity  = "shippingbox.fill"            // 容量
        static let confirm   = "checkmark"                   // 确认
        static let retry     = "arrow.clockwise"             // 重试
        static let empty     = "tray"                        // 空态
        static let info      = "info.circle"                 // 说明
        static let lock      = "lock.shield"                 // 隐私
        static let notify    = "bell"                        // 通知
        static let settings  = "gearshape"                   // 设置
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// 枚举：与 Domain 层一致，但预览工程不依赖 SwiftPM，所以这里独立声明
// ═══════════════════════════════════════════════════════════════════════════

enum DKStatus: String, CaseIterable {
    case pending, accepted, pickedUp, inTransit, delivered, cancelled

    var label: String {
        switch self {
        case .pending:   "Pending"
        case .accepted:  "Accepted"
        case .pickedUp:  "Picked up"
        case .inTransit: "In transit"
        case .delivered: "Delivered"
        case .cancelled: "Cancelled"
        }
    }
}

enum DKService: String, CaseIterable {
    case express, sameDay, scheduled, openBid, priority

    var label: String {
        switch self {
        case .express:   "Express"
        case .sameDay:   "Same Day"
        case .scheduled: "Scheduled"
        case .openBid:   "Open Bid"
        case .priority:  "Priority"
        }
    }
}
