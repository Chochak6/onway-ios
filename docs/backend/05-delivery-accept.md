# 接受任务（原子抢占）

承运方点「接受」，把自己写成这一单的承运方，订单从 `PENDING` 变 `ACCEPTED`。**这是全系统唯一的抢占操作。**

> **依据**：`docs/api/BACKEND-SPEC.md` §7.7、§8.1（另有 §6.2 流转、§6.4 承运方无退出路径、§8.4 事务、§8.6 重试）。本文件是它的展开，冲突时以 `BACKEND-SPEC.md` 为准。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | /delivery-requests/{id}/accept | 抢占：写 `carrier_user_id` 并置 `ACCEPTED`；被抢走返回 `409` |

本清单之外的路径不存在：**没有**「放弃 / 退出 / 转单」接口（§6.4），**没有**批量接单，**没有**预约接单。

## 接受任务

**鉴权**：必须登录。**成功**：`200`。

### 请求

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `id` | string | 是 | 路径参数，`requestId` | 必须存在；**不是 `orderId`** |

**请求体必须为空**（可以传 `{}`）。路径里是 `requestId`：接单是按请求接的，订单随请求一起创建；用 `orderId` 接单在本契约里没有定义。

**客户端提交这些字段一律静默忽略、不报错**：

| 字段 | 为什么忽略 |
|---|---|
| `carrierUserId` / `carrierId` | 从 JWT 的 `sub` 派生；传了也不能决定归属 |
| `status` | 固定写 `ACCEPTED`，没有入口可指定 |
| `senderId` | 订单上已有，服务端不读请求体 |
| `acceptedAt` | 服务端时间 |

请求示例：

```http
POST /delivery-requests/REQ-20261202-0001/accept
Authorization: Bearer <access_token>
Content-Type: application/json

{}
```

### 响应

| 字段 | 类型 | 说明 |
|---|---|---|
| `orderId` | string | 订单 ID |
| `carrierId` | string | **必非空**，等于当前 JWT 的用户 ID |
| `senderId` | string | 该订单的寄件方 |
| `status` | string | 恒为 `"ACCEPTED"` |

响应体**不返回** `request` / `matchResult` / 建议价。要拿这些，客户端自己再调详情。

```json
{
  "orderId": "MY-2026-1201-0001",
  "carrierId": "U-b2c3d4e5",
  "senderId": "U-a1b2c3d4",
  "status": "ACCEPTED"
}
```

### 业务规则

按下列顺序判定，任一不通过即返回对应错误码，**不再往下判**：

1. **鉴权**：无 token / token 无效或过期 → `401 UNAUTHENTICATED`。
2. **取请求**：按 `requestId` 查；不存在 → `404 REQUEST_NOT_FOUND`。**先判存在再判关系**——反过来会让「别人的请求」的判定混进状态分支。
3. **关系校验**：请求的 `sender_user_id` 等于当前用户 → `403 CANNOT_ACCEPT_OWN_REQUEST`。**自己的单必须在抢占之前拦下**，不该走到第 4 步。
4. **原子抢占（必须这样实现）**：一条条件 `UPDATE`，把期望状态写进 `WHERE`，**只看数据库返回的受影响行数**：

   ```sql
   UPDATE orders
      SET carrier_user_id = :currentUserId,
          status          = 'ACCEPTED',
          version         = version + 1,
          updated_at      = CURRENT_TIMESTAMP(3)
    WHERE order_id          = :orderId
      AND status            = 'PENDING'
      AND carrier_user_id IS NULL;
   ```

   | 受影响行数 | 含义 | 返回 |
   |---|---|---|
   | `1` | 抢占成功 | 继续第 5 步 |
   | `0` | 已被他人抢先 / 状态已变 | `409 ORDER_ALREADY_ACCEPTED` + 真实 `currentState` |

   **「先查再改」一律不通过评审**：两个人同时点，先查都看到 `PENDING`，后写的会覆盖前一个，两人都以为自己接到了。`WHERE` 里的 `status = 'PENDING' AND carrier_user_id IS NULL` 是乐观锁，不是重复校验。
   **不需要**手写 `SELECT ... FOR UPDATE`：条件更新自动加行锁。隔离级别显式 `READ COMMITTED`；死锁最多重试 2 次，仍失败 → `500`。
