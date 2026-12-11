# M-11 订单历史

> 依赖：M-01、M-04、M-06 · 优先级：P1 · **前端列表页与详情页的数据来源**

---

## 接口

| 方法 | 路径 | 说明 | 认证 |
|---|---|---|---|
| GET | `/orders/mine` | 我的订单列表 | 是 |
| GET | `/orders/{id}` | 订单详情 | 是 |

---

## 一个必须先说清的路径问题

PRD 里同时出现过两个详情路径：

- `GET /orders/{id}`（M-11 §6 契约表）
- `GET /delivery-requests/{id}`（M-04 的正文里）

它们指向**同一个实体**，只是视角不同。

**本规格的决定**：

| 路径 | 职责 |
|---|---|
| `GET /orders/{id}` | **权威详情接口**。返回订单视角的字段（含对方信息、金额、状态副文案） |
| `GET /delivery-requests/{id}` | 寄件方视角。返回**自己填过的东西**（车型、容量、时间窗） |

实现建议：**两个路由指向同一个 handler，只是响应字段不同**。
不要写两套查询逻辑——两套必然漂移。

如果只做一套：**做 `/orders/{id}`**，因为它是 PRD M-11 的契约，
而且列表页跳详情走的就是这条。

---

## GET /orders/mine

### 查询参数

| 参数 | 类型 | 必填 | 取值 | 说明 |
|---|---|---|---|---|
| `relationship` | Enum | **是** | `sent` / `carried` | `sent`=我发的，`carried`=我接的 |
| `group` | Enum | 否 | `PENDING` / `ACTIVE` / `COMPLETED` | 三组筛选 |
| `status` | Enum | 否 | 6 值之一 | 精确状态筛选 |
| `serviceType` | Enum | 否 | 5 值之一 | 服务类型筛选 |
| `keyword` | String | 否 | ≤100 字符 | 搜订单号 / 地址 / 姓名 |
| `from` / `to` | ISO 8601 | 否 | — | 下单时间范围 |
| `limit` | Int | 否 | 1–50，默认 20 | |
| `cursor` | String | 否 | 不透明游标 | |

`relationship` **必填**。不传 → 400 `VALIDATION_FAILED` 指向该字段。

**为什么必填**：列表页顶部就是 `Sender` / `Carrier` 两个 tab，
不存在「两个都要」的界面。要求必填能避免「不传时返回什么」这种歧义。

### `group` 与 `status` 的映射

后端要按这张表过滤，**不要自己重新定义**：

| `group` | 包含的 `status` |
|---|---|
| `PENDING` | `PENDING` |
| `ACTIVE` | `ACCEPTED`、`PICKED_UP`、`IN_TRANSIT` |
| `COMPLETED` | `DELIVERED`、`CANCELLED` |

**注意 `CANCELLED` 归在 `COMPLETED`**，不是归 PENDING。
已取消的订单不是「等待中」，它结束了。

**`GET /orders/mine` 必须能查到已取消的订单**——取消是写状态，不是删记录。

### `keyword` 搜索范围

`orderId`（订单号）、`dropoffAreaName`（地址）、`counterpartyName`（对方姓名）。

**不要搜 `cargoInfo` / `orderNote`**——那两个是用户自由文本，
搜出来会命中一堆无关结果。

### 响应 200

```json
{
  "items": [
    {
      "orderId": "MY-2026-1212-0001",
      "cargoModelName": "Cold Van 4.2m",
      "serviceType": "SCHEDULED",
      "status": "IN_TRANSIT",
      "statusText": "Driver en route · ETA 24 min",
      "dropoffAreaName": "Pavilion KL, Bukit Bintang, Kuala Lumpur",
      "totalAmount": "194.90",
      "createdAt": "2026-12-12T10:30:00+08:00",
      "deliveredAt": null,
      "counterpartyName": "Siti Aminah",
      "counterpartyPhone": "011****5390"
    }
  ],
  "nextCursor": "eyJpZCI6...",
  "hasMore": true
}
```

