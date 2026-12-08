# Onway Mock 数据契约（v1.0）

> 负责人：Lead 后端开发。本项目本期**没有真实后端**，移动端全部页面都靠这份 mock 渲染。
> 权威来源：`W1 §8`（REST 契约）+ `W3`（Table 3.6 为准，3.10 作废）+ `W7`（cancel / detail 按正文实现）+ `W4`（六状态裁定）。
> 实现对象：`mobile_app/OnwayDomain/Sources/OnwayDomain/Repositories.swift` 里的五个 Repository 协议。
> 落地位置：`assets/mock/**`，共 37 个 JSON 文件。

---

## 0. 一句话结论

**移动端可以照这份 mock 直接开工，字段名、状态值、错误信封、失败形态都按真后端口径造，接上真后端不需要改 UI 层。**

三条不可退让的红线：

1. 订单状态**只有六个值**：`PENDING / ACCEPTED / PICKED_UP / IN_TRANSIT / DELIVERED / CANCELLED`。`MATCHED` 不是状态（那是提案遗留），`COMPLETED` 是错误写法（正确是 `DELIVERED`）。
2. **「无合格候选」与「路线服务超时」是两个不同的响应形态**，不是「都返回空数组」。前者是正常业务结果（200，不可重试），后者是依赖故障（可重试）。
3. 字段名、错误结构、状态码**逐字对齐 W1 §8**，不许自创。

---

## 1. 契约路径：哪些能用，哪些已作废

以报告 **Table 3.6**（p.76）为唯一权威。Table 3.10 属早期测试计划草稿，其路径**全部作废**。

| 状态 | 路径 | 依据 |
|---|---|---|
| ✅ 有效 | `POST /auth/register` | W1 §8 |
| ✅ 有效 | `POST /auth/login` | W1 §8 |
| ✅ 有效 | `POST /delivery-requests` | W1 §8 |
| ✅ 有效 | `POST /routes` | W1 §8 |
| ✅ 有效 | `GET /delivery-requests/available` | W1 §8 |
| ✅ 有效 | `POST /delivery-requests/{id}/accept` | W1 §8 |
| ✅ 有效 | `PATCH /orders/{id}/status` | W1 §8 |
| ✅ 有效 | `GET /orders/mine` | W1 §8 |
| ✅ 有效（补录） | `POST /orders/{id}/cancel` | 报告 §4.3.3 正文（W3 Q-02 / W7 §2.1） |
| ✅ 有效（补录） | `GET /delivery-requests/{id}` | 报告 §4.3.3 正文（W3 Q-03 / W7 §2.1） |
| ❌ 作废 | `POST /register`、`POST /login` | Table 3.10 草稿 |
| ❌ 作废 | `POST /logout` | 无此接口，客户端清本地 token |
| ❌ 作废 | `POST /delivery-request`、`GET /delivery-request/{id}` | 少了个 `s` |
| ❌ 作废 | `POST /carrier-route`、`GET /carrier-route/{id}` | 契约叫 `/routes` |
| ❌ 作废 | `POST /match` | 匹配由服务端自动跑，客户端不调 |
| ❌ 作废 | `PUT /order/{id}/status` | 契约是 `PATCH /orders/{id}/status` |
| ❌ 作废 | `GET /order-history` | 契约叫 `/orders/mine` |
| — 不在范围 | `GET /admin/users`、`GET /admin/orders` | 移动端不做（D-08） |

---

## 2. 通用约定

### 2.1 字段命名

**wire 层（JSON）一律 camelCase**，与 Swift `Codable` 默认策略一致，**不启用** `keyDecodingStrategy = .convertFromSnakeCase`。
理由：一旦启用 snake_case 转换，同一个字段在 JSON 里写 `order_id`、在 DTO 里写 `orderId`，评审时无法逐字比对契约，G-11 会失守。

数据库列名（`sender_user_id` 等）属于服务端内部，**不出现在响应体里**。

### 2.2 时间与金额

