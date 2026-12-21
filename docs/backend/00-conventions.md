# 00 · 通用约定（所有接口共用）

> 本文件是 `docs/backend/` 的横切约定。**功能文档不要重复定义这些规则，引用本节即可。**
> 冲突时：功能文档里的接口特有规则优先，通用规则以本节为准。

## 1. 传输与地址

| 项 | 约定 |
|---|---|
| 协议 | HTTPS（本地开发 `http://localhost:8080`） |
| baseURL | 客户端 `HTTPClient` 的 `baseURL`（无 `/api` 前缀），路径直接拼在其后：`baseURL + "auth/register"` |
| 路径写法 | 文档里一律写 `/auth/register` 这种**以 `/` 开头的完整路径**；客户端拼的是相对段 `auth/register`，两者指同一资源 |
| 媒体类型 | 请求与响应一律 `application/json; charset=utf-8` |
| 字符集 | UTF-8。中文、emoji 按字符计长（不是字节） |
| 超时 | 客户端单请求 30 秒（`HTTPClient.swift:36-42`）。服务端应在 30 秒内返回，长任务（匹配计算）不得让请求挂住 |

## 2. 鉴权

| 项 | 约定 |
|---|---|
| 头 | `Authorization: Bearer <accessToken>` |
| 免鉴权 | 只有 `POST /auth/register`、`POST /auth/login` |
| 身份来源 | 一律取 JWT `sub`。**请求体/查询参数里的 `senderId`/`carrierId`/`userId`/`actorId`/`role` 一律静默忽略**，不报错、更不采信 |
| 角色 | **没有角色字段**。`sender`/`carrier` 是订单上的关系，不是账号属性；同一用户可以在不同订单上是不同角色 |
| 管理员 | `users.is_admin` 每次查库判定，**不读 token** |

**token 生命周期（按客户端现状写实）**

| 项 | 现状 |
|---|---|
| 有效期 | 24 小时（`exp = iat + 86400`） |
| 存储 | 客户端当前是**内存**实现，进程重启即丢，必须重新登录（`mobile_app/OnwayApp/AppDependencies.swift` `InMemoryAuthTokenStore`） |
| 刷新 | **没有 refresh 接口**。过期只能重新登录 |
| 登出 | **没有后端接口**。客户端清掉本地 token 即可 |
| 401 处理 | 客户端清会话、回登录页。服务端不得用 401 表示「已登录但无权限」 |

**401 / 403 分界**

| 情况 | 返回 |
|---|---|
| 无 token / token 无效 / 过期 / 用户已不存在 | **401** `UNAUTHENTICATED` |
| 已登录，但对该资源做**写操作**而关系不对 | **403** `FORBIDDEN`（或域内码，如 `NOT_ASSIGNED_CARRIER`） |
| 已登录，但**查看**与自己无关的资源 | **404**（与「不存在」同码同文案，防止枚举） |

## 3. 时间

| 项 | 约定 |
|---|---|
| 格式 | ISO 8601 **UTC**，**必须带 `Z`**，如 `2026-12-21T09:30:00Z`（秒精度；毫秒可选，有则 `.SSS`） |
| 禁止 | 本地时区偏移（`+08:00`）、Unix 时间戳数字、无时区后缀的裸时间 |
| 字段命名 | 时刻用 `…At`（`createdAt`、`deliveredAt`），区间用 `{start, end}`（`expectedPickupWindow`） |
| 校验 | 区间一律 `end > start`（**相等也拒**） |
| 归月 | 收益按 `deliveredAt` 归月，不按 `createdAt` |

## 4. 金额与单位

| 项 | 约定 |
|---|---|
| 形状 | `Money = { "cents": <int>, "currencyCode": "MYR" }`，**整数分** |
| 禁止 | 浮点（`18.5`）、字符串（`"18.50"`）、单独数字不带币种 |
| 币种 | 本期固定 `MYR`，服务端下发、客户端不自创 |
| `null` 语义 | 金额字段为 `null` 表示**未知/未定价**，客户端**不得当 `0`**，也不得用 `suggestedPrice` 顶替 `totalAmount` |
| 单位 | 重量 **kg**、尺寸 **cm**、长度 **m**、载重 **t**、体积 **m³**。同一字段在契约里只有一个单位，不得混用 |

