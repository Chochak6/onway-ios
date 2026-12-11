// OnwayData —— 承运侧仓储的真实网络实现（Live）
//
// 契约依据：
// - docs/api/BACKEND-SPEC.md §5.6（列表信封：page / pageSize / total）、§5.6.1（列表项字段）
// - docs/backend/07-orders-mine.md（relationship / group 取值与 group↔status 映射）
//
// ═══════════════════════════════════════════════════════════════════════════
// 这个实现为什么长这样
// ═══════════════════════════════════════════════════════════════════════════
//
// 后端没有「月收益」汇总接口，`/orders/mine` 也不接受时间范围参数
// （07 文末明确：`keyword` / `from` / `to` / `cursor` 是旧稿，不在权威契约内）。
// 所以「这个月挣了多少」只能由客户端翻已完成的订单自己加。
//
// 两条约束决定了翻页策略：
//
//   · 列表按 `createdAt` 倒序，而我们要的是按 `deliveredAt` 归月。
//     两个排序不同，**不能提前退出**（看到上个月的单不代表后面没有了），
//     必须把 `group=completed` 全部翻完。
//   · 每页最多 20 条（§5.6 硬上限）。所以请求数 = 已完成订单数 / 20。
//
// 因此设了 `maximumPages` 上限：翻不完就抛错，**不返回截断过的金额**。
// 上限的意义是防止无界翻页，不是绕开字段缺失 —— 字段现在是齐的
// （`totalAmount` 与 `deliveredAt` 由 c492e19 补进 §5.6.1 与 07）。
//
// ═══════════════════════════════════════════════════════════════════════════
// 三条必须守住的规矩
// ═══════════════════════════════════════════════════════════════════════════
//
//   ① **按 `deliveredAt` 归月，不是 `createdAt`。**
//      11 月下单、12 月送达的单，钱算 12 月 —— 钱是送达那天才挣到的。
//      `createdAt` 是下单时刻，用它归月会把上例算进 11 月。
//
//   ② **金额用 `totalAmount`，不用 `suggestedPrice`。**
//      `suggestedPrice` 是**建议价**且可为 null（路线服务失败时就没有）。
//      拿它加总等于把「还没定的价」算成收入。`totalAmount` 才是这单的金额。
//
//   ③ **`group=completed` 同时包含 `CANCELLED`。**
//      §5.6.1 的 group↔status 映射把已取消归进 completed。必须按 `status`
//      显式排除，否则取消掉的单会被算进收入。
//
// 金额路径上读不懂的情形一律抛 `AppError`，绝不返回一个「差不多」的和：
// 已送达却没有 `deliveredAt`、`totalAmount` 缺失、求和溢出、超过翻页上限。
//
// 本文件不得出现强制解包与强制 try（门禁 G-01 的检查对象）。
// `Money` 的 init 是 failable，所有构造点都显式兜住。

import Foundation
import OnwayDomain

// MARK: - Live 实现

/// `CarryRepository` 的真实网络实现。
///
/// 与 `CarryRepositoryMock` 共用同一份协议签名，切换点只在依赖注入处
/// （`OnwayApp/AppDependencies.swift` 的 `.live` 分支）。
///
/// 线程模型：全部存储属性都是 `let` 且类型自身 `Sendable`，
/// 因此并发读取不需要锁。
public final class CarryRepositoryLive: CarryRepository {

    // MARK: - 常量

    /// 列表接口路径。**不带前导斜杠** —— `HTTPClient` 用
    /// `baseURL.appendingPathComponent(_:)` 拼接，带斜杠会拼出双斜杠。
    private static let ordersPath = "orders/mine"

    /// §5.6：`1 ≤ pageSize ≤ 20`，超过 20 服务端强制截断为 20。
    /// 取上限，把请求数压到最少。
    public static let maximumPageSize = 20

    /// 翻页上限。20 × 100 = 2000 单已完成订单。
    ///
    /// 超过这个量级说明要么用户在跑车队，要么服务端分页有问题；
    /// 无论哪种，**返回一个截断过的金额都是错的** —— 用户对账时
    /// 发现不了是客户端只翻了一部分。宁可让页面显示失败。
    ///
    /// 真到了这个量级，正确解法是后端加一个按 `delivered_at` 汇总的接口，
    /// 而不是把上限调大：那只是把问题推迟到下一个量级。
    public static let defaultMaximumPages = 100

