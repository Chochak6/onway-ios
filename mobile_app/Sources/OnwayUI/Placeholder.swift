// OnwayUI —— SwiftUI 表现层（MVVM）
//
// 依赖方向：OnwayUI → OnwayData（Data 内含 HTTP 错误映射）
//           OnwayUI → OnwayDomain
//
// MVVM 约定：
// - View：只管布局与绑定，无业务判断
// - ViewModel：@Observable，持有状态、调 Repository，**不 import SwiftUI**
// - 状态用 Domain 层的 Loadable / FormState，不自造

import Observation

/// 占位：验证 @Observable 可用。真实 ViewModel 从 F-01 起填入。
@Observable
final class PlaceholderViewModel {
    var title: String = "Onway"
}