## 5. ID

| 类型 | 格式 | 客户端怎么用 |
|---|---|---|
| 用户 | `U-xxxxxxxx`（不透明） | 只透传，不解析 |
| 请求 / 订单 | `REQ-YYYYMMDD-NNNN` / `GP-…` 等稳定格式 | 当作**不透明字符串**，不解析、不从格式推断含义 |
| 路线 | 服务端生成 | 同上是字符串 |

路径里的 ID 必须做转义（`/` 会被拆成两段）。ID 一律以字符串在 JSON 里传输，不用数字。

## 6. 分页、排序、筛选

```
GET /orders/mine?relationship=sent&group=active&page=1&pageSize=20
```

| 项 | 约定 |
|---|---|
| 参数 | `page` 从 **1** 起；`pageSize` 默认 **20**，硬上限 **20**，超过按 20 截断（不报错） |
| 非法 | `page < 1`、`pageSize < 1`、带小数 → **400** `VALIDATION_FAILED`（不静默夹到 1） |
| 信封 | `{ "items": [...], "page": 1, "pageSize": 20, "total": 0 }` |
| 空结果 | `200` + `items: []` + `total: 0`。**不是 404、不是 204** |
| 超出末页 | `200` + 空 `items`，`total` 仍是真实总数。**不是错误** |
| 排序 | 每接口写死并**必须稳定**（一般 `createdAt DESC, id DESC`）。不稳定排序会让翻页重复或漏项 |
| 计数 | `total` 必须与 `items` 用**同一组 `WHERE`**、同一快照 |

## 7. 统一响应与错误信封

成功响应直接是业务对象（不包 `{data: …}`）。

**所有非 2xx 响应同一个形状：**

```json
{
  "status": 409,
  "code": "CONFLICT",
  "message": "Another carrier has already accepted this request.",
  "fieldErrors": [{ "field": "pickupTime", "message": "Pickup time cannot be in the past." }],
  "currentState": "ACCEPTED",
  "traceId": "7f3e9a2c"
}
```

| 字段 | 必填 | 说明 |
|---|---|---|
| `status` | 是 | HTTP 状态码，**必须与响应行一致** |
| `code` | 是 | 稳定机器码，客户端只认它分类 |
| `message` | 是 | 给人看的安全文案，可本地化 |
| `fieldErrors` | 否 | 仅 400；每项**只有** `field` + `message` |
| `currentState` | 否 | 仅 409（状态类冲突）；订单当前真实状态 |
| `traceId` | 否 | 排查用。**4xx 可带便于排障；500 不得带**（见下）。不带堆栈/SQL/内部路径 |

> **客户端现状（`6c0dcb0`）**：服务端**必须**返回 `currentState`，但客户端目前**不解析**它（`HTTPErrorMapper` 的 409 分支只给 `.conflict(currentState: nil)`）。规格不变，客户端后续补齐；后端不要因此省略该字段。
>
> **500 是例外，响应体必须逐字节等于三字段样例**：
>
> ```json
> { "status": 500, "code": "INTERNAL_ERROR", "message": "Something went wrong. Please retry." }
> ```
>
> 即 **500 不得带 `traceId` / `fieldErrors` / `currentState`**（依据 `docs/api/BACKEND-SPEC.md` §5.8.1 的快照要求，`09-errors.md` 已按此写）。`traceId` 只进**服务端日志**，客户端拿不到也不该依赖它。

**绝对不返回**：`stackTrace`、`exception`、`className`、`sql`、`serverPath`、内部主机名、数据库连接串、文件路径。

### fieldErrors

- 元素只有两个键：`field`、`message`，**没有 code**。
- `field` 用**点号路径**指向具体字段：`pickup.latitude`、`expectedPickupWindow.start`；数组元素用方括号：`specialHandling[2]`。
- 一次返回**全部**出错字段，不是只报第一个。
- `message` 文案要**稳定**：客户端靠它反推本地化文案，后端不要随意改写同一错误的措辞。

## 8. 并发与幂等