| 类型 | 格式 | 示例 |
|---|---|---|
| 时间戳 | ISO 8601，UTC，带 `Z` | `2026-12-01T02:15:00Z` |
| 时间窗 | `{start, end}` 两个时间戳 | 见 §4.3 |
| 金额 | `{cents: Int, currencyCode: "MYR"}`，**整数分**，杜绝浮点误差 | `{"cents": 1850, "currencyCode": "MYR"}` |
| 距离 | `{meters: Int}`，必须 **> 0**，禁止用 0 表示失败 | `{"meters": 8450}` |
| 时长 | `{seconds: Int}` | `{"seconds": 1620}` |
| 坐标 | `{latitude, longitude, label?}`，纬度 ∈ [-90,90]，经度 ∈ [-180,180] | 见 §4.2 |
| 容量 | `capacityLiters: Int`（升，正整数）；重量 `weightKg: Int`（kg）；尺寸 `dimensionsCm.{length,width,height}`（cm） | W7 §4 |

**所有时间用固定值，禁止 `now()`**，否则快照测试天天漂移。

### 2.3 错误信封（统一结构）

所有 4xx / 5xx 响应体都是这一个形状：

```json
{
  "status": 409,
  "code": "ORDER_ALREADY_ACCEPTED",
  "message": "Another carrier has already accepted this request.",
  "fieldErrors": [{ "field": "email", "message": "Email format is invalid." }],
  "currentState": "ACCEPTED"
}
```

| 字段 | 必填 | 说明 |
|---|---|---|
| `status` | 是 | 与 HTTP 状态码一致的整数 |
| `code` | 是 | 稳定错误码，**机器判断只认这个**，不要 match 文案 |
| `message` | 是 | 面向用户的安全文案，**不含堆栈、类名、SQL、内部路径** |
| `fieldErrors` | 否 | 仅 400 使用，逐字段。**缺省时不是空数组而是不出现该键** |
| `currentState` | 否 | 仅 409 使用，回传订单当前真实状态（六个值之一），供客户端刷新定位 |

`fieldErrors` 的 `field` 用**点号路径**指向具体字段：`expectedPickupWindow.start`、`pickup.latitude`、`destination.longitude`。

**错误码缺失的畸形响应**（只有 `message`）→ 客户端按 500 处理（PRD AC-FR-13-5）。

### 2.4 状态码语义（全团队统一）

| 码 | 含义 | mock 文件 |
|---|---|---|
| 400 | 字段/格式非法 | `*_400.json` |
| 401 | 未认证 / token 无效 | `*_401.json` |
| 403 | 有身份但无权限/无关系 | `*_403.json` |
| 404 | 资源不存在 | `*_404.json` |
| 409 | 状态冲突（被抢占、非法流转、终态回退） | `*_409.json` |
| 500 | 未预期异常，不暴露内部细节 | `*_500.json` |
| 503 | 外部依赖（路线服务）不可用，可重试 | `available_503_route_failed.json` |

> **503 说明**：W1 §8 表里 `GET /delivery-requests/available` 只列了 401 / 500。路线服务故障本质是**依赖不可用**，语义上 503 比 500 精确。此处按 503 造，同时保留 `orders/mine_500.json` 作为真正的服务端异常样本。**需确认**：真后端若统一用 500，客户端 `ErrorMapper` 必须把 503 和 500 都映射到可重试的 `dependencyUnavailable`，不得只认一个。

---

## 3. 状态机（六个值，多一个都不行）

```
PENDING → ACCEPTED → PICKED_UP → IN_TRANSIT → DELIVERED
        ↘ CANCELLED（仅 sender，且只在 PENDING / ACCEPTED 可用）
```

| 值 | 含义 | 终态 |
|---|---|---|
| `PENDING` | 请求已创建，尚无承运方归属 | 否 |
| `ACCEPTED` | 承运方已接受，`carrierId` 已写入 | 否 |
| `PICKED_UP` | 货已取走 | 否 |
| `IN_TRANSIT` | 运输中 | 否 |
| `DELIVERED` | 已送达。**注意：不是 `COMPLETED`** | 是 |
| `CANCELLED` | 已取消 | 是 |

**`MATCHED` 不是状态。** 它是派生显示标志 `hasCandidates: Bool`，挂在仍是 `PENDING` 的订单上。
mock 里的表达：`ORD-20261201-0001` 是 `PENDING` + `hasCandidates: true` + `carrierId: null`——**有候选不等于有归属**。

**`COMPLETED` 是错误写法**，一律写 `DELIVERED`。UI 上的 `Completed` 只是订单列表的 **Tab 分组名**，不是状态值。

---

## 4. 接口逐个说明

### 4.1 认证

#### `POST /auth/register`

