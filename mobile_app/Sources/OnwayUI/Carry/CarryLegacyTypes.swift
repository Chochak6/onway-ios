// OnwayUI —— T837：旧承运流程删除后仍存活的纯值类型
//
// 背景：新 Carrier 三步下单（T832）只复用旧限制页的两个纯值类型：
//   · `CarryRestriction`（5 个限制项 + 互斥判定）
//   · `CarryRestrictionsDraft`（草稿 / 互斥归一化 / 校验）
// 旧 C3 页面文件已删除，这两个类型原样迁到本文件：public API、行为、文案均不变。
//
// `validate()` 原先经旧页的 Copy 类型读 `carry.restrictions.error.otherNoteRequired`；
// 旧 Copy 已随页面删除，这里直接读同一个 L10n key（返回值不变）。
//
// 本文件不含 SwiftUI 视图 —— 纯值类型可单测（CarryRestrictionsDraftTests 保留）。

import Foundation
import OnwayUIKit

/// 三个具体限制 + 「其他」+ 一个互斥的「不限制」。
///
/// 与后端口径（`docs/backend/10-data-dictionary.md` §5）：`restrictionTags` 只有
/// SMALL_CARGO / COLD_CHAIN / NO_FRAGILE 三值，「不限制」对应空数组而非 tag；
/// 「其他」备注在服务端暂无字段（T415），仅进草稿不提交，不伪造 tags 值。
public enum CarryRestriction: String, CaseIterable, Hashable, Sendable {
    case smallCargo
    case coldChain
    case noFragile
    case other
    case noLimit

    var titleKey: String {
        switch self {
        case .smallCargo: return "carry.restrictions.smallCargo"
        case .coldChain:  return "carry.restrictions.coldChain"
        case .noFragile:  return "carry.restrictions.noFragile"
        case .other:      return "carry.restrictions.other"
        case .noLimit:    return "carry.restrictions.noLimit"
        }
    }

    /// 「不限制」是互斥项，其余三项是普通项。
    var isExclusive: Bool { self == .noLimit }

    /// 普通项（不含「不限制」）。
    static var concrete: [CarryRestriction] {
        allCases.filter { !$0.isExclusive }
    }
}

// MARK: - 草稿

/// C3 的输入状态。
///
/// **所有互斥规则都写在这个值类型里** —— 界面只负责调 `toggle(_:)`，
/// 不需要自己判断「现在能不能点」。
public struct CarryRestrictionsDraft: Equatable, Sendable {

    /// 已选中的项。`.noLimit` 与其余项（含 `.other`）不会同时存在。
    public private(set) var selected: Set<CarryRestriction>
    /// 是否参与拼单。
    public var sharedDelivery: Bool
    /// 「其他」备注原文。仅草稿：服务端 `restrictionTags` 暂无对应字段（字典 §5），不提交。
    public var otherNote: String
    /// 可用容量摘要（上一步带过来的只读回显）。
    public let capacitySummary: String

    public init(
        selected: Set<CarryRestriction> = [],
        sharedDelivery: Bool = true,
        otherNote: String = "",
        capacitySummary: String = ""
    ) {
        self.selected = Self.normalized(selected)
        self.sharedDelivery = sharedDelivery
        // 不限制开启时备注不保留：与「什么都接」矛盾，且切回时不该冒出旧字。
        self.otherNote = selected.contains(.noLimit) ? "" : otherNote
        self.capacitySummary = capacitySummary
    }

    /// 保持「不限制」独占：一旦它出现，其余项全部剔除。
    ///
    /// 为什么在 init 里也归一化：外部可能直接传一个 `[.coldChain, .noLimit]`
    /// 进来（比如从持久化恢复）。不归一化就会造出一个 UI 表达不了的非法态，
    /// 之后无论怎么渲染都不对。
    private static func normalized(_ input: Set<CarryRestriction>) -> Set<CarryRestriction> {
        guard input.contains(.noLimit) else { return input }
        return [.noLimit]
    }

    /// 「不限制」当前是否开启。
    public var isUnlimited: Bool { selected.contains(.noLimit) }

    /// 某一项现在可不可以点。
    ///
    /// 「不限制」永远可点（它是取消互斥状态的唯一出口）；
    /// 其余项在「不限制」开启时不可点。
    public func isEnabled(_ item: CarryRestriction) -> Bool {
        item.isExclusive || !isUnlimited
    }

    /// 某一项当前是否勾选。
    public func isOn(_ item: CarryRestriction) -> Bool {
        selected.contains(item)
    }

    /// 切换某一项。**互斥规则全在这里**。
    public mutating func toggle(_ item: CarryRestriction) {
        guard isEnabled(item) else { return }

        if item.isExclusive {
            if selected.contains(item) {
                // 取消「不限制」→ 其余项恢复可选（它们本来就是空的）
                selected.remove(item)
            } else {
                // 勾上「不限制」→ 清掉其余全部（含「其他」），只留它一个；备注同步清空
                selected = [item]
                otherNote = ""
            }
            return
        }

        if selected.contains(item) {
            selected.remove(item)
        } else {
            selected.insert(item)
        }
    }

    /// 已选项的数量（用于页面上的计数）。
    public var selectedCount: Int { selected.count }

    /// 提交前的拦截项。空选允许（等于什么都接）；但勾了「其他」必须写清备注，
    /// 只勾不写等于把限制丢了——行内标「请填写其他限制说明」。
    public func validate() -> String? {
        if selected.contains(.other),
           otherNote.trimmingCharacters(in: .whitespaces).isEmpty {
            return L10n.text("carry.restrictions.error.otherNoteRequired")
        }
        return nil
    }
}