### 列表项字段

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `orderId` | String | 是 | `MY-YYYY-MMDD-NNNN` |
| `cargoModelName` | String | 是 | 如 `Small Cargo` / `Cold Van 4.2m` |
| `serviceType` | Enum | 是 | 5 值之一 |
| `status` | Enum | 是 | 6 值之一 |
| `statusText` | String | 是 | 副文案，如 `Driver en route · ETA 24 min` |
| `dropoffAreaName` | String | 是 | 送达地全称 |
| `totalAmount` | String(Decimal) | 是 | 两位小数，单位 RM |
| `createdAt` | ISO 8601 | 是 | 用于排序 |
| `deliveredAt` | ISO 8601 \| null | 否 | 送达时间 |
| `counterpartyName` | String | 是 | 对方姓名 |
| `counterpartyPhone` | String | 否 | **掩码形态** `011****5390` |
| `requestId` | String | 是 | 寄件请求 ID。本期等于 `orderId`，语义上分开 |
| `senderId` | String | 是 | 寄件方用户 ID |
| `carrierId` | String \| null | 是 | 承运方用户 ID；未接单为 `null` |
| `hasCandidates` | Bool | 是 | 是否已算出候选 |

### ⚠️ 后四个字段不许省

前端的 `OrderSummary` 类型有这四个字段，**缺了整条列表解不出来**。

`senderId` / `carrierId` 尤其关键：前端靠它们判断「这单是不是我的」。
省略或者返回空串，会让权限判断永远为假，表现是**用户点不进自己的订单**，
而服务端日志一切正常 —— 这种 bug 极难查。

如果后端暂时给不出，**返回 500 并说明**，不要静默省字段。

### ⚠️ `totalAmount` 不是收益

**承运方侧这个字段也叫 `totalAmount`，不能叫 `earnings`。**

同一张订单，寄件方看到的是「我付了多少」，承运方看到的是「这单值多少」。
字段名一致，前端才能用同一个类型解析列表。

如果将来要区分实收（扣除平台费），**另加字段** `netAmount`，
不要把 `totalAmount` 的语义改掉。

### `statusText` 由谁生成

**服务端生成。** 前端不拼。

理由：副文案里带 ETA、带司机名、带时间，前端拼需要额外请求。
服务端在手上有全部信息时一次给全最省事。

如果服务端暂时给不出：返回 `null`，前端按 `status` 显示默认文案。
**不要返回空字符串**——空字符串会让前端显示一个空白行。

### `counterpartyPhone` 必须掩码

规则：保留前 3 位和后 4 位，中间用 `****`。

```
01112345390 → 011****5390
```

**不要返回完整号码**。完整号码只在订单详情页、且仅在双方确认接单后给。

### 排序

按 `createdAt` **倒序**（新的在前）。

`createdAt` 相同时按 `orderId` 倒序兜底——**排序必须稳定**，
否则翻页时会看到重复或漏掉的项。

### 分页

游标分页。`limit` 最大 50（PRD 规定），不是 100。

`nextCursor` 为 `null` 且 `hasMore=false` 时表示没有更多。

---

## GET /orders/{id}

### 响应 200

```json
{
  "orderId": "MY-2026-1212-0001",
  "status": "IN_TRANSIT",
  "statusText": "Driver en route · ETA 24 min",
  "serviceType": "SCHEDULED",
  "cargoModelName": "Cold Van 4.2m",
  "totalAmount": "194.90",

  "pickupAddressLine": "Pavilion KL, Bukit Bintang, 55100 Kuala Lumpur",
  "pickupContactMasked": "011****5390",
  "dropoffAddressLine": "Mid Valley Megamall, Lingkaran Syed Putra, 59200 Kuala Lumpur",
  "dropoffContactMasked": "012****8841",

  "pickupTimeExact": "2026-12-12T15:00:00+08:00",
  "pickupWindowEarliest": null,
  "pickupWindowLatest": null,

  "cargoInfo": "Two boxes of books",
  "orderNote": "Call before arriving",

  "counterpartyName": "Siti Aminah",
  "counterpartyPhone": "011****5390",

  "createdAt": "2026-12-12T10:30:00+08:00",
  "updatedAt": "2026-12-12T14:05:00+08:00",
  "deliveredAt": null,

  "requestId": "MY-2026-1212-0001",
  "senderId": "U-a1b2c3d4",
  "carrierId": "U-e5f6g7h8",
  "hasCandidates": true,

  "history": [
    {
      "fromStatus": "PENDING",
      "toStatus": "ACCEPTED",
      "at": "2026-12-12T11:00:00+08:00",
      "actorName": "Siti Aminah",
      "note": null
    },
    {
      "fromStatus": "ACCEPTED",
      "toStatus": "PICKED_UP",
      "at": "2026-12-12T14:05:00+08:00",
      "actorName": "Siti Aminah",
      "note": "Picked up at lobby"
    }
  ]
}
```