- 成功 `201` → `auth/register_201.json`
- 失败 `400` → `auth/register_400.json`（`fieldErrors` 覆盖 email / password / displayName）
- 失败 `409` → `auth/register_409.json`（`EMAIL_ALREADY_REGISTERED`）

响应体是**安全投影**，**不含** password / passwordHash / token / 内部字段（NFR-13）：

```json
{ "userId": "U-0001", "displayName": "Siti Aminah", "email": "siti.aminah@example.com", "isAdmin": false }
```

`isAdmin` 是**只读回显**，不是客户端可写字段。客户端任何请求体都不得出现它。

#### `POST /auth/login`

- 成功 `200` → `auth/login_200.json`（`{userId, displayName, token}`）
- 失败 `400` → `auth/login_400.json`
- 失败 `401` → `auth/login_401.json`

**401 文案必须是「邮箱或密码错误」这种不区分项的说法**（PRD AC-FR-02-1 防枚举）。mock 里写的是 `"Email or password is incorrect."`，不得改成「该邮箱不存在」。

---

### 4.2 `POST /delivery-requests`（创建寄件请求）

- 成功 `201` → `delivery_requests/create_201.json`
- 成功但路线服务失败 `201` → `delivery_requests/create_201_route_failed.json`
- 失败 `400` → `delivery_requests/create_400.json`
- 失败 `401` → `delivery_requests/create_401.json`

**请求体不含任何身份字段**（W1 §8.1）。`senderId` 由服务端从 JWT 派生，只在响应的 `order.senderId` 里回显。

响应结构：

```json
{
  "request": { ...请求实体... },
  "order":   { ...订单摘要... },
  "routeStatus": { "result": "OK", "distance": {...}, "duration": {...} }
}
```

`routeStatus.result` **只有 `OK` / `FAILED` 两个值**，刻意不叫 `status`，避免与订单 `status` 混淆。
`FAILED` 时形如：

```json
{ "result": "FAILED", "reason": "TIMEOUT", "retryable": true }
```

此时 `order.suggestedPrice` 为 `null`，订单仍然创建成功（**不能丢单**，NFR-07），但建议价算不出来。
客户端表现：订单已创建 + 建议价区显示「暂无建议价」，**不是**整个请求失败。

`reason` 枚举：`TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED`。

#### 请求实体（`request`）字段表

| 字段 | 类型 | 说明 |
|---|---|---|
| `requestId` | String | `REQ-YYYYMMDD-NNNN` |
| `parcelName` | String | 包裹名 |
| `parcelType` | String | `DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL` |
| `weightKg` | Int | > 0 |
| `dimensionsCm` | `{length,width,height}` | 单位 cm（W7 §4） |
| `specialHandling` | [String] | `NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT` |
| `pickup` | GeoPoint | 取件地 |
| `destination` | GeoPoint | 目的地 |
| `expectedPickupWindow` | `{start,end}` | 期望取件时间窗 |
| `createdAt` | String | 固定时间戳 |

#### 订单摘要（`order` / 列表项）字段表

严格对应 `OrderSummary`（`Repositories.swift:8-39`）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `orderId` | String | `ORD-YYYYMMDD-NNNN` |
| `requestId` | String | 对应的 `REQ-…` |
| `status` | String | **六值之一** |
| `hasCandidates` | Bool | 派生标志，**不是状态**。只读、只用于显示 |
| `carrierId` | String? | `PENDING` 时为 `null` |
| `senderId` | String | 服务端回显，客户端不可提交 |
| `createdAt` | String | 固定时间戳 |
| `suggestedPrice` | Money? | 嵌入式建议价（Q-04 裁定） |

---

### 4.3 `GET /delivery-requests/available`（浏览可接任务）

- 成功 `200` → `delivery_requests/available_200.json`（4 条，有满有空）
- 成功但空 `200` → `delivery_requests/available_200_empty.json`
- 依赖故障 `503` → `delivery_requests/available_503_route_failed.json`

分页信封（对应 `Page<T>`）：

```json
{ "items": [ ...订单摘要+request... ], "page": 1, "pageSize": 20, "total": 4 }
```

**硬约束**：自己的请求 100% 不出现（服务端排除，不是客户端过滤）。

**「空」与「故障」的区别**：

