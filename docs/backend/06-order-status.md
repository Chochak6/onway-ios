# 订单状态：更新状态与取消

订单状态机只有六个状态、六条合法流转；状态更新走 `PATCH /orders/{id}/status`，取消走 `POST /orders/{id}/cancel`，两者都是「改状态 + 同事务追加一条历史」，从不删订单行。

> **依据**：`docs/api/BACKEND-SPEC.md` §6（状态机）、§7.8、§7.9、§8.2、§8.3、§8.4。
> 本文件是它的展开，冲突时以 `BACKEND-SPEC.md` 为准。
> 本文件之外的状态接口**不存在**：没有 `PUT /order/{id}/status`，没有 `DELETE /orders/{id}`，没有承运方的取消或退出接口。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| PATCH | /orders/{id}/status | 被指派的承运方推进订单状态（`ACCEPTED` → `PICKED_UP` → `IN_TRANSIT` → `DELIVERED`） |
| POST | /orders/{id}/cancel | 寄件方取消订单（仅 `PENDING` / `ACCEPTED` 可取消） |

两个接口共用同一个路径参数与同一个鉴权前提：**必须登录**，`id` 是 `orderId`（订单 ID），不是 `requestId`。

---

## 订单状态机（先读这一节，再看接口）

### 六个状态（§6.1）

| 值 | 含义 | 终态 |
|---|---|---|
| `PENDING` | 请求已创建，尚无承运方归属 | 否 |
| `ACCEPTED` | 承运方已接受，`carrier_user_id` 已写入 | 否 |
| `PICKED_UP` | 货物已被取走 | 否 |
| `IN_TRANSIT` | 运输中 | 否 |
| `DELIVERED` | 已送达 | **是** |
| `CANCELLED` | 已取消 | **是** |

> **不存在 `MATCHED`。** 「已匹配」不是订单生命周期的一环，而是派生显示标志 `hasCandidates`。
> **不存在 `COMPLETED`。** 已送达的正确写法是 `DELIVERED`。
>
> 这两个词一旦出现在数据库、代码或响应体里，即为契约违规。数据库层面用 `ENUM` 定义该列，写入非法值会被直接拒绝。

### 合法流转表（§6.2，只有以下 6 对）

| From | To | 谁可以触发 | 接口 |
|---|---|---|---|
| `PENDING` | `ACCEPTED` | 任何**非 sender** 的登录用户 | `POST /delivery-requests/{id}/accept` |
| `PENDING` | `CANCELLED` | 该订单的 **sender** | `POST /orders/{id}/cancel` |
| `ACCEPTED` | `PICKED_UP` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |
| `ACCEPTED` | `CANCELLED` | 该订单的 **sender** | `POST /orders/{id}/cancel` |
| `PICKED_UP` | `IN_TRANSIT` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |
| `IN_TRANSIT` | `DELIVERED` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |

### 36 格总览（6 × 6，30 格非法）

下表把「状态是否允许转」和「从哪个入口转」分开看。状态机允许、但入口不对的，同样返回 409。

| From \ To | `PENDING` | `ACCEPTED` | `PICKED_UP` | `IN_TRANSIT` | `DELIVERED` | `CANCELLED` |
|---|---|---|---|---|---|---|
| `PENDING` | ❌ 同状态 | ✅ accept 接口 | ❌ 跳步 | ❌ 跳步 | ❌ 跳步 | ✅ cancel 接口 |
| `ACCEPTED` | ❌ 回退 | ❌ 同状态 | ✅ PATCH | ❌ 跳步 | ❌ 跳步 | ✅ cancel 接口 |
| `PICKED_UP` | ❌ 回退 | ❌ 回退 | ❌ 同状态 | ✅ PATCH | ❌ 跳步 | ❌ `CANCELLATION_NOT_ALLOWED` |
| `IN_TRANSIT` | ❌ 回退 | ❌ 回退 | ❌ 回退 | ❌ 同状态 | ✅ PATCH | ❌ `CANCELLATION_NOT_ALLOWED` |
| `DELIVERED` | ❌ 终态 | ❌ 终态 | ❌ 终态 | ❌ 终态 | ❌ 同状态 | ❌ 终态 |
| `CANCELLED` | ❌ 终态 | ❌ 终态 | ❌ 终态 | ❌ 终态 | ❌ 终态 | ❌ 同状态 |

