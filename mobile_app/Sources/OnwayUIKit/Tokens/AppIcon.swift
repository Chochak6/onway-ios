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
#if canImport(UIKit)
import UIKit
#endif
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
    // MARK: - 统一风格自定义图标（T490 设计 / T504 接线）
    // ─────────────────────────────────────────────────────────────────────
    //
    // 15 个 SVG 源文件在 `docs/design/icons/`（24 网格、1.8 线宽、currentColor），
    // 本组是它们的代码登记：名字即 Bundle 里的资源名（不带扩展名）。
    //
    // 与上面 Cargo / Vehicle 两组的区别：那两组是 **SF Symbols 符号名**（字符串），
    // 本组是 **Bundle 内的模板图资源名**。两套并存、互不替换对方的登记：
    //   · B1 之外的使用点（状态胶囊、服务类型、16pt 小图标）继续用 SF Symbols ——
    //     设计文档 §2.1 判定 walking / fragile 在 16pt 弱化，不进胶囊；
    //   · 本组只用于「车型 / 货物同族并排」的场景（寄件第 1 步四格、承运车辆示意）。
    //
    // 为什么用 resources（Bundle）不用 Assets.xcassets：仓内唯一 `.xcassets`
    // 在 App target，UIKit 层拿不到；SPM 的 `.process("Resources")` 会把 SVG
    // 原样拷进 `Onway_OnwayUIKit.bundle`（子目录拍平），`UIImage(named:in:)`
    // 即可命中。资源名只写在这里一处，视图里不裸写字符串。
    //
    // 模板渲染：SVG 是 `currentColor` 设计，加载时统一
    // `withRenderingMode(.alwaysTemplate)`，由调用方用 `foregroundStyle`
    // 给色（默认 `textSecondary`、选中 `primary`）——浅色深色自动跟随，
    // 不会出现深色下变黑块。禁止在视图里给单个图标另调色值或线宽。

    /// 车型图标（对应 `TransportMode` 五类 + `car-cargo` 扩展预留）。
    public enum VehicleCustom {
        public static let car         = "vehicle-car"
        public static let motorcycle  = "vehicle-motorcycle"
        public static let van         = "vehicle-van"
        public static let bicycle     = "vehicle-bicycle"
        public static let walking     = "vehicle-walking"
        /// 车顶货箱的扩展预留：`TransportMode` 没有这个枚举值，
        /// 只登记名字、不建映射函数（等产品口径，见设计文档 §3.1）。
        public static let carCargo    = "vehicle-car-cargo"
    }

    /// 货物图标（对应 `ParcelKind` 五项 + 四个扩展预留）。
    ///
    /// `.other` 的图标是本套的 `cargo-other`（开放板条箱），不再借用
    /// `Nav.edit` 的铅笔 —— 铅笔表达的是「可编辑」，不是货物类别。
    public enum CargoCustom {
        public static let documents   = "cargo-documents"
        public static let parcel      = "cargo-parcel"
        public static let box         = "cargo-box"
        public static let fragile     = "cargo-fragile"
        public static let other       = "cargo-other"
        // 扩展四项：风格预留，`ParcelKind` 无对应枚举，只登记名字（设计文档 §3.2）。
        public static let food        = "cargo-food"
        public static let furniture   = "cargo-furniture"
        public static let electronics = "cargo-electronics"
        public static let clothing    = "cargo-clothing"
    }

    /// 按 `TransportMode` 取车型模板图名。
    public static func vehicleCustomName(for mode: TransportMode) -> String {
        switch mode {
        case .car:        return VehicleCustom.car
        case .motorcycle: return VehicleCustom.motorcycle
        case .van:        return VehicleCustom.van
        case .bicycle:    return VehicleCustom.bicycle
        case .walking:    return VehicleCustom.walking
        }
    }

    /// 按资源名取模板图。
    ///
    /// ⚠️ 加载失败直接 `fatalError`，不静默返回空图：本文件的存在理由就是
    /// 「名字写错运行时渲染成空白、靠人眼截图才发现」（文件头两起事故）。
    /// 自定义图没有系统符号库可核对，所以这里用运行期硬失败替代
    /// `allSymbolNames` 的测试核对 —— 写错一个名字，第一时间在开发期炸出来，
    /// 而不是上线后某个格子是空的。15 个名字的覆盖由
    /// `Tests/OnwayUIKitTests/AppIconCustomTests.swift` 真遍历断言（见下）。
    ///
    /// ⚠️ 为什么 iOS 必须走 Asset Catalog、macOS 只能按文件读（实测，T504）：
    ///   · `UIImage(contentsOfFile:)` **不解码 SVG**，返回 nil → fatalError。
    ///     iOS 只认位图；SVG 图必须进 `.car` 才有解码路径，真机路径已证。
    ///   · `NSImage(named:)` 在 macOS 只查主 Bundle，查不到 SPM 的 `.module`。
    ///   · `Image(_:bundle:)` 在 macOS 上对 SPM `.module` 按名查 catalog
    ///     **不可靠**：本地 Xcode 27.2 命中、远端 Xcode 26.6 查不到返回空图
    ///     （PR #189 两轮复现，`cargo-documents` 处 fatal）——本地绿不能替代远端。
    ///   · 按文件 URL 读裸 SVG 在 SPM 里必须**不带 subdirectory**：`.process`
    ///     把 `Resources/icons/` 拍平到 bundle 根；带 `"icons"` 查不到。
    ///
    /// 结论是两路取图、同一份几何源：
    ///   · iOS：`Media.xcassets` imageset + `UIImage(named:in: .module)`（查 `.car`）
    ///   · macOS：`Resources/icons/*.svg` + `Bundle.module.url(...)`（无 subdirectory）
    ///     + `NSImage(contentsOf:)`（读文件，`isTemplate = true`）
    /// 两份资源都由设计源文件生成（`docs/design/icons/` 是唯一事实源），
    /// 改图标时两边要同步 —— 上面那条测试在 macOS 宿主上逐名核裸 SVG 路径，
    /// iOS 真机路径由寄件五格实拍覆盖。
    /// 模板渲染统一 `alwaysTemplate` / `isTemplate`，由调用方 `foregroundStyle` 给色。
    public static func templateImage(named name: String) -> Image {
        #if os(iOS)
        guard let uiImage = UIImage(named: name, in: .module, compatibleWith: nil) else {
            fatalError("AppIcon: template image resource \"\(name)\" not found in Bundle — check Media.xcassets sync and spelling")
        }
        return Image(uiImage: uiImage.withRenderingMode(.alwaysTemplate))
        #elseif os(macOS)
        // macOS 宿主（快照基线）：按文件 URL 读裸 SVG，不走 catalog 按名查
        // （`Image(_:bundle:)` 在 Xcode 26.6 上对 SPM `.module` 查不到，见头注释）。
        // 注意：这里的 `Bundle.module` 是 OnwayUIKit 自己的 bundle；
        // 测试代码里写的同名符号指的是测试 target 的 bundle、指不到这里，
        // 测试必须走本函数的公开入口验证，不能自己拼 URL。
        guard let url = Bundle.module.url(forResource: name, withExtension: "svg") else {
            fatalError("AppIcon: template image resource \"\(name)\" not found in Bundle — check Resources/icons sync and spelling")
        }
        guard let nsImage = NSImage(contentsOf: url) else {
            fatalError("AppIcon: template image resource \"\(name)\" exists at \(url.path) but failed to decode")
        }
        nsImage.isTemplate = true
        return Image(nsImage: nsImage)
        #else
        return Image(systemName: "questionmark.square.dashed")
        #endif
    }

    /// 本套 15 个资源名的全清单（给测试核对 Bundle 是否齐全）。
    public static var allCustomIconNames: [String] {
        [VehicleCustom.car, VehicleCustom.motorcycle, VehicleCustom.van,
         VehicleCustom.bicycle, VehicleCustom.walking, VehicleCustom.carCargo,
         CargoCustom.documents, CargoCustom.parcel, CargoCustom.box,
         CargoCustom.fragile, CargoCustom.other, CargoCustom.food,
         CargoCustom.furniture, CargoCustom.electronics, CargoCustom.clothing]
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