| 场景 | 响应 | 客户端 |
|---|---|---|
| 确实没人顺路 | `200` + `items: []` | 空态 + 「放宽条件」+「稍后再试」+「取消请求」。**不是错误** |
| 系统没算出来 | `503` + 错误信封 | 错误态 + 「重试」 |

`available_200_empty.json` 的 `total` 是 `0`，`items` 是 `[]`——**这是合法业务结果，不许当错误**。

---

### 4.4 `POST /delivery-requests/{id}/accept`（接受任务，抢占）

- 成功 `200` → `delivery_requests/accept_200.json`
- 失败 `403` → `delivery_requests/accept_403.json`（`CANNOT_ACCEPT_OWN_REQUEST`，自己的单）
- 失败 `404` → `delivery_requests/accept_404.json`
- 失败 `409` → `delivery_requests/accept_409.json`（`ORDER_ALREADY_ACCEPTED`，被别人抢了，`currentState: "ACCEPTED"`）

成功响应是 `AcceptedOrder` 形状，**`carrierId` 必非空**（对应 `MatchResult.swift:91-114`）：

```json
{ "orderId": "ORD-20261201-0001", "carrierId": "U-0002", "senderId": "U-0001", "status": "ACCEPTED" }
```

**409 的处理是「刷新」，不是「重发原请求」**。POST 绝不自动重试（会造成重复接受）。

---

### 4.5 `GET /delivery-requests/{id}`（请求详情 + 匹配结果）

这是本任务最关键的一个接口，`matchResult` 的 **`type` 字段决定客户端走哪个分支**，一共三种形态：

#### 形态一：有候选

`delivery_requests/detail_200_candidates.json`

```json
{
  "type": "CANDIDATES",
  "evaluatedAt": "2026-12-01T02:16:10Z",
  "candidates": [
    { "requestId": "REQ-20261201-0001", "carrierId": "U-0002",
      "score": 0.87, "detour": { "meters": 1200 }, "timeWindowFit": 0.92 }
  ],
  "candidateLimit": 20
}
```

候选按 `score` **严格降序**。`score` 与 `timeWindowFit` 都是 0~1 的归一化值。

#### 形态二：无合格候选（**正常业务结果**）

`delivery_requests/detail_200_no_eligible.json`

```json
{
  "type": "NO_ELIGIBLE_CANDIDATE",
  "evaluatedAt": "2026-12-01T07:31:05Z",
  "evaluatedCandidateCount": 6,
  "rejectedByHardFilter": {
    "INSUFFICIENT_CAPACITY": 4,
    "GOODS_RESTRICTION": 1,
    "TIME_WINDOW_UNSATISFIABLE": 1
  }
}
```

- HTTP **200**，不是 4xx/5xx
- **不可重试**（`retryable` 字段刻意不存在，因为这不是失败）
- 客户端渲染：空态 + 「放宽条件」/「稍后再试」/「取消请求」
- **绝不映射成任何错误码**

#### 形态三：路线服务失败（**可重试故障**）

`delivery_requests/detail_200_route_failed.json`

```json
{
  "type": "ROUTE_SERVICE_FAILED",
  "reason": "TIMEOUT",
  "retryable": true,
  "failedAt": "2026-12-01T07:31:05Z",
  "attemptCount": 2,
  "timeoutMs": 20000
}
```

- **不可退化成空数组**（W6 §4.1 铁律 4）
- **不可把距离写成 0**（用 0 兜底 = 匹配分全错，NFR-12 明令禁止）
- 客户端渲染：错误态 + 「重试」

> **为什么两者都是 200**：HTTP 层面服务端都成功返回了一个「匹配结果对象」。区分靠 `type` 与 `retryable`，**不靠状态码**。客户端必须用 `MatchResult` 四态联合（`MatchResult.swift:20-46`）解析，`isError` 与 `isRetryable` 已由类型提供。

#### 附带的 `routeStatus`

三种形态都带 `routeStatus`（`OK` / `FAILED`），供 UI 显示距离与用时。`NO_ELIGIBLE_CANDIDATE` 时 `routeStatus.result` 仍是 `OK`——因为**路线算出来了，只是没人顺路**。这是两个概念的分离证据。

#### 其他字段

- `404` → `delivery_requests/detail_404.json`

> **W7 §2.3 待确认项**：详情是否含状态历史。当前按「**含候选、不含历史**」造；历史走 `GET /orders/mine`。真后端就绪时必须确认。

