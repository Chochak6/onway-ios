# 订单状态：更新状态与取消

承运方推进履约状态、寄件方取消订单；两者都是「改 `status` + 同事务追加一条历史」，从不删除订单行。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| PATCH | `/orders/{id}/status` | 被指派的承运方推进订单状态：`ACCEPTED → PICKED_UP → IN_TRANSIT → DELIVERED` |
| POST | `/orders/{id}/cancel` | 寄件方取消订单，仅 `PENDING` / `ACCEPTED` 可取消 |

`id` 是 `orderId`（订单 ID），不是 `requestId`。本清单之外的路径**不存在**：没有 `PUT /order/{id}/status`，没有 `DELETE /orders/{id}`，也没有承运方的取消/退出接口。

**两个接口共用的状态机**（`BACKEND-SPEC.md` §6.1 / §6.2 / §6.3，逐字照抄）：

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
> 这两个词出现在数据库、代码或响应体里即为契约违规；`orders.status` 是 `ENUM`，写入非法值会被数据库直接拒绝。

合法流转**只有以下 6 对**，其余 30 格全部非法（6 × 6 − 6，逐格断言见 §10.3）：

| From | To | 谁可以触发 | 接口 |
|---|---|---|---|
| `PENDING` | `ACCEPTED` | 任何**非 sender** 的登录用户 | `POST /delivery-requests/{id}/accept` |
| `PENDING` | `CANCELLED` | 该订单的 **sender** | `POST /orders/{id}/cancel` |
| `ACCEPTED` | `PICKED_UP` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |
| `ACCEPTED` | `CANCELLED` | 该订单的 **sender** | `POST /orders/{id}/cancel` |
| `PICKED_UP` | `IN_TRANSIT` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |
| `IN_TRANSIT` | `DELIVERED` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |

非法流转清单（§6.3，**必须返回 409**）：

