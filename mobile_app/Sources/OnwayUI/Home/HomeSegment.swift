// OnwayUI —— 首页：分段与内容契约
//
// 规格来源：
// - docs/design/IA-FLOW.md §2.4（2026-12-10 修订：改为「有首页 + 页内分段」）
// - docs/design/SCREENS.md（编号已重排，见该文件 §0 的修订说明）
//
// ⚠ 这次修订推翻了 IA-FLOW 原 §2.4「不做首页」的裁决与 §3.2 第 2 条
//   「禁止页内 Sender/Carrier 切换」。推翻是 Owner 的明确要求（2026-12-10），
//   理由是「首页」是产品形态本身，而不是导航细节。
//
//   但有一条**不能跟着一起推翻**：§3.2 的其余六条禁止项全部有效。
//   特别是第 1 条（注册/首登不做身份二选一）与第 3 条（不做「你还没成为承运方」提示）。
//   首页的分段切换是**视图切换**，不是身份选择，不改变账号模型。
//
// ─────────────────────────────────────────────────────────────────
// 这个文件只放类型与纯函数，不放任何视图
// ─────────────────────────────────────────────────────────────────
//
// 与 AuthState.swift 同一取舍：分段状态机必须能脱离界面被单测直接构造。
// 视图在 HomeView / HomeContent；编排在 HomeViewModel（另卡）。

import Foundation

// MARK: - 分段

/// 首页的两个视图。
///
/// 为什么是 enum 而不是 Bool（`isCarrier: Bool`）：
///
///   `Bool` 的字段名会诱使调用方写 `if isCarrier { … } else { … }`，
///   而「else」在第三个分段出现时会变成**隐式的错**——加了一个分段，
///   所有 `else` 分支都在悄悄处理它。enum 的 switch 是穷尽的，
///   加 case 编译器立刻报错，逼着人回来改。
///
/// 为什么叫 `send` / `carry` 而不是 `sender` / `carrier`：
///
///   名词（sender/carrier）听起来像**账号身份**，而本项目明确规定
///   「同一个 User 账号的两种工作流，不是账号属性」（IA-FLOW §3.1）。
///   用动词（send/carry）从命名上就不容易滑向「我是承运方」那个错误。
public enum HomeSegment: String, CaseIterable, Sendable {
    /// 寄件：我要发一个寄送请求
    case send
    /// 承运：我要发布一条顺路带货路线
    case carry

    /// 分段标题的本地化 key。
    ///
    /// 放在类型上而不是散落在视图里：视图拿 label 时不需要知道 key 长什么样，
    /// 也让「有哪些分段」与「每个分段叫什么」在同一个地方可查。
    public var titleKey: String {
        switch self {
        case .send:  return "home.segment.send"
        case .carry: return "home.segment.carry"
        }
    }
}

// MARK: - 首页内容契约

/// 首页某一侧要展示的**内容块**。
///
/// 这是给下一批卡（真正的首页内容）留的接口：HomeView 只负责
/// 「选中哪一段 → 渲染对应的块」，具体块长什么样由后续实现决定。
///
/// 为什么现在就要定：不定的话，做内容的人会直接在 HomeView 里写
/// `if segment == .send { …一大堆… }`，两边的布局逻辑就会长在一起。
/// 定成 enum，各自的块天然分开，也各自可单独拍快照。
public enum HomeSection: Sendable, Equatable {
    /// 寄件侧入口（M-04 发布寄件请求 的入口卡片等）
    case sendEntry
    /// 承运侧入口（M-06 发布承运路线 的入口卡片等）
    case carryEntry

    /// 这一块属于哪个分段。
    ///
    /// 用 computed property 而不是在视图里 switch：归属关系是**数据**，
    /// 不该散落在渲染代码里。测试可直接断言它。
    public var segment: HomeSegment {
        switch self {
        case .sendEntry:  return .send
        case .carryEntry: return .carry
        }
    }
}

// MARK: - 分段选择的纯逻辑

/// 首页分段状态机。
///
/// 刻意做成**无界面依赖的纯值类型**：切换逻辑（含「点当前段不变」这条）
/// 能用单测直接断言，不需要起 SwiftUI。
public struct HomeSegmentState: Equatable, Sendable {

    /// 当前选中的分段。**初始值固定为 `.send`**。
    ///
    /// 为什么默认寄件：这是本产品的主路径（寄件人发起请求是交易的起点），
    /// 承运是响应方。默认值表达的是「先有需求」，不是「寄件更高级」。
    public private(set) var selected: HomeSegment

    public init(selected: HomeSegment = .send) {
        self.selected = selected
    }

    /// 选择某一段。
    ///
    /// - Returns: 是否**真的发生了变化**。调用方用它决定要不要做副作用
    ///   （比如滚动到顶部、重新加载数据）。
    ///
    /// 为什么要有返回值：无脑回调会让「点当前段」也触发一次重算，
    /// 用户看到的是切换动画闪一下但内容没变。返回值把「有没有变」
    /// 这件事交给调用方判断，而不是让它自己再比一次。
    @discardableResult
    public mutating func select(_ segment: HomeSegment) -> Bool {
        guard segment != selected else { return false }
        selected = segment
        return true
    }

    /// 当前分段应展示的内容块。
    public var visibleSections: [HomeSection] {
        HomeSection.allCasesFor(selected)
    }
}

extension HomeSection {
    /// 某一分段下的全部内容块，**顺序即渲染顺序**。
    ///
    /// 顺序写死在这里而不是由视图决定：调用方不该有能力调整
    /// 「入口卡在上还是在下」——那会让两个分段的布局逐渐分叉。
    static func allCasesFor(_ segment: HomeSegment) -> [HomeSection] {
        switch segment {
        case .send:  return [.sendEntry]
        case .carry: return [.carryEntry]
        }
    }
}
