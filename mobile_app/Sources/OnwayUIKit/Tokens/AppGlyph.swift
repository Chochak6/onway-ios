// OnwayUIKit —— T857 图标语义层（换图准备；现有页面与 AppIcon 符号表都不动）
//
// 为什么要有 AppGlyph：
//   旧代码到处写 `Image(systemName: "…")` / `AppIcon.xxx`，以后用户给来一套新图标时，
//   要一页页替换。AppGlyph 把「语义」（home / send / truck / walk …）与「资源」分开：
//   新页面/新控件只写 `AppGlyphView(.truck)`，换图标只改这里，不碰页面。
//
// 现在全部映射到现有 SF Symbols（与 AppIcon 同义的复用同一符号名，保持现在的观感）。
//
// ── 以后怎么换图（只改一处 / 加资源即可）──────────────────────────────
// 1. 把新图标按语义命名成单色模板图（SVG/PDF 或提供 @2x/@3x PNG），加入
//    `Sources/OnwayUIKit/Resources/Media.xcassets` 的 imageset。
// 2. 名字任选其一：优先 `glyph-<rawValue>`（如 `glyph-home`、`glyph-chevron-right` 对应
//    `.chevronRight` 的 rawValue `chevronRight` → `glyph-chevronRight`），其次 `<rawValue>`（如 `home`）。
//    imageset 勾选 Template Image（或单色黑图）→ AppGlyphView 自动以 `.alwaysTemplate` 渲染，
//    颜色仍由调用方 `.foregroundStyle(AppGlassColor.teal / .ink …)` 决定。
// 3. 若只是某几个语义换图：在 Media.xcassets 加对应 imageset 即可，不改代码；若想改某语义的
//    回退 SF Symbol，改 `AppGlyph.symbolName` 的 switch 一行。
// 4. `AppGlyph.assetNames` 已给出查找顺序（glyph- 前缀优先，否则无前缀），可单测核对。
// 5. macOS 离屏快照宿主（`swift test`）若读不到 SPM 编译的 assets，可同时把同名 PNG 放到
//    `Sources/OnwayUIKit/Resources/`（Bundle.module 可读）；真机/模拟器 iOS 走 `UIImage(named:in:.module)`。
// 6. 旧页面仍用 AppIcon（符号表未改），后续新页面统一用 AppGlyphView。

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// 语义图标 key。`rawValue` 即 key（也用于拼资源名 `glyph-<key>`）。
public enum AppGlyph: String, CaseIterable, Sendable, Hashable {

    // 导航 / 动作
    case back
    case forward
    case close
    case more
    case filter
    case search
    case plus
    case minus
    case edit
    case share
    case chevronRight
    case chevronDown
    case chevronLeft
    case chevronUp
    case arrowUp
    case arrowDown

    // Tab / 页面入口
    case home
    case send
    case carry
    case orders
    case me
    case map
    case swap

    // 状态 / 反馈 / 通用
    case clock
    case calendar
    case check
    case checkCircle
    case checkSquare
    case square
    case warning
    case info
    case star
    case starFilled
    case bell
    case notify
    case settings
    case offline
    case retry
    case bolt
    case saved
    case message
    case note
    case location

    // 人 / 联系 / 账号
    case phone
    case lock
    case lockShield
    case password
    case user
    case userChecked
    case displayName
    case email

    // 运力 / 货物 / 路线
    case truck
    case box
    case parcel
    case documents
    case fragile
    case van
    case suv
    case lorry
    case car
    case walk
    case bike
    case motorcycle
    case pickup
    case dropoff
    case pin
    case route
    case weight
    case size
    case capacity
    case distance
    case match
    case timeline
    case fuel
    case temp
    case money
    case wallet
    case card
    case qrcode

