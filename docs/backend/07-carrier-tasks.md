# 07 · 承运任务与收益

> 承运方视角的「我正在送什么、我送过什么、我挣了多少」。字段定义复用 `06-orders.md`，本文件只写差异与聚合。

## 1. 职责边界

| 本文件负责 | 不负责（见别处） |
|---|---|
| 进行中任务列表、历史任务列表的**查询口径** | 订单摘要字段全集 → `06-orders.md` §4.3 |
| 29 页 `OrderProgressJob` 每个字段的**来源** | 详情字段 → `06-orders.md` §5.2 |
| `GET /carriers/me/earnings` 的契约与统计口径 | 状态推进/取消 → `06-orders.md` §7/§8 |
| 收益与订单金额的口径关系 | `totalAmount` 的定义 → `10-data-dictionary.md` §15 |
| 客户端翻页聚合的兜底口径 | 信封、分页、金额格式 → `00-conventions.md` |

## 2. 接口清单

| 方法 | 路径 | 鉴权 | 成功 | 用途 |
|---|---|---|---|---|
| GET | `/orders/mine?relationship=carried&group=active` | Bearer | `200` | 进行中任务 |
| GET | `/orders/mine?relationship=carried&group=completed` | Bearer | `200` | 历史任务 |
| GET | `/carriers/me/earnings?from=...&to=...` | Bearer | `200` | 收益汇总（**新增**） |

前两个复用 `06-orders.md` §4，本文件只写承运方视角的用法，**不重复字段表**。

## 3. 进行中任务

查询口径 + 29 页字段来源 + 聚合做法。

### 3.1 查询

```
GET /orders/mine?relationship=carried&group=active&page=1&pageSize=20
Authorization: Bearer <accessToken>
```

`group=active` 含 `ACCEPTED` / `PICKED_UP` / `IN_TRANSIT`（`06-orders.md` §3.1）。
**要不要含 `PENDING`**：进行中任务页只显示「已接的单」，所以**不含** `PENDING`。若要「待接任务」另查 `group=pending`。

### 3.2 29 页 `OrderProgressJob` 字段来源

客户端 UI 模型：

| `OrderProgressJob` 字段 | 类型 | 来源 | 说明 |
|---|---|---|---|
| `orderNumber` | string | 列表 `items[].orderId` 或详情 `orderId` | 订单号，页副标题 |
| `status` | OrderStatus | 列表/详情 `status` | **页面上一切由它派生**：标题、hint、按钮文案 |
| `pickup` | string | 详情 `request.pickup.label`（列表 `request.pickup.label`） | 取件点名 |
| `dropoff` | string | 详情 `request.destination.label` | 送达点名 |
| `parcel` | string | `request.parcelName` + `request.weightKg` 拼接 | 如 `Birthday gift · 2 kg` |
| `collectCash` | Money? | 详情 `totalAmount`（推荐）或 `suggestedPrice` | 到付现金。**`totalAmount` 为 `null` 时不要当 0**，也不要拿 `suggestedPrice` 顶替（`10-data-dictionary.md` §15） |
| `senderName` | string | 详情 `senderName` 或 `request.sender.displayName` | 寄件人姓名（需详情扩展字段，见下） |
| `senderDetail` | string | `sender` 的评分等派生展示 | 如 `Sender · 4.9 ★`；由客户端拼，服务端给原始值 |
| `senderPhone` | string? | 详情 `counterpartyPhone`（掩码） | **接单后**才下发（Q6）；`null` 时界面不渲染 Call 行 |
| `arrivalText` | string? | 详情 `updatedAt`/预计到达派生 | 只有 `IN_TRANSIT` 的 hint 用得上；服务端可给 `arrivalAt`（新增） |

**需要的详情扩展字段**（在 `06-orders.md` §5.2 已列为「新增（客户端待接）」）：`senderName`、`counterpartyPhone`、`totalAmount`、`carrier` 对象。本文件引用它们，不重复定义。

### 3.2.1 29 页数据聚合（推荐做法）