---

### 4.6 `POST /routes`（发布承运路线）

- 成功 `201` → `routes/create_201.json`
- 失败 `400` → `routes/create_400.json`
- 失败 `401` → `routes/create_401.json`

```json
{
  "routeId": "RTE-20261201-0001",
  "origin": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
  "destination": { "latitude": 2.7456, "longitude": 101.7072, "label": "KLIA Terminal 1" },
  "departureTime": "2026-12-02T08:30:00Z",
  "arrivalWindow": { "start": "2026-12-02T09:15:00Z", "end": "2026-12-02T10:30:00Z" },
  "transportMode": "car",
  "capacityLiters": 120,
  "restrictions": ["NO_FRAGILE", "NO_LIQUID"]
}
```

`transportMode` 枚举：`car` / `motorcycle` / `van` / `bicycle` / `walking`（对应 `TransportMode`）。
路线同样**不含**任何用户 ID 字段，归属由 JWT 派生。

---

### 4.7 `PATCH /orders/{id}/status`（更新状态）

- 成功 `200` → `orders/status_200.json`
- 失败 `400` → `orders/status_400.json`（`status` 值不在六值枚举内）
- 失败 `403` → `orders/status_403.json`（`NOT_ASSIGNED_CARRIER`）
- 失败 `404` → `orders/status_404.json`
- 失败 `409` → `orders/status_409.json`（`ILLEGAL_STATUS_TRANSITION`，`currentState: "ACCEPTED"`）

成功响应：

```json
{
  "order": { ...订单摘要，status 已是新值... },
  "historyEvent": {
    "orderId": "ORD-20261201-0002",
    "fromStatus": "ACCEPTED",
    "toStatus": "PICKED_UP",
    "actorId": "U-0002",
    "at": "2026-12-02T09:05:00Z",
    "note": "Picked up at KL Sentral locker"
  }
}
```

**状态历史是 append-only**，`historyEvent` 只追加，不提供删除接口。

**合法流转**（只有 6 对，其余 30 对全部 409）：

| from | to | 谁 |
|---|---|---|
| `PENDING` | `ACCEPTED` | 任何非寄件方的合格账号 |
| `PENDING` | `CANCELLED` | 寄件方 |
| `ACCEPTED` | `PICKED_UP` | 被指派的承运方 |
| `ACCEPTED` | `CANCELLED` | 寄件方 |
| `PICKED_UP` | `IN_TRANSIT` | 被指派的承运方 |
| `IN_TRANSIT` | `DELIVERED` | 被指派的承运方 |

**承运方永远不能取消**（W4 §3.5）。`PICKED_UP` 之后寄件方也不能取消。

---

### 4.8 `GET /orders/mine`（我的订单/历史）

- 成功 `200` → `orders/mine_200.json`（7 条，覆盖全部六个状态）
- 成功但空 `200` → `orders/mine_200_empty.json`
- 失败 `401` → `orders/mine_401.json`
- 失败 `500` → `orders/mine_500.json`

**是 O1 统一订单列表的唯一数据源**。`relationship`（`sent` / `carried` / `all`）与 `group`（`pending` / `active` / `completed`）是**客户端侧筛选维度**。

> **需确认**：这两个筛选参数是由服务端在 query string 上支持，还是客户端拉回来后本地分组。当前 mock 按「服务端返回全量、客户端本地分组」造（W7 §2.4 的「放宽条件」同属客户端侧重发）。若真后端要服务端过滤，`orders/mine_200.json` 需拆成多份不同 `group` 的样本。

`group` 与状态映射（**`Completed` 只是 Tab 名**）：

| group | 含哪些状态 |
|---|---|
| `pending` | `PENDING` |
| `active` | `ACCEPTED`、`PICKED_UP`、`IN_TRANSIT` |
| `completed` | `DELIVERED`、`CANCELLED` |

**500 响应体不含堆栈、类名、SQL、内部路径**（PRD AC-FR-13-2）：`{"status":500,"code":"INTERNAL_ERROR","message":"Something went wrong. Please retry."}`。

---

### 4.9 `POST /orders/{id}/cancel`（取消订单）

- 成功 `200` → `orders/cancel_200.json`
- 失败 `403` → `orders/cancel_403.json`（`NOT_ORDER_SENDER`，只有寄件方能取消）
- 失败 `404` → `orders/cancel_404.json`
- 失败 `409` → `orders/cancel_409.json`（`CANCELLATION_NOT_ALLOWED`，`currentState: "PICKED_UP"`）

