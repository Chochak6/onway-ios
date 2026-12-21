# 06 · 订单（列表 / 详情 / 时间线 / 推进 / 取消）

> 订单是「一次寄送业务」的账本主体。本文件覆盖 5 个接口与订单全生命周期。

## 1. 职责边界

| 本文件负责 | 不负责（见别处） |
|---|---|
| `GET /orders/mine`、`GET /orders/{id}`、`GET /orders/{id}/history`、`PATCH /orders/{id}/status`、`POST /orders/{id}/cancel` | 接单、写 `carrier_user_id` → `05-accept.md` |
| 订单状态六值、生命周期、两视角字段差异 | 匹配候选与分数 → `04-matching.md` |
| 时间线（只追加）的写入与读取 | 承运任务页（进行中/历史/收益）→ `07-carrier-tasks.md` |
| 并发的乐观校验、事务边界 | 信封、分页、金额、时间格式 → `00-conventions.md` |

## 2. 接口清单

| 方法 | 路径 | 鉴权 | 成功 | 用途 |
|---|---|---|---|---|
| GET | `/orders/mine` | Bearer | `200` | 我的订单（分页、可按关系与状态组过滤） |
| GET | `/orders/{id}` | Bearer | `200` | 订单详情 |
| GET | `/orders/{id}/history` | Bearer | `200` | 订单时间线（状态历史） |
| PATCH | `/orders/{id}/status` | Bearer | `200` | 承运方推进状态 |
| POST | `/orders/{id}/cancel` | Bearer | `200` | 寄件方取消订单 |

## 3. 订单状态总览

三个小节：状态值、合法流转（恰好 6 对）、生命周期与两视角差异。

### 3.1 六个状态值

| 值 | 中文 | 终态 | `group` 归属 |
|---|---|---|---|
| `PENDING` | 等待接单 | 否 | `pending` |
| `ACCEPTED` | 已接单 | 否 | `active` |
| `PICKED_UP` | 已取件 | 否 | `active` |
| `IN_TRANSIT` | 运输中 | 否 | `active` |
| `DELIVERED` | 已送达 | **是** | `completed` |
| `CANCELLED` | 已取消 | **是** | `completed` |

**只有这六个值**。`MATCHED` / `COMPLETED` 等不是状态（`hasCandidates` 是派生标志，`DELIVERED` 才是「完成」）。

### 3.2 合法流转：**恰好 6 对**

权威来源：客户端 `OrderStateMachine.legalTransitions`。

| # | from | to | 谁触发 | 入口 |
|---|---|---|---|---|
| 1 | `PENDING` | `ACCEPTED` | 任何非寄件方的合格账号 | `POST /delivery-requests/{id}/accept`（`05-accept.md`） |
| 2 | `PENDING` | `CANCELLED` | 寄件方 | `POST /orders/{id}/cancel` |
| 3 | `ACCEPTED` | `PICKED_UP` | 被指派承运方 | `PATCH /orders/{id}/status` |
| 4 | `ACCEPTED` | `CANCELLED` | 寄件方 | `POST /orders/{id}/cancel` |
| 5 | `PICKED_UP` | `IN_TRANSIT` | 被指派承运方 | `PATCH /orders/{id}/status` |
| 6 | `IN_TRANSIT` | `DELIVERED` | 被指派承运方 | `PATCH /orders/{id}/status` |

**其余 30 对全部非法**（6×6=36 格全覆盖）。判据是「目标 = 当前状态的唯一后继」，不是「目标在白名单里」。

### 3.3 生命周期

```
PENDING ──accept──> ACCEPTED ──PATCH──> PICKED_UP ──PATCH──> IN_TRANSIT ──PATCH──> DELIVERED（终态）
   │                    │
   └──cancel────────────┴──cancel──> CANCELLED（终态）
```

**承运方没有退出路径**：接受之后不能取消。承运方想退出只能「不接受」。

### 3.4 两视角字段差异

| 字段 | 寄件方看 | 承运方看 | 无关第三方 |
|---|---|---|---|
| 订单主体、状态、时间线 | 可见 | 可见 | **不可见（404）** |
| `carrier`（承运方信息） | 接单后可见 | 自己可见 | — |
| `counterpartyPhone` | 接单后（承运方电话，掩码） | 接单后（寄件方电话，掩码） | 不返回 |
| `suggestedPrice` | 可见 | 可见 | — |
| 候选 / `canViewMatches` | 仅 `PENDING` | 不适用 | — |

