# M-06 发布承运路线

> 依赖：M-01 · 优先级：P0 · **产品的第二个核心写接口**

---

## 接口

| 方法 | 路径 | 说明 | 认证 |
|---|---|---|---|
| POST | `/routes` | 发布承运能力 | 是 |
| GET | `/routes/{id}` | 详情 | 是 |
| GET | `/routes/mine` | 我发布的全部 | 是 |
| POST | `/routes/{id}/close` | 关闭 | 是 |

---

## 两种发布类型（关键）

PRD M-06 §6.4 明确：**`ROUTE` 与 `SERVICE_AREA` 二选一，两者都必须实现。**

| | `ROUTE` | `SERVICE_AREA` |
|---|---|---|
| 语义 | 「我走这条路，顺路带货」 | 「我在这片区域接单」 |
| 必填 | 起点 + 终点 + 时间窗 | 中心点 + 半径 |
| 匹配算法 | 路线相似度 | 区域覆盖判定 |

**不允许只实现一种。** 只做 `ROUTE` 的话，「我在 KL 市区随便跑」这种承运方就发不了。

---

## POST /routes

### 请求（`publishType=ROUTE`）

```json
{
  "publishType": "ROUTE",
  "vehicleCategory": "VAN",
  "vehicleModel": "Cold Van 4.2m",
  "plateNumber": "WQK 8184",
  "lengthMinM": 3.8,
  "lengthMaxM": 4.3,
  "loadMinT": 1.5,
  "loadMaxT": 2.0,
  "volumeMinM3": 12.3,
  "volumeMaxM3": 19.8,
  "accessTypes": ["SIDE", "TAIL"],
  "temperature": "COLD",
  "restrictionTags": ["COLD_CHAIN"],
  "startAreaName": "Kuala Lumpur City Centre",
  "destinationAreaName": "Petaling Jaya",
  "travelStartAt": "2026-12-12T14:30:00+08:00",
  "travelEndAt": "2026-12-12T18:00:00+08:00",
  "availableForSharedDelivery": true
}
```

### 请求（`publishType=SERVICE_AREA`）

```json
{
  "publishType": "SERVICE_AREA",
  "vehicleCategory": "MOTORCYCLE",
  "vehicleModel": "Honda Wave",
  "plateNumber": "WQK 8184",
  "lengthMinM": 0.5,
  "lengthMaxM": 0.8,
  "loadMinT": 0.05,
  "loadMaxT": 0.1,
  "volumeMinM3": 0.1,
  "volumeMaxM3": 0.2,
  "accessTypes": ["TAIL"],
  "temperature": "AMBIENT",
  "startAreaName": "Kuala Lumpur zone",
  "centerLatitude": 3.1390,
  "centerLongitude": 101.6869,
  "radiusKm": 8.5,
  "areaName": "Kuala Lumpur zone",
  "travelStartAt": "2026-12-12T09:00:00+08:00",
  "travelEndAt": "2026-12-12T21:00:00+08:00",
  "availableForSharedDelivery": true
}
```

### 字段表

| 字段 | 类型 | 必填 | 规则 |
|---|---|---|---|
| `publishType` | Enum | 是 | `ROUTE` / `SERVICE_AREA` |
| `vehicleCategory` | Enum | 是 | 10 值，见 `data-dictionary.md` |
| `vehicleModel` | String | 是 | 1–64 字符 |
| `plateNumber` | String | 是 | 1–16 字符；大写字母数字与空格 |
| `lengthMinM` / `lengthMaxM` | Decimal | 是 | 单位 **m**；`0 < min ≤ max` |
| `loadMinT` / `loadMaxT` | Decimal | 是 | 单位 **t** |
| `volumeMinM3` / `volumeMaxM3` | Decimal | 是 | 单位 **m³** |
| `accessTypes` | Array\<Enum\> | 是 | `SIDE` / `TAIL`；**至少一项** |
| `temperature` | Enum | 是 | `COLD` / `FROZEN` / `AMBIENT` |
| `restrictionTags` | Array\<Enum\> | 否 | `SMALL_CARGO` / `COLD_CHAIN` / `NO_FRAGILE`；可为空数组 |
| `startAreaName` | String | 是 | 1–120 字符 |
| `destinationAreaName` | String | 条件 | `publishType=ROUTE` 时必填 |
| `travelStartAt` | ISO 8601 | 是 | **不得早于当前时间** |
| `travelEndAt` | ISO 8601 | 是 | 必须**晚于** `travelStartAt` |
| `availableForSharedDelivery` | Bool | 是 | 关掉则不进入匹配池 |

### `SERVICE_AREA` 专有字段

| 字段 | 类型 | 必填 | 规则 |
|---|---|---|---|
| `centerLatitude` | Double | 是 | −90 ~ 90 |
| `centerLongitude` | Double | 是 | −180 ~ 180 |
| `radiusKm` | Decimal | 是 | **0.5 ~ 50.0** |
| `areaName` | String | 是 | 1–120 字符 |

### 交叉校验（容易漏）

