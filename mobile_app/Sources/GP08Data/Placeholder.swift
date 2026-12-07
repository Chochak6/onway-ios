// GP08Data —— Repository 实现层
//
// 本层放 Mock 与 Live 两套 Repository 实现。
// 依赖方向：GP08Data → GP08Domain（单向）。
// 本层**不得** import SwiftUI —— 数据层不该知道 UI 的存在。

import Foundation
import GP08Domain

/// 占位：真实实现由 F-01 起逐步填入。
/// 保留此文件是为了让 target 非空、可独立编译。
enum GP08DataModuleInfo {
    static let version = "0.1.0"
}
