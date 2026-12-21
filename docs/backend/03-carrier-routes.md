# 03 · 承运路线（Carrier Routes）

> 负责：承运方发布路线、查看我的路线、路线详情、关闭、收藏（保存）。
> 接口：`POST /routes`、`GET /routes/mine`、`GET /routes/{id}`、`POST /routes/{id}/close`、`POST /routes/{id}/save`、`DELETE /routes/{id}/save`。

**权威关系**：本目录为当前唯一权威。
**通用约定**见 `README.md` / `00-conventions.md`；**车型枚举见 `10-data-dictionary.md`（10 值权威 + 5 值兼容映射），本文不重复造值**。

---

## 职责边界

| 本文件负责 | 不负责 |
|---|---|
| 路线的创建、查询、关闭、收藏 | 车型 10 值的完整枚举 → `10-data-dictionary.md` |
| 路线状态与过期口径 | 可接任务列表的筛选参数 → `02-sender-requests.md` |
| 容量/时间窗校验 | 匹配打分 → `04-matching.md` |
| 与可接列表的关系（`fitsRoute` / `detour` 从哪来） | 接单 → `05-accept.md` |

**一句话**：路线是「承运方声明自己愿意跑哪一段、能装多少、什么时候跑」。它**不锁定**任何任务；可接列表按路线算 `fitsRoute` 与 `detour`，但接单是另一件事。

---

## 接口清单

| # | 方法 | 路径 | 说明 | 成功 |
|---|---|---|---|---|
| 1 | POST | `/routes` | 发布路线 | 201 |
| 2 | GET | `/routes/mine` | 我的路线（已发布 / 已保存） | 200 |
| 3 | GET | `/routes/{id}` | 路线详情 | 200 |
| 4 | POST | `/routes/{id}/close` | 关闭路线 | 200 |
| 5 | POST | `/routes/{id}/save` | 收藏路线 | 200 |
| 6 | DELETE | `/routes/{id}/save` | 取消收藏 | 200 |

---

## POST /routes — 发布承运路线

### 请求

| 字段 | 类型 | 必填 | 范围 / 枚举 | 默认 | 校验 / 说明 |
|---|---|---|---|---|---|
| `origin` | object | 是 | `{latitude,longitude,label?}` | — | 纬度 −90…90，经度 −180…180 |
| `destination` | object | 是 | 同上 | — | 不得与 `origin` 完全相同 |
| `departureTime` | string | 是 | ISO 8601 UTC 带 `Z` | — | **不得早于当前时刻** |
| `arrivalWindow` | object | 是 | `{start,end}` | — | `start >= departureTime`；`end > start` |
| `vehicleCategory` | string | 条件 | 10 值，见 `10-data-dictionary.md` | — | **权威字段**。与 `transportMode` **二者至少给一个**：只给 `transportMode` 时服务端按映射折算（见下行）；两个都给以本字段为准。**客户端当前尚未发送本字段**（`RoutePublishBody` 只有旧的 `transportMode`），所以服务端不得把它当无条件必填 |
| `transportMode` | string | 条件 | `car` / `motorcycle` / `van`（**仅这 3 值**；客户端现发的是 5 值枚举，多出的 `bicycle`/`walking` 见右） | — | **兼容旧字段**：过渡期可传，服务端折算成 `vehicleCategory`：`car`→`CAR`、`motorcycle`→`MOTORCYCLE`、`van`→`VAN`。**`bicycle` / `walking` → `400 VALIDATION_FAILED`**（`fieldErrors: [{field:"transportMode", message:…}]`，无对应大级）。两者同时传时**以 `vehicleCategory` 为准** |
| `capacityLiters` | integer | 是 | 1–5000 | — | 单位**升** |
| `capacityKg` | integer | 否 | 1–5000 | 由 `capacityLiters` 派生 | 单位 kg |
| `restrictions` | string[] | 否 | `fragile` / `food` / `liquid` / `chilled` / `oversized` | `[]` | 可承接限制 |
| `contactName` | string | 否 | 1–80 | — | 本期新增（客户端草稿已有，发布映射尚未带） |
| `contactPhone` | string | 否 | 基本手机格式 | — | 同上 |
| `plateNumber` | string | 否 | 1–20 | — | 步行时免除 |
| `note` | string | 否 | ≤500 | — | |