```
1. 进入 29 页: GET /orders/{id}  → 拿全量详情（含 counterpartyPhone、totalAmount）
2. 点「我已取到包裹」: PATCH /orders/{id}/status {status:"PICKED_UP"}
3. 响应 {order, historyEvent} 里的 order 就是最新 detail → 直接回写本页，不再 GET 一次
```

**推进响应必须带最新 detail**（`06-orders.md` §7.2）：否则每次推进都要多一次 GET，且两次请求之间状态可能又变了。

### 3.3 错误

同 `06-orders.md` §4.6（400/401/500）。

## 4. 历史任务

```
GET /orders/mine?relationship=carried&group=completed&page=1&pageSize=20
```

含 `DELIVERED` / `CANCELLED`。UI 上要能区分这两者（一个「已送达」、一个「已取消」），**不要都画成完成**。
历史卡片若要显示金额，用 `totalAmount`（`DELIVERED` 有值、`CANCELLED` 为 `null`）。

## 5. `GET /carriers/me/earnings`（新增）

收益汇总。口径是这个接口最容易实现错的部分，见 §5.3。

### 5.1 请求

| 参数 | 类型 | 必填 | 说明 | 校验 |
|---|---|---|---|---|
| `from` | string | 是 | 区间起点，ISO 8601 UTC 带 `Z`（如 `2026-12-01T00:00:00Z`） | 格式非法 → 400 |
| `to` | string | 是 | 区间终点，同上 | 格式非法 → 400；`from > to` → 400；`from == to` → 允许（返回 0） |

无身份参数：承运人恒为 token 的 `sub`。传 `carrierId` 静默忽略。

### 5.2 响应

| 字段 | 类型 | 必返 | 说明 |
|---|---|---|---|
| `total` | Money | 是 | 区间内收益合计 `{cents, currencyCode}` |
| `deliveryCount` | integer | 是 | 区间内完成的送达单数 |
| `period` | object | 是 | `{from, to}` 回显（规范化成 UTC 带 `Z`） |
| `cashCollected` | Money | 否（新增，客户端待接） | 到付现金合计，用于对账 |

> **本期客户端只消费 `total`**：客户端 `CarryRepository.monthlyEarnings(in:) -> Money`
> 只取 `total` 一个字段，`deliveryCount` / `period` / `cashCollected` 可正常返回但会被忽略。
> 服务端**不要因此省略**它们（是稳定契约，后续客户端会接），也不要改变 `total` 的含义。
> 客户端协议将来换成 `EarningsSummary` 时直接读全部字段，接口形状不必再改。

```json
{
  "total": { "cents": 18900, "currencyCode": "MYR" },
  "deliveryCount": 3,
  "period": { "from": "2026-12-01T00:00:00Z", "to": "2026-12-31T23:59:59Z" },
  "cashCollected": { "cents": 18900, "currencyCode": "MYR" }
}
```

### 5.3 统计口径（写死，实现与测试都按这个）

| # | 规则 |
|---|---|
| 1 | **按 `deliveredAt` 归期**，不是 `createdAt`：11 月下单、12 月送达的单算 12 月（钱是送达时才算挣到） |
| 2 | **按承运人过滤**：`orders.carrier_user_id = sub`，只看本人 |
| 3 | **只统计 `DELIVERED`**：`PENDING`/`ACCEPTED`/`PICKED_UP`/`IN_TRANSIT`/`CANCELLED` 全部不计 |
| 4 | **金额用订单金额**（`totalAmount`），不用 `suggestedPrice`：建议价可空且是估价，加总会把「还没定的价」算成收入 |
| 5 | **`null` 金额不计入合计，但单独计数**：`totalAmount` 为 `null` 的已送达单（创建时路线服务失败）不计金额、仍计入 `deliveryCount`，并建议在响应里加 `unpricedDeliveryCount`（新增）让客户端能提示「N 单金额未知」。**绝不能当 0** |
| 6 | **取消不计**：`CANCELLED` 不进 `deliveryCount`、不进 `total` |
| 7 | **时区与边界**：区间是 **UTC 半开区间 `[from, to)`**，`from` 含、`to` 不含。客户端传的 `Z` 时间一律按 UTC 解释，不按服务器本地时区 |
| 8 | **币种一致**：本期单币种 `MYR`；若出现多币种，不得相加，按 `currencyCode` 分组或报 500 并留日志 |
| 9 | **权限只本人**：不接受任何指定他人的参数 |