| 情况 | 返回 |
|---|---|
| `publishType=ROUTE` 但没给 `destinationAreaName` | 400，`fieldErrors` 指向该字段 |
| `publishType=SERVICE_AREA` 但没给中心点/半径 | 400，指向缺失字段 |
| `publishType=SERVICE_AREA` 但给了 `destinationAreaName` | **忽略**，不报错 |
| `publishType=ROUTE` 但给了中心点/半径 | **忽略**，不报错 |
| `accessTypes` 是空数组 | 400 `REQUIRED` |
| `radiusKm` 超出 0.5–50 | 400 `INVALID_FORMAT` |
| `travelEndAt` ≤ `travelStartAt` | 400，指向 `travelEndAt` |
| `travelStartAt` 早于当前时间 | 400，指向 `travelStartAt` |
| `plateNumber` 含非法字符 | 400 `INVALID_FORMAT` |

**「忽略」而不是「报错」的理由**：前端可能把上次的草稿整体回传，
里面有另一类型的字段。报错会让用户困惑「我明明没填这个」。

### 客户端不得提交

| 字段 | 原因 |
|---|---|
| `carrierUserId` / `carrierId` | 从 token 推导 |
| `status` | 服务端置 `ACTIVE` |
| `routeId` / `createdAt` | 服务端生成 |

### 响应 201

```json
{
  "routeId": "R-7f3e9a2c",
  "carrierUserId": "U-a1b2c3d4",
  "status": "ACTIVE",
  "publishType": "ROUTE",
  "createdAt": "2026-12-12T09:15:00+08:00"
}
```

### 错误

| 状态 | code | 触发条件 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段不合法 |
| 400 | `TRAVEL_TIME_IN_PAST` | `travelStartAt` 早于当前 |
| 400 | `INVALID_TIME_RANGE` | `travelEndAt` ≤ `travelStartAt` |
| 401 | `UNAUTHENTICATED` | |

---

## GET /routes/{id}

返回完整对象（含所有提交字段 + `routeId` / `carrierUserId` / `status` / `createdAt`）。

**权限**：承运方本人可看全部；其他用户可看**公开部分**（车型、区域、时间窗），
**看不到** `plateNumber`。

**为什么车牌要藏**：车牌能定位到具体的人。匹配阶段不需要知道车牌，
接单之后才需要。

本期为了简化：**所有已认证用户都能看全部字段**。
但请记住这条将来要收紧（等 M-09 接单做完）。

---

## GET /routes/mine

```
GET /routes/mine?status=ACTIVE&limit=20&cursor=<opaque>
```

| 参数 | 可选值 | 默认 |
|---|---|---|
| `status` | `ACTIVE` / `CLOSED` | 全部 |
| `limit` | 1–100 | 20 |
| `cursor` | 不透明游标 | — |

### 响应 200

```json
{
  "items": [
    {
      "routeId": "R-7f3e9a2c",
      "publishType": "ROUTE",
      "vehicleModel": "Cold Van 4.2m",
      "startAreaName": "Kuala Lumpur City Centre",
      "destinationAreaName": "Petaling Jaya",
      "travelStartAt": "2026-12-12T14:30:00+08:00",
      "travelEndAt": "2026-12-12T18:00:00+08:00",
      "status": "ACTIVE",
      "createdAt": "2026-12-12T09:15:00+08:00"
    }
  ],
  "nextCursor": null,
  "hasMore": false
}
```

列表项是**摘要**，不含全部字段——列表页不需要容量细节。

---

## POST /routes/{id}/close

### 请求

无请求体（或空对象）。

### 响应 200

```json
{
  "routeId": "R-7f3e9a2c",
  "status": "CLOSED",
  "closedAt": "2026-12-12T19:00:00+08:00"
}
```

### 规则

- 只有 `carrierUserId` 本人能关
- 已经是 `CLOSED` 再关 → 409 `ORDER_NOT_EDITABLE`（复用该码，语义是「当前状态不允许这个操作」）
- 关闭后**不再进入匹配池**，但已有的进行中订单不受影响

---

## 验证清单

- [ ] `ROUTE` 类型发布成功
- [ ] `SERVICE_AREA` 类型发布成功（**两种都要测**）
- [ ] `ROUTE` 缺 `destinationAreaName` → 400 且指向该字段
- [ ] `SERVICE_AREA` 缺 `radiusKm` → 400 且指向该字段
- [ ] `radiusKm=0.4` → 400；`radiusKm=50.1` → 400；`0.5` 和 `50` 通过
- [ ] `accessTypes: []` → 400 `REQUIRED`
- [ ] `travelEndAt` 早于 `travelStartAt` → 400
- [ ] `travelStartAt` 是过去时间 → 400
- [ ] 客户端传 `carrierUserId` 被忽略
- [ ] `/routes/mine` 只返回自己的
- [ ] 别人关我的路线 → 404
- [ ] 关闭后再关 → 409
- [ ] `availableForSharedDelivery=false` 的路线不出现在匹配候选里（M-08 做完后测）
