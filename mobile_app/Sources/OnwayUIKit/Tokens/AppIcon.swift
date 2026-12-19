import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import OnwayDomain

public enum AppIcon {

    // MARK: - 线宽

    /// 行内小图标（10–20pt）
    public static let weightSmall = Font.Weight.medium
    /// 装饰性大图标（30pt 以上）
    public static let weightLarge = Font.Weight.light

    // MARK: - 六状态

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

    // MARK: - 五服务类型

    public static func symbol(for serviceType: ServiceType) -> String {
        switch serviceType {
        case .express:   return "bolt.fill"
        case .sameDay:   return "sun.max"
        case .scheduled: return "calendar"
        case .openBid:   return "tag"
        case .priority:  return "exclamationmark.2"
        }
    }

    // MARK: - 货物类型（B1 四格）

    public enum Cargo {
        public static let documents = "doc.text"
        public static let parcel    = "cube.box"
        public static let box       = "shippingbox"
        public static let fragile   = "exclamationmark.triangle"
    }

    // MARK: - 车辆类型（C2 四格）

    public enum Vehicle {
        public static let car   = "car.side"
        public static let suv   = "suv.side"
        public static let van   = "box.truck"
        public static let lorry = "truck.pickup.side"
    }

    // MARK: - 统一风格自定义图标（T490 设计 / T504 接线）

    /// 车型图标（对应 `TransportMode` 五类 + `car-cargo` 扩展预留）。
    public enum VehicleCustom {
        public static let car         = "vehicle-car"
        public static let motorcycle  = "vehicle-motorcycle"
        public static let van         = "vehicle-van"
        public static let bicycle     = "vehicle-bicycle"
        public static let walking     = "vehicle-walking"
        /// 车顶货箱的扩展预留：`TransportMode` 没有这个枚举值，
        public static let carCargo    = "vehicle-car-cargo"
    }

    /// 货物图标（对应 `ParcelKind` 五项 + 四个扩展预留）。
    public enum CargoCustom {
        public static let documents   = "cargo-documents"
        public static let parcel      = "cargo-parcel"
        public static let box         = "cargo-box"
        public static let fragile     = "cargo-fragile"
        public static let other       = "cargo-other"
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
    public static func templateImage(named name: String) -> Image {
        #if os(iOS)
        guard let uiImage = UIImage(named: name, in: .module, compatibleWith: nil) else {
            fatalError("AppIcon: template image resource \"\(name)\" not found in Bundle — check Media.xcassets sync and spelling")
        }
        return Image(uiImage: uiImage.withRenderingMode(.alwaysTemplate))
        #elseif os(macOS)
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

    // MARK: - 导航与动作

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

    // MARK: - 领域概念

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
        public static let personChecked = "person.fill.checkmark"

        public static let capacity  = "shippingbox.fill"
        public static let confirm   = "checkmark"
        public static let retry     = "arrow.clockwise"
        /// 对调两个值（B2 的取件地 ↔ 送达地）。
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

        public static let email     = "envelope"
        public static let password  = "lock"
        public static let displayName = "person.text.rectangle"
        public static let checkmarkCircle = "checkmark.circle"
        public static let square = "square"
        public static let squareChecked = "checkmark.square.fill"
        public static let infoCircle = "info.circle"
        public static let bolt = "bolt"
    }

    // MARK: - 全目录清单（给测试用）

    public static var allSymbolNames: [String] {
        var names: [String] = []

        names += OrderStatus.allCases.map { symbol(for: $0) }
        names += ServiceType.allCases.map { symbol(for: $0) }

        names += [Cargo.documents, Cargo.parcel, Cargo.box, Cargo.fragile]
        names += [Vehicle.car, Vehicle.suv, Vehicle.van, Vehicle.lorry]

        names += [Nav.send, Nav.carry, Nav.orders, Nav.me, Nav.back, Nav.forward,
                  Nav.close, Nav.more, Nav.filter, Nav.search, Nav.add, Nav.share, Nav.edit]

        names += [Field.parcel, Field.weight, Field.size, Field.pickup, Field.dropoff,
                  Field.route, Field.clock, Field.truck, Field.fuel, Field.temp,
                  Field.money, Field.match, Field.timeline, Field.distance,
                  Field.capacity, Field.confirm, Field.retry, Field.swap, Field.empty, Field.info,
                  Field.lock, Field.notify, Field.settings, Field.offline, Field.warning,
                  Field.person, Field.phone, Field.saved, Field.repeatReq]

        names += [Field.email, Field.password, Field.displayName,
                  Field.checkmarkCircle, Field.square, Field.squareChecked,
                  Field.infoCircle, Field.bolt]

        return names
    }
}
