# 接受任务（原子抢占）

| 项 | 值 |
|---|---|
| 接口 | `POST /delivery-requests/{id}/accept` |
| 优先级 | P0 |
| 依赖 | M-01 注册登录；`GET /delivery-requests/available`（没有列表就没有入口） |
| 前端对应 | 承运侧列表 / 详情页的「接受」按钮，消费方 `RequestRepository.acceptRequest(id:)` |
| 权威定义 | `docs/api/BACKEND-SPEC.md` §7.7、§8.1 |

承运方点「接受」，把自己写成这一单的承运方，订单从 `PENDING` 变 `ACCEPTED`。
**这是全系统唯一的抢占操作。**

---

## 1. 功能实现说明

### 1.1 职责边界

| 做 | 不做 |
|---|---|
| 用**一条条件 `UPDATE`** 抢占，把 `carrier_user_id` 写成当前用户、状态写成 `ACCEPTED` | 不建订单（订单在发布请求时就已存在，`PENDING`） |
| 同一事务内追加一条 `order_status_history`（`PENDING → ACCEPTED`） | 不触发匹配、不改 `sender_user_id`、不动建议价 |
| 抢不到时返回 `409`，并带上订单当前真实状态 | 不重试、不覆盖、不「第二个也算成功」 |
| 归属从 JWT 的 `sub` 派生 | 不读请求体里的任何用户 ID |

**`carrier_user_id` 只写一次。** 写进去之后，任何路径都不能再改它（§7.7 规则 3）。
承运方接了单没有退出路径（§6.4），要退出只能在**接之前**不接。

### 1.2 调用时序

```
承运方在详情页点「接受」
    → POST /delivery-requests/{id}/accept   （body 为空）
    → 事务开始
        ① 查订单是否存在          不存在 → 404
        ② 查是否自己的单          是     → 403 CANNOT_ACCEPT_OWN_REQUEST
        ③ UPDATE orders SET carrier_user_id=我, status='ACCEPTED', version=version+1
             WHERE order_id=? AND status='PENDING' AND carrier_user_id IS NULL
        ④ 受影响行数 = 1 ?
             否 → 说明已经不是 PENDING：再查一次订单，确认是「被接走」→ 409 ORDER_ALREADY_ACCEPTED
             是 → INSERT order_status_history (PENDING → ACCEPTED)
    → 事务提交
    → 200 返回 orderId / carrierId / senderId / status
```

**②在③之前**：自己的单不该走到抢占那一步。③之后如果受影响行数是 0，
就只剩「被抢了」这一种解释，直接 409。

### 1.3 业务规则

- [ ] 请求体必须为空；客户端传 `carrierUserId` / `carrierId` → **静默忽略**
- [ ] 三条必须同时满足才算成功：
      1. 订单当前 `status = 'PENDING'` 且 `carrier_user_id IS NULL`
      2. 当前用户**不是** `sender_user_id`
      3. `carrier_user_id` 只写一次，此后不可改
- [ ] 抢占成功 → `200`，响应里 `status` 固定 `"ACCEPTED"`、`carrierId` 必等于当前用户
- [ ] 抢占失败（已被别人接走 / 状态已变）→ **409 `ORDER_ALREADY_ACCEPTED`**，
      带 `currentState`（六个状态值之一）
- [ ] 自己的单 → `403 CANNOT_ACCEPT_OWN_REQUEST`
- [ ] 请求不存在 → `404 REQUEST_NOT_FOUND`
- [ ] **同一个请求不能被接两次**：第二次必然 409，**不得**幂等返回 200
- [ ] 状态变更与历史写入**必须同一事务**；否则会出现「状态变了但没历史」
- [ ] 服务端**不得**对 accept 做自动重试，网关层也不得重试（§8.6）

### 1.4 错误分支