成功响应同 §4.7 结构：`{order, historyEvent}`，`order.status` 已是 `CANCELLED`。

**取消是写状态 + 追加历史事件，不是删记录**。取消后订单仍能在 `/orders/mine` 里查到。

`reason` 可选，留空不阻断取消（PRD AC-FR-04-6）。

---

## 5. 「空结果」与「路线失败」的完整对照表

这是本项目最容易写歪的地方，单独列表。四条铁律来自 `W6 §4.1`：

| 维度 | 无合格候选 | 路线服务失败 |
|---|---|---|
| `matchResult.type` | `NO_ELIGIBLE_CANDIDATE` | `ROUTE_SERVICE_FAILED` |
| HTTP 状态码 | `200` | `200`（`available` 接口是 `503`） |
| `retryable` 字段 | **不出现** | `true` |
| 是否错误 | **不是错误** | 是错误 |
| 客户端 `isError` | `false` | `true` |
| 客户端 `isRetryable` | `false` | `true` |
| 主操作 | 「放宽条件」（改输入重发） | 「重试」（重发同一请求） |
| 辅助操作 | 「稍后再试」+「取消请求」 | 无 |
| 文案与图标 | 中性色、中性图标 | 错误样式、warning 图标 |
| 是否给「重试原请求」 | **不给**（再点还是空） | 给 |
| 距离字段 | 有（路线算出来了） | **没有**（算不出来就绝不写 0） |
| 对应类型 | `MatchResult.noEligibleCandidate` | `MatchResult.routeServiceFailed(reason)` |

**mock 文件对照**：

| 文件 | 形态 |
|---|---|
| `delivery_requests/detail_200_no_eligible.json` | 无合格候选 |
| `delivery_requests/detail_200_route_failed.json` | 路线服务超时 |
| `delivery_requests/available_200_empty.json` | 空列表（第三种：没人发布任务，不是匹配问题） |
| `delivery_requests/available_503_route_failed.json` | 依赖故障 |

---

## 6. 文件清单与 Repository 映射

命名规则：`<资源组>/<动作>_<http状态码>[_<变体>].json`。**文件名即场景**，测试里直接引用文件名，禁止在测试内联构造大段 JSON。

| # | 接口 | 成功 | 受控失败 | Repository 方法 |
|---|---|---|---|---|
| 1 | `POST /auth/register` | `register_201` | `register_400`、`register_409` | `AuthRepository.register` |
| 2 | `POST /auth/login` | `login_200` | `login_400`、`login_401` | `AuthRepository.login` |
| 3 | `POST /delivery-requests` | `create_201`、`create_201_route_failed` | `create_400`、`create_401` | `RequestRepository.createRequest` |
| 4 | `POST /routes` | `routes/create_201` | `routes/create_400`、`routes/create_401` | `RouteRepository.publishRoute` |
| 5 | `GET /delivery-requests/available` | `available_200`、`available_200_empty` | `available_503_route_failed` | `RequestRepository.fetchAvailableRequests` |
| 6 | `POST /delivery-requests/{id}/accept` | `accept_200` | `accept_403`、`accept_404`、`accept_409` | `RequestRepository.acceptRequest` |
| 7 | `PATCH /orders/{id}/status` | `orders/status_200` | `orders/status_400`、`403`、`404`、`409` | —（见 §7 缺口 1） |
| 8 | `GET /orders/mine` | `orders/mine_200`、`mine_200_empty` | `mine_401`、`mine_500` | `OrderRepository.fetchOrders` |
| 9 | `GET /delivery-requests/{id}` | `detail_200_candidates`、`detail_200_no_eligible`、`detail_200_route_failed` | `detail_404` | `OrderRepository.fetchOrderDetail` / `RouteRepository.matchCandidates` |
| 10 | `POST /orders/{id}/cancel` | `orders/cancel_200` | `cancel_403`、`cancel_404`、`cancel_409` | `OrderRepository.cancelOrder` |

### 6.1 数据一致性（能串成故事）

同一组 mock 里的 ID 互相引用得上，跨页面流程才走得通：

