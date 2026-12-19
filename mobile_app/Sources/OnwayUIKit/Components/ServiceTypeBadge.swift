// OnwayUIKit —— 业务组件：服务类型标识
//
// 规格来源：COMPONENTS.md §3.2（ServiceTypeBadge）
// 类型依据：W17 Q-02（serviceType 采 5 种，不是 3 种）
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么是「文字」而不是「胶囊」
// ─────────────────────────────────────────────────────────────────────────
// 截图 p122 / p133 里 `Small Cargo · Express` 是「货物类型 · 服务类型」连写，
// 整行是普通文字。服务类型不加底色是刻意的：如果它也做成胶囊，屏幕上就有
// 两种胶囊（状态胶囊 + 服务类型胶囊），用户无法一眼区分「这单在什么阶段」
// 与「这单是什么服务」。所以这里只出文字，加 `.textSecondary` 弱化（§3.2.3/5）。
//
// ─────────────────────────────────────────────────────────────────────────
// 类型归属（已迁移，此处不再定义 enum）
// ─────────────────────────────────────────────────────────────────────────
// `ServiceType` 原先是本文件里的一段 enum——T21 落地时 Domain 层还没有它，
// 谁先用到谁先写。Senior 1 提 req 指出两处各写一份会重复声明，已由 Lead
// 迁到 `OnwayDomain/ServiceType.swift`。
//
// **本文件只负责「怎么显示」，不负责「有哪些值」。** 要改服务类型清单，
// 改 Domain 那一份；本文件会跟着编译报错，这正是我们要的。

import SwiftUI
import OnwayDomain

// MARK: - 组件

public struct ServiceTypeBadge: View {

    private let serviceType: ServiceType
    /// T858：玻璃 chip 外观（L4 软玻璃胶囊 + AppGlyphView）；默认 `false` 旧文字外观不变。
    private let glass: Bool

    /// 按规格 §3.2.2 的参数名构造（`serviceType:`）。
    ///
    /// 保留这个带标签的形式，是因为规格的 API 表写的就是 `serviceType`，
    /// 页面与预览渲染器都按这个名字调用；下面再给一个无标签的便捷构造，
    /// 让 `ServiceTypeBadge(.express)` 这种短写法也能用。
    public init(serviceType: ServiceType, glass: Bool = false) {
        self.serviceType = serviceType
        self.glass = glass
    }

    /// 便捷构造：`ServiceTypeBadge(.express)`。
    public init(_ serviceType: ServiceType, glass: Bool = false) {
        self.serviceType = serviceType
        self.glass = glass
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            classicBody
        }
    }

    /// 旧外观（与加 `glass` 前逐字一致）。
    private var classicBody: some View {
        HStack(spacing: AppSpacing.xs) {
            // 图标 + 文字，**不做胶囊**。
            // 服务器类型也做成胶囊的话，屏幕上就有两种胶囊（状态 + 服务），
            // 用户无法一眼区分「这单在什么阶段」与「这单是什么服务」。
            Image(systemName: symbol)
                .font(.system(size: 10, weight: AppIcon.weightSmall))
                .accessibilityHidden(true)
            Text(label)
                .font(AppFont.caption)
        }
        .foregroundStyle(AppColor.textSecondary)
            // 与「货物类型」连写时（`Small Cargo · Express`），AX3 下允许换行，
            // 不横向挤压、不截断（§3.2.7）。这里只允许纵向撑开。
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Service type: \(label)")
    }

    /// T858 玻璃芯片：L4 软玻璃胶囊 + 1pt 玻璃描边 + AppGlyphView 服务图标 + t13 ink2 文字。
    private var glassBody: some View {
        HStack(spacing: AppSpacing.xs) {
            AppGlassGlyph(symbol: symbol, size: 12, weight: AppIcon.weightSmall)
                .accessibilityHidden(true)
            Text(label)
                .appGlassType(.t13)
        }
        .foregroundStyle(AppGlassColor.ink2)
        .padding(.horizontal, 10)
        .padding(.vertical, AppSpacing.xs)
        .frame(minHeight: 28)
        .glassSurface(.soft, radius: AppRadius.capsule)
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(AppGlassColor.glassBorder,
                              lineWidth: AppGlassControlMetrics.hairline)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel("Service type: \(label)")
    }

    // MARK: - 五值文字

    private var label: String {
        ServiceTypeBadge.label(for: serviceType)
    }

    private var symbol: String {
        ServiceTypeBadge.symbol(for: serviceType)
    }

    /// 五值 → 图标名。与页面共用 AppIcon 目录，不在这里重复写字符串。
    static func symbol(for serviceType: ServiceType) -> String {
        AppIcon.symbol(for: serviceType)
    }

    // MARK: - 五值文字（可单测）

    /// 5 值 → UI 文字。与 W17 Q-02 的枚举逐项对应。
    ///
    /// 为什么要抽成 static：`Same Day` / `Open Bid` 是**两个词**，很容易被后人
    /// 「规范化」成 `SameDay` / `OpenBid`（跟 enum case 名同形），一改就跟截图不符了。
    /// 用断言钉死比看快照图更早发现问题。
    static func label(for serviceType: ServiceType) -> String {
        switch serviceType {
        case .express:   return "Express"
        case .sameDay:   return "Same Day"
        case .scheduled: return "Scheduled"
        case .openBid:   return "Open Bid"
        case .priority:  return "Priority"
        }
    }
}

// MARK: - Previews
//
// 基线清单（§3.2.8）：express / sameDay / scheduled / openBid / all_dark / express_ax3。
// 5 种值必须全部覆盖——只做 3 种（W15 初期口径）是遗漏，见 W17 Q-02。
// Preview 只肉眼验，自动 snapshot 基线待 Tests/OnwayUIKitTests 有归属后补。

#Preview("Express") {
    ServiceTypeBadge(.express)
        .padding()
        .background(AppColor.background)
}

#Preview("Same Day") {
    ServiceTypeBadge(.sameDay)
        .padding()
        .background(AppColor.background)
}

#Preview("Scheduled") {
    ServiceTypeBadge(.scheduled)
        .padding()
        .background(AppColor.background)
}

#Preview("Open Bid") {
    ServiceTypeBadge(.openBid)
        .padding()
        .background(AppColor.background)
}

#Preview("Priority") {
    ServiceTypeBadge(.priority)
        .padding()
        .background(AppColor.background)
}

#Preview("All five · dark") {
    VStack(alignment: .leading, spacing: AppSpacing.xs) {
        ServiceTypeBadge(.express)
        ServiceTypeBadge(.sameDay)
        ServiceTypeBadge(.scheduled)
        ServiceTypeBadge(.openBid)
        ServiceTypeBadge(.priority)
    }
    .padding()
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("Express · AX3 stacked with cargo type") {
    // 真实用法：货物类型 + 服务类型。默认字号连写成 `Small Cargo · Express`；
    // AX3 下改为**上下两行**（§3.2.7），不横向挤压、不截断。
    VStack(alignment: .leading, spacing: AppSpacing.xs) {
        Text("Small Cargo")
            .font(AppFont.caption)
            .foregroundStyle(AppColor.textSecondary)
        ServiceTypeBadge(.express)
    }
    .padding()
    .background(AppColor.background)
    .environment(\.dynamicTypeSize, .accessibility3)
}