| 触发条件 | HTTP | code | 客户端处理 |
|---|---|---|---|
| 没登录 / token 无效或过期 | 401 | `UNAUTHENTICATED` | 清 token 回登录页 |
| 这是自己发的请求 | 403 | `CANNOT_ACCEPT_OWN_REQUEST` | 提示「不能接自己的单」；按钮应本来就不显示 |
| 请求不存在 | 404 | `REQUEST_NOT_FOUND` | 回列表刷新 |
| 已被别人接走 / 状态已不是 `PENDING` | **409** | `ORDER_ALREADY_ACCEPTED` | **刷新为最新状态**，重算入口，**不重发原请求** |
| 未预期异常 | 500 | `INTERNAL_ERROR` | 通用提示 + 重试 |

**被抢走是 409，不是 400。** 400 表示「你的请求写错了」，用户会去改参数；
409 表示「世界变了」，用户该做的是刷新，不是重填。用 400 会把人引到错误的方向。

**409 不是网络错误。** 客户端拿到 409 的正确动作是
重新 `GET /delivery-requests/{id}` 或 `GET /orders/mine` 拉最新状态；
超时后重发 accept 会造成「第一次其实成功了、第二次拿 409」的假冲突。

### 1.5 原子抢占（必须这样实现）

**先查再改一律不通过评审。** 两个人同时点「接受」，先查再改会让两个人都以为自己接到了：

```
T1: SELECT ... WHERE status='PENDING'   → 看到 PENDING
T2: SELECT ... WHERE status='PENDING'   → 也看到 PENDING
T1: UPDATE ... SET carrier_user_id=2
T2: UPDATE ... SET carrier_user_id=3    ← 覆盖，一人白高兴
```

正确实现是**条件更新 + 判断受影响行数**：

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
| `1` | 抢占成功 | `200`，同一事务内 `INSERT order_status_history` |
| `0` | 已被他人抢先 / 状态已变 | `409 ORDER_ALREADY_ACCEPTED` |

**关键点：**

- `WHERE` 里的 `status = 'PENDING' AND carrier_user_id IS NULL` 是**乐观锁**，不是重复校验
- 判断依据必须是**数据库返回的受影响行数**，不能是「先 `SELECT` 再判断」
- 不需要手写 `SELECT ... FOR UPDATE`：条件更新会自动加行锁（§8.5）
- 状态更新与历史写入必须同一事务（§8.4）
- 隔离级别显式声明（`READ COMMITTED`）；死锁最多重试 2 次后返回 500

**受影响行数为 0 之后的判定顺序固定**：先查订单是否存在（`404`）→ 再查关系（`403`）→
最后才判「状态已变」（`409`）。顺序颠倒会把别人的订单返回 409 而不是 404，泄露存在性（§8.2）。

---

## 2. 字段说明

### 2.1 请求

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| （无 body） | — | — | 请求体必须为空 |

路径参数：

| 参数 | 类型 | 说明 |
|---|---|---|
| `id` | string | `requestId`，不是 `orderId` |

**注意路径里是 `requestId`**：接单是按请求接的，订单是随请求一起建的。
用 `orderId` 去接单在本契约里没有定义。

### 2.2 响应 `200`

| 字段 | 类型 | 必有 | 说明 |
|---|---|---|---|
| `orderId` | string | 是 | 订单 ID |
| `carrierId` | string | 是 | **必非空**，等于当前 JWT 的用户 ID |
| `senderId` | string | 是 | 该订单的寄件方 |
| `status` | string | 是 | 固定 `"ACCEPTED"` |

响应体**不返回** `request` / `matchResult` / 建议价。要拿这些，客户端自己再调详情。

### 2.3 客户端不得提交

| 字段 | 为什么 |
|---|---|
| `carrierUserId` / `carrierId` | 从 JWT 的 `sub` 派生；传了也不能决定归属 |
| `status` | 固定写 `ACCEPTED`，没有入口可指定 |
| `senderId` | 订单上已有，服务端不读请求体 |
| `acceptedAt` | 服务端时间 |

**行为：静默忽略，不报错。**

### 2.4 单位与格式

| 维度 | 正确写法 | 错误写法 |
|---|---|---|
| 路径参数 | `requestId` 字符串 | ~~`orderId`~~ ~~数字不加引号~~ |
| 状态 | 大写枚举 `ACCEPTED` | ~~`Accepted`~~ ~~`accepted`~~ |
| 时间 | ISO 8601（示例用 `+08:00`） | ~~时间戳~~ |

