# 发布寄件请求

| 项 | 值 |
|---|---|
| 接口 | `POST /delivery-requests` |
| 优先级 | P0 |
| 依赖 | M-01 注册登录（没有 token 调不了） |
| 前端对应 | B1 `SendParcelView` → B2 `SendPlaceView` → B3 `SendTimeView` → B4 `SendReviewView` 提交 |
| 权威定义 | `docs/api/BACKEND-SPEC.md` §7.3 |

寄件人填完包裹信息后，把请求发给系统；系统建一条 `PENDING` 订单，并把建议价一并返回。

---

## 1. 功能实现说明

### 1.1 职责边界

| 做 | 不做 |
|---|---|
| 在**同一事务**内建 `delivery_requests` + `orders`（`PENDING`）+ 首条 `order_status_history` | **不返回匹配结果**（没有候选列表，那是详情接口的事） |
| 订单初始状态固定 `PENDING`，`carrier_user_id = NULL` | 不写 `carrier_user_id`，也不改状态 |
| 建议价用它自己算的结果，可失败、可为 `null` | 不提供独立的估价接口 |
| 归属从 JWT 的 `sub` 派生 | 不读客户端传的任何身份、ID、状态字段 |
| 请求成功后触发匹配，产物写 `matching_records` | 匹配**不改变订单状态、不写承运方** |

**建议价是附属信息，不是创建的前置条件。** 路线服务挂了，订单照样要建成功——
丢单比没有建议价严重得多（§7.3「路线服务失败时仍返回 201」）。

### 1.2 调用时序

```
B1 包裹信息 → B2 取送地 → B3 时间窗 → B4 核对
    → 前端本地校验（必填、上限、时间窗）
    → POST /delivery-requests
    → 事务开始
        INSERT delivery_requests
        INSERT orders (status='PENDING', carrier_user_id=NULL)
        INSERT order_status_history (from_status=NULL, to_status='PENDING')
    → 事务提交
    → 调路线服务算距离/时长/建议价（失败不影响已提交的订单）
    → 201 返回 request + order + routeStatus
    → 异步触发匹配（写 matching_records，不改订单）
```

**建单事务与路线服务是两个阶段。** 不要在事务里等外部 HTTP——路线服务超时会把
数据库连接一起拖住，高峰期直接拖垮建单。

### 1.3 业务规则

- [ ] `parcelName` 去首尾空白后长度 1–80；空白串按缺失处理
- [ ] `parcelType` 必须是五个值之一：`DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL`。
      大小写敏感，未定义值返回 400，**不默认成 `GENERAL`**
- [ ] `weightKg` 必须是整数，1 ≤ x ≤ 500。`1.5` 返回 400（不是四舍五入）
- [ ] `dimensionsCm.length` / `width` / `height` 各为整数，1 ≤ x ≤ 300，单位 **cm**
- [ ] `specialHandling` 元素必须来自 `NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT`，
      最多 4 项，省略时按 `[]` 存
- [ ] `pickup.latitude` / `destination.latitude` 在 [-90, 90]，经度在 [-180, 180]
- [ ] `pickup.label` / `destination.label` 可选，长度 ≤ 120
- [ ] `expectedPickupWindow.start` 必须是 ISO 8601 且**晚于当前时间**；`end` 必须**晚于 `start`**
- [ ] `userOfferedPrice` 可选，结构 `{cents, currencyCode}`，**只落库记录，不参与建议价计算**
- [ ] 订单号、请求号由服务端生成，且必须并发安全（见 §1.5）
- [ ] 客户端传 `senderId` / `senderUserId` / `orderId` / `requestId` / `status` / `createdAt` / `hasCandidates` / `suggestedPrice`
      → **静默忽略，不报错**（前端会把详情对象整体回传）
- [ ] 本接口**非幂等**：重复提交会产生多条请求与订单。防重复点击是客户端的责任（§8.6）
- [ ] 一张请求只能对应一张订单（`uk_orders_request` 兜底）

### 1.4 错误分支

| 触发条件 | HTTP | code | 客户端处理 |
|---|---|---|---|
| 任一字段缺失/格式错/越界/枚举非法 | 400 | `VALIDATION_FAILED` | 按 `fieldErrors[].field` 逐字段行内显示，保留已填内容 |
| 时间窗 `start` 已过去 | 400 | `VALIDATION_FAILED` | 指向 `expectedPickupWindow.start` |
| 时间窗 `end` ≤ `start` | 400 | `VALIDATION_FAILED` | 指向 `expectedPickupWindow.end` |
| 没登录 / token 无效或过期 | 401 | `UNAUTHENTICATED` | 清 token 回登录页 |
| 未预期异常 | 500 | `INTERNAL_ERROR` | 「服务异常，请稍后重试」 |

