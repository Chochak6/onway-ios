// OnwayUIKit —— 图标目录
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么需要这个文件
// ═══════════════════════════════════════════════════════════════════════════
//
// `Image(systemName: "documents")` 是能编译通过的——符号名只是个 String。
// 写错不会报错、不会崩溃、不会有日志，运行时渲染成一块**空白**。
//
// 本项目已经因为这个踩过两次：
//   · B1「Documents」格的图标是空的（`documents` 不存在）
//   · C2 的 SUV / Van / Lorry 三格全空（`suv` / `van` / `lorry` 都不存在）
//
// 两次都是靠人眼看截图才发现的。把名字集中登记在一处，至少做到：
//   1. 只能从这里取名字，页面里不写裸字符串
//   2. `allSymbolNames` 让测试能逐个去系统符号库核对
//
// 设计依据见 docs/design/ICON-CATALOG.md（316 行，逐符号核过 iOS 版本）。

import SwiftUI
import OnwayDomain

public enum AppIcon {

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 线宽
    // ─────────────────────────────────────────────────────────────────────
    //
    // 按尺寸分两档，不留中间态——留了就会出现「这个 20 那个 22」的漂移。

    /// 行内小图标（10–20pt）
    public static let weightSmall = Font.Weight.medium
    /// 装饰性大图标（30pt 以上）
    public static let weightLarge = Font.Weight.light

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 六状态
    // ─────────────────────────────────────────────────────────────────────
    //
    // 选型依据：**轮廓**差异最大化，不依赖颜色。色觉障碍用户也必须能分。
    //
    //   PENDING     时钟       圆 + 指针
    //   ACCEPTED    空心对勾   圆 + 勾
    //   PICKED_UP   立方体     等轴测六边形
    //   IN_TRANSIT  货车       横向长方形 + 两个轮
    //   DELIVERED   实心印章   实心八角星 + 挖空勾（全目录唯一 .fill）
    //   CANCELLED   八角停止牌 八角
    //
    // 为什么 IN_TRANSIT 用 box.truck 而不是 truck.box：后者是 iOS 17.0 引入，
    // 前者是 iOS 16.0，语义等价、兼容更宽（ICON-CATALOG 查系统符号库查出来的）。
    //
    // 为什么 CANCELLED 用八角不用圆圈：clock / checkmark.circle 的外框都是圆，
    // 再加一个 xmark.circle 就变成「三个圈」，远看分不出。八角把三者的轮廓拉开。

