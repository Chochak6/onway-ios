// OnwayData —— HTTP 状态码 → 语义错误的翻译层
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
    ///
    /// - Parameter fieldErrors: 400 的逐字段错误。**为空时不能返回
    ///   `.validation([])`** —— 见 `case 400` 那段注释。
    public static func map(
        statusCode: Int,
        fieldErrors: [FieldError] = []
    ) -> AppError {
        switch statusCode {
        case 400:
            // ═══════════════════════════════════════════════════════════
            // 400 但没有一条逐字段错误 = 界面上一个字都不会显示
            // ═══════════════════════════════════════════════════════════
            //
            // `.validation([])` 在 UI 上是**不可见**的，这不是 UI 的 bug：
            //   · 逐字段错误按设计走输入框行内（`FieldErrorText`）
            //   · 整页提示按设计对 `.validation` 返回 nil
            //     （见 `AuthFailureCopy.registrationKey/loginKey`）
            // 两条合起来，空数组 = 没有任何出口。用户看到的是
            // 「点了提交、按钮转一圈、屏幕上什么都没变」，会以为没生效，
            // 然后反复点。
            //
            // 什么时候会走到这里：服务端回了 400 但响应体里没有 `fieldErrors`
            // （只给 message），或者整个错误信封解不开。契约 §5.7 说 400 应当
            // 带 fieldErrors，所以这是**服务端违约**，不是正常路径。
            //
            // 为什么落到 `.unexpected` 而不是别的 case：
            //   · `.dependencyUnavailable` 是「依赖不可用」，与 400 无关，
            //     用户会被引去查网络，方向错了；
            //   · `.unauthenticated` / `.forbidden` / `.notFound` / `.conflict`
            //     都带明确的后续动作（重新登录 / 无权限 / 资源没了 / 刷新），
            //     这里一条都对不上。
            // `.unexpected` 有整页文案（「出了点问题，请稍后再试」），至少
            // 让用户知道「操作没成功」，而不是对着一个毫无反馈的界面猜。
            //
            // 代价说清楚：`.unexpected` 是可重试的，而这种 400 重试大概率
            // 仍然失败。但在「服务端没告诉我们是哪个字段错」的前提下，
            // 「给一句通用失败提示 + 允许重试」仍好过「静默无反应」——
            // 前者最多白试一次，后者会让用户以为界面坏了。
            return fieldErrors.isEmpty ? .unexpected : .validation(fieldErrors)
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