**本接口没有 409。** 字段冲突在这里都归 400；`409` 是状态机接口（接单/改状态/取消）的语义。
**路线服务失败不是错误**：仍返回 201，只是 `routeStatus.result = "FAILED"`、`suggestedPrice = null`。

### 1.5 订单号与请求号的生成（必须并发安全）

**禁止 `SELECT COUNT(*) + 1`。** 两个并发事务会读到同一个 count，于是拿到同一个号：
轻则唯一键冲突报 500，重则写入两条同号订单（如果没加唯一约束）。

```
T1: SELECT COUNT(*) FROM orders   → 41
T2: SELECT COUNT(*) FROM orders   → 41
T1: INSERT orders (order_no = 42)
T2: INSERT orders (order_no = 42)  ← 撞号
```

同样禁止「取当前时间戳拼接」「随机数拼接后不校验」。正确做法三种，按优先级：

**A. 直接用数据库自增（推荐，也是 `BACKEND-SPEC.md` §3.1 的 DDL）**

`orders.order_id` / `delivery_requests.request_id` 都是 `BIGINT UNSIGNED AUTO_INCREMENT`。
由 InnoDB 分配，天然并发安全。JSON 里转成字符串返回（§5.2）。

**B. 需要可读编号时，用独立的序列行原子自增**

不要数行数，让数据库对一个**计数器行**做自增，一次只有一个事务能推进：

```sql
-- 一天一行、一类编号一行；UPDATE 会拿行锁，天然串行
UPDATE id_sequences
   SET next_val = LAST_INSERT_ID(next_val + 1)
 WHERE scope = 'ORDER:2026-12-12';

SELECT LAST_INSERT_ID();   -- 本事务分到的号
```

**C. 需要分布式/不可猜测时用 UUIDv7（或 ULID）**

时间有序、无需协调者、不会撞号。代价是比自增长，适合对外暴露。

**共同要求：唯一性最终由数据库约束保证。** 不论用哪种生成方式，
`orders.order_id` 是主键、`delivery_requests.request_id` 是主键，撞号必须直接失败，
而不是静默覆盖。若另建可读编号列（如 `order_no`），必须加 `UNIQUE` 并在冲突时重试一次。

---

## 2. 字段说明

### 2.1 请求

| 字段 | 类型 | 必填 | 取值范围 | 默认 | 校验规则 |
|---|---|---|---|---|---|
| `parcelName` | string | 是 | 1–80 字符 | — | trim 后非空 |
| `parcelType` | string | 是 | 五个枚举值 | — | 严格匹配，大小写敏感 |
| `weightKg` | integer | 是 | 1–500 | — | 整数；单位 **kg** |
| `dimensionsCm` | object | 是 | 见下 | — | 三个字段都必填 |
| `dimensionsCm.length` | integer | 是 | 1–300 | — | 单位 **cm** |
| `dimensionsCm.width` | integer | 是 | 1–300 | — | 单位 **cm** |
| `dimensionsCm.height` | integer | 是 | 1–300 | — | 单位 **cm** |
| `specialHandling` | string[] | 否 | 四个枚举值 | `[]` | 元素合法；最多 4 项 |
| `pickup` | object | 是 | 见 2.2 | — | 必填坐标 |
| `destination` | object | 是 | 见 2.2 | — | 必填坐标 |
| `expectedPickupWindow` | object | 是 | 见下 | — | — |
| `expectedPickupWindow.start` | string | 是 | ISO 8601 | — | **必须晚于当前时间** |
| `expectedPickupWindow.end` | string | 是 | ISO 8601 | — | **必须晚于 `start`** |
| `userOfferedPrice` | object | 否 | `{cents, currencyCode}` | — | `cents ≥ 0`；仅记录，不影响建议价 |

### 2.2 坐标对象

| 字段 | 类型 | 必填 | 校验规则 |
|---|---|---|---|
| `latitude` | number | 是 | -90 ≤ x ≤ 90 |
| `longitude` | number | 是 | -180 ≤ x ≤ 180 |
| `label` | string | 否 | 长度 ≤ 120 |

### 2.3 响应