5. **写历史（同一事务）**：`INSERT order_status_history`（`from_status = 'PENDING'`、`to_status = 'ACCEPTED'`、`actor_user_id` = 当前用户）。`UPDATE` 与 `INSERT` 必须同一事务，否则出现「状态变了但没历史」，审计链断裂。
6. **受影响行数为 0 之后的判定顺序固定**：先查订单是否存在（`404`）→ 再查关系（`403`）→ 最后才判「状态已变」（`409`）。顺序颠倒会把别人的订单返回 `409`，泄露存在性。
7. **`carrier_user_id` 只写一次**：写进去之后任何路径都不能再改（§7.7 规则 3）。承运方接了单**没有退出路径**（§6.4）——想退只能在接之前不接，接了再退是纠纷源头（本期线下现金、无仲裁机制）。
8. **同一个请求不能被接两次**：第二次必然 `409`，**不得幂等返回 `200`**。
9. **不做自动重试**：服务端不得对 accept 重试，网关层也不得重试（§8.6）。超时后重发会造成「第一次其实成功了、第二次拿 409」的假冲突；客户端拿到 409 的正确动作是重新 `GET /delivery-requests/{id}` 或 `GET /orders/mine` 拉最新状态，**不重发原请求**。
**双向接单落点**：本接口是双向闭环的唯一交点（`04-delivery-browse.md` 匹配算法节）——寄件向环在本页只读看候选、不写归属；写归属只在承运方于任务详情点 Accept 时发生，就是这里。被抢先返回 `409` 后客户端停留当前页、提示「已被接单」并刷新本页，不跳页。
10. **409 是「世界变了」不是「请求写错了」**：用 400 会把用户引去改参数，而正确动作是刷新状态。这条是本接口最容易实现错的地方。
11. **本接口明确不做**（已知限制，不要自行扩展）：
    - 承运方取消 / 退出：设计上不存在，要加必须先改 `BACKEND-SPEC.md`；
    - 接单后顺带返回详情：响应只有四个字段；
    - 幂等键：第二次必然 409，按契约不是幂等接口；
    - 预约 / 定时接单、一次接多单：契约只有立即、单笔抢占。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清本地会话，回登录页 |
| `CANNOT_ACCEPT_OWN_REQUEST` | 这是自己发布的请求 | 提示「不能接自己的单」，不清会话；「接受」按钮本来就不该显示 |
| `REQUEST_NOT_FOUND` | 请求不存在 | 回列表刷新 |
| `ORDER_ALREADY_ACCEPTED` | 已被别人接走 / 状态已不是 `PENDING`；响应带真实 `currentState` | **刷新为最新状态**、重算入口，**不重发原请求** |
| `INTERNAL_ERROR` | 未预期异常（含死锁重试 2 次仍失败） | 通用提示 + 可重试；响应体不含堆栈、SQL、类名 |

**本接口没有 400**：没有请求体可校验，路径参数非法等同于「不存在」（404）。

## 依赖

- `01-auth.md`：需要有效 JWT，`carrierId` 从 `sub` 派生
- `02-delivery-create.md`：接单的前提是有一张 `PENDING` 订单
- `04-delivery-browse.md`：接单入口来自 `available` 列表或详情；接单后该请求从 `available` 消失
- `06-order-status.md`：接单后的 `ACCEPTED → PICKED_UP → IN_TRANSIT → DELIVERED` 由状态接口推进
- 权威定义：`docs/api/BACKEND-SPEC.md` §7.7 / §8.1（冲突时以它为准）
- 上游约定：[后端总览](README.md)