**服务端忽略**：`carrierId` / `carrierUserId` / `routeId` / `status` / `createdAt` / `matchSummary`。

> **与客户端现状的关系**：客户端 `RoutePublishBody` 目前只发 `origin`、`destination`、`departureTime`、`arrivalWindow`、`transportMode`、`capacityLiters`、`restrictions`。`vehicleCategory`、`contactName`、`contactPhone`、`plateNumber` 是**新增字段**，客户端尚未发送（草稿里已有前三项中的联系信息）。服务端必须**同时接受**旧字段与新字段。
>
> **客户端待迁移（重要）**：客户端 `TransportMode` 目前仍有 `bicycle` / `walking` 两值（`Repositories.swift:420-422`），而按 `10-data-dictionary.md` 它们**没有对应的 `vehicleCategory` 大级**。本期服务端一律 400。客户端需**移除或禁用**步行 / 骑行选项，否则用户选中后发布必失败。

```json
{
  "origin":      { "latitude": 3.139,  "longitude": 101.6869, "label": "KL Sentral" },
  "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
  "departureTime": "2026-12-02T02:00:00Z",
  "arrivalWindow": { "start": "2026-12-02T02:00:00Z", "end": "2026-12-02T06:00:00Z" },
  "vehicleCategory": "MOTORCYCLE",
  "capacityLiters": 40,
  "restrictions": ["fragile"],
  "contactName": "Siti Aminah",
  "contactPhone": "+60 12-345 6789",
  "plateNumber": "WXY 1234"
}
```

### 响应

**201 Created**

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `routeId` | string | 否 | 形如 `R-7f3e9a2c` |
| `carrierUserId` | string | 否 | 从 JWT 派生 |
| `origin` / `destination` | object | 否 | `{latitude,longitude,label?}` |
| `departureTime` | string | 否 | ISO 8601 UTC 带 `Z` |
| `arrivalWindow` | object | 否 | `{start,end}` |
| `vehicleCategory` | string | 否 | 回显 |
| `transportMode` | string | 是 | 兼容旧客户端的粗略值。**反查是多对一且不完整**：只有 `CAR`→`car`、`MOTORCYCLE`→`motorcycle`、`VAN`→`van` 三条；其余 7 个大类没有对应旧值时为 `null`（旧客户端显示「货车」兜底，**不得强塞 `van`**） |
| `capacityLiters` | integer | 否 | |
| `capacityKg` | integer | 否 | |
| `restrictions` | string[] | 否 | 无则 `[]` |
| `status` | string | 否 | `ACTIVE` |
| `publishedAt` | string | 否 | |
| `expiresAt` | string | 是 | 默认 = `arrivalWindow.end`；过期后不再参与匹配 |

```json
{
  "routeId": "R-7f3e9a2c",
  "carrierUserId": "U-b2c3d4e5",
  "origin":      { "latitude": 3.139,  "longitude": 101.6869, "label": "KL Sentral" },
  "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
  "departureTime": "2026-12-02T02:00:00Z",
  "arrivalWindow": { "start": "2026-12-02T02:00:00Z", "end": "2026-12-02T06:00:00Z" },
  "vehicleCategory": "MOTORCYCLE",
  "transportMode": "motorcycle",
  "capacityLiters": 40,
  "capacityKg": 30,
  "restrictions": ["fragile"],
  "status": "ACTIVE",
  "publishedAt": "2026-12-01T09:12:00Z",
  "expiresAt": "2026-12-02T06:00:00Z"
}
```

### 业务规则