    // MARK: - 依赖

    private let client: AuthenticatedHTTPClient
    private let pageSize: Int
    private let maximumPages: Int

    // MARK: - 初始化

    /// - Parameters:
    ///   - client: 已带认证的客户端。token 从 `AuthTokenStore` 现取，
    ///     仓储自己不碰 token。
    ///   - pageSize: 每页条数。夹在 `1...maximumPageSize`；越界取最近的合法值
    ///     而不是抛错 —— 这是构造参数，不是用户输入，让它在启动时崩掉没有意义。
    ///   - maximumPages: 翻页上限，见 `defaultMaximumPages`。
    public init(
        client: AuthenticatedHTTPClient,
        pageSize: Int = CarryRepositoryLive.maximumPageSize,
        maximumPages: Int = CarryRepositoryLive.defaultMaximumPages
    ) {
        self.client = client
        self.pageSize = min(max(pageSize, 1), CarryRepositoryLive.maximumPageSize)
        self.maximumPages = max(maximumPages, 1)
    }

    // MARK: - CarryRepository

    /// 指定月份的承运收益合计。
    ///
    /// - Parameter month: 要统计的月份区间，**由调用方给**（协议注释里说明了
    ///   为什么不在这一层推算：日历与时区的选择属于表现层）。
    /// - Returns: 该区间内已送达订单的 `totalAmount` 之和。币种取自第一笔金额，
  ///   之后每一笔都要与之相同，不同直接抛错（不同币种的分值不能相加）。
    /// - Throws: `AppError`。任何一处数据读不懂都抛错，不返回部分和。
    public func monthlyEarnings(in month: DateInterval) async throws -> Money {
        var page = 1
        var totalCents = 0
        /// 已累加金额的币种。第一笔时确定，之后每一笔都要与之相同。
        var summedCurrency: String?
        // 偏移分页在「边翻边变」的列表上会把边界行算两次：按 createdAt 倒序时，
        // 新订单插在最前面，后面每一页的窗口整体后移一格。服务端没有游标，
        // 客户端只能按 orderId 去重兜住「多算」。**少算**兜不住（取消会把行
        // 从前面的位置抽走），这是偏移分页的固有限制，已在报告里写明。
        var seenOrderIds = Set<String>()
        var expectedTotal: Int?

        while true {
            if page > maximumPages {
                // 不返回截断金额。宁可让页面显示失败、让用户重试，
                // 也不能显示一个少了几百块的「本月收益」。
                throw AppError.unexpected
            }

            let response = try await client.get(
                Self.ordersPath,
                query: Self.query(page: page, pageSize: pageSize),
                as: OrderPageDTO.self
            )
            // 首页的 total 是翻页终点。用第一页的值而不是每页更新：
            // 中途订单状态变化会让 total 抖动，跟着它走可能永远翻不到头。
            if expectedTotal == nil {
                expectedTotal = response.total
            }

            for item in response.items {
                guard seenOrderIds.insert(item.orderId).inserted else { continue }

                switch item.status {
                case .delivered:
                    guard let deliveredAt = item.deliveredAt else {
                        // 已送达却没有送达时刻 —— 无法判断归属月份。
                        // 跳过会少算，算进去会算错月，两者都是错的金额，
                        // 所以这里当作服务端违约。
                        throw AppError.createdButUnreadable
                    }
                    guard month.contains(deliveredAt) else { continue }
                    guard let amount = item.totalAmount else {
                        // §5.6.1：totalAmount 是必填。缺失时不能当 0 ——
                        // 「这单不值钱」和「这单的钱读不到」是两件事。
                        throw AppError.createdButUnreadable
                    }
                    // 币种必须全程一致。
                    //
                    // `Money` 的 `currencyCode` 默认是 MYR，如果这里不显式比对，
                    // 服务端将来引入非 MYR 的订单时，不同币种的分值会被直接
                    // 相加再标成 MYR —— 那不是舍入误差，是**完全错误的数字**，
                    // 而且没有任何地方会报错。
                    //
                    // 本期产品是马来西亚单币种，这条检查永远不会触发；
                    // 它的价值是在引入多币种的那一天，让问题在第一次请求时炸出来，
                    // 而不是先算错几个月的账。
                    if let currency = summedCurrency {
                        guard currency == amount.currencyCode else {
                            throw AppError.createdButUnreadable
                        }
                    } else {
                        summedCurrency = amount.currencyCode
                    }

                    let (sum, overflowed) = totalCents.addingReportingOverflow(amount.cents)
                    guard !overflowed else { throw AppError.createdButUnreadable }
                    totalCents = sum

                case .cancelled:
                    // 取消不是收益。刻意按状态显式跳过，而不是靠
                    // 「deliveredAt 为空」间接判断：规则要读得出来。
                    continue

                default:
                    // 请求的是 completed 组，收到 PENDING/ACTIVE 说明
                    // 后端没按 §5.6.1 的 group↔status 映射过滤。
                    // 静默跳过会让金额少算而无人知晓。
                    throw AppError.createdButUnreadable
                }
            }

            // 三种结束条件，任一成立就停：
            //   · 空页（`page` 超过末页时服务端返回 `items: []`，§5.6 明确不是错误）
            //   · 已经取满第一页报告的 total
            //   · 本页不足一页（末页）
            if response.items.isEmpty { break }
            if let expectedTotal, page * pageSize >= expectedTotal { break }
            if response.items.count < pageSize { break }

            page += 1
        }

        // 一单都没有时 `summedCurrency` 为 nil —— 那是「这个月没挣到钱」，
        // 用默认币种构造零值即可（零在哪个币种下都是零）。
        guard let money = Money(
            cents: totalCents,
            currencyCode: summedCurrency ?? "MYR"
        ) else {
            // `Money` 只拒绝负数分与空币种。求和的每一项都非负，
            // 所以走不到；写成 guard 是因为金额上的崩溃无法向用户解释。
            throw AppError.unexpected
        }
        return money
    }