## 4. `GET /orders/mine`

订单列表。字段表以客户端 `OrderListItemDTO` 的 Codable key 为准。

### 4.1 请求

| 参数 | 类型 | 必填 | 默认 | 取值 | 校验 |
|---|---|---|---|---|---|
| `relationship` | string | 否 | `all` | `sent` / `carried` / `all` | 枚举外 → 400 |
| `group` | string | 否 | `pending` | `pending` / `active` / `completed` | 枚举外 → 400 |
| `page` | integer | 否 | 1 | ≥ 1 | `< 1` 或小数 → 400 |
| `pageSize` | integer | 否 | 20 | 1–20 | `< 1` → 400；**> 20 按 20 截断，不报错** |

`group` 与状态映射（与 §3.1 一致）：`pending` = `PENDING`；`active` = `ACCEPTED`/`PICKED_UP`/`IN_TRANSIT`；`completed` = `DELIVERED`/`CANCELLED`。

**`relationship=all` 是客户端枚举值**：语义为「我参与的全部」（`sender_user_id = me OR carrier_user_id = me`）。服务端**必须**支持它；不支持而返回 400 会让客户端默认查询直接失败。

> **`group` 大小写（写死）**：
> - **入参**：服务端**大小写不敏感**，`pending` 与 `PENDING` 等价（同理 `active`/`ACTIVE`、`completed`/`COMPLETED`）。客户端协议 rawValue 是小写、发请求时 `uppercased()`，两侧任一改动都不该断。
> - **出参与日志**：需要回显或记录 `group` 时**统一大写**（`PENDING` / `ACTIVE` / `COMPLETED`），不要一半小写一半大写。
> - **`relationship` 不同**：它是小写 `sent` / `carried` / `all`，服务端按小写接受（大小写不敏感也不应拒绝）。
> - **状态值本身永远大写**（`PENDING`…`CANCELLED`），`group` 只是查询维度，两者不要混。

身份参数（`userId` / `senderId` / `carrierId`）**不接受**：传了静默忽略，「我是谁」只从 token 推导。

### 4.2 响应

信封：`{ items, page, pageSize, total }`。

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `items` | array | 是 | 订单摘要数组，可为空 |
| `page` | integer | 是 | 回显实际页码 |
| `pageSize` | integer | 是 | 回显实际页大小（被截断时为 20） |
| `total` | integer | 是 | **过滤后**总条数，不是全表条数、不是本页条数 |

**空结果不是错误**：`200` + `items: []` + `total: 0`，不得返回 404 / 204。

### 4.3 订单摘要 `OrderItemDTO`（列表项）

| 字段 | 类型 | 必返 | 可空 | 说明 |
|---|---|---|---|---|
| `orderId` | string | 是 | 否 | 订单 ID |
| `requestId` | string | 是 | 否 | 对应寄件请求 ID |
| `status` | string | 是 | 否 | 六值之一 |
| `hasCandidates` | boolean | 是 | 否 | 派生标志，**不是状态** |
| `carrierId` | string | 是（键必须在） | **是** | `PENDING` 时为 `null`，其余非终态必非空 |
| `senderId` | string | 是 | 否 | 服务端派生 |
| `createdAt` | string | 是 | 否 | ISO 8601 UTC 带 `Z` |
| `suggestedPrice` | object | 是（键必须在） | **是** | `Money` 或 `null`（路线服务失败 / 未定价） |
| `request` | object | 是 | 否 | 请求快照，见 §4.4 |

**`carrierId` 的双层可选问题（写死）**：客户端 `OrderListItemDTO` 用 `container.contains` 区分「键缺失」与「显式 `null`」。
- **键必须始终存在**；无承运方时值为 `null`。
- 「键缺失」被客户端判为**服务端违约**。所以不要用「省略字段」表达空。

**`suggestedPrice` 同理**：键必须在，值可为 `null`。

#### 必填性总则（`requestId` / `senderId` / `hasCandidates` / `updatedAt` / `request`）

上表「必返 = 是」的字段，**服务端必须每次都发**。客户端把它们解成可选（`String?` / `Bool?`）**只是容错**，不是许可：

