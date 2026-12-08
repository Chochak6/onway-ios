// OnwayCore —— HTTP 状态码 → 语义错误的翻译层
//
// 为什么在 Core 而不是 Domain：
// Domain 定义「什么是业务错误」（AppError 的 case），
// 但「400 这个数字代表什么」是 HTTP 协议的知识，属于基础设施。
// Domain 不该知道 HTTP 存在——这是分层铁律。
//
// 依赖方向：Core → Domain（只依赖 AppError 这个语义类型）
// 注意：Core 不 import 任何业务实体，只认 AppError。

import Foundation
import OnwayDomain

public enum HTTPErrorMapper {

    /// 把 HTTP 状态码翻译成语义错误。
    /// 这是全项目**唯一**允许出现 HTTP 状态码字面量的地方。
    public static func map(
        statusCode: Int,
        fieldErrors: [FieldError] = []
    ) -> AppError {
        switch statusCode {
        case 400:
            return .validation(fieldErrors)
        case 401:
            return .unauthenticated
        case 403:
            return .forbidden
        case 404:
            return .notFound
        case 409:
            // 409 的具体状态由调用方在解析响应体后填充；
            // 此处只给「冲突」这个语义，不给具体状态。
            return .conflict(currentState: nil)
        case 500...599:
            // 5xx 是可重试的依赖故障
            return .dependencyUnavailable(retryable: true)
        default:
            return .unexpected
        }
    }

    /// 带响应体的 409：从响应中解析出当前订单状态，供 UI 刷新用。
    /// 409 的处理方式是**刷新**，不是重发原请求。
    public static func conflictWithState(_ status: OrderStatus) -> AppError {
        .conflict(currentState: status)
    }
}
