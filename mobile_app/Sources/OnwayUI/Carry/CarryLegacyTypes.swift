import Foundation
import OnwayUIKit

/// 三个具体限制 + 「其他」+ 一个互斥的「不限制」。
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
        self.otherNote = selected.contains(.noLimit) ? "" : otherNote
        self.capacitySummary = capacitySummary
    }

    private static func normalized(_ input: Set<CarryRestriction>) -> Set<CarryRestriction> {
        guard input.contains(.noLimit) else { return input }
        return [.noLimit]
    }

    /// 「不限制」当前是否开启。
    public var isUnlimited: Bool { selected.contains(.noLimit) }

    /// 某一项现在可不可以点。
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
                selected.remove(item)
            } else {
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

    /// 提交前的拦截项。空选允许（等于什么都接）；但勾了「其他」必须写清备注， 只勾不写等于把限制丢了——行内标「请填写其他限制说明」。
    public func validate() -> String? {
        if selected.contains(.other),
           otherNote.trimmingCharacters(in: .whitespaces).isEmpty {
            return L10n.text("carry.restrictions.error.otherNoteRequired")
        }
        return nil
    }
}
