import Foundation
import OnwayDomain

// MARK: - 订单仓储的空壳

/// `OrderRepository` 的未实现版本。**任何方法一调即 `fatalError`。**
public struct UnimplementedOrderRepository: OrderRepository {

    public init() {}

    /// 未实现。见文件头「为什么必须 fatalError」。
    public func fetchOrders(_ query: OrderQuery) async throws -> Page<OrderSummary> {
        fatalError("OrderRepository.fetchOrders is not implemented. See T174.")
    }

    public func fetchOrderDetail(id: String) async throws -> OrderSummary {
        fatalError("OrderRepository.fetchOrderDetail is not implemented. See T174.")
    }

    public func cancelOrder(id: String, reason: String?) async throws -> OrderSummary {
        fatalError("OrderRepository.cancelOrder is not implemented. See T174.")
    }

    public func updateStatus(
        id: String,
        to: OrderStatus,
        remark: String?
    ) async throws -> StatusUpdateResult {
        fatalError("OrderRepository.updateStatus is not implemented. See T174.")
    }
}

// MARK: - 页面侧应当依赖什么
