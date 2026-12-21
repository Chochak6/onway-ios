# 10 · 数据字典（枚举真源）

> **所有枚举只在这里定义。** 其它文档引用本节，不重复造值。
> 大小写敏感：枚举值一律**全大写蛇形**（`PICKED_UP`），字段名一律 **camelCase**（`pickupTime`）。

## 1. `OrderStatus`（6 值）

| 值 | 中文 | 终态 | `group` 归属 |
|---|---|---|---|
| `PENDING` | 待接单 | 否 | `pending` |
| `ACCEPTED` | 已接单 | 否 | `active` |
| `PICKED_UP` | 已取件 | 否 | `active` |
| `IN_TRANSIT` | 运送中 | 否 | `active` |
| `DELIVERED` | 已送达 | **是** | `completed` |
| `CANCELLED` | 已取消 | **是** | `completed` |

不存在 `MATCHED`、`COMPLETED`。写进数据库或响应即为契约违规。

### 1.1 合法流转（6 对，其余 30 格全部非法）

来源：`mobile_app/Sources/OnwayDomain/OrderStatus.swift` `OrderStateMachine.legalTransitions`。

| From | To | 谁触发 | 接口 |
|---|---|---|---|
| `PENDING` | `ACCEPTED` | 任何非寄件方的合格账号 | `POST /delivery-requests/{id}/accept` |
| `PENDING` | `CANCELLED` | 该单寄件方 | `POST /orders/{id}/cancel` |
| `ACCEPTED` | `PICKED_UP` | 被指派承运方 | `PATCH /orders/{id}/status` |
| `ACCEPTED` | `CANCELLED` | 该单寄件方 | `POST /orders/{id}/cancel` |
| `PICKED_UP` | `IN_TRANSIT` | 被指派承运方 | `PATCH /orders/{id}/status` |
| `IN_TRANSIT` | `DELIVERED` | 被指派承运方 | `PATCH /orders/{id}/status` |

**非法流转一律 409**（带 `currentState`）：跳步（`ACCEPTED→DELIVERED`）、回退、终态再流转、同状态空操作（`ACCEPTED→ACCEPTED`，不做幂等成功）、从 `PENDING` 直接 `PATCH`。
**取件后取消**（`PICKED_UP`/`IN_TRANSIT`/`DELIVERED` → `CANCELLED`）同样 409，语义用 `CANCELLATION_NOT_ALLOWED`。

> `CANCELLED` 必须回 `group=completed`：它结束了，不是在等什么。放 `pending` 会让待处理列表永远清不掉。
> 取消时 `carrier_id` 置回 `NULL`（历史归属保留在 `order_status_history.actor_id` 与 `note`）。

### 1.2 `group` 映射

| `group` | 含状态 |
|---|---|
| `pending` | `PENDING` |
| `active` | `ACCEPTED`、`PICKED_UP`、`IN_TRANSIT` |
| `completed` | `DELIVERED`、`CANCELLED` |

与客户端 `ContractFenceTests.testOrderGroupMapping` 一致。

## 2. `OrderRelationship`（查询过滤）

| 值 | 条件 |
|---|---|
| `sent` | `sender_id = 当前用户` |
| `carried` | `carrier_id = 当前用户` |
| `all` | 两者任一（默认） |

## 3. `ServiceType`（5 值）

| 值 | 中文 | 含义 |
|---|---|---|
| `EXPRESS` | 加急 | 尽快送达 |
| `SAME_DAY` | 当日达 | 当天内 |
| `SCHEDULED` | 预约 | 指定时间 |
| `OPEN_BID` | 开放报价 | 承运方出价 |
| `PRIORITY` | 优先 | 排普通单之前 |

## 4. 车型：`vehicleCategory`（10 值，权威）与旧 `transportMode`（5 值，兼容）

### 4.1 `vehicleCategory`（10 值，两级目录的第一级）

| 值 | 中文 | 典型载重 | 对应旧 `transportMode` |
|---|---|---|---|
| `MOTORCYCLE` | 摩托车 | 0.05–0.1 t | `motorcycle` |
| `CAR` | 轿车 | 0.1–0.3 t | `car` |
| `SMALL` | 小型货车 | 0.5–1.0 t | `van` |
| `FOUR_WHEEL` | 四轮车 | 0.8–1.5 t | `van` |
| `MINI_VAN` | 小型面包车 | 1.0–1.5 t | `van` |
| `VAN` | 面包车 | 1.5–2.0 t | `van` |
| `MEDIUM` | 中型货车 | 2.0–5.0 t | `van` |
| `LARGE` | 大型货车 | 5.0–10.0 t | `van` |
| `IVECO` | 依维柯 | 1.5–3.0 t | `van` |
| `MICRO_CARGO` | 微型货车 | 0.5–1.0 t | `van` |

**第二级** `vehicleModel` 是具体型号（如 `Cold Van 4.2m`），由第一级带出三维容量，客户端只读跟随、不可手改。