| 场景 | 约定 |
|---|---|
| 接单 | 条件更新（`WHERE status='PENDING' AND carrier_id IS NULL`），只看受影响行数；失败 **409** + `currentState`。**不得先查再改** |
| 状态推进 | 条件更新把期望状态写进 `WHERE`；非法流转 **409**，不得幂等成功 |
| 取消 | 非幂等：第二次取消 **409** |
| 创建 | 非幂等：重复提交产生多条。防重复是客户端责任 |
| 幂等键 | 本期契约**不定义** `Idempotency-Key` |

## 9. 重试与超时

| 接口类型 | 可否自动重试 |
|---|---|
| `GET` | 可（只读，安全） |
| `POST` / `PATCH` / `DELETE` | **不可自动重试**。非幂等，重发会造出「第一次成功、第二次 409」的假冲突 |

超时后正确做法：重新 `GET` 拉最新状态，不重发原请求。服务端对写接口也不做自动重试（死锁最多重试 2 次，仍失败 → 500）。

### 9.1 各接口能否安全重试

| 接口 | 可自动重试 | 理由 |
|---|---|---|
| `GET /orders/mine`、`/orders/{id}`、`/orders/{id}/history`、`/delivery-requests/available`、`/delivery-requests/{id}`、`/carriers/{id}`、`/carriers/me/earnings`、`/routes/mine`、`/routes/{id}`、`/notifications`、`/payment-methods`、`/addresses`、`/users/me`、`/admin/*` | **是** | 只读，重发不改变状态 |
| `POST /auth/register`、`/auth/login` | 否 | 可能重复建号；重试先做幂等判断 |
| `POST /delivery-requests` | 否 | 非幂等，重复会建两单 |
| `POST /routes` | 否 | 同上 |
| `POST /delivery-requests/{id}/accept` | **绝不** | 抢占类：超时后重发会拿到 409 假冲突 |
| `PATCH /orders/{id}/status` | 否 | 状态机写操作 |
| `POST /orders/{id}/cancel` | 否 | 第二次必然 409 |
| `POST /routes/{id}/close`、`POST/DELETE /routes/{id}/save` | 否 | 写操作 |
| `POST /notifications/{id}/read` | **是** | 标记已读天然幂等（已读再标仍成功） |
| `PATCH /users/me`、`POST/PATCH/DELETE /addresses` | 否 | 写操作，重试前先 GET 对账 |

## 10. 错误码总表

> 其它域文档出现的码必须在这里登记；若域文档用了未登记的码，README 的映射表会标出待对齐。