---

## 3. 完整示例

### 3.1 请求

```http
POST /delivery-requests/REQ-20261202-0001/accept HTTP/1.1
Authorization: Bearer <token>
Content-Type: application/json

{}
```

### 3.2 成功响应 `200`

```json
{
  "orderId": "MY-2026-1201-0001",
  "carrierId": "U-b2c3d4e5",
  "senderId": "U-a1b2c3d4",
  "status": "ACCEPTED"
}
```

### 3.3 被抢先 `409`

```json
{
  "status": 409,
  "code": "ORDER_ALREADY_ACCEPTED",
  "message": "Another carrier has already accepted this request.",
  "currentState": "ACCEPTED",
  "traceId": "req-8f3e9a2c"
}
```

### 3.4 接自己的单 `403`

```json
{
  "status": 403,
  "code": "CANNOT_ACCEPT_OWN_REQUEST",
  "message": "This request was created by you. You cannot carry your own parcel.",
  "traceId": "req-8f3e9a2c"
}
```

### 3.5 不存在 `404`

```json
{
  "status": 404,
  "code": "REQUEST_NOT_FOUND",
  "message": "This delivery request no longer exists.",
  "traceId": "req-8f3e9a2c"
}
```

---

## 4. 验证清单

- [ ] 正常接单 → 200；库里 `carrier_user_id` 是当前用户、`status='ACCEPTED'`、`version` +1
- [ ] 同一事务内多了一条 `order_status_history`：`from_status='PENDING'`、`to_status='ACCEPTED'`、`actor_user_id` 是当前用户
- [ ] 同一个人再点一次 → **409**，不是 200（不是幂等成功）
- [ ] 另一个承运方再点 → 409，且库里承运方**没有**被覆盖
- [ ] 接自己的单 → 403 `CANNOT_ACCEPT_OWN_REQUEST`
- [ ] 不存在的 id → 404 `REQUEST_NOT_FOUND`
- [ ] 请求体传 `carrierUserId=999` → 被忽略，库里仍是 token 对应的用户
- [ ] **并发测试（必做）**：N ≥ 5 个线程同时 accept 同一单 →
      恰好 **1 个 200 + N-1 个 409**；库里承运方只有一个人；历史只有一条 `PENDING → ACCEPTED`
- [ ] 先 `SELECT` 再 `UPDATE` 的实现 → 并发测试必挂（用来证明实现真的原子）
- [ ] 409 响应带 `currentState`，且是六个合法值之一
- [ ] 服务端没有对 accept 做任何自动重试
- [ ] 500 响应里没有堆栈、类名、SQL

---

## 5. 已知限制

| 没做 | 为什么 | 什么时候 |
|---|---|---|
| 承运方取消/退出 | §6.4 明确：承运方接受后**没有退出路径**。唯一取消入口只对 sender 开放。接了再退是纠纷源头（本期线下现金、无仲裁） | 不做 |
| 接单后顺带返回详情 | 响应只有四个字段；客户端需要就再拉详情 | 不做 |
| 幂等键 | 第二次必然 409，按契约不是幂等接口 | 待产品定义 |
| 预约/定时接单 | 契约只有立即抢占 | 不做 |
| 一次接多单 | 每次一个 `requestId` | 不做 |

**准入与验收的差异（以实现为准）：**

- 详情越权用 `404`（`04-delivery-browse.md` §1.5），但 **accept 的「自己的单」用 `403`**：
  这是业务规则不允许（不是「无权查看这条资源」），403 更准确，也和
  `assets/mock/delivery_requests/accept_403.json` 的 `CANNOT_ACCEPT_OWN_REQUEST` 对齐。
- 本文的 `404` 用 `REQUEST_NOT_FOUND`（路径参数是 `requestId`），与详情接口同一个 code；
  `ORDER_NOT_FOUND` 只用于按 `orderId` 操作的接口（改状态、取消）。