「✅ accept 接口」「✅ cancel 接口」两格**不属于本文件的两个接口**：承运方接单在 `05-delivery-accept.md`，寄件方取消走本文件的 cancel。**`PATCH /orders/{id}/status` 只承担三格**：`ACCEPTED → PICKED_UP`、`PICKED_UP → IN_TRANSIT`、`IN_TRANSIT → DELIVERED`。

### 非法流转清单（§6.3，必须返回 409）

| 情况 | 示例 | 返回 |
|---|---|---|
| 从终态再流转 | `DELIVERED → ACCEPTED`、`CANCELLED → PENDING` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 跳步 | `PENDING → PICKED_UP`、`ACCEPTED → DELIVERED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 回退 | `IN_TRANSIT → ACCEPTED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 同状态空操作 | `ACCEPTED → ACCEPTED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 取件后取消 | `PICKED_UP → CANCELLED`、`IN_TRANSIT → CANCELLED` | 409 `CANCELLATION_NOT_ALLOWED` |

> **同状态视为非法**，不是幂等成功。理由是：承运方重复点「已取件」应得到明确反馈，而不是静默成功。
>
> 另外两类容易漏的 409：
> **① `PATCH` 传 `CANCELLED`**——`CANCELLED` 是合法枚举值，但取消有独立入口，`PATCH` 不接受它，按非法目标状态处理，返回 409 `ILLEGAL_STATUS_TRANSITION`（不是 400，见下一节）。
> **② `PATCH` 用在 `PENDING` 订单上**——`PENDING → ACCEPTED` 必须走 accept 接口，本接口在 `PENDING` 下对任何目标都返回 409。

### 409 与 400 的分界（本文件最重要的一条）

| 客户端传的 `status` | 返回 | 客户端该做什么 |
|---|---|---|
| 不在六个合法值内（如 `COMPLETED`、`matched`、`in_transit`） | **400** `VALIDATION_FAILED`，`fieldErrors[].field = "status"` | 这是客户端 bug，逐个字段提示 |
| 是六个值之一，但不是当前状态的合法目标（跳步、回退、终态、同状态、`CANCELLED`） | **409** `ILLEGAL_STATUS_TRANSITION`，带 `currentState` | **刷新为最新状态**，不重发原请求 |

**为什么不能统一成 400**：

- `400` 是「这个请求本身就不对」——字段拼错、枚举不存在。修的是客户端代码。
- `409` 是「请求格式没问题，但当前状态不允许」——订单在别处已经变了，或操作顺序错了。修的是界面状态：刷新、回列表、提示「已被取消」。
- 混用会让客户端把「状态冲突」当成「表单填错」，反复重试同一请求，状态永远不会成功；反过来把「字段错」当成「状态冲突」，客户端会静默刷新而不报错，缺陷被吞掉。

权威文档 §7.8 原文：「`status` 是合法六值之一但**不是合法目标**（如 `ACCEPTED → DELIVERED` 跳步）时，返回 **409 而不是 400**。400 是『这个值根本不存在』，409 是『这个值存在但当前不能转过去』。」

### 承运方没有退出路径（§6.4）

**承运方接受任务后不能取消。** 唯一的取消入口 `POST /orders/{id}/cancel` 只对 sender 开放。

承运方想退出，走的是「**不接受**」而不是「接了再退」。理由：本期支付是线下现金、无仲裁机制，接受后再退是纠纷源头。

落到实现上：

- 承运方调用 `POST /orders/{id}/cancel` → **403** `NOT_ORDER_SENDER`（关系判定先于状态判定，见「业务规则」的判定顺序）。
- 承运方没有「放弃任务」按钮对应的接口，也不要新增。承运方唯一能做的是把状态往前推。
- 因此 `ACCEPTED` 之后只有两条路：承运方推进到 `DELIVERED`，或寄件方取消到 `CANCELLED`。

### 状态历史只追加（§6.5）

每次状态变更（含取消）必须在**同一事务内**向 `order_status_history` **追加**一条记录：

```
history(actor_user_id, from_status, to_status, note, created_at)
```

- 只 INSERT，**永不 UPDATE / DELETE**
- 取消是写 `to_status = 'CANCELLED'` + 一条历史，**不是删除订单行**
- 取消后的订单仍必须能在 `GET /orders/mine` 中查到

数据库层面已有强制手段（脚本见 [`db-schema.sql`](db-schema.sql)）：函数 `forbid_history_mutation()` 配合触发器 `trg_history_no_update`、`trg_history_no_delete`，对 `order_status_history` 的任何 `UPDATE` / `DELETE` 直接 `RAISE EXCEPTION`。

> **这条不是洁癖**：订单历史是纠纷排查的唯一依据，改了就失去证据价值。应用层不要写任何「修正历史」的语句；写错了就再追加一条更正记录，而不是改旧行。

---

## PATCH /orders/{id}/status

### 请求

**鉴权**：必须登录，`Authorization: Bearer <access_token>`。
**权限**：必须是该订单**被指派的承运方**（`orders.carrier_user_id = JWT.sub`）。

#### 路径参数

| 参数 | 类型 | 说明 |
|---|---|---|
| `id` | string | `orderId`（注意是订单 ID，不是请求 ID） |

#### 请求体

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `status` | string | 是 | 目标状态 | 必须是六个状态值之一，且必须是**合法目标状态**（见 §6.2）；由本接口可接受的只有 `PICKED_UP`、`IN_TRANSIT`、`DELIVERED` |
| `remark` | string | 否 | 备注，写入历史事件的 `note` | 长度 ≤ 200 |

```json
{ "status": "PICKED_UP", "remark": "Picked up at KL Sentral locker" }
```

客户端提交的 `actorId` / `carrierId` / `fromStatus` / `orderId` 一律**静默忽略**，不报错——归属与当前状态只能由服务端（JWT + 数据库）决定。

### 响应

#### 成功响应 `200`

```json
{
  "order": {
    "orderId": "2",
    "requestId": "2",
    "status": "PICKED_UP",
    "hasCandidates": true,
    "carrierId": "2",
    "senderId": "1",
    "createdAt": "2026-12-01T03:40:00Z",
    "suggestedPrice": { "cents": 2400, "currencyCode": "MYR" }
  },
  "historyEvent": {
    "orderId": "2",
    "fromStatus": "ACCEPTED",
    "toStatus": "PICKED_UP",
    "actorId": "2",
    "at": "2026-12-02T09:05:00Z",
    "note": "Picked up at KL Sentral locker"
  }
}
```

`order.status` 已是**新状态**。`historyEvent` 是本次流转追加的那一条。

| 字段 | 类型 | 说明 |
|---|---|---|
| `order` | object | 订单摘要，8 个字段固定（`orderId` / `requestId` / `status` / `hasCandidates` / `carrierId` / `senderId` / `createdAt` / `suggestedPrice`），与创建响应、列表项完全一致 |
| `order.hasCandidates` | boolean | **派生值**，实时由 `matching_records` 是否存在算得，不落库、不参与流转判断 |
| `order.carrierId` | string \| null | 本接口成功时必非空（`ck_orders_carrier_state` 保证 `ACCEPTED` 及之后必须有承运方） |
| `order.suggestedPrice` | object \| null | `{cents, currencyCode}`；路线服务失败时为 `null` |
| `historyEvent.orderId` | string | 所属订单 |
| `historyEvent.fromStatus` | string | 本次流转前的状态 |
| `historyEvent.toStatus` | string | 本次流转后的状态，等于 `order.status` |
| `historyEvent.actorId` | string | 操作者，本接口固定等于 JWT `sub`（被指派的承运方） |
| `historyEvent.at` | string | ISO 8601 UTC，如 `2026-12-02T09:05:00Z` |
| `historyEvent.note` | string \| null | 请求体的 `remark`；未传时为 `null` |

> 金额一律整数分（`{"cents": 2400, "currencyCode": "MYR"}`），时间一律 ISO 8601 UTC 带 `Z`。不用浮点、不用本地时区偏移。

### 业务规则

判定顺序**必须固定**为「401 鉴权 → 400 格式 → 404 存在 → 403 关系 → 409 状态」，顺序颠倒会泄漏订单存在性：

1. **鉴权**：无 token / token 无效或过期 → 401 `UNAUTHENTICATED`。
2. **重放保护（400 前置校验）**：`status` 不在六个合法值内 → 400 `VALIDATION_FAILED`，`fieldErrors[].field = "status"`。`remark` 超过 200 字符同样 400。
3. **查订单**：不存在 → 404 `ORDER_NOT_FOUND`。
4. **查关系**：`orders.carrier_user_id ≠ JWT.sub` → 403 `NOT_ASSIGNED_CARRIER`（**不能返回 409**，也不能返回 404）。
5. **查状态并更新**：用条件更新把「期望的当前状态」写进 `WHERE`，判断数据库返回的受影响行数。

```sql
UPDATE orders
   SET status    = :toStatus,
       version   = version + 1,
       updated_at = CURRENT_TIMESTAMP(3)
 WHERE order_id         = :orderId
   AND carrier_user_id  = :currentUserId
   AND status           = :fromStatus;     -- 期望状态作为前置条件
