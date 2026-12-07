// GP08UIKit —— 业务组件：服务类型标识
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
// 为什么 enum 定义在这个文件里（已知缺口，已提 req）
// ─────────────────────────────────────────────────────────────────────────
// COMPONENTS.md §3.2.2 把 `ServiceType` 标为 **Domain 枚举**，W17 Q-02 也给了
// 完整定义（5 个值）。但 `GP08Domain/` 里目前没有这个类型——骨架落地（T8）
// 时 serviceType 还没被裁定，W17 是后来才补的。
//
// 本任务 allowed_files 只有 Components/ 下 5 个文件，不含 Domain，所以这里
// **暂放**一份定义让编译成立。若 Lead 后续把它迁到 `GP08Domain/ServiceType.swift`，
// 请**直接删掉本文件下面这段 enum**，其余代码一行都不用改。
//
// 提 req 时已说明：T22 的 OrderCard 也需要这个类型，两处各写一份会重复声明。

import SwiftUI
import GP08Domain

// MARK: - 服务类型（临时归属，见文件头说明）

/// 服务类型。5 个值，与 W17 Q-02 一致。
///
/// `EXPRESS` / `PRIORITY` 时间窗最严，`SCHEDULED` 宽松，`OPEN_BID` 主要看价格协商。
/// 它影响匹配时的 TimeCompatibility 严格度，但不是本组件的职责——本组件只负责显示。
public enum ServiceType: String, CaseIterable, Sendable, Codable {
    case express   = "EXPRESS"
    case sameDay   = "SAME_DAY"
    case scheduled = "SCHEDULED"
    case openBid   = "OPEN_BID"
    case priority  = "PRIORITY"
}

// MARK: - 组件

public struct ServiceTypeBadge: View {

    private let serviceType: ServiceType

    /// 按规格 §3.2.2 的参数名构造（`serviceType:`）。
    ///
    /// 保留这个带标签的形式，是因为规格的 API 表写的就是 `serviceType`，
    /// 页面与预览渲染器都按这个名字调用；下面再给一个无标签的便捷构造，
    /// 让 `ServiceTypeBadge(.express)` 这种短写法也能用。
    public init(serviceType: ServiceType) {
        self.serviceType = serviceType
    }

    /// 便捷构造：`ServiceTypeBadge(.express)`。
    public init(_ serviceType: ServiceType) {
        self.serviceType = serviceType
    }

    public var body: some View {
        Text(label)
            .font(AppFont.caption)
            .foregroundStyle(AppColor.textSecondary)
            // 与「货物类型」连写时（`Small Cargo · Express`），AX3 下允许换行，
            // 不横向挤压、不截断（§3.2.7）。这里只允许纵向撑开。
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Service type: \(label)")
    }

    // MARK: - 五值文字

    private var label: String {
        ServiceTypeBadge.label(for: serviceType)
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
// Preview 只肉眼验，自动 snapshot 基线待 Tests/GP08UIKitTests 有归属后补。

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