| # | 判定 | 不通过 |
|---|---|---|
| 1 | 鉴权 | `401 UNAUTHENTICATED` |
| 2 | 必填字段齐全 | `400 VALIDATION_FAILED` + `fieldErrors` |
| 3 | 坐标范围；`origin != destination` | 400 |
| 4 | `departureTime` 不早于当前；`arrivalWindow.start >= departureTime`；`end > start` | 400 |
| 5 | 车型：`vehicleCategory` 与 `transportMode` **至少给一个**；`vehicleCategory` 须在 10 值内，或 `transportMode` ∈ {`car`,`motorcycle`,`van`} 可映射；`bicycle`/`walking` 直接 400 | 400 |
| 6 | `capacityLiters` 1–5000 | 400 |
| 7 | 同一承运方已有 `ACTIVE` 路线是否允许并存 | **允许**（多路线），但同一时间窗高度重叠时给出提示字段（不拒绝） |
| 8 | 插入路线，`status = ACTIVE` | 500 |
| 9 | 返回 201 | — |

### 错误码

| 状态 | `code` | 触发 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段缺失 / 越界 / 时间窗非法 |
| 401 | `UNAUTHENTICATED` | token 问题 |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

---

## GET /routes/mine — 我的路线

### 请求

| 参数 | 类型 | 必填 | 范围 | 默认 | 说明 |
|---|---|---|---|---|---|
| `status` | string | 否 | `published` / `saved` / `closed` / `all` | `all` | 已发布 / 已收藏 / 已关闭 |
| `page` | integer | 否 | ≥1 | 1 | |
| `pageSize` | integer | 否 | 1–20 | 20 | 超过按 20 截断 |

### 响应

**200 OK** `{ items: [RouteSummary], page, pageSize, total }`

`RouteSummary` 元素：

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `routeId` | string | 否 | |
| `origin` / `destination` | object | 否 | `{latitude,longitude,label?}` |
| `departureTime` | string | 否 | ISO 8601 UTC 带 `Z` |
| `arrivalWindow` | object | 是 | `{start,end}` |
| `vehicleCategory` | string | 否 | |
| `transportMode` | string | 是 | 兼容值，反查口径同 `POST /routes` 响应（多对一、无对应旧值时为 `null`） |
| `capacityLiters` | integer | 否 | |
| `capacityKg` | integer | 是 | |
| `restrictions` | string[] | 否 | |
| `status` | string | 否 | `ACTIVE` / `CLOSED` / `EXPIRED` |
| `saved` | boolean | 否 | 我是否收藏过 |
| `publishedAt` | string | 否 | |
| `expiresAt` | string | 是 | |

```json
{
  "items": [
    { "routeId": "R-7f3e9a2c",
      "origin": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
      "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
      "departureTime": "2026-12-02T02:00:00Z",
      "arrivalWindow": { "start": "2026-12-02T02:00:00Z", "end": "2026-12-02T06:00:00Z" },
      "vehicleCategory": "MOTORCYCLE", "transportMode": "motorcycle",
      "capacityLiters": 40, "capacityKg": 30, "restrictions": ["fragile"],
      "status": "ACTIVE", "saved": false,
      "publishedAt": "2026-12-01T09:12:00Z", "expiresAt": "2026-12-02T06:00:00Z" }
  ],
  "page": 1, "pageSize": 20, "total": 1
}
```

### 业务规则

1. 鉴权 `401`。
2. **只返回调用方自己的路线**（`carrier_user_id = sub`），不接受客户端传的 `carrierId`（静默忽略）。
3. `status` 过滤；`saved` 过滤走收藏表。
4. 排序：`publishedAt` 降序，同值按 `routeId` 升序。
5. 空结果 `200 + items: []`。

### 错误码

400 `VALIDATION_FAILED`（分页/枚举非法）、401、500。

---

## GET /routes/{id} — 路线详情

### 请求

| 参数 | 位置 | 类型 | 必填 |
|---|---|---|---|
| `id` | path | string | 是 |

### 响应

**200 OK**：字段同 `POST /routes` 的 201 响应，另加：

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `saved` | boolean | 否 | 当前调用方是否收藏 |
| `matchSummary` | object | 是 | `{eligibleRequestCount, nearestDetourMeters?}`（本期可返回 `null`） |

### 业务规则

1. 鉴权 `401`。
2. 路线不存在 → `404 ROUTE_NOT_FOUND`。
3. 路线属于别人：**可查看**（路线本身是半公开信息，用于说明「我为什么看到这些任务」），但 `carrierUserId` 之外的联系信息（电话、车牌）**不返回**。
4. 已关闭 / 过期的路线仍可读，`status` 如实返回。