```

| 受影响行数 | 含义 | 返回 |
|---|---|---|
| `1` | 流转成功 | `200`，并在**同一事务内** INSERT `order_status_history` |
| `0` | 状态已被别处改掉 | **409** `ILLEGAL_STATUS_TRANSITION`，`currentState` = 重新读到的最新状态 |

- **判断依据必须是数据库返回的受影响行数**，不能是「先 SELECT 再判断」。`SELECT` 后 `UPDATE` 的写法一律不通过评审。
- `:fromStatus` 必须是当前状态的**唯一合法前驱**：`ACCEPTED` 只接受目标 `PICKED_UP`，`PICKED_UP` 只接受 `IN_TRANSIT`，`IN_TRANSIT` 只接受 `DELIVERED`。
- 若当前状态是 `DELIVERED` / `CANCELLED`（终态）或目标状态不匹配 → 409 `ILLEGAL_STATUS_TRANSITION`，`currentState` 为真实当前状态。
- **同状态也走 409**（如 `ACCEPTED → ACCEPTED`），不要为了「幂等」返回 200。
- 事务边界：`UPDATE orders` 与 `INSERT order_status_history` **必须同一事务**（§8.4）。只改状态不写历史，审计链就断了。
- `hasCandidates` 在响应里实时派生，**不因本接口改变**；`status` 与 `hasCandidates` 是两个互不相干的东西。
- `POST` / `PATCH` **不允许在网关或客户端自动重试**（§8.6）。超时后重发会得到「第一次其实成功了、第二次 409」的假冲突；正确做法是失败后重新拉取订单状态。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| 200 | 流转成功 | 用响应里的 `order.status` 覆盖本地状态，把 `historyEvent` 追加到时间线 |
| 400 `VALIDATION_FAILED` | `status` 不在六个合法值内，或 `remark` > 200 字符 | 客户端 bug，按 `fieldErrors` 修；**不要刷新状态重试** |
| 401 `UNAUTHENTICATED` | 无 token、token 无效/过期、用户不存在 | 清本地会话，回登录页 |
| 403 `NOT_ASSIGNED_CARRIER` | 调用者不是该订单被指派的承运方 | 留在原页提示无权，**不清会话** |
| 404 `ORDER_NOT_FOUND` | 订单不存在 | 提示已不存在，回订单列表 |
| 409 `ILLEGAL_STATUS_TRANSITION` | 跳步、回退、终态再流转、同状态、`PATCH` 传 `CANCELLED`、`PENDING` 下调用 | 用响应 `currentState` 刷新界面，**不重发原请求** |
| 500 `INTERNAL_ERROR` | 未预期异常（含死锁重试 2 次仍失败） | 通用提示 + 重试；响应体不得含堆栈、SQL、类名 |

失败响应统一用错误信封（`status` / `code` / `message`，409 额外带 `currentState`）：

```json
{
  "status": 409,
  "code": "ILLEGAL_STATUS_TRANSITION",
  "message": "Cannot move from ACCEPTED directly to DELIVERED.",
  "currentState": "ACCEPTED"
}
```

`currentState` 必须是订单的**真实当前状态**，供客户端定位差异。

---

## POST /orders/{id}/cancel

### 请求

**鉴权**：必须登录。
**权限**：必须是该订单的 **sender**（承运方无论如何都不能取消）。

#### 路径参数

| 参数 | 类型 | 说明 |
|---|---|---|
| `id` | string | `orderId` |

#### 请求体

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `reason` | string | 否 | 取消原因，写入历史事件的 `note` | 长度 ≤ 200；留空不阻断取消 |

```json
{ "reason": "Sender cancelled before carrier pickup" }
```

### 响应

#### 成功响应 `200`

```json
{
  "order": {
    "orderId": "1",
    "requestId": "1",
    "status": "CANCELLED",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "1",
    "createdAt": "2026-12-01T02:15:00Z",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" }
  },
  "historyEvent": {
    "orderId": "1",
    "fromStatus": "PENDING",
    "toStatus": "CANCELLED",
    "actorId": "1",
    "at": "2026-12-01T10:12:00Z",
    "note": "Sender cancelled before carrier pickup"
  }
}
```

- `order.status` 固定为 `CANCELLED`。
- `order.carrierId` 固定为 `null`——取消时服务端把 `carrier_user_id` 置回 `NULL`（原因见下一条业务规则）。
- `historyEvent.fromStatus` 是取消前的真实状态：`PENDING` 或 `ACCEPTED`。

### 业务规则

**取消是写状态 + 追加历史，不是删记录。**

1. **为什么不删**：订单是资金与责任的凭据，删除后无法回答「这单是谁发的、有没有承运方接过、什么时候取消的」。历史表又是只追加的，删订单行只会留下指向空订单的历史。因此取消只做 `status = 'CANCELLED'`。
2. **取消后订单仍可查**：`GET /orders/mine` 必须能查到该订单（`status = CANCELLED`，归入 `completed` 组），列表里不应消失。
3. **必须同时把 `carrier_user_id` 置回 `NULL`**：数据库约束 `ck_orders_carrier_state` 要求 `CANCELLED` 属于「无承运方」一组（`status IN ('PENDING','CANCELLED') AND carrier_user_id IS NULL`）。不置空，从 `ACCEPTED` 取消的订单会违反约束、写入失败并返回 500。
4. **归属信息不会丢**：原承运方记录在 `order_status_history.actor_user_id`（谁取消的）与取消前的状态（`from_status`）里，审计链完整。

取消的 UPDATE 语句**必须**是这一条（条件写全，不要先查后写）：

```sql
UPDATE orders
   SET status          = 'CANCELLED',
       carrier_user_id = NULL,
       version         = version + 1,
       updated_at      = CURRENT_TIMESTAMP(3)
 WHERE order_id        = :orderId
   AND sender_user_id  = :currentUserId
   AND status IN ('PENDING','ACCEPTED');
