# 05 · 接单（Accept）

> 唯一写 `orders.carrier_user_id` 的入口。本文件是实现方对「谁能接、接了之后世界变成什么样」的唯一判据。

## 1. 职责边界

| 本文件负责 | 不负责（见别处） |
|---|---|
| `POST /delivery-requests/{id}/accept` 的请求/响应、原子性、并发、幂等口径 | 候选怎么算、谁进候选名单 → `04-matching.md` |
| 接单成功后的订单状态、双方关系、时间线事件 | 订单详情/列表/推进/取消 → `06-orders.md` |
| 接单失败三态（被抢 / 消失 / 系统错）与客户端落点 | 进行中任务页字段 → `07-carrier-tasks.md` |
| 「承运方抢单」与「寄件方选择承运人」两条业务流程的 API 归属 | 错误码总表 → `00-conventions.md` |

**本期已定口径（Q2）**：**不做寄件方指定承运人 / 邀请**。寄件方在详情页只读看候选，不写归属。因此「寄件方选择候选人」这条业务**没有**独立端点，见 §3.3。

## 2. 接口清单

| 方法 | 路径 | 鉴权 | 成功 | 用途 |
|---|---|---|---|---|
| POST | `/delivery-requests/{id}/accept` | Bearer JWT | `200` | 承运方抢占一个 `PENDING` 请求 |

## 3. 请求

本节覆盖路径参数、请求头、请求体（空）与不允许出现的字段。

### 3.1 路径参数

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | string | 是 | `requestId`（**不是** `orderId`）。不透明字符串，服务端不得解析其格式 |

### 3.2 请求头

| 头 | 必填 | 值 |
|---|---|---|
| `Authorization` | 是 | `Bearer <accessToken>` |
| `Content-Type` | 否 | 本接口无请求体，可不带 |

### 3.3 请求体：**空**

客户端 `RequestRepositoryLive.acceptRequest(id:)` 发的是**空体**（`EmptyBody`）。服务端必须接受「无请求体」与「`{}`」两种写法，不得因缺 body 报 400。

**语义归属（写死，不再二选一）**：

| 业务流程 | API 归属 | 本期状态 |
|---|---|---|
| 承运方「抢单」 | 本端点。`carrierId` 由 token 隐式决定，请求体不带任何用户 ID | **本期实现** |
| 寄件方「选择这位承运人」 | **无独立端点**，也不复用本端点传 `carrierId` | **本期不做（Q2）** |

寄件方视角的行为是只读的：`GET /delivery-requests/{id}` 看候选 → 等承运方 Accept → 刷新看到状态变化。

> **备选方案（未采用，供评审）：** 若将来产品要做「寄件方指定承运人」，应新增 `POST /delivery-requests/{id}/select-carrier`，请求体 `{ "carrierId": string }`，鉴权要求 `sender_user_id = sub`，语义是「指定」而非「抢占」。
> 标记：**新增（客户端待接）**。本期不实现，客户端也没有对应调用；不要把它塞进 `/accept` 的请求体里（同一个端点两种授权主体会让「谁有权写归属」变得不可判定）。

### 3.4 请求体里不允许出现的字段

`senderId` / `carrierId` / `userId` / `actorId` / `status` / `orderId`。出现则**静默忽略**（不报错、不参与鉴权、不落库）。客户端传了这些是「读-改-写」的常见副作用，不是恶意。

## 4. 响应 `200`

客户端解码类型：`AcceptResponseBody`（`RequestRepositoryLive.swift`）。

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `orderId` | string | 是 | 被接订单的 ID |
| `carrierId` | string | 是 | 承运方用户 ID，**等于 JWT `sub`** |
| `senderId` | string | 是 | 寄件方用户 ID，等于该请求的 `sender_user_id` |
| `status` | string | 是 | 接单后的订单状态。**必须是 `ACCEPTED`，不能是 `PENDING`** |

**客户端校验**：`AcceptedOrder.make` 对 `status` 再判一次，`PENDING` 或未知 raw 值 → 客户端按「服务端违约」处理。所以 `status` 必须是六值枚举里的合法值，且不得为 `PENDING`。

响应**不要**多带 `request` / `matchResult` 等大对象：客户端只解上述四个字段，多带会让「接单后拿详情」变成隐式契约，而详情有独立接口（`06-orders.md`）。

```json
{
  "orderId": "GP-20261221-0001",
  "carrierId": "U-b2c3d4e5",
  "senderId": "U-a1b2c3d4",
  "status": "ACCEPTED"
}
```

## 5. 业务规则