| 情况 | 示例 | 返回 |
|---|---|---|
| 从终态再流转 | `DELIVERED → ACCEPTED`、`CANCELLED → PENDING` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 跳步 | `PENDING → PICKED_UP`、`ACCEPTED → DELIVERED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 回退 | `IN_TRANSIT → ACCEPTED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 同状态空操作 | `ACCEPTED → ACCEPTED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 取件后取消 | `PICKED_UP → CANCELLED`、`IN_TRANSIT → CANCELLED` | 409 `CANCELLATION_NOT_ALLOWED` |

> **同状态视为非法**，不是幂等成功。理由是：承运方重复点「已取件」应得到明确反馈，而不是静默成功。

**409 与 400 的分界**（本文件最容易实现错的一条）：

| 客户端传的 `status` | 返回 | 客户端该做什么 |
|---|---|---|
| 不在六个合法值内（`COMPLETED`、`matched`、`in_transit`） | **400** `VALIDATION_FAILED`，`fieldErrors[].field = "status"` | 客户端 bug，逐字段提示 |
| 是六个值之一，但不是当前状态的合法目标（跳步、回退、终态、同状态、`CANCELLED`） | **409** `ILLEGAL_STATUS_TRANSITION`，带 `currentState` | **刷新为最新状态**，不重发原请求 |

`400` 是「这个值根本不存在」，修的是客户端代码；`409` 是「这个值存在但当前不能转过去」，修的是界面状态。混用会让客户端把状态冲突当表单错误反复重试，或把字段错误当状态冲突静默刷新，缺陷被吞掉（§7.8 原文）。

**承运方没有退出路径**（§6.4）：承运方接受任务后不能取消。唯一的取消入口只对 sender 开放。承运方想退出，走的是「**不接受**」而不是「接了再退」——本期支付是线下现金、无仲裁机制，接受后再退是纠纷源头。

#### 六值转移表（逐格判据，实现方照此写校验）

状态只有六个值（`PENDING` / `ACCEPTED` / `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` / `CANCELLED`）。下表横轴为**当前状态**、纵轴为**客户端提交的目标状态**，每格写明结果：`✓ 接口` 表示合法且走哪个入口，`409` 表示返回 `409 ILLEGAL_STATUS_TRANSITION`（`PICKED_UP → CANCELLED` 一格例外，见表下注）。

| 当前＼目标 | `PENDING` | `ACCEPTED` | `PICKED_UP` | `IN_TRANSIT` | `DELIVERED` | `CANCELLED` |
|---|---|---|---|---|---|---|
| `PENDING` | 同状态 409 | ✓ Accept（`05-delivery-accept.md`） | 跳步 409 | 跳步 409 | 跳步 409 | ✓ Cancel（本文件） |
| `ACCEPTED` | 回退 409 | 同状态 409 | ✓ PATCH | 跳步 409 | 跳步 409 | ✓ Cancel（本文件） |
| `PICKED_UP` | 回退 409 | 回退 409 | 同状态 409 | ✓ PATCH | 跳步 409 | 409 `CANCELLATION_NOT_ALLOWED`（取件后取消） |
| `IN_TRANSIT` | 回退 409 | 回退 409 | 回退 409 | 同状态 409 | ✓ PATCH | 409 `CANCELLATION_NOT_ALLOWED` |
| `DELIVERED` | 终态 409 | 终态 409 | 终态 409 | 终态 409 | 同状态 409 | 终态 409 `CANCELLATION_NOT_ALLOWED` |
| `CANCELLED` | 终态 409 | 终态 409 | 终态 409 | 终态 409 | 终态 409 | 同状态 409（再取消） |

> 读法：只有 6 格合法（2 格走 Accept/Cancel 入口、3 格走 PATCH、1 格 `PENDING → CANCELLED` 走 Cancel），其余 30 格全是 `409`。**同状态不算幂等成功**——重复点「已取件」要得到明确反馈，不要静默 `200`。
> `DELIVERED → CANCELLED` 按 `CANCELLATION_NOT_ALLOWED`（语义是「已送达，无法取消」）；其余终态出发一律 `ILLEGAL_STATUS_TRANSITION`。两者的共同点都是 `409` + `currentState`，客户端先刷新不重发。
> 唯一合法后继原则：每个非终态除取消外只有**恰好一个**合法下一步（`ACCEPTED → PICKED_UP → IN_TRANSIT → DELIVERED` 单链），校验时只认「目标 = 当前状态的唯一后继」，不要写「目标在白名单里」这类宽松判断。

#### 同单编辑（U-2）：本期无编辑接口

产品 M-05-04 要求「仅 `PENDING` 可编辑」，但权威契约未定义编辑端点（见 `02-delivery-create.md` U-2）。本文件定稿：**本期不提供编辑接口**，寄件人改单只能取消后重发（`POST /orders/{id}/cancel` → `POST /delivery-requests`）。理由与窗口划分如下，实现方不得自创 `PATCH /delivery-requests/{id}`：

| 状态 | 可否编辑（本期定稿） | 理由 |
|---|---|---|
| `PENDING`（无承运方） | **本期无端点**；将来补时只允许改 `delivery_requests` 可变列，必须重算建议价与匹配 | 此时改目的地/时间窗会让已算的 `matching_records` 与建议价失真，不重算就是脏数据 |
| `ACCEPTED` 及之后 | 任何形态都不可编辑 | 建议价已冻结为 `totalAmount`，承运方已在路上准备取件；改单等于单方面改约，后端必须以 `409` 拒绝（若防不住前端直调） |

> 前端在 `ACCEPTED` 后「编辑」入口**元素不存在**（非置灰，M-05 AC-M05-1）。补编辑接口须另卡立项，先改 `BACKEND-SPEC.md` §7 再实现。

**状态历史只追加**（§6.5）：每次状态变更（含取消）必须在**同一事务内**向 `order_status_history` 追加一条 `history(actor_user_id, from_status, to_status, note, created_at)`；只 INSERT，永不 UPDATE / DELETE。数据库层面由 `BEFORE UPDATE` / `BEFORE DELETE` 两条触发器强制，任何修改直接报错——订单历史是纠纷排查的唯一依据。

⚠️ **触发器语法必须匹配权威 SPEC 的数据库方言（MySQL）**：用 `SIGNAL SQLSTATE '45000'`，**不是** PostgreSQL 的 `RAISE EXCEPTION`。权威建表语句见 `docs/api/BACKEND-SPEC.md` §3.1。

**时间格式**：本文所有时间一律 ISO 8601 **UTC，带 `Z`**（`BACKEND-SPEC.md` §5.3）。**禁止返回本地时区偏移**（如 `+08:00`）或 Unix 时间戳数字——偏移写法与 `Z` 都能被客户端解析成同一时刻，但语义只有一个是对的：出现偏移就分不清服务端存的是本地时间还是 UTC。

## PATCH /orders/{id}/status — 更新订单状态

### 请求

**鉴权**：必须登录。**权限**：必须是该订单**被指派的承运方**。

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `id` | string | 是 | 路径参数，`orderId` | 必须存在；是订单 ID，不是请求 ID |
| `status` | string | 是 | 目标状态 | 必须是六个状态值之一，且必须是合法目标状态（§6.2）。本接口实际只接受 `PICKED_UP`、`IN_TRANSIT`、`DELIVERED` |
| `remark` | string | 否 | 备注，写入历史事件的 `note` | 去首尾空白后长度 ≤ 200 |

```json
{ "status": "PICKED_UP", "remark": "Picked up at KL Sentral locker" }
```

客户端提交的 `actorId` / `carrierId` / `fromStatus` / `orderId` 一律**静默忽略**、不报错——归属与当前状态只能由服务端（JWT + 数据库）决定。

### 响应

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

| 字段 | 类型 | 说明 |
|---|---|---|
| `order` | object | 订单摘要，8 个字段固定，与创建响应、列表项完全一致（附录 C） |
| `order.orderId` / `order.requestId` | string | 订单 ID / 请求 ID |
| `order.status` | string | **新状态**（已流转完成） |
| `order.hasCandidates` | boolean | 派生值，实时由 `matching_records` 是否存在算得，不落库、不参与流转判断 |
| `order.carrierId` | string | 本接口成功时必非空（`ck_orders_carrier_state` 保证 `ACCEPTED` 及之后必须有承运方） |
| `order.senderId` | string | 服务端派生，客户端不可提交 |
| `order.createdAt` | string | ISO 8601 UTC，如 `2026-12-01T03:40:00Z` |
| `order.suggestedPrice` | object \| null | `{cents, currencyCode}` 整数分；路线服务失败时为 `null` |
| `historyEvent.orderId` | string | 所属订单 |
| `historyEvent.fromStatus` / `toStatus` | string | 流转前 / 后的状态；`toStatus == order.status` |
| `historyEvent.actorId` | string | 操作者，本接口固定等于 JWT `sub` |
| `historyEvent.at` | string | ISO 8601 UTC |
| `historyEvent.note` | string \| null | 请求体的 `remark`；未传时为 `null` |

### 业务规则

按下列顺序判定，任一不通过即返回对应错误码，不再往下判：

1. **鉴权**：无 token / token 无效或过期 / 用户不存在 → `401 UNAUTHENTICATED`。
2. **取订单**：`orderId` 不存在 → `404 ORDER_NOT_FOUND`。**先判存在，再判关系**。若把「状态合法性」提前到「关系校验」之前，别人的订单会先撞上状态判定、拿到 409，那就泄漏了订单的存在性与当前状态——本应先返回 403。
3. **关系校验**：`orders.carrier_user_id ≠ JWT.sub` → `403 NOT_ASSIGNED_CARRIER`。sender 本人调用也落在这一条（sender 只能取消，不能推进状态）。
4. **`status` 枚举校验**：不在六个值内 → `400 VALIDATION_FAILED`，`fieldErrors[].field = "status"`。`remark` 去空白后 > 200 字符同样 → `400`。
5. **合法目标校验**：目标状态不是当前状态的唯一合法后继 → `409 ILLEGAL_STATUS_TRANSITION`，`currentState` 必须是**真实当前状态**。覆盖以下五类：
   - 终态再流转（`DELIVERED` / `CANCELLED` 出发）→ 409；
   - 跳步（`ACCEPTED → DELIVERED`）→ 409；
   - 回退（`PICKED_UP → ACCEPTED`）→ 409；
   - 同状态空操作（`ACCEPTED → ACCEPTED`）→ 409，**不做幂等成功**；
   - 目标为 `CANCELLED` → 409，取消有独立入口，本接口不接受；
   - 当前为 `PENDING` → 409，任何目标都不合法（`PENDING → ACCEPTED` 只能走 accept 接口）。
6. **执行**：条件更新，把期望的当前状态写进 `WHERE`，只看数据库返回的受影响行数，**不允许「先 SELECT 再判断」**：

   ```sql
   UPDATE orders
      SET status     = :toStatus,
          version    = version + 1,
          updated_at = CURRENT_TIMESTAMP(3)
    WHERE order_id        = :orderId
      AND carrier_user_id = :currentUserId
      AND status          = :fromStatus;
   ```

   `1` 行即成功；`0` 行说明状态已被别处改掉，按第 2–5 步重新判定后返回对应错误码（通常是 `409` + 最新 `currentState`）。
7. **写历史（同一事务）**：INSERT 一条 `order_status_history`（`from_status = :fromStatus`、`to_status = :toStatus`、`actor_user_id = JWT.sub`、`note = remark`）。`UPDATE` 与 `INSERT` 必须同一事务，否则出现「状态变了没历史」或「有历史状态没变」，审计链断裂（§8.4）。
8. **组装响应**：`order` 用更新后的行重新读（`status` 是新状态），`hasCandidates` 实时派生，`historyEvent` 用刚插入的那一条。
9. **不自动重试**：`PATCH` 不允许在网关或客户端自动重试（§8.6）。超时后重发会得到「第一次其实成功了、第二次 409」的假冲突；正确做法是失败后重新拉取订单状态。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `VALIDATION_FAILED` | `status` 不在六个合法值内；`remark` > 200 字符 | 按 `fieldErrors[].field` 逐字段显示，**不要刷新状态重试** |
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清本地会话，回登录页 |
| `NOT_ASSIGNED_CARRIER` | 调用者不是该订单被指派的承运方 | 留在原页提示无权，**不清会话** |
| `ORDER_NOT_FOUND` | 订单不存在 | 提示已不存在，回订单列表 |
| `ILLEGAL_STATUS_TRANSITION` | 跳步、回退、终态再流转、同状态、目标 `CANCELLED`、`PENDING` 下调用 | 用响应 `currentState` 刷新界面，**不重发原请求** |
| `INTERNAL_ERROR` | 未预期异常（含死锁重试 2 次仍失败） | 通用提示 + 重试；响应体不得含堆栈、SQL、类名 |

## POST /orders/{id}/cancel — 取消订单

### 请求

**鉴权**：必须登录。**权限**：必须是该订单的 **sender**（承运方无论如何都不能取消）。

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `id` | string | 是 | 路径参数，`orderId` | 必须存在 |
| `reason` | string | 否 | 取消原因，写入历史事件的 `note` | 去首尾空白后长度 ≤ 200；留空不阻断取消 |

```json
{ "reason": "Sender cancelled before carrier pickup" }
```

### 响应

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

| 字段 | 类型 | 说明 |
|---|---|---|
| `order.status` | string | 恒为 `CANCELLED` |
| `order.carrierId` | null | 恒为 `null`——取消时 `carrier_user_id` 被置回 `NULL`，原承运方记录在历史里 |
| `order.hasCandidates` | boolean | 派生值；取消不改变 `matching_records`，该值按实际计算返回 |
| `order.suggestedPrice` | object \| null | 保留作为记录，不因取消清零 |
| `historyEvent.fromStatus` | string | 取消前的真实状态：`PENDING` 或 `ACCEPTED` |
| `historyEvent.toStatus` | string | 恒为 `CANCELLED` |
| `historyEvent.actorId` | string | 恒为 JWT `sub`（sender 本人） |
| `historyEvent.note` | string \| null | 请求体的 `reason`；未传时为 `null` |

`order` 其余字段与 PATCH 的订单摘要结构完全一致（附录 C 不变式：`carrierId === null` ⟺ `status ∈ {PENDING, CANCELLED}`）。

### 业务规则

按下列顺序判定，任一不通过即返回对应错误码，不再往下判：

1. **鉴权**：无 token / token 无效或过期 → `401 UNAUTHENTICATED`。
2. **取订单**：`orderId` 不存在 → `404 ORDER_NOT_FOUND`。
3. **关系校验**：`orders.sender_user_id ≠ JWT.sub` → `403 NOT_ORDER_SENDER`。**承运方调用也落在这一条**（不是 409，也不是 200）——承运方没有退出路径（§6.4）。
4. **参数校验**：`reason` 去空白后 > 200 字符 → `400 VALIDATION_FAILED`。
5. **可用状态校验**（§7.9）：
   - `PENDING` / `ACCEPTED` → 允许取消；
   - `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` → `409 CANCELLATION_NOT_ALLOWED` + 真实 `currentState`
     （附录 A 把该码的触发条件写死为「`PICKED_UP` 及之后」，`DELIVERED` 在其中。
     语义上也对：用户点取消、单已送达，该说的是「已送达，无法取消」，
     不是「状态冲突」）；
   - `CANCELLED` → `409 ILLEGAL_STATUS_TRANSITION`
     （同状态空操作，§6.3 里唯一有明确归属的一格）；
   - `CANCELLED` → `409 ILLEGAL_STATUS_TRANSITION`（同状态空操作，按 §6.3 归类；§7.9 的可用状态表只写「409（同状态空操作）」未指定码，见文末附）。
6. **执行**：条件更新，语句**必须**是这一条（`carrier_user_id = NULL` 不是可选项）：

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

   漏掉 `carrier_user_id = NULL`，从 `ACCEPTED` 取消的订单会违反 `ck_orders_carrier_state`（`CANCELLED` 必须属于「无承运方」一组），写入失败并返回 500。
7. **写历史（同一事务）**：INSERT 一条 `order_status_history`（`from_status` = 取消前状态、`to_status = 'CANCELLED'`、`actor_user_id = JWT.sub`、`note = reason`）。归属信息不会因置空而丢失——它完整保留在这条历史里。
8. **不删记录**：取消是写状态 + 追加历史，**不是删除订单行**。订单是资金与责任的凭据，删了就无法回答「谁发的、有没有承运方接过、什么时候取消的」；历史表又只追加，删订单行只会留下指向空订单的历史。取消后订单仍必须能在 `GET /orders/mine` 查到（`status = CANCELLED`，归 `completed` 组）。
9. **不幂等**：第二次取消必然 409（§8.6），不要当成功返回。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `VALIDATION_FAILED` | `reason` > 200 字符 | 按 `fieldErrors` 修，或干脆不传 |
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清会话，回登录 |
| `NOT_ORDER_SENDER` | 调用者不是该订单的 sender（含承运方试图取消） | 提示无权，不清会话；承运方没有退出路径，别给它造一个 |
| `ORDER_NOT_FOUND` | 订单不存在 | 提示已不存在，回列表 |
| `CANCELLATION_NOT_ALLOWED` | 已取件及之后（`PICKED_UP` / `IN_TRANSIT` / `DELIVERED`） | 用 `currentState` 刷新，提示「已取件/已送达，无法取消」 |
| `ILLEGAL_STATUS_TRANSITION` | 跳步、回退、同状态空操作（含 `CANCELLED` 再取消） | 用 `currentState` 刷新，提示「当前状态不支持该操作」 |
| `ILLEGAL_STATUS_TRANSITION` | 已取消再取消（同状态空操作） | 刷新为最新状态；界面按钮应已不可点 |
| `INTERNAL_ERROR` | 未预期异常（如漏置 `carrier_user_id = NULL` 触发约束违反） | 通用提示 + 重试；同时说明这是实现缺陷，必须修 |

## 依赖

- `05-delivery-accept.md`：`PENDING → ACCEPTED` 由 accept 接口完成，本文件不实现该流转；accept 成功时写入 `carrier_user_id`，本文件的两个接口都依赖这个归属
- `07-orders-mine.md`：取消后的订单必须仍能在「我的订单」中查到，`CANCELLED` 归入 `completed` 组
- 权威建表语句：`docs/api/BACKEND-SPEC.md` §3.1（`orders.status` 的 ENUM、`order_status_history`；触发器方言是 MySQL）
- 上游约定：[后端总览](README.md)
- 权威定义：`docs/api/BACKEND-SPEC.md` §6 / §7.8 / §7.9 / §8.2 / §8.3 / §8.4（冲突时以它为准）

---

## 附：实现方必须知道但模板容纳不下的内容

正规模板不含此节，但以下三块必须让实现方知道，否则会去猜。

**一、数据一致性要求（评审必查）**

| 机制 | 要求 | 为什么 |
|---|---|---|
| 条件更新 | 期望状态写进 `UPDATE ... WHERE`，只看受影响行数 | 「先查再写」在并发下会双双成功，订单被改两次状态 |
| 单事务 | `UPDATE orders` + `INSERT order_status_history` 同一事务 | 否则审计链断裂（§8.4） |
| 乐观锁 | `version = version + 1` | 并发写冲突可检测，也便于排查 |
| 行锁 | 依赖 `UPDATE ... WHERE` 自动行锁，**不手写** `SELECT ... FOR UPDATE`，不用表级锁 | 手写锁易长持有、易死锁 |
| 死锁 | 捕获死锁异常，重试最多 2 次，仍失败 → 500 | 无限重试会把故障放大 |
| 隔离级别 | `READ COMMITTED`（或显式声明 `REPEATABLE READ`） | 默认值与声明值必须写清楚 |
| 不重试 | `PATCH` / `POST` 不做自动重试 | 重发会造出「假冲突」 |

**二、验收自测清单**

PATCH：

- [ ] 36 格全覆盖：6 格合法成功、30 格 409，且非法时**订单状态未变、历史未新增**
- [ ] `status` 传 `COMPLETED` / `matched` / `In Transit` → 400，`fieldErrors[].field = "status"`
- [ ] `ACCEPTED → DELIVERED` → 409，`currentState = "ACCEPTED"`
- [ ] `PATCH` 传 `CANCELLED` → 409（不是 200，也不是 400）；`PENDING` 下任意 PATCH → 409
- [ ] 非被指派的承运方（含 sender）→ 403（不是 404 / 409）；不存在订单 → 404
- [ ] 成功一次后历史恰好 +1 条，`actor_user_id` = 承运方，`note` = `remark`
- [ ] 并发两次同目标 PATCH：恰好 1 个 200，另一个 409，历史只多 1 条
- [ ] 响应 `order` 字段集与创建响应/列表项完全一致（快照锁定，不用 `containsAll`）

cancel：

- [ ] `PENDING` 取消：`status = CANCELLED`、`carrierId = null`、历史 +1（`from_status = PENDING`）
- [ ] `ACCEPTED` 取消：`carrierId` 变 `null`，历史 `from_status = ACCEPTED`，**无约束违反、无 500**
- [ ] `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` 取消 → 409 `CANCELLATION_NOT_ALLOWED`（与上面业务规则一致）
- [ ] `CANCELLED` 再取消 → 409 `ILLEGAL_STATUS_TRANSITION`
- [ ] 已取消再取消 → 409，历史不新增
- [ ] 承运方调用 → 403 `NOT_ORDER_SENDER`；sender 取消别人的单 → 403；不存在 → 404
- [ ] 取消后 `GET /orders/mine` 仍能查到，`group=completed` 能筛出来
- [ ] 数据库无任何 DELETE：`orders` 行数不变，`order_status_history` 行数 +1
- [ ] 试 `UPDATE order_status_history SET note='x'` → 触发器报错 `order_status_history is append-only`

**三、未覆盖 / 待契约确认**

| 项 | 说明 |
|---|---|
| 承运方退出/放弃接口 | **设计上不存在**（§6.4），不是缺失。要加必须先改 `BACKEND-SPEC.md` |
| 状态历史查询接口 | 没有 `GET /orders/{id}/history`；响应只回本次那一条 `historyEvent`，完整时间线客户端只能本地累积 |
| `CANCELLED` 再取消的错误码 | §7.9 只写「409（同状态空操作）」未给码；本文件按 §6.3 取 `ILLEGAL_STATUS_TRANSITION`。若契约负责人另有裁定，以更新后的 SPEC 为准 |
| 退款 | 本期线下现金，取消不涉及退款；`suggestedPrice` 保留作为记录 |
