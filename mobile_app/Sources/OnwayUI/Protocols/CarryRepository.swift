import Foundation
import OnwayDomain

// MARK: - 承运侧仓储的空壳

/// `CarryRepository`（见 `OnwayDomain/Repositories.swift`）的未实现版本。
public struct UnimplementedCarryRepository: CarryRepository {

    public init() {}

    /// 未实现。见类型注释。
    public func monthlyEarnings(in month: DateInterval) async throws -> Money {
        fatalError("CarryRepository.monthlyEarnings is not implemented. See T174.")
    }
}

// MARK: - 「进行中任务」的取法（给实现者照抄，不改它就没坑）