| HTTP | code | 触发条件 | 客户端动作 |
|---|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段缺失、类型错、越界、枚举非法、区间倒置 | 按 `fieldErrors[].field` 逐字段提示 |
| 400 | `ADDRESS_LIMIT_REACHED` | 单用户常用地址已达上限 50（域 09） | 提示「地址数量已达上限」，先删再加 |
| 401 | `UNAUTHENTICATED` | 无 token / 无效 / 过期 / 用户不存在 | 清会话，回登录页 |
| 401 | `INVALID_CREDENTIALS` | 邮箱不存在或密码错（**合并，不区分**） | 表单顶部提示，不清 token |
| 403 | `FORBIDDEN` | 已登录但对资源无权限（通用） | 提示无权，留在原页，不清会话 |
| 403 | `NOT_ASSIGNED_CARRIER` | 非该订单被指派的承运方 | 同上 |
| 403 | `NOT_ORDER_SENDER` | 非该订单寄件方 | 同上 |
| 403 | `CANNOT_ACCEPT_OWN_REQUEST` | 试图接自己发的单 | 提示「不能接自己的单」 |
| 403 | `ADMIN_ONLY` | 非管理员访问 admin 接口 | 提示无权 |
| 403 | `NOT_ROUTE_OWNER` | 已登录但对这条路线做写操作而非本人（域 03） | 提示无权，留在原页，不清会话 |
| 404 | `NOT_FOUND` | 资源不存在**或无权查看**（两者不可区分） | 提示「内容已不存在」+ 回列表 |
| 404 | `REQUEST_NOT_FOUND` | 请求不存在或无权 | 同上 |
| 404 | `ORDER_NOT_FOUND` | 订单不存在或无权 | 同上 |
| 404 | `CARRIER_NOT_FOUND` | 承运方不存在 | 回列表 |
| 404 | `ROUTE_NOT_FOUND` | 路线不存在**或无权查看**（域 03） | 回路线列表 |
| 404 | `ADDRESS_NOT_FOUND` | 常用地址不存在**或无权**（域 09） | 回地址列表 |
| 404 | `NOTIFICATION_NOT_FOUND` | 通知不存在**或无权**（域 09） | 回通知列表 |
| 409 | `CONFLICT` | 通用状态冲突（带 `currentState`） | 先重拉再算按钮，不重发 |
| 409 | `ILLEGAL_STATUS_TRANSITION` | 非法状态流转（跳步/回退/终态/同状态） | 用 `currentState` 刷新 |
| 409 | `INVALID_TRANSITION` | 同上，速记别名（非正式名，见「码名别名」） | 用 `currentState` 刷新 |
| 409 | `CANCELLATION_NOT_ALLOWED` | 取件后取消 | 刷新，提示不可取消 |
| 409 | `EMAIL_ALREADY_REGISTERED` | 注册邮箱已存在 | 邮箱字段行内提示 |
| 409 | `ORDER_ALREADY_ACCEPTED` | 订单已被他人接走（域接单） | 留页提示已被接单，先重拉再算按钮 |
| 429 | `RATE_LIMITED` | 触发限流（预留，本期未实现） | 退避后重试 |
| 500 | `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 可重试 |
| 503 | `ROUTE_SERVICE_UNAVAILABLE` | 路线服务不可用 | 「路线服务暂不可用」+ 重试 |

**码是稳定契约**：一经发布不可改名，只能新增；文案可优化，机器判断只依赖 `code`。

### 码名别名（同一事实只有一个正式名）

| 正式名 | 别名 | 处理 |
|---|---|---|
| `ILLEGAL_STATUS_TRANSITION` | `INVALID_TRANSITION` | 同一个 409 语义。服务端返回**正式名** `ILLEGAL_STATUS_TRANSITION`（v1 SPEC / 06 附录 A 的口径）；`INVALID_TRANSITION` 是速记别名。客户端只按 HTTP 409 处理、两种都要能识别。
| `ORDER_ALREADY_ACCEPTED` | `ALREADY_ACCEPTED` | 同一个 409 语义，正式名是带 `ORDER_` 前缀的那个。服务端返回**正式名**；客户端两种都要能识别。

### 两个请求体的兼容约定

| 接口 | 服务端必须接受 | 说明 |
|---|---|---|
| `PATCH /orders/{id}/status` | `{ "status": "PICKED_UP", "remark": "…" }`（正式），并兼容 `{ "to": "PICKED_UP" }` | 客户端 `StatusBody` 实际编码的是 `status`（不是 `to`）。只接 `to` 会让全部请求 400。`remark` 可缺省 |
| `POST /orders/{id}/cancel` | 无 body、`{}`、`{ "reason": "…" }` 三种 | `reason` 可缺省；缺省时 `note = null`。**`{"reason": ""}` 不算「没填」**——空串是用户明确清空，按有值处理 |

## 11. 服务端不信任客户端的事实

| 客户端可能提交 | 服务端必须 |
|---|---|
| `senderId` / `carrierId` / `userId` / `actorId` / `role` / `isAdmin` | 忽略，身份只取 `sub` |
| `status` / `fromStatus` | 忽略，状态只由服务端按状态机决定 |
| `orderId` / `requestId` / `routeId` | 忽略（服务端生成） |
| `createdAt` / `updatedAt` / `deliveredAt` / `acceptedAt` | 忽略，一律服务端时间 |
| `suggestedPrice` / `totalAmount` / `score` / `matchPercent` | 忽略，服务端计算 |
| `hasCandidates` | 忽略，派生字段不落库 |

**静默忽略，不报错**（客户端常把整个详情对象回传）。但若字段出现在**路径参数**里，它就是资源标识，必须校验存在性。