判定顺序：任一不通过即返回对应错误码，**不再往下判**。

1. **鉴权**：无 token / 无效 / 过期 → `401 UNAUTHENTICATED`。
2. **取请求**：`requestId` 不存在 → `404 REQUEST_NOT_FOUND`。
3. **资格**：`sender_user_id = sub` → `403 CANNOT_ACCEPT_OWN_REQUEST`（不能接自己的单）。
4. **原子抢占**（见 §5.2）：请求仍可接（`PENDING` 且有可接订单）→ 成功；已被接 / 已取消 / 已过期 → `409`。
5. **写状态与归属**（同一事务，见 §5.1）。
6. **返回** §4 四字段。

### 5.1 成功时必须发生的事（同一事务）

| # | 动作 | 说明 |
|---|---|---|
| 1 | `orders.status`：`PENDING` → `ACCEPTED` | 条件更新，不得无条件覆盖 |
| 2 | `orders.carrier_user_id`：`NULL` → `sub` | **全系统只有两处写归属**：创建时写 `sender_user_id`，这里写 `carrier_user_id` |
| 3 | `orders.version = version + 1`、`updated_at` 更新 | 乐观锁与审计 |
| 4 | 追加一条 `order_status_history`：`from_status = PENDING`、`to_status = ACCEPTED`、`actor_user_id = sub` | 只追加，永不 UPDATE / DELETE |

事务边界：2 与 4 必须同一事务，否则出现「状态变了没历史」或「有历史状态没变」，审计链断裂。

### 5.2 原子性与并发（核心）

**判据**：N 个承运方同时接同一单，**只允许 1 个成功，其余全部 409**，且数据库里不得出现两个 `carrier_user_id`。

推荐的实现（任选其一，但必须能自证）：

| 做法 | 语句要点 |
|---|---|
| 条件更新（推荐） | `UPDATE orders SET status='ACCEPTED', carrier_user_id=:me, version=version+1 WHERE order_id=:id AND status='PENDING' AND carrier_user_id IS NULL;` 影响行数 `1` 才算成功，`0` → 409 |
| 唯一约束兜底 | `orders` 上「一个 request 只有一条有效订单」或 `carrier_user_id` 非空唯一的部分索引；冲突时捕获并转 409 |
| 行锁 | `SELECT ... FOR UPDATE` 锁订单行后再判状态 |

**不要**用「先 SELECT 查状态、再 UPDATE」作为唯一手段：两者之间有竞态窗口。条件更新的 `WHERE` 才是最终保证（与注册接口的唯一索引同理）。

**死锁**：并发更新同一行时最多重试 2 次，仍失败 → `500 INTERNAL_ERROR`（不要返回 409 掩盖）。

### 5.3 幂等：**非幂等**，重复接单返回 409

| 情形 | 返回 |
|---|---|
| 同一承运人重复接同一单（已 `ACCEPTED` 且 `carrier_user_id = sub`） | **`409 ORDER_ALREADY_ACCEPTED`** + `currentState` |
| 别的承运人接已被接走的单 | `409 ORDER_ALREADY_ACCEPTED` + `currentState` |
| 请求已取消 / 订单已终态 | `409 ILLEGAL_STATUS_TRANSITION` + `currentState` |

**为什么同一个人重复接不返回 200 幂等**：客户端把「409」当作「世界变了 → 刷新」，而幂等 200 会让界面以为「刚刚接成功」，掩盖「其实是很久以前接的」这个事实。且旧契约明确本接口非幂等。**两种 409 的 `code` 要能区分**，客户端才能决定是「提示已被抢」还是「提示状态不支持」。

## 6. 调用时序

```
承运方                      客户端                         服务端
  |  点「接单」                 |                              |
  |--------------------------->| 本地预检（可选）              |
  |                            |--- POST /delivery-requests/{id}/accept --->|
  |                            |                              | 鉴权 → 取请求 → 资格 → 原子抢占
  |                            |<--------- 200 四字段 --------|  成功：ACCEPTED + 归属 + 历史
  |                            |  跳 29 进行中任务页            |
  |                            |<--------- 409 + currentState -|  失败：刷新，不重发
  |                            |<--------- 404 --------------|  消失：回列表
```

**失败三态与客户端落点**（`AcceptState`）：

