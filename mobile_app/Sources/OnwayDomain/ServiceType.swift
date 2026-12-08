// OnwayDomain —— 服务类型
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么这个枚举住在 Domain，不住在 OnwayUIKit
// ─────────────────────────────────────────────────────────────────────────
// 它最初被写进 `OnwayUIKit/Components/ServiceTypeBadge.swift`（T21 时 Domain 层
// 还没有它，谁先用到谁先写）。那是错的归属，原因有三：
//
// 1. **它来自后端契约，不是视觉决策。**
//    BACKEND-SPEC 的下单请求体里 `serviceType` 是五个固定字符串之一。它决定服务端
//    怎么算时效、怎么算价，跟界面上画成什么样子无关。
//
// 2. **它影响匹配严格度，是业务规则。**
//    `EXPRESS` / `PRIORITY` 的时间窗最严，`SCHEDULED` 宽松，`OPEN_BID` 主要看价格
//    协商——这是 MatchResult 里 `TimeCompatibility` 的输入。放在 UIKit 层，Domain
//    要用它就得反向依赖 UI 层，四层架构直接破掉。
//
// 3. **两个业务组件都要它。**
//    `ServiceTypeBadge` 与 `OrderCard` 同时引用。留在 Components 层，只要有人再写
//    一份就是重复声明编译不过——Senior 2 已经撞上过一次。
//
// 视觉层要的「怎么念给读屏听」是另一回事，作为 extension 留在 UIKit 里（见
// `OrderCard.swift` 末尾的 `ServiceType.accessibilityName`）。**业务值在 Domain，
// 文案在 UI**，这条分界线不要破。
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么是 5 个值，且不接受别的
// ─────────────────────────────────────────────────────────────────────────
// W17 Q-02 裁定：报告正文里出现过 `Express` / `Same Day` / `Scheduled` /
// `Open Bid` / `Priority` 五种服务，没有第六种。
//
// 收成枚举之后，拼错的 `"EXPRESS_DELIVERY"`、多余的 `"ECONOMY"` 在**类型层面就
// 构造不出来**。如果这里是 String，任何页面都能传一个后端不认的值进去，只能在
// 联调时才发现。

import Foundation

/// 服务类型。5 个值，与 W17 Q-02 一致。
///
/// 影响匹配时的 `TimeCompatibility` 严格度，也决定服务端如何计算时效与价格。
/// 本类型只承载业务值；显示文案与读屏念法在 UI 层。
public enum ServiceType: String, CaseIterable, Sendable, Codable {
    case express   = "EXPRESS"
    case sameDay   = "SAME_DAY"
    case scheduled = "SCHEDULED"
    case openBid   = "OPEN_BID"
    case priority  = "PRIORITY"
}