### 错误码

401、404 `ROUTE_NOT_FOUND`、500。

---

## POST /routes/{id}/close — 关闭路线

### 请求

无 body（或 `{}`）。可选 `{ "reason": string }`（≤500，记录用）。

### 响应

**200 OK**：返回更新后的路线对象（同 `GET /routes/{id}`），`status = CLOSED`。

### 业务规则

1. 鉴权 `401`。
2. 不存在 → `404 ROUTE_NOT_FOUND`。
3. **非本人 → `403 NOT_ROUTE_OWNER`**（写操作，用 403 而非 404；理由见 `01-auth-session.md` 的 401/403/404 分界）。
4. **幂等**：已 `CLOSED` 时再关闭一次，仍返回 `200` + 同一对象（不报 409）。
5. 关闭后：不再参与匹配，不再出现在可接列表的来源中；已接的单**不受影响**（订单独立于路线）。
6. 过期路线关闭也返回 200，`status` 变 `CLOSED`。

### 错误码

401、403 `NOT_ROUTE_OWNER`、404 `ROUTE_NOT_FOUND`、500。

---

## POST /routes/{id}/save — 收藏路线

### 请求

无 body。收藏的是**一条已存在的路线**（不是草稿）。

### 响应

**200 OK**：`{ "routeId": "R-7f3e9a2c", "saved": true, "savedAt": "2026-12-01T10:00:00Z" }`

### 业务规则

1. 鉴权 `401`。
2. 路线不存在 → `404 ROUTE_NOT_FOUND`。
3. **幂等**：重复收藏返回 200，`savedAt` 保持首次时间（不刷新）。
4. 收藏是**每用户独立**的，不要求是路线主人（可以收藏别人的路线）。
5. 唯一约束 `(user_id, route_id)` 兜底并发重复插入。

### 错误码

401、404、500。

---

## DELETE /routes/{id}/save — 取消收藏

### 响应

**200 OK**：`{ "routeId": "R-7f3e9a2c", "saved": false }`

### 业务规则

1. 鉴权 `401`。
2. 路线不存在 → `404 ROUTE_NOT_FOUND`。
3. **幂等**：本来没收藏也返回 200（不报 404）。
4. 不删路线本身，只删收藏记录。

### 错误码

401、404、500。

---

## 路线状态与过期

| `status` | 含义 | 参与匹配 |
|---|---|---|
| `ACTIVE` | 已发布、未过期、未关闭 | ✅ |
| `CLOSED` | 承运方主动关闭 | ❌ |
| `EXPIRED` | 过了 `expiresAt`（= `arrivalWindow.end` 默认） | ❌ |

`EXPIRED` 由服务端按时间判定（读时计算或定时任务更新），客户端不需要自己算。

---

## 与可接列表的关系

`GET /delivery-requests/available` 返回的任务，其 `fitsRoute` / `detourMeters` 是**按调用方当前 `ACTIVE` 路线**算出来的：

- 没有 `ACTIVE` 路线 → `fitsRoute: null`、`detourMeters: null`（不是 `false` / `0`，那两个值有别的含义）。
- 有多条 → 每条都算，取 `detour` 最小的一条作为展示。

**路线不是锁**：`fitsRoute: true` 不代表该任务已被保留，别人仍可接。

---

## 容量与单位

| 字段 | 单位 | 说明 |
|---|---|---|
| `capacityLiters` | 升（体积） | 权威字段，客户端已发 |
| `capacityKg` | kg（重量） | 可选；不传时服务端按体积派生 |
| 包裹 `weightKg` / `dimensionsCm` | kg / cm | 见 `02-sender-requests.md` |

---

## 依赖

| 依赖 | 用途 |
|---|---|
| `01-auth-session.md` | 鉴权、401 |
| `02-sender-requests.md` | 可接列表与任务详情 |
| `04-matching.md` | 路线如何参与匹配、`fitsRoute` / `detour` |
| `10-data-dictionary.md` | 车型 10 值与 5 值映射 |
| `12-testing.md` | 本域验收用例 |