    /// 回退的 SF Symbol 名（**当前全部使用这一套**，与既有 AppIcon 同义映射同一符号）。
    public var symbolName: String {
        switch self {
        case .back: return "chevron.left"
        case .forward: return "chevron.right"
        case .close: return "xmark"
        case .more: return "ellipsis"
        case .filter: return "line.3.horizontal.decrease"
        case .search: return "magnifyingglass"
        case .plus: return "plus"
        case .minus: return "minus"
        case .edit: return "pencil"
        case .share: return "square.and.arrow.up"
        case .chevronRight: return "chevron.right"
        case .chevronDown: return "chevron.down"
        case .chevronLeft: return "chevron.left"
        case .chevronUp: return "chevron.up"
        case .arrowUp: return "arrow.up"
        case .arrowDown: return "arrow.down"

        case .home: return "house"
        case .send: return "paperplane"
        case .carry: return "car"
        case .orders: return "list.bullet.rectangle"
        case .me: return "person.crop.circle"
        case .map: return "map"
        case .swap: return "arrow.up.arrow.down"

        case .clock: return "clock"
        case .calendar: return "calendar"
        case .check: return "checkmark"
        case .checkCircle: return "checkmark.circle"
        case .checkSquare: return "checkmark.square.fill"
        case .square: return "square"
        case .warning: return "exclamationmark.triangle"
        case .info: return "info.circle"
        case .star: return "star"
        case .starFilled: return "star.fill"
        case .bell: return "bell"
        case .notify: return "bell"
        case .settings: return "gearshape"
        case .offline: return "wifi.slash"
        case .retry: return "arrow.clockwise"
        case .bolt: return "bolt"
        case .saved: return "mappin.circle"
        case .message: return "text.bubble"
        case .note: return "text.bubble"
        case .location: return "location.fill"

        case .phone: return "phone"
        case .lock: return "lock.shield"
        case .lockShield: return "lock.shield"
        case .password: return "lock"
        case .user: return "person.crop.circle"
        case .userChecked: return "person.fill.checkmark"
        case .displayName: return "person.text.rectangle"
        case .email: return "envelope"

        case .truck: return "box.truck"
        case .box: return "shippingbox"
        case .parcel: return "cube.box"
        case .documents: return "doc.text"
        case .fragile: return "exclamationmark.triangle"
        case .van: return "box.truck"
        case .suv: return "suv.side"
        case .lorry: return "truck.pickup.side"
        case .car: return "car.side"
        case .walk: return "figure.walk"
        case .bike: return "bicycle"
        case .motorcycle: return "motorcycle"
        case .pickup: return "mappin.and.ellipse"
        case .dropoff: return "flag.checkered"
        case .pin: return "mappin"
        case .route: return "point.topleft.down.to.point.bottomright.curvepath"
        case .weight: return "scalemass"
        case .size: return "ruler"
        case .capacity: return "shippingbox.fill"
        case .distance: return "road.lanes"
        case .match: return "arrow.triangle.branch"
        case .timeline: return "clock.arrow.circlepath"
        case .fuel: return "fuelpump"
        case .temp: return "thermometer.medium"
        case .money: return "banknote"
        case .wallet: return "wallet.pass"
        case .card: return "creditcard"
        case .qrcode: return "qrcode"
        }
    }

    /// 查找 Media.xcassets imageset 的名字顺序：`glyph-<rawValue>` 优先，其次裸 `<rawValue>`。
    public var assetNames: [String] {
        ["glyph-\(rawValue)", rawValue]
    }
}

/// 语义图标视图。优先用 Media.xcassets 中同名 imageset（模板渲染），没有则回退 `Image(systemName:)`。
public struct AppGlyphView: View {

    private let glyph: AppGlyph
    private let size: CGFloat
    private let weight: Font.Weight

    /// - Parameters:
    ///   - glyph: 语义 key（`AppGlyph`）
    ///   - size: 点尺寸（默认 20）
    ///   - weight: SF Symbol 字重（默认 `.medium`；使用新图标 imageset 时字重不参与）
    public init(_ glyph: AppGlyph, size: CGFloat = 20, weight: Font.Weight = .medium) {
        self.glyph = glyph
        self.size = size
        self.weight = weight
    }

    public var body: some View {
        Group {
            if let asset = AppGlyphAssetLookup.image(for: glyph) {
                asset
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
            } else {
                Image(systemName: glyph.symbolName)
                    .font(.system(size: size, weight: weight))
            }
        }
    }
}

/// 仅一处做「xcassets imageset → Image」的探测；新增 imageset 自动命中，不用改这里。
private enum AppGlyphAssetLookup {

    static func image(for glyph: AppGlyph) -> Image? {
        for name in glyph.assetNames {
            if let image = image(named: name) { return image }
        }
        return nil
    }

    private static func image(named name: String) -> Image? {
#if canImport(UIKit)
        guard let uiImage = UIImage(named: name, in: .module, compatibleWith: nil) else {
            return nil
        }
        return Image(uiImage: uiImage.withRenderingMode(.alwaysTemplate))
#elseif canImport(AppKit)
        guard let nsImage = Bundle.module.image(forResource: NSImage.Name(name)) else {
            return nil
        }
        nsImage.isTemplate = true
        return Image(nsImage: nsImage)
#else
        _ = name
        return nil
#endif
    }
}