### 4.2 兼容映射（过渡期）

| 方向 | 规则 |
|---|---|
| 旧 → 新（服务端收到 `transportMode`） | `motorcycle`→`MOTORCYCLE`；`car`→`CAR`；`van`→`VAN`；`bicycle`/`walking`→ **400**（已废弃，无对应大类） |
| 新 → 旧（服务端返回给旧客户端） | 按上表反查；**多对一**（5 个值都映射到 `van`），旧客户端只能得到粗略类别 |
| 请求优先级 | 同时出现 `vehicleCategory` 与 `transportMode` 时，**以 `vehicleCategory` 为准**；只出现旧字段则按映射转换并记录一次兼容日志 |
| 废弃 | `bicycle` / `walking` 已删（产品定稿无方式层）。**不得**为它们保留兼容分支 |

**客户端现状**：`mobile_app/Sources/OnwayDomain/Repositories.swift:400-402` 仍是五值 `TransportMode`。切到十值是客户端改动，属「新增」字段，后端先按十值实现。

## 5. 包裹品类 `parcelType`（5 值）

`DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL`

「其他」：用独立文本字段 `otherNote`（≤500），**不给枚举加 `OTHER`**。选了「其他」才出现并必填；未选时该字段不出现、不传、传了静默忽略。

## 6. 特殊处理 `specialHandling`（4 值）

表示该包裹**不能承受**的条件：`NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT`。数组，最多 4 项，默认 `[]`。

## 7. 温度 `temperature`（3 值）

`COLD`（冷藏 2–8°C）/ `FROZEN`（冷冻 <−18°C）/ `AMBIENT`（常温）

## 8. 装卸方式 `accessType(s)`（2 值）

`SIDE`（侧门）/ `TAIL`（尾门）。寄件方单数 `accessType`，承运方复数 `accessTypes`（至少一项）。

## 9. 承运限制标签 `restrictionTags`（3 值）

`SMALL_CARGO`（只接小件）/ `COLD_CHAIN`（需冷链）/ `NO_FRAGILE`（不接易碎）。
「不限制」= 空数组（派生，不是取值）。「其他」= `restrictionNote` 文本字段（同 `otherNote` 口径）。

## 10. 时间模式 `scheduleMode`（2 值）

`EXACT_TIME`（精确时刻，配 `pickupTimeExact`）/ `TIME_WINDOW`（时间窗，配 `pickupWindowEarliest` + `pickupWindowLatest`）

## 11. 匹配结果 `MatchResult`（4 态）

| 值 / 形态 | 含义 | HTTP |
|---|---|---|
| `CANDIDATES` | 有合格候选 | 200 |
| `NO_ELIGIBLE_CANDIDATE` | 算过、硬过滤全淘汰 | 200（**正常业务结果，不是错误**） |
| `ROUTE_SERVICE_FAILED` + `reason` | 外部路线服务失败 | 200（带 `retryable: true`） |
| 输入非法 | wire 上是 **400** + `fieldErrors`，**不是** `type` | 400 |

`reason` 枚举：`TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED`。

## 12. 取消原因 `cancelReason`（可选枚举，P1）

`CHANGED_MIND` / `WRONG_ADDRESS` / `NO_CARRIER` / `OTHER`（配 `reasonNote` ≤200）。
本期接口只接受自由文本 `reason`（≤200），枚举是建议扩展，客户端未实现 → 标注「新增」。

## 13. 错误码

见 `00-conventions.md` §10 总表。本字典不重复。

## 15. 跨文档引用约定

| 规则 | 说明 |
|---|---|
| 枚举只在本文定义 | 其它文档写「见 `10-data-dictionary.md` §N」，不复制值表；复制就会有两份真源 |
| 字段名以本文 §14 为准 | `camelCase`、时刻 `…At`、区间 `{start,end}`、金额 `Money` |
| 状态只引用 §1 | 任何文档都不得自造第七个状态或使用 `MATCHED`/`COMPLETED` |
| 车型只引用 §4 | 十值为权威、五值为兼容；别处不要重列十值 |
| 错误码只引用 `00-conventions.md` §10 | 本文不重复错误码表 |

## 14. 字段命名与形状约定

| 约定 | 规则 | 例 |
|---|---|---|
| JSON 键 | `camelCase` | `pickupTime`、`deliveryRequests` |
| 枚举值 | `UPPER_SNAKE` | `PICKED_UP` |
| 时刻字段 | `…At`，ISO 8601 UTC 带 `Z` | `createdAt` |
| 区间 | `{start, end}` | `expectedPickupWindow` |
| 金额 | `Money = {cents, currencyCode}` | `suggestedPrice` |
| 可空 | 「字段必有、值可空」优先于「键可缺省」 | `totalAmount: null` |
| 布尔 | `is…` / `has…` 前缀，只用于真布尔 | `hasCandidates` |
| 数组 | 复数名，空数组 `[]` 不用 `null` | `specialHandling: []` |