**SQL 口径参考**（实现者可直接对照）：

```sql
SELECT SUM(o.suggested_price_cents)           AS total_cents,     -- = totalAmount，同源，见下
       COUNT(*)                             AS delivery_count,   -- 全部已送达（含金额未知）
       SUM(o.suggested_price_cents IS NULL)  AS unpriced_count   -- 金额未知单数，别当 0
  FROM orders o
 WHERE o.carrier_user_id = :sub
   AND o.status         = 'DELIVERED'
   AND o.delivered_at  >= :from
   AND o.delivered_at  <  :to;
```

**关于 `suggested_price_cents` 与 `totalAmount`**：两者**同源**（`totalAmount` 非空时恒等于 `suggestedPrice`，见 `10-data-dictionary.md` §15），所以用 `suggested_price_cents` 求和与正文「金额用 `totalAmount`」**不矛盾** —— 同一个数的两种叫法，不是两套口径。

但 `SUM` 的 `NULL` 语义要当心：`totalAmount` 为 `null` 的行会被静默跳过。这**正是** §5.3 规则 5 要的行为（不计金额），但必须**单独 `COUNT` 出来**（上面的 `unpriced_count`），否则「3 单里有 1 单金额未知」会显示成看起来完整的合计。

### 5.4 错误

| 码 | code | 条件 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | `from`/`to` 格式非法、`from > to`；`fieldErrors: [{field:"from"|"to", message:...}]` |
| 401 | `UNAUTHENTICATED` | 无 / 无效 token |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

### 5.5 兜底：后端未提供汇总时客户端怎么聚合

本版**定为提供该接口**。若后端暂时没有，客户端按下面口径翻页聚合，结果必须与服务端口径一致：

| 项 | 口径 |
|---|---|
| 数据源 | `GET /orders/mine?relationship=carried&group=completed&page=N&pageSize=20` 翻完全部页 |
| 过滤 | 只取 `status = DELIVERED` 且 `deliveredAt ∈ [from, to)` |
| 金额 | 累加 `totalAmount`；`null` 的跳过并计数 |
| 翻页上限 | 必须设上限（如 50 页 = 1000 单）并在超限时提示「数据过多，请缩小时间范围」，不得无限翻 |
| 失败语义 | 任一页失败 → 整体失败并提示重试，**不得返回部分求和的金额**（少算的钱看起来像真的） |
| 排序依赖 | 依赖列表 `created_at DESC`，所以聚合必须按 `deliveredAt` 再过一次，不能假设顺序 |

## 6. 依赖

| 依赖 | 关系 |
|---|---|
| `06-orders.md` | 列表/详情/推进的字段与规则的唯一来源 |
| `05-accept.md` | 接单后才进入进行中任务 |
| `10-data-dictionary.md` | `status` 六值、`Money` 结构、`totalAmount` 取值口径 |
| `00-conventions.md` | 分页、时间、金额、错误码 |

## 7. 验收清单

- [ ] 进行中列表只含 `ACCEPTED`/`PICKED_UP`/`IN_TRANSIT`，不含 `PENDING`/终态
- [ ] 历史列表含 `DELIVERED` 与 `CANCELLED`，UI 可区分
- [ ] 推进后响应里的 `order` 是最新 detail，页面不用再 GET
- [ ] 收益：11 月下单 12 月送达的单算在 12 月
- [ ] 收益：取消的单不计入金额与单数
- [ ] 收益：`totalAmount` 为 `null` 的送达单不计金额、仍计单数，不当 0
- [ ] 收益：`to` 那一刻的单**不计入**（`[from, to)` 半开）
- [ ] 收益：`from > to` → 400 且 `fieldErrors` 指向字段
- [ ] 收益：别人的单不计入（只按 `sub`）