| 字段 | 类型 | 必有 | 说明 |
|---|---|---|---|
| `request.requestId` | string | 是 | 服务端生成 |
| `request.parcelName` | string | 是 | 原样回显 |
| `request.parcelType` | string | 是 | 五个枚举值之一 |
| `request.weightKg` | integer | 是 | 单位 kg |
| `request.dimensionsCm` | object | 是 | 三个整数，单位 cm |
| `request.specialHandling` | string[] | 是 | 无则 `[]`，**不返回 null** |
| `request.pickup` | object | 是 | 同请求结构 |
| `request.destination` | object | 是 | 同请求结构 |
| `request.expectedPickupWindow` | object | 是 | `start` / `end` |
| `request.createdAt` | string | 是 | ISO 8601 |
| `order.orderId` | string | 是 | 服务端生成 |
| `order.requestId` | string | 是 | 与 `request.requestId` 相同 |
| `order.status` | string | 是 | 固定 `PENDING` |
| `order.hasCandidates` | boolean | 是 | 创建时固定 `false` |
| `order.carrierId` | string \| null | 是 | 创建时固定 `null` |
| `order.senderId` | string | 是 | 从 JWT 派生 |
| `order.createdAt` | string | 是 | 与 `request.createdAt` 相同 |
| `order.suggestedPrice` | object \| null | 是 | `{cents, currencyCode}`，路线失败时为 `null` |
| `routeStatus.result` | string | 是 | **只有 `OK` / `FAILED`** |
| `routeStatus.distance` | object | 仅 `OK` | `{meters}`，必须 > 0 |
| `routeStatus.duration` | object | 仅 `OK` | `{seconds}`，必须 > 0 |
| `routeStatus.reason` | string | 仅 `FAILED` | `TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED` |
| `routeStatus.retryable` | boolean | 仅 `FAILED` | `true` |

**`routeStatus` 不叫 `status`**：订单状态是 `PENDING`，路线状态是 `OK`/`FAILED`，两个维度不能混用一个字段名。

### 2.4 客户端不得提交

| 字段 | 为什么 |
|---|---|
| `senderId` / `senderUserId` | 身份从 JWT 的 `sub` 派生 |
| `orderId` / `requestId` | 数据库自增生成 |
| `status` | 创建即 `PENDING`，没有任何入口能指定 |
| `hasCandidates` | 派生字段，不是列 |
| `carrierId` | 接单成功那一刻才写入 |
| `suggestedPrice` | 服务端算，客户端自报价不得影响它 |
| `createdAt` / `updatedAt` | 服务端时间 |

**行为：静默忽略，不报错。** 前端常把详情接口返回的对象整体回传（读-改-写），
因为多带了几个字段就 400，会让它莫名失败。

### 2.5 单位与格式

| 维度 | 正确写法 | 错误写法 |
|---|---|---|
| 长度 | **cm，整数**（`"length": 30`） | ~~m~~ ~~m³~~ 小数 |
| 重量 | **kg，整数**（`"weightKg": 1`） | ~~t~~ ~~克~~ 小数 |
| 金额 | **整数「分」对象**：`{ "cents": 1850, "currencyCode": "MYR" }` | ~~`18.50` 浮点~~ ~~`"18.00"` 字符串~~ |
| 时间 | ISO 8601（示例用 `+08:00`） | ~~Unix 时间戳~~ ~~本地时间无偏移~~ |
| 坐标 | WGS84 十进制度 | ~~度分秒~~ |
| 距离 | `{ "meters": 8450 }`，必须 > 0 | ~~用 0 表示失败~~ |

**金额为什么是整数分**：客户端 `Money` 类型就是 `{cents, currencyCode}`，
`displayString` 负责显示成 `RM 18.50`（`mobile_app/Sources/OnwayDomain/Repositories.swift:45`），
`assets/mock/` 下 15 处金额也全是 `cents`。传两位小数是显示层的形态，不是传输格式。

> ⚠️ 与 `docs/backend/README.md` 的「金额（字符串两位小数）」不一致：以本文与
> `BACKEND-SPEC.md` §5.4 为准（整数分），README 那节待改。

---

## 3. 完整示例

### 3.1 请求

```http
POST /delivery-requests HTTP/1.1
Authorization: Bearer <token>
Content-Type: application/json

{
  "parcelName": "Contract envelope",
  "parcelType": "DOCUMENT",
  "weightKg": 1,
  "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
  "specialHandling": ["NO_FRAGILE"],
  "pickup":      { "latitude": 3.139,  "longitude": 101.6869, "label": "KL Sentral" },
  "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
  "expectedPickupWindow": {
    "start": "2026-12-02T08:00:00+08:00",
    "end":   "2026-12-02T12:00:00+08:00"
  }
}
```

### 3.2 成功响应 `201`