    // MARK: - 查询参数

    /// 拼 `GET /orders/mine` 的查询串。
    ///
    /// `relationship` / `group` 的取值**必须全小写**（§5.6 / 07）：
    /// `carried` / `completed`。`OrderGroup` 的 rawValue 本身就是小写，
    /// 直接用它，不要自己写字符串字面量。
    private static func query(page: Int, pageSize: Int) -> [String: String] {
        [
            "relationship": OrderRelationship.carried.rawValue,
            "group": OrderGroup.completed.rawValue,
            "page": String(page),
            "pageSize": String(pageSize),
        ]
    }
}

// MARK: - DTO
//
// 只声明这个实现真正用到的字段。少声明一个字段就少一处会随服务端演进
// 失效的耦合；必填字段缺失则会在解码时报错 —— 这是想要的：
// 契约变了应该立刻知道，而不是拿到一堆 nil 继续算钱。
//
// 字段名与 JSON 键**完全同名**（camelCase）。`HTTPClient` 刻意没有设
// `keyDecodingStrategy`（BACKEND-SPEC §5.1：JSON 层用 camelCase，
// snake_case 只出现在数据库列），所以这里不需要做任何映射。

private struct OrderPageDTO: Decodable {
    let items: [OrderItemDTO]
    /// 回显请求值，≥ 1。
    let page: Int
    /// 1–20，被截断时回显 20。
    let pageSize: Int
    /// 满足 relationship + group 的总条数（不是本页条数）。
    let total: Int
}

private struct OrderItemDTO: Decodable {
    let orderId: String
    let status: OrderStatus
    /// 订单金额 `{cents, currencyCode}`。§5.6.1 列为必填，
    /// 但仍按可选解码，好让「缺失」落到本层一条明确的错误上。
    let totalAmount: Money?
    /// 送达时刻。**ISO 8601 解成 `Date`** —— `HTTPClient` 设了
    /// `dateDecodingStrategy`（同时接受带毫秒与不带毫秒），本层不用手工解析。
    let deliveredAt: Date?
}