### 详情字段

| 字段 | 类型 | 说明 |
|---|---|---|
| `pickupAddressLine` / `dropoffAddressLine` | String | 全地址（不是区域名） |
| `pickupContactMasked` / `dropoffContactMasked` | String | 掩码电话 |
| `counterpartyName` / `counterpartyPhone` | String | 对方信息 |
| `history` | Array | 状态变更历史，**按时间正序** |

### `history` 的关键约束

**只增不改。** 每次状态变更追加一条，绝不修改或删除已有记录。

取消也是**追加**一条（`fromStatus → CANCELLED`），不是删记录。

**为什么**：订单的历史是事实记录。改了就没法追责、没法排查纠纷。

`history` 按 `at` **正序**（早的在前）——时间线从上往下读。

### 权限

**只有 `senderUserId` 或 `carrierId` 本人能看。**

别人查 → **404 `NOT_FOUND`**，不是 403。

---

## 状态机（后端必须校验）

```
PENDING ──accept──> ACCEPTED ──pickup──> PICKED_UP ──transit──> IN_TRANSIT ──deliver──> DELIVERED
   │                    │
   └──cancel────────────┴──> CANCELLED
```

| 允许的流转 | |
|---|---|
| `PENDING` → `ACCEPTED` | 承运方接单 |
| `PENDING` → `CANCELLED` | 寄件方取消 |
| `ACCEPTED` → `PICKED_UP` | 承运方取件 |
| `ACCEPTED` → `CANCELLED` | 双方都可取消（还没取件） |
| `PICKED_UP` → `IN_TRANSIT` | 承运方出发 |
| `IN_TRANSIT` → `DELIVERED` | 承运方送达 |

**其他所有组合都是非法**，返回 409 `ILLEGAL_STATUS_TRANSITION`。

特别注意：
- ❌ `PENDING` → `DELIVERED`（跳过中间步骤）
- ❌ `PICKED_UP` → `CANCELLED`（货已经在路上，不能取消）
- ❌ `DELIVERED` → 任何状态（终态）
- ❌ `CANCELLED` → 任何状态（终态）

**实现建议**：用一张显式的转移表，不要写 `if` 链。
`if` 链加状态时一定会漏，表加一行就行。

---

## 验证清单

- [ ] 不传 `relationship` → 400 且指向该字段
- [ ] `relationship=sent` 只返回我发的
- [ ] `relationship=carried` 只返回我接的
- [ ] `group=COMPLETED` 包含 `CANCELLED`（不是漏掉）
- [ ] 已取消的订单能在列表里查到
- [ ] `limit=51` → 400 或夹到 50（二选一，但要一致）
- [ ] 用第一页的 `nextCursor` 请求第二页，结果不重复不遗漏
- [ ] `createAt` 相同的两条，两次请求顺序一致
- [ ] `counterpartyPhone` 是掩码，不是完整号码
- [ ] `totalAmount` 是字符串 `"194.90"`
- [ ] 承运方侧字段名也是 `totalAmount`，不是 `earnings`
- [ ] 查别人的订单 → 404（不是 403）
- [ ] `history` 按时间正序
- [ ] 已送达的订单 `history` 里有完整的 4 条流转记录
- [ ] 非法流转 → 409 `ILLEGAL_STATUS_TRANSITION`
- [ ] 空列表返回 `200 + items: []`（不是 404）