| 字段 | 规格 | 客户端解码 | 缺失时客户端行为 |
|---|---|---|---|
| `requestId` | 必返 | `String?` | `RequiredOrderFields` 校验抛错 |
| `senderId` | 必返 | `String?` | 同上 |
| `hasCandidates` | 必返 | `Bool?` | 同上 |
| `updatedAt`（详情） | 必返 | `String?` | 同上 |
| `request`（列表） | 必返 | `RequestSnapshotDTO?` | 同上 |

**「缺失 = 服务端违约」**。可选解码存在的理由是「不要把一次解码失败放大成整页崩溃」，不是「可以不发」。后端不要因为看到 `String?` 就省字段。

> 注：`carrierId` 与 `suggestedPrice` 是**另一种**情况 —— 键必在、值可为 `null`（见上），不要和本节混为一谈。

### 4.4 `request` 快照

| 字段 | 类型 | 必返 | 说明 |
|---|---|---|---|
| `requestId` | string | 是 | |
| `parcelName` | string | 是 | |
| `parcelType` | string | 是 | 见 `10-data-dictionary.md` |
| `weightKg` | integer | 是 | 1–500 |
| `pickup` | object | 是 | `{latitude, longitude, label}` |
| `destination` | object | 是 | 同上 |
| `createdAt` | string | 是 | ISO 8601 UTC |

### 4.5 排序与分页

- **排序写死**：`created_at DESC, order_id DESC`。第二列是稳定排序兜底，缺少它翻页会重复或漏项。
- `total` 与列表用**完全相同**的 `WHERE`（同用户、同 `relationship`、同 `group`）。
- `page` 超过末页 → `200` + `items: []`，`total` 不变（不是 400、不是 404）。

### 4.6 错误

| 码 | code | 条件 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | 枚举非法 / 页码越界 / 小数 |
| 401 | `UNAUTHENTICATED` | 无 / 无效 token |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

### 4.7 示例