| HTTP | code | 客户端语义 | 界面 |
|---|---|---|---|
| `409` | `ORDER_ALREADY_ACCEPTED` | `takenByOther` | 整屏提示「已被接单」+ 回列表，**不重发** |
| `404` | `REQUEST_NOT_FOUND` | `gone` | 提示「该任务已不存在」+ 回列表 |
| `409` | `ILLEGAL_STATUS_TRANSITION` | 冲突 | 用 `currentState` 刷新，不重发 |
| `403` | `CANNOT_ACCEPT_OWN_REQUEST` | 无资格 | 提示「不能接自己的单」，「接受」按钮本不该出现 |
| `401` | `UNAUTHENTICATED` | 会话失效 | 清会话回登录页 |
| `500` / 网络 | `INTERNAL_ERROR` / 超时 | `failed` | 可重试；提交中按钮禁用 |

**提交中必须禁用按钮**，且不得自动重试（超时重发会造成「第一次其实成功了、第二次 409」的假冲突）。

## 7. 错误分支与返回码

| 码 | code | 触发条件 | 响应体要点 |
|---|---|---|---|
| 400 | `VALIDATION_FAILED` | 路径参数格式非法（如空串） | `fieldErrors: [{field:"id", message:...}]` |
| 401 | `UNAUTHENTICATED` | 无 / 无效 / 过期 token | 无 `fieldErrors` |
| 403 | `CANNOT_ACCEPT_OWN_REQUEST` | 寄件方接自己的单 | 无 `fieldErrors` |
| 404 | `REQUEST_NOT_FOUND` | 请求不存在 | 无 `fieldErrors`；不得区分「不存在」与「无权查看」 |
| 409 | `ORDER_ALREADY_ACCEPTED` | 已被接走 / 本人重复接 | **必带 `currentState`** |
| 409 | `ILLEGAL_STATUS_TRANSITION` | 当前状态不允许接（已取消、终态） | **必带 `currentState`** |
| 500 | `INTERNAL_ERROR` | 未预期异常（含死锁重试耗尽） | 不得含堆栈 / SQL / 类名 |

错误信封（与 `00-conventions.md` 一致，此处复述关键点）：

```json
{
  "status": 409,
  "code": "ORDER_ALREADY_ACCEPTED",
  "message": "Another carrier has already accepted this request.",
  "currentState": "ACCEPTED"
}
```

> `currentState` 是客户端 `AppError.conflict(currentState:)` 的必填来源；缺了它，客户端只能整页重拉。

## 8. 依赖

| 依赖 | 关系 |
|---|---|
| `01-auth-session.md` | JWT 校验、`sub` 派生；本接口全部鉴权规则来自它 |
| `04-matching.md` | 谁进候选、`fitsRoute` 等资格口径；本接口只做「最终抢占」 |
| `06-orders.md` | 接单后的订单读写（详情/列表/推进/取消）；本接口写的 `ACCEPTED` 是它的起点 |
| `07-carrier-tasks.md` | 接单成功后进入「进行中任务」列表的数据来源 |
| `00-conventions.md` | 信封、错误码总表、时间与金额格式 |

## 9. 示例

以下示例均可被 `json.loads` 解析，字段与 §4 / §7 一致。

### 9.1 成功

```json
{
  "orderId": "GP-20261221-0001",
  "carrierId": "U-b2c3d4e5",
  "senderId": "U-a1b2c3d4",
  "status": "ACCEPTED"
}
```

### 9.2 被抢（409）

```json
{
  "status": 409,
  "code": "ORDER_ALREADY_ACCEPTED",
  "message": "Another carrier has already accepted this request.",
  "currentState": "ACCEPTED"
}
```

### 9.3 请求已不存在（404）

```json
{
  "status": 404,
  "code": "REQUEST_NOT_FOUND",
  "message": "This delivery request no longer exists."
}
```

### 9.4 接自己的单（403）

```json
{
  "status": 403,
  "code": "CANNOT_ACCEPT_OWN_REQUEST",
  "message": "You cannot accept your own delivery request."
}
```

## 10. 验收清单

- [ ] 两个承运方并发接同一单：恰好 1 个 200、另一个 409，库里只有一个 `carrier_user_id`
- [ ] 成功后 `orders.status = ACCEPTED`、`carrier_user_id = sub`、`version` 递增、`order_status_history` 多一条
- [ ] 重复接同一单 → 409 `ORDER_ALREADY_ACCEPTED`（不是 200）
- [ ] 已取消的单 → 409 `ILLEGAL_STATUS_TRANSITION`
- [ ] 不存在 → 404 `REQUEST_NOT_FOUND`
- [ ] 接自己的单 → 403 `CANNOT_ACCEPT_OWN_REQUEST`
- [ ] 请求体带 `carrierId` 被静默忽略，落库仍是 `sub`
- [ ] 无 token → 401
- [ ] 409 响应体带 `currentState`