| 用户 | 身份 |
|---|---|
| `U-0001` Siti Aminah | 当前登录用户（寄件方视角） |
| `U-0002` Ahmed Rahman | 承运方 A |
| `U-0003` Lim Wei Jie | 承运方 B |
| `U-0004` Nur Farah | 承运方 C（只在候选里出现） |

订单覆盖全部六个状态：

| 订单 | 状态 | `hasCandidates` | `carrierId` |
|---|---|---|---|
| `ORD-20261201-0001` | `PENDING` | `true` | `null` |
| `ORD-20261201-0002` | `ACCEPTED` | `true` | `U-0002` |
| `ORD-20261201-0003` | `PICKED_UP` | `true` | `U-0003` |
| `ORD-20261201-0004` | `IN_TRANSIT` | `true` | `U-0002` |
| `ORD-20261201-0005` | `DELIVERED` | `true` | `U-0003` |
| `ORD-20261201-0006` | `CANCELLED` | `false` | `U-0002` |
| `ORD-20261201-0007` | `PENDING` | `false` | `null` |

### 6.2 隐私

禁止真实个人信息（NFR-13）。姓名用 `Siti Aminah` / `Ahmed Rahman` 这类明显虚构值；邮箱用 `@example.com`；坐标用吉隆坡公开地标（KL Sentral、Bangsar South、Sunway Pyramid、KLIA）附近的合理值，**不用真实住址**。

---

## 7. 已知缺口与待确认项

这几条不会阻塞移动端开工（mock 已按临时口径造好），但接真后端前必须确认：

| # | 缺口 | 当前 mock 口径 | 需谁确认 |
|---|---|---|---|
| 1 | **`PATCH /orders/{id}/status` 没有对应的 Repository 方法** | `Repositories.swift` 里 `OrderRepository` 只有 `fetchOrders` / `fetchOrderDetail` / `cancelOrder`，**缺 `updateStatus`**。mock 文件已按契约造好 | 移动端 Lead：补协议方法（属 domain 层变更） |
| 2 | `GET /orders/mine` 的 `relationship` / `group` 是服务端过滤还是客户端本地分组 | 按「服务端返回全量、客户端本地分组」造 | 真后端就绪时确认 |
| 3 | `GET /delivery-requests/{id}` 是否返回状态历史 | 按「含候选、不含历史」造（W7 §2.3） | 真后端就绪时确认 |
| 4 | 路线服务故障用 503 还是 500 | `available` 用 503，`mine` 用 500 作对照样本 | 真后端就绪时确认；客户端两种都要映射到可重试 |
| 5 | 建议价是嵌入式还是独立接口（Q-04） | 按嵌入式：`order.suggestedPrice` | 真后端就绪时确认 |
| 6 | `POST /delivery-requests` 路线失败时，是 201 还是非 2xx | 按 **201**（订单已创建，不能丢单，NFR-07） | 真后端就绪时确认 |

---

## 8. 给移动端的验收要求

**这份 mock 只负责数据形态，不负责 UI。** 但移动端消费它时必须满足：

1. **状态值只认六个**，解析到 `MATCHED` / `COMPLETED` 必须**解析失败**，不得降级成默认值（W6 §1.1）。
2. **`matchResult.type` 必须走四态联合**，不得用「数组是否为空」判断。空数组只能来自 `NO_ELIGIBLE_CANDIDATE` 对应的 UI 分支。
3. **`hasCandidates` 不参与流转判断**，只用于显示 `New matches` 标记。
4. **409 是刷新，不是重试**。`accept` / `status` / `cancel` 的 POST/PATCH 绝不自动重试。
5. **400 后表单内容必须保留**，只把 `fieldErrors` 里的字段标红。
6. **`routeStatus.result === "FAILED"` 时距离字段不存在**，UI 不得渲染 0 km。
7. **500 响应体里的字段一个都不许渲染到界面**，只显示通用提示 + 重试。

**关于 `MockRepository` 骨架**：本任务的 allowed_files 只有 `docs/api/MOCK-CONTRACT.md` 与 `assets/mock/**`，`mobile_app/` 属移动端 Lead 的占用范围，后端侧**不越界写**。若移动端需要 `MockRepository` 骨架（实现 OnwayDomain 的五个协议 + 读这批 JSON），需要另开工单派给能写 `mobile_app/` 的角色。本文 §6 的 Repository 映射表已给出每个方法该读哪个文件，照表填即可。