    public static func symbol(for status: OrderStatus) -> String {
        switch status {
        case .pending:   return "clock"
        case .accepted:  return "checkmark.circle"
        case .pickedUp:  return "shippingbox"
        case .inTransit: return "box.truck"
        case .delivered: return "checkmark.seal.fill"
        case .cancelled: return "xmark.octagon"
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 五服务类型
    // ─────────────────────────────────────────────────────────────────────

    public static func symbol(for serviceType: ServiceType) -> String {
        switch serviceType {
        case .express:   return "bolt.fill"
        case .sameDay:   return "sun.max"
        case .scheduled: return "calendar"
        case .openBid:   return "tag"
        case .priority:  return "exclamationmark.2"
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 货物类型（B1 四格）
    // ─────────────────────────────────────────────────────────────────────

    public enum Cargo {
        public static let documents = "doc.text"
        public static let parcel    = "cube.box"
        public static let box       = "shippingbox"
        public static let fragile   = "exclamationmark.triangle"
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 车辆类型（C2 四格）
    // ─────────────────────────────────────────────────────────────────────
    //
    // 注意：`suv` / `van` / `lorry` 都**不是**合法符号名，必须用 .side 系列。

    public enum Vehicle {
        public static let car   = "car.side"
        public static let suv   = "suv.side"
        public static let van   = "box.truck"
        public static let lorry = "truck.pickup.side"
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 导航与动作
    // ─────────────────────────────────────────────────────────────────────

    public enum Nav {
        public static let send    = "paperplane"
        public static let carry   = "car"
        public static let orders  = "list.bullet.rectangle"
        public static let me      = "person.crop.circle"
        public static let back    = "chevron.left"
        public static let forward = "chevron.right"
        public static let close   = "xmark"
        public static let more    = "ellipsis"
        public static let filter  = "line.3.horizontal.decrease"
        public static let search  = "magnifyingglass"
        public static let add     = "plus"
        public static let share   = "square.and.arrow.up"
        public static let edit    = "pencil"
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 领域概念
    // ─────────────────────────────────────────────────────────────────────

    public enum Field {
        public static let parcel    = "cube.box"
        public static let weight    = "scalemass"
        public static let size      = "ruler"
        public static let pickup    = "mappin.and.ellipse"
        public static let dropoff   = "flag.checkered"
        public static let route     = "point.topleft.down.to.point.bottomright.curvepath"
        public static let clock     = "clock"
        public static let truck     = "box.truck"
        public static let fuel      = "fuelpump"
        public static let temp      = "thermometer.medium"
        public static let money     = "banknote"
        public static let match     = "arrow.triangle.branch"
        public static let timeline  = "clock.arrow.circlepath"
        public static let distance  = "road.lanes"
        /// 人像 + 对勾 —— 「另一个人接走了」。
        ///
        /// 与 `.person` 的区别是那个对勾：C5 的被抢态要说「被别人抢先」，
        /// 光是人像只表示「有个人」，对勾才表示「他已经完成了接单动作」。
        /// 设计稿 `C5TaskDetailScreen.swift` 用的就是这个符号。
        public static let personChecked = "person.fill.checkmark"

        public static let capacity  = "shippingbox.fill"
        public static let confirm   = "checkmark"
        public static let retry     = "arrow.clockwise"
        /// 对调两个值（B2 的取件地 ↔ 送达地）。
        /// 放在 Field 组而不是 Nav 组：它是表单内的操作，不是页面跳转。
        public static let swap      = "arrow.up.arrow.down"
        public static let empty     = "tray"
        public static let info      = "info.circle"
        public static let lock      = "lock.shield"
        public static let notify    = "bell"
        public static let settings  = "gearshape"
        public static let offline   = "wifi.slash"
        public static let warning   = "exclamationmark.triangle"
        public static let person    = "person.crop.circle"
        public static let phone     = "phone"
        public static let saved     = "mappin.circle"
        public static let repeatReq = "arrow.clockwise"

        // 认证与表单（2026-12-11 新增：设计图 A2/A3 的卡内行式要图标槽）
        //
        // 为什么单独成组而不是并进上面那串：这几个是**表单专用**的，
        // 与业务图标（route / weight / truck）没有关系。
        // 混在一串里，下一个人会以为它们是同一类东西。
        public static let email     = "envelope"
        public static let password  = "lock"
        public static let displayName = "person.text.rectangle"
        public static let checkmarkCircle = "checkmark.circle"
        public static let square = "square"
        public static let squareChecked = "checkmark.square.fill"
        public static let infoCircle = "info.circle"
        public static let bolt = "bolt"
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: - 全目录清单（给测试用）
    // ─────────────────────────────────────────────────────────────────────
    //
    // 任何人新增一个符号，都要往这里加一条。
    // 测试会拿这份清单逐个去系统符号库核对——**这是唯一能自动发现
    // 「名字写错、运行时渲染成空白」的机制**。

    public static var allSymbolNames: [String] {
        var names: [String] = []

        // 六状态 + 五服务
        names += OrderStatus.allCases.map { symbol(for: $0) }
        names += ServiceType.allCases.map { symbol(for: $0) }

        // 货物 / 车辆
        names += [Cargo.documents, Cargo.parcel, Cargo.box, Cargo.fragile]
        names += [Vehicle.car, Vehicle.suv, Vehicle.van, Vehicle.lorry]

        // 导航
        names += [Nav.send, Nav.carry, Nav.orders, Nav.me, Nav.back, Nav.forward,
                  Nav.close, Nav.more, Nav.filter, Nav.search, Nav.add, Nav.share, Nav.edit]

        // 领域
        names += [Field.parcel, Field.weight, Field.size, Field.pickup, Field.dropoff,
                  Field.route, Field.clock, Field.truck, Field.fuel, Field.temp,
                  Field.money, Field.match, Field.timeline, Field.distance,
                  Field.capacity, Field.confirm, Field.retry, Field.swap, Field.empty, Field.info,
                  Field.lock, Field.notify, Field.settings, Field.offline, Field.warning,
                  Field.person, Field.phone, Field.saved, Field.repeatReq]

        // 认证与表单
        names += [Field.email, Field.password, Field.displayName,
                  Field.checkmarkCircle, Field.square, Field.squareChecked,
                  Field.infoCircle, Field.bolt]

        return names
    }
}