```json
{
  "items": [
    {
      "orderId": "GP-20261221-0001",
      "requestId": "REQ-20261221-0001",
      "status": "ACCEPTED",
      "hasCandidates": true,
      "carrierId": "U-b2c3d4e5",
      "senderId": "U-a1b2c3d4",
      "createdAt": "2026-12-21T02:15:00Z",
      "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
      "request": {
        "requestId": "REQ-20261221-0001",
        "parcelName": "Contract envelope",
        "parcelType": "DOCUMENT",
        "weightKg": 1,
        "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
        "createdAt": "2026-12-21T02:15:00Z"
      }
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

## 5. `GET /orders/{id}`（新增）

客户端已在调用（`OrderRepositoryLive.fetchOrderDetail`），但旧契约没有它。

### 5.1 请求

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | string | 是 | `orderId`，不透明字符串。客户端做路径转义，服务端不得解析格式 |

### 5.2 响应 `OrderDetailDTO`

| 字段 | 类型 | 必返 | 可空 | 说明 |
|---|---|---|---|---|
| `orderId` | string | 是 | 否 | |
| `requestId` | string | 是 | 否 | |
| `status` | string | 是 | 否 | 六值之一 |
| `hasCandidates` | boolean | 是 | 否 | 派生 |
| `carrierId` | string | 是（键必须存在） | **是** | 无承运方为 `null` |
| `senderId` | string | 是 | 否 | |
| `createdAt` | string | 是 | 否 | ISO 8601 UTC |
| `suggestedPrice` | object | 是（键必须存在） | **是** | `Money` 或 `null` |
| `updatedAt` | string | 是 | 否 | 任何状态变更都要更新 |
| `history` | array | 否 | 是 | 内嵌时间线，元素同 §6.3。**与 `/history` 接口同源同序** |
| `deliveredAt` | string | 否 | 是 | 仅 `DELIVERED` 有值 |
| `cancelledAt` | string | 否 | 是 | 仅 `CANCELLED` 有值 |
| `cancelReason` | string | 否 | 是 | 取消原因，来自取消请求的 `reason` |

**客户端实际只解上面这些键**。下面是**新增（客户端待接）**的扩展字段，本期可选下发、不得替代上面的必返字段：

| 字段 | 类型 | 状态 | 说明 |
|---|---|---|---|
| `statusText` | string | 新增（客户端待接） | 状态展示文案，客户端可本地化时不要下发 |
| `pickupLabel` / `dropoffLabel` | string | 新增（客户端待接） | 取送点展示名；客户端目前自己拼 |
| `cargoName` / `serviceType` / `weightText` | string | 新增（客户端待接） | 展示摘要 |
| `totalAmount` | object | 新增（客户端待接） | `Money` 或 `null`，口径见 `10-data-dictionary.md` §15 |
| `collectCash` | object | 新增（客户端待接） | 到付现金 `Money` |
| `carrier` | object | 新增（客户端待接） | `{carrierId, displayName, rating, vehicleModel, plateNumber, counterpartyPhone}` |
| `counterpartyPhone` | string | 新增（客户端待接） | 对方电话，**掩码**，接单后才有（Q6） |

> 字段名以客户端 Codable key 为准。客户端没接的字段加了也不算违约（Decodable 忽略未知键），但**不能**改名或替换已解字段。

### 5.3 角色与可见性（防枚举，写死）

| 角色 | 判据 | 返回 |
|---|---|---|
| 寄件方 | `sender_user_id = sub` | `200` 全量 |
| 承运方 | `carrier_user_id = sub` | `200` 全量 |
| 无关第三方 | 都不是 | **`404 ORDER_NOT_FOUND`** |

**选 404 不选 403**：403 等于确认「这个订单存在，只是你不能看」，可用于枚举。404 把「不存在」与「无权」压成同一响应，且与 `GET /delivery-requests/{id}` 的口径一致（`04-matching.md`）。客户端两者都映射成 `.notFound`，行为无差别。

`counterpartyPhone` 规则（Q6）：**接单前不返回或为 `null`**；接单后返回**掩码**（如 `+60 12-*** 6789`），永不返回完整号码。候选中不给电话。

### 5.4 错误

| 码 | code | 条件 |
|---|---|---|
| 401 | `UNAUTHENTICATED` | 无 / 无效 token |
| 404 | `ORDER_NOT_FOUND` | 不存在**或**无权查看（不区分） |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

### 5.5 示例

```json
{
  "orderId": "GP-20261221-0001",
  "requestId": "REQ-20261221-0001",
  "status": "ACCEPTED",
  "hasCandidates": true,
  "carrierId": "U-b2c3d4e5",
  "senderId": "U-a1b2c3d4",
  "createdAt": "2026-12-21T02:15:00Z",
  "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
  "updatedAt": "2026-12-21T02:20:00Z",
  "history": [
    {
      "fromStatus": "PENDING",
      "toStatus": "ACCEPTED",
      "at": "2026-12-21T02:20:00Z",
      "actorId": "U-b2c3d4e5",
      "note": null
    }
  ]
}
```

## 6. `GET /orders/{id}/history`（新增）

时间线读取接口。与详情内嵌 `history` 同源同序。

### 6.1 用途与关系

时间线的**独立读取接口**。详情里的 `history` 内嵌字段与它**同源**：
- 需要订单主体 + 少量事件 → 用详情的内嵌 `history`
- 只需要时间线、或要分页/完整历史 → 用本接口

两者数据必须一致（同一张表、同一排序），不得一套裁剪一套全量。

### 6.2 请求

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | string | 是 | `orderId` |

权限与详情相同（寄件方 / 承运方 200，无关第三方 404）。

### 6.3 响应

信封：`{ items: [StatusHistoryEvent], page, pageSize, total }`（与其它列表统一；本期不要求分页，可返回全部并把 `pageSize` 设为实际条数）。

| 字段 | 类型 | 必返 | 可空 | 说明 |
|---|---|---|---|---|
| `orderId` | string | 是 | 否 | |
| `fromStatus` | string | 是 | 否 | 变更前状态。**首条（创建事件）也必须给非空值，用 `PENDING` 兜底，不要写 `null`** |
| `toStatus` | string | 是 | 否 | 变更后状态 |
| `at` | string | 是 | 否 | ISO 8601 UTC 带 `Z`，精确到秒 |
| `actorId` | string | 是 | 是 | 操作者用户 ID；系统动作为 `null` |
| `note` | string | 否 | 是 | 备注 / 取消原因 |

**排序写死：按 `at` 正序（早的在前）**。理由：客户端 `updateStatus` 取 `history.last` 当「刚追加的那条」，倒序会让它取到最旧的一条。同秒冲突时按插入顺序（`history_id ASC`）兜底。

**至少一条**：订单创建即写一条创建事件。空数组只允许出现在「历史表被清了」这种故障态，不得作为正常返回。

> **首条的 `fromStatus` 用 `PENDING` 兜底（写死）**：客户端 `HistoryItemDTO.fromStatus` 是**非可选** `String`，
> 给 `null` 会解码失败、整条时间线都读不出来。创建事件的语义是「从无到 `PENDING`」，
> 用 `fromStatus = PENDING`、`toStatus = PENDING`（`note` 可写 `"order created"`）表达，
> 语义上略糙但可读、且不会崩。**不要写 `null`，也不要省略这个键。**
> 客户端若将来改可选，可再放开；在此之前服务端按本节执行。

### 6.4 错误

| 码 | code | 条件 |
|---|---|---|
| 401 | `UNAUTHENTICATED` | 无 / 无效 token |
| 404 | `ORDER_NOT_FOUND` | 不存在或无权（不区分） |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

### 6.5 示例

```json
{
  "items": [
    {
      "orderId": "GP-20261221-0001",
      "fromStatus": "PENDING",
      "toStatus": "PENDING",
      "at": "2026-12-21T02:15:00Z",
      "actorId": "U-a1b2c3d4",
      "note": null
    },
    {
      "orderId": "GP-20261221-0001",
      "fromStatus": "PENDING",
      "toStatus": "ACCEPTED",
      "at": "2026-12-21T02:20:00Z",
      "actorId": "U-b2c3d4e5",
      "note": null
    }
  ],
  "page": 1,
  "pageSize": 2,
  "total": 2
}
```

## 7. `PATCH /orders/{id}/status`

承运方推进状态。请求字段名以客户端 `StatusBody` 为准。

### 7.1 请求

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | string | 是 | 路径参数 `orderId` |
| `status` | string | 是 | 目标状态，六值之一 |
| `remark` | string | 否 | 备注，≤ 200 字符，写入时间线 `note` |

> **字段名以客户端为准：是 `status`，不是 `to`。** 客户端 `StatusBody` 编码 `{ "status": ..., "remark": ... }`。
> 服务端若只接 `to` 会全部 400。为兼容旧文档，服务端可同时接受 `to` 作为别名，但**响应与文档以 `status` 为准**，客户端不改。

### 7.2 响应

**定稿：`{ order, historyEvent }` 包装对象**（客户端 `StatusUpdateResult` 的声明形状）。

| 字段 | 类型 | 必返 | 说明 |
|---|---|---|---|
| `order` | object | 是 | 最新订单详情，字段同 §5.2（**必须是更新后的状态**），**且必须内嵌完整 `history` 数组** |
| `historyEvent` | object | 是 | 本次追加的事件，字段同 §6.3 |

**`order` 必须是完整的详情形状**：客户端推进成功后用它回写详情、列表与首页进度卡。只回 `{orderId, status}` 会让客户端无法更新界面。

> **客户端行为注（实现方必读，不是可选项）**
>
> 客户端 `OrderRepositoryLive.updateStatus`（`mobile_app/Sources/OnwayData/OrderRepositoryLive.swift:166-190`）
> 的声明返回类型是 `StatusUpdateResult`，但**它从响应体里解的是订单详情本体** `OrderDetailDTO`，
> 然后自己取 `history.last` 造出 `historyEvent`：
>
> ```swift
> let updated: OrderDetailDTO = try await client.patch(..., as: OrderDetailDTO.self)
> let event = Self.lastHistoryEvent(from: updated) ?? StatusHistoryEvent(...)
> return StatusUpdateResult(order: summary, historyEvent: event)
> ```
>
> 也就是说：**`historyEvent` 这个键客户端并不读，它读的是 `order` 里的 `history`**。
> 因此后端必须做到：
>
> 1. 返回 `{ order, historyEvent }` 包装（本规格的形状）；
> 2. `order` 内嵌**完整且正序**的 `history`（含本次新增那条，且它在**最后**）；
> 3. `historyEvent` 照常给（将来客户端会直接读它，现在忽略）。
>
> 若只返回 `historyEvent` 而 `order.history` 为空或缺失，客户端会用自己拼的兜底事件
> （`actorId` 为空串、`at` 取 `updatedAt`），**审计信息就是错的**。
> **不要**改成「只返回详情本体」：包装对象是契约，客户端解包逻辑不应因后端形状而改。

### 7.3 业务规则

1. 鉴权 → 401。
2. 订单不存在 → 404 `ORDER_NOT_FOUND`。
3. **仅被指派的承运方**可推进：`carrier_user_id ≠ sub` → 403 `NOT_ASSIGNED_CARRIER`（含寄件方本人）。
4. 目标值不在六值内 → 400 `VALIDATION_FAILED`，`fieldErrors: [{field:"status", message:...}]`。
5. 状态机判定（§3.2）：非法 → 409 `ILLEGAL_STATUS_TRANSITION` + `currentState`；同状态也算非法（不幂等）。
6. 同状态重复推进 → 409，**不得静默 200**。
7. `remark` > 200 → 400。
8. 条件更新 + 追加时间线（同事务）；送达时写 `deliveredAt`。
9. 返回最新详情 + 事件。

**并发乐观校验**：`UPDATE ... WHERE order_id=:id AND status=:fromStatus`，影响行数 0 → 409 + 最新 `currentState`（说明别处已改）。

### 7.4 错误

| 码 | code | 条件 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | `status` 非法值 / `remark` 超长 |
| 401 | `UNAUTHENTICATED` | 无 / 无效 token |
| 403 | `NOT_ASSIGNED_CARRIER` | 非被指派承运方（含寄件方） |
| 404 | `ORDER_NOT_FOUND` | 订单不存在 |
| 409 | `ILLEGAL_STATUS_TRANSITION` | 跳步 / 回退 / 终态 / 同状态；带 `currentState` |
| 500 | `INTERNAL_ERROR` | 未预期异常（含死锁重试耗尽） |

### 7.5 示例

请求：

```json
{ "status": "PICKED_UP", "remark": "Picked up at 14:20" }
```

响应（`order` 省略部分键）：

```json
{
  "order": {
    "orderId": "GP-20261221-0001",
    "requestId": "REQ-20261221-0001",
    "status": "PICKED_UP",
    "hasCandidates": true,
    "carrierId": "U-b2c3d4e5",
    "senderId": "U-a1b2c3d4",
    "createdAt": "2026-12-21T02:15:00Z",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
    "updatedAt": "2026-12-21T06:20:00Z",
    "history": []
  },
  "historyEvent": {
    "orderId": "GP-20261221-0001",
    "fromStatus": "ACCEPTED",
    "toStatus": "PICKED_UP",
    "at": "2026-12-21T06:20:00Z",
    "actorId": "U-b2c3d4e5",
    "note": "Picked up at 14:20"
  }
}
```

## 8. `POST /orders/{id}/cancel`

寄件方取消。响应形状以客户端解码的 `OrderDetailDTO` 为准。

### 8.1 请求

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | string | 是 | 路径参数 `orderId` |
| `reason` | string | 否 | 取消原因，≤ 200，写入时间线 `note` 与详情 `cancelReason` |

客户端 `CancelBody.reason` 是**非可选 String**，但「不传整个 body」也被支持（`reason` 为 nil 时不带请求体）。服务端：**`reason` 可缺省**，缺省时 `note = null`。

> **口径对齐**：卡面说 `{ reason? }`，客户端类型是非可选但在 `nil` 时**不带 body**。两种写法服务端都要接受（无 body / `{}` / `{"reason":"..."}`），语义相同。**不要**把 `{"reason": ""}` 当作「没填理由」——空字符串是用户明确清空，按有值处理（落 `""`）。

### 8.2 响应

**返回订单详情形状**（客户端 `cancelOrder` 解码 `OrderDetailDTO`，不是 `OrderSummary`）。

字段同 §5.2，`status = CANCELLED`，并带：
- `cancelledAt`：取消时刻
- `cancelReason`：`reason` 原值（未传为 `null`）
- `carrierId`：**恒为 `null`**（取消时置空 `carrier_user_id`）
- `history`：至少含本次取消事件

### 8.3 业务规则

| # | 规则 |
|---|---|
| 1 | 鉴权 → 401 |
| 2 | 订单不存在 → 404 `ORDER_NOT_FOUND` |
| 3 | **仅寄件方**可取消：`sender_user_id ≠ sub` → 403 `NOT_ORDER_SENDER`（承运方也不行） |
| 4 | 可取消状态：`PENDING` / `ACCEPTED` |
| 5 | `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` → 409 `CANCELLATION_NOT_ALLOWED` + `currentState` |
| 6 | 已 `CANCELLED` 再取消 → 409 `ILLEGAL_STATUS_TRANSITION` + `currentState`（不幂等返回 200） |
| 7 | 条件更新 `... WHERE status IN ('PENDING','ACCEPTED') AND sender_user_id=:me`；同时 `carrier_user_id = NULL`、`version+1` |
| 8 | 追加时间线（`from_status` = 取消前状态、`to_status = CANCELLED`、`note = reason`）同事务 |
| 9 | `reason` > 200 → 400 |

**释放指派**：`carrier_user_id = NULL` 是必须的，漏掉会违反「`CANCELLED` 必须无承运方」的约束，写入失败变 500。原承运方信息保留在时间线里，不丢。

**归 `completed`**：`CANCELLED` 属 `completed` 组（§3.1），取消后在 `GET /orders/mine?group=completed` 可查。取消是改状态，**不删订单行**。

### 8.4 错误

| 码 | code | 条件 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | `reason` 超长 |
| 401 | `UNAUTHENTICATED` | 无 / 无效 token |
| 403 | `NOT_ORDER_SENDER` | 非寄件方（含承运方） |
| 404 | `ORDER_NOT_FOUND` | 订单不存在 |
| 409 | `CANCELLATION_NOT_ALLOWED` | 已取件及之后；带 `currentState` |
| 409 | `ILLEGAL_STATUS_TRANSITION` | 已取消再取消；带 `currentState` |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

### 8.5 示例

请求：

```json
{ "reason": "Sender cancelled before carrier pickup" }
```

响应（节选）：

```json
{
  "orderId": "GP-20261221-0001",
  "requestId": "REQ-20261221-0001",
  "status": "CANCELLED",
  "hasCandidates": false,
  "carrierId": null,
  "senderId": "U-a1b2c3d4",
  "createdAt": "2026-12-21T02:15:00Z",
  "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
  "updatedAt": "2026-12-21T07:12:00Z",
  "cancelledAt": "2026-12-21T07:12:00Z",
  "cancelReason": "Sender cancelled before carrier pickup"
}
```

## 9. 并发与事务

| 场景 | 要求 |
|---|---|
| 两个承运方同时 accept | 只 1 个成功（`05-accept.md` 条件更新） |
| 推进与取消同时发生 | 都用 `WHERE status = :fromStatus` 条件更新，输的一方 409 + `currentState` |
| 状态更新 + 写历史 | **同一事务**，否则审计链断裂 |
| 死锁 | 最多重试 2 次，仍失败 → 500 |
| 读接口 | 不加锁；`hasCandidates` 实时 `EXISTS`，不读冗余列 |

## 10. 依赖

| 依赖 | 关系 |
|---|---|
| `01-auth-session.md` | 鉴权与 `sub` 派生 |
| `02-sender-requests.md` | `request` 快照的来源结构 |
| `05-accept.md` | `PENDING → ACCEPTED` 与 `carrier_user_id` 的写入点 |
| `07-carrier-tasks.md` | 本文件的列表与详情是它的数据来源 |
| `00-conventions.md` | 信封、分页、金额、时间、错误码总表 |

## 11. 验收清单

- [ ] 6 对合法流转全部 200，其余 30 对全部 409（36 格全覆盖单测）
- [ ] 非被指派方推进 → 403；寄件方推进 → 403
- [ ] 重复推进同状态 → 409，不是 200
- [ ] 取消后 `carrier_user_id` 为 `NULL`，详情 `carrierId` 为 `null`
- [ ] 取消后仍在 `group=completed` 列表里
- [ ] 无关第三方查详情/时间线 → 404（不是 403）
- [ ] `pageSize=50` 返回 `pageSize: 20`
- [ ] `carrierId` 键始终存在（`PENDING` 时为 `null`，不是缺键）
- [ ] 时间线正序，`history.last` 是刚追加的那条
- [ ] 409 全部带 `currentState`