```json
{
  "request": {
    "requestId": "REQ-20261202-0001",
    "parcelName": "Contract envelope",
    "parcelType": "DOCUMENT",
    "weightKg": 1,
    "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
    "specialHandling": ["NO_FRAGILE"],
    "pickup":      { "latitude": 3.139,  "longitude": 101.6869, "label": "KL Sentral" },
    "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
    "expectedPickupWindow": {
      "start": "2026-12-02T08:00:00+08:00",
      "end":   "2026-12-02T12:00:00+08:00"
    },
    "createdAt": "2026-12-01T10:15:00+08:00"
  },
  "order": {
    "orderId": "MY-2026-1201-0001",
    "requestId": "REQ-20261202-0001",
    "status": "PENDING",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "U-a1b2c3d4",
    "createdAt": "2026-12-01T10:15:00+08:00",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" }
  },
  "routeStatus": {
    "result": "OK",
    "distance": { "meters": 8450 },
    "duration": { "seconds": 1620 }
  }
}
```

### 3.3 路线服务失败仍 `201`

```json
{
  "order": {
    "orderId": "MY-2026-1201-0007",
    "requestId": "REQ-20261203-0007",
    "status": "PENDING",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "U-a1b2c3d4",
    "createdAt": "2026-12-01T15:30:00+08:00",
    "suggestedPrice": null
  },
  "routeStatus": {
    "result": "FAILED",
    "reason": "TIMEOUT",
    "retryable": true
  }
}
```

### 3.4 失败响应 `400`

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "Please check the highlighted fields.",
  "fieldErrors": [
    { "field": "parcelName", "code": "REQUIRED", "message": "Parcel name must not be empty." },
    { "field": "weightKg", "code": "INVALID_FORMAT", "message": "Weight must be a whole number." },
    { "field": "expectedPickupWindow.start", "code": "INVALID_FORMAT", "message": "Pickup window cannot start in the past." },
    { "field": "pickup.latitude", "code": "INVALID_FORMAT", "message": "Latitude must be between -90 and 90." }
  ],
  "traceId": "req-8f3e9a2c"
}
```

---

## 4. 验证清单

- [ ] 完整请求 → 201，`order.status` 是 `PENDING`、`carrierId` 是 `null`、`hasCandidates` 是 `false`
- [ ] 库里 `delivery_requests` / `orders` / `order_status_history` 各多一行，且 `history.from_status = NULL`、`to_status = 'PENDING'`
- [ ] 构造一次中途失败（如 INSERT history 抛错）→ 三张表都没有残留（同一事务）
- [ ] 客户端传 `senderId=999` → 被忽略，库里 `sender_user_id` 是 token 对应的用户
- [ ] 客户端传 `status=ACCEPTED` → 被忽略，仍是 `PENDING`
- [ ] 客户端传 `orderId` / `createdAt` → 被忽略
- [ ] `dimensionsCm.length=301` → 400；`=300` 通过
- [ ] `weightKg=0` / `=501` / `=1.5` → 400
- [ ] `parcelType="DOCUMENTS"`（多一个 S）→ 400，**不默认成 GENERAL**
- [ ] `expectedPickupWindow.start` 传过去时间 → 400，`fieldErrors` 指向该字段
- [ ] `end` 等于 `start` → 400（相等也拒）
- [ ] `specialHandling` 传 5 项或非法值 → 400
- [ ] 路线服务超时 → 仍 201，`suggestedPrice=null`，`routeStatus.result="FAILED"`，订单未回滚
- [ ] 响应里**没有** `candidates` / `matchResult`（匹配结果不在本接口）
- [ ] 并发 20 次同时创建 → 20 条记录、20 个不同订单号，无撞号
- [ ] 500 响应里没有堆栈、类名、SQL

---

## 5. 已知限制

| 没做 | 为什么 | 什么时候 |
|---|---|---|
| 幂等键（`Idempotency-Key`） | 契约没有定义；重复提交由客户端防抖 | 待产品定义 |
| 独立估价接口 | 建议价随创建返回，本期不需要单独估价 | 不做 |
| 创建即返回候选 | 匹配是异步的，写完才可能出候选 | 不做，详情接口查 |
| 编辑已发布的请求 | 契约只有创建；编辑会改匹配池 | 待产品定义 |
| 订单号对客户的格式 | 对外是不透明字符串，客户端**不得**按格式解析或拼接 | 不做 |

**两条口径差异（已确认，以待同步）：**

1. 金额：本文用整数分（与 `BACKEND-SPEC.md` §5.4、客户端 `Money`、`assets/mock/` 一致），
   而 `docs/backend/README.md` 的「金额」一节写的是字符串两位小数。README 待改。
2. 越权：详情接口用 404 不用 403（见 `04-delivery-browse.md`），
   与 `BACKEND-SPEC.md` §7.6 的 `403 FORBIDDEN` 不同——以 04 为准，SPEC 下一版吸收。