```

判定顺序同样固定：

1. **鉴权** → 401 `UNAUTHENTICATED`。
2. **`reason` > 200 字符** → 400 `VALIDATION_FAILED`。
3. **查订单** → 不存在 404 `ORDER_NOT_FOUND`。
4. **查关系** → `orders.sender_user_id ≠ JWT.sub` → 403 `NOT_ORDER_SENDER`（承运方也落在这一条，**不是 409**）。
5. **条件更新** → 受影响行数 `1` 即成功；`0` 时按上面 1–4 的顺序重新判定，仍不满足则返回 409。
6. **同事务 INSERT** 一条 `order_status_history`（`from_status` = 取消前状态，`to_status = 'CANCELLED'`，`actor_user_id` = JWT `sub`，`note` = `reason`）。

#### 可用状态

| 当前状态 | 能否取消 |
|---|---|
| `PENDING` | ✅ |
| `ACCEPTED` | ✅ |
| `PICKED_UP` | ❌ 409 |
| `IN_TRANSIT` | ❌ 409 |
| `DELIVERED` | ❌ 409 |
| `CANCELLED` | ❌ 409（同状态空操作） |

- 取件之后取消返回 409 **`CANCELLATION_NOT_ALLOWED`**（不是 `ILLEGAL_STATUS_TRANSITION`）。
- `DELIVERED` 再取消同样是 409 `CANCELLATION_NOT_ALLOWED`（这单已经送达，不能取消）。
- 已取消（`CANCELLED`）再取消是 **同状态空操作**，409 `ILLEGAL_STATUS_TRANSITION`（§6.3 把同状态统一归为非法流转）。
- **取消不幂等**：第二次取消必然 409（§8.6），不要当成功返回。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| 200 | 取消成功 | 用响应覆盖本地状态；把 `historyEvent` 追加到时间线；列表项保留 |
| 400 `VALIDATION_FAILED` | `reason` > 200 字符 | 按 `fieldErrors` 修，或干脆不传 |
| 401 `UNAUTHENTICATED` | 无 token、token 无效/过期 | 清会话，回登录 |
| 403 `NOT_ORDER_SENDER` | 调用者不是该订单的 sender（含承运方试图取消） | 提示无权，不清会话；承运方没有退出路径，别给它造一个 |
| 404 `ORDER_NOT_FOUND` | 订单不存在 | 提示已不存在，回列表 |
| 409 `CANCELLATION_NOT_ALLOWED` | 已取件及之后（`PICKED_UP` / `IN_TRANSIT` / `DELIVERED`） | 用 `currentState` 刷新界面，提示「已取件，无法取消」 |
| 409 `ILLEGAL_STATUS_TRANSITION` | 已取消再取消（`CANCELLED → CANCELLED`，同状态空操作，§6.3） | 刷新为最新状态；界面按钮应已不可点 |
| 500 `INTERNAL_ERROR` | 未预期异常（如漏置 `carrier_user_id = NULL` 触发约束违反） | 通用提示 + 重试；同时说明这是实现缺陷，必须修 |

```json
{
  "status": 409,
  "code": "CANCELLATION_NOT_ALLOWED",
  "message": "This parcel has already been picked up, so it can no longer be cancelled.",
  "currentState": "PICKED_UP"
}
```

---

## 数据一致性（这两个接口的验收重点）

| 机制 | 要求 | 为什么 |
|---|---|---|
| 条件更新 | 把期望状态写进 `UPDATE ... WHERE`，只看受影响行数 | 「先查再写」在并发下会双双成功，订单被改两次状态 |
| 单事务 | `UPDATE orders` + `INSERT order_status_history` 同一事务 | 否则出现「状态变了没历史」或「有历史状态没变」，审计链断裂 |
| 乐观锁 | `version = version + 1` | 让并发写冲突可被检测，也便于排查 |
| 行锁 | 依赖 `UPDATE ... WHERE` 自动行锁，**不手写** `SELECT ... FOR UPDATE`，不用表级锁 | 手写锁容易长持有、易死锁 |
| 死锁 | 捕获死锁异常，重试最多 2 次，仍失败 → 500 | 无限重试会把故障放大 |
| 隔离级别 | `READ COMMITTED`（或显式声明 `REPEATABLE READ`） | 默认值与声明值必须写清楚 |
| 历史只追加 | DB 触发器挡 `UPDATE` / `DELETE` | 应用层漏写也改不动历史 |
| 承运方归属 | `carrierId !== null` ⟺ `status ∈ {ACCEPTED, PICKED_UP, IN_TRANSIT, DELIVERED}` | 约束 `ck_orders_carrier_state` 与响应字段必须同时成立 |
| 不重试 | `PATCH` / `POST` 不做自动重试 | 重发会造出「假冲突」，用户看不懂 |

> 本节的可执行版本在 [`db-schema.sql`](db-schema.sql)：`orders.version`、`ck_orders_carrier_state`、`forbid_history_mutation()` 与两条 `trg_history_no_*` 触发器。

## 验证清单

**PATCH /orders/{id}/status**

- [ ] 36 格全覆盖：6 格合法成功、30 格返回 409 且**订单状态未变、历史未新增**
- [ ] `status` 传 `COMPLETED` / `matched` / `In Transit` → 400 `VALIDATION_FAILED`，`fieldErrors[].field = "status"`
- [ ] `ACCEPTED → DELIVERED`（跳步）→ 409 `ILLEGAL_STATUS_TRANSITION`，`currentState = "ACCEPTED"`
- [ ] `PATCH` 传 `CANCELLED` → 409 `ILLEGAL_STATUS_TRANSITION`（不是 200，也不是 400）
- [ ] `PENDING` 订单上任意 `PATCH` → 409（`PENDING → ACCEPTED` 只能走 accept 接口）
- [ ] 非被指派的承运方（含 sender 本人）→ 403 `NOT_ASSIGNED_CARRIER`（**不是** 404 / 409）
- [ ] 不存在的订单 → 404 `ORDER_NOT_FOUND`；别人的订单先 403 还是先 404，按判定顺序断言
- [ ] 成功一次后 `order_status_history` 恰好 +1 条，`actor_user_id` = 承运方，`note` = `remark`
- [ ] `remark` 201 字符 → 400；200 字符 → 200
- [ ] 并发两次同目标 `PATCH`：恰好 1 个 200，另一个 409，历史只多 1 条
- [ ] 响应 `order` 字段集与创建响应/列表项**完全一致**（快照锁定，不用 `containsAll`）

**POST /orders/{id}/cancel**

- [ ] `PENDING` 取消成功：`status = CANCELLED`、`carrierId = null`、历史 +1（`from_status = PENDING`）
- [ ] `ACCEPTED` 取消成功：`carrierId` 变为 `null`，历史 `from_status = ACCEPTED`，**没有约束违反、没有 500**
- [ ] 取件后（`PICKED_UP` / `IN_TRANSIT` / `DELIVERED`）取消 → 409 `CANCELLATION_NOT_ALLOWED`
- [ ] 已取消再取消 → 409（同状态空操作），历史不新增
- [ ] 承运方调用 → 403 `NOT_ORDER_SENDER`（不是 409，也不是 200）
- [ ] sender 取消别人的订单 → 403 `NOT_ORDER_SENDER`；不存在的订单 → 404
- [ ] 取消后 `GET /orders/mine` 仍能查到该订单，`group=completed` 能筛出来
- [ ] 数据库里**没有任何 DELETE**：`orders` 行数不变，`order_status_history` 行数 +1
- [ ] 试 `UPDATE order_status_history SET note = 'x'` → 触发器报错 `order_status_history is append-only`
- [ ] `reason` 201 字符 → 400；留空 → 200

## 已知限制

- 承运方没有退出/放弃接口，这是**设计决定**，不是缺失（§6.4）。若产品要加，必须先进 `BACKEND-SPEC.md` 再实现。
- 状态历史没有对外查询接口：`PATCH` / cancel 的响应只回本次那一条 `historyEvent`，完整时间线要等契约新增（当前 12 个接口里没有 `GET /orders/{id}/history`）。客户端要展示完整时间线，只能本地累积。
- 取消为线下现金场景设计，不涉及退款；`suggestedPrice` 保留在订单上作为记录，不因取消而清零。
- 死锁重试上限固定 2 次；超过返回 500。重试是服务端行为，客户端看到 500 只应通用提示 + 手动重试。
- §7.9 的「可用状态」表对「已取消 → 409（同状态空操作）」没给错误码，本文件按 §6.3「同状态空操作 = `ILLEGAL_STATUS_TRANSITION`」取值。若契约负责人另有裁定，以更新后的 `BACKEND-SPEC.md` 为准。

## 依赖

- [`05-delivery-accept.md`](05-delivery-accept.md)：`PENDING → ACCEPTED` 由 accept 接口完成，本文件不实现该流转。
- [`07-orders-mine.md`](07-orders-mine.md)：取消后的订单必须仍能在「我的订单」中查到，`CANCELLED` 归入 `completed` 组。
- [`db-schema.sql`](db-schema.sql)：`orders` 的 `status` 约束、`version` 乐观锁、`ck_orders_carrier_state`；`order_status_history` 与两条 append-only 触发器。
- 上游约定：[后端总览](README.md) · 权威定义 [`BACKEND-SPEC.md`](../api/BACKEND-SPEC.md) §6 / §7.8 / §7.9 / §8
