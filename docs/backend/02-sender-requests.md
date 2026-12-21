# 02 · 寄件请求（Sender Requests）

> 负责：寄件方发布请求、承运方浏览可接任务、任务详情（含匹配结果）。
> 三个接口：`POST /delivery-requests`、`GET /delivery-requests/available`、`GET /delivery-requests/{id}`。

**权威关系**：本目录为当前唯一权威。
**通用约定**（时间 UTC 带 `Z`、金额 `{cents,currencyCode}`、分页 `page/pageSize` 上限 20、错误信封）见 `README.md` 与 `00-conventions.md`。

---

## 职责边界

| 本文件负责 | 不负责（见别处） |
|---|---|
| 寄件请求的创建、可接列表、详情 | 匹配打分公式与候选字段 → `04-matching.md` |
| 请求实体 `request` 的字段定义 | 接单原子性与 409 → `05-accept.md` |
| 详情按角色裁剪（电话、匹配结果） | 订单状态机与时间线 → `06-orders.md` |
| 客户端身份/价格的安全忽略 | 车型 10 值枚举 → `10-data-dictionary.md` |
| | 认证与 401 → `01-auth-session.md` |

---

## 接口清单

| # | 方法 | 路径 | 说明 | 调用方 | 成功 |
|---|---|---|---|---|---|
| 1 | POST | `/delivery-requests` | 发布寄件请求 | 寄件方 | 201 |
| 2 | GET | `/delivery-requests/available` | 浏览可接任务（27 页） | 承运方 | 200 |
| 3 | GET | `/delivery-requests/{id}` | 完整任务详情 + `matchResult` | 寄件方本人 / 承运方 | 200 |

**不存在的接口**：

| 不存在的接口 | 为什么 |
|---|---|
| `PATCH /delivery-requests/{id}` | 本期不做编辑（Q3）。客户端走「取消 + 重发」。**文档不要出现它**。 |
| `GET /match` 或 `POST /match` | 匹配结果只通过 `GET /delivery-requests/{id}` 的 `matchResult` 暴露（Q2：寄件方不能指定承运人）。 |
| `POST /delivery-requests/quote` | 价格预估随创建响应返回 `suggestedPrice`；不另设预估接口。 |
| `DELETE /delivery-requests/{id}` | 删除请走订单取消（`POST /orders/{id}/cancel`）。 |

---

## POST /delivery-requests — 发布寄件请求

创建一条寄件请求，并**在同一事务里**创建对应的订单（`status = PENDING`）与第一条时间线事件。

### 请求

| 字段 | 类型 | 必填 | 范围 / 枚举 | 默认 | 校验 / 说明 |
|---|---|---|---|---|---|
| `parcelName` | string | 是 | 1–80 字符（trim 后） | — | 包裹名称 |
| `parcelType` | string | 是 | `DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL` | — | 包裹品类枚举 |
| `otherNote` | string | 否 | ≤500 | 不出现 | **仅 `parcelType == GENERAL` 且有值时出现**；其余情况整个键省略（不传 `null`、不传空串） |
| `weightKg` | integer | 是 | 1–500 | — | 单位 kg |
| `dimensionsCm` | object | 是 | `{length,width,height}` 每维 1–300 | — | 单位 cm |
| `specialHandling` | string[] | 否 | 元素来自 `NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT` | `[]` | 无则不传或传 `[]`。**客户端当前恒发 `[]`**（尚未接这个选项），服务端须接受空数组并支持四个值 |
| `pickup` | object | 是 | `{latitude,longitude,label?}` | — | 纬度 −90…90，经度 −180…180。**客户端当前只发 `latitude`/`longitude`，不发 `label`** → 服务端必须把 `label` 当可选 |
| `destination` | object | 是 | 同上 | — | 不得与 `pickup` 完全相同。**同样当前不发 `label`** |
| `expectedPickupWindow` | object | 是 | `{start,end}` ISO 8601 UTC | — | `end > start`（相等也拒）；`start` 必须**晚于当前时间** |
| `userOfferedPrice` | object | 否 | `{cents,currencyCode}`，`cents ≥ 0` | 不出现 | 寄件人自报价；**只落库记录，不参与建议价计算** |

**客户端不发、服务端忽略的字段**（静默忽略，不报错，绝不落库）：

`senderId` / `senderUserId` / `carrierId` / `orderId` / `requestId` / `status` / `suggestedPrice` / `totalAmount` / `createdAt` / `hasCandidates` / `isAdmin`

> **为什么这条是硬要求**：身份只能从 JWT 的 `sub` 派生。若接受客户端传的 `senderId`，任何人都能替别人下单；若接受 `suggestedPrice`，客户端就能把价格改成 0。

**关于客户端传的价格**：`userOfferedPrice` 是用户**主动议价**的输入，原样记录（这是产品语义，不是服务端定价）。而 `suggestedPrice` 必须由服务端算，客户端传的版本**忽略**。

```json
{
  "parcelName": "Contract envelope",
  "parcelType": "DOCUMENT",
  "weightKg": 1,
  "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
  "specialHandling": ["NO_FRAGILE"],
  "pickup":      { "latitude": 3.139,  "longitude": 101.6869, "label": "KL Sentral" },
  "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
  "expectedPickupWindow": {
    "start": "2026-12-02T08:00:00Z",
    "end":   "2026-12-02T12:00:00Z"
  },
  "userOfferedPrice": { "cents": 1500, "currencyCode": "MYR" }
}
```

### 响应

**201 Created**

| 字段 | 类型 | 可空 | 客户端 | 说明 |
|---|---|---|---|---|
| `order` | object | 否 | **必需** | 订单摘要，见 `06-orders.md`。**必须返回且字段完整** —— 客户端 `CreateResponseBody` 只解这一个键 |
| `request` | object | 否 | 忽略（可选） | 请求实体，见下表。服务端应返回；客户端不解码 |
| `routeStatus` | object | 否 | 忽略（可选） | 路线服务状态 `{result, reason?, retryable?}`。服务端应返回；客户端不解码 |

> **客户端实际只解 `order`**（`RequestRepositoryLive.swift:270-272`：`struct CreateResponseBody { let order: OrderBody }`）。
> 所以 `order` 是**契约必需项**；`request` / `routeStatus` 是**服务端诊断与回显用途**，客户端忽略。
> 后端仍应三块都返回（便于排障与后续客户端使用），但**不得省掉 `order`**，也不得把 `order` 改成嵌套或改名。

`request` 字段：

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `requestId` | string | 否 | 形如 `REQ-20261202-0001`（不透明） |
| `parcelName` | string | 否 | |
| `parcelType` | string | 否 | 枚举原值 |
| `otherNote` | string | 是 | 仅 GENERAL 时有值，否则省略 |
| `weightKg` | integer | 否 | |
| `dimensionsCm` | object | 否 | `{length,width,height}` |
| `specialHandling` | string[] | 否 | 无则 `[]`，**不返回 `null`** |
| `pickup` / `destination` | object | 否 | 同请求的坐标结构 |
| `expectedPickupWindow` | object | 否 | `{start, end}` |
| `userOfferedPrice` | object | 是 | `{cents, currencyCode}`，未传则省略 |
| `createdAt` | string | 否 | ISO 8601 UTC 带 `Z` |

`routeStatus`：

| `result` | 含义 | 附带字段 |
|---|---|---|
| `OK` | 路线服务正常，已算出距离/建议价 | `distance: {meters}`（> 0） |
| `FAILED` | 路线服务失败 | `reason`：`TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED`；`retryable: boolean` |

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
    "expectedPickupWindow": { "start": "2026-12-02T08:00:00Z", "end": "2026-12-02T12:00:00Z" },
    "userOfferedPrice": { "cents": 1500, "currencyCode": "MYR" },
    "createdAt": "2026-12-01T02:15:00Z"
  },
  "order": {
    "orderId": "MY-2026-1201-0001",
    "requestId": "REQ-20261202-0001",
    "status": "PENDING",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "U-a1b2c3d4",
    "createdAt": "2026-12-01T02:15:00Z",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" }
  },
  "routeStatus": { "result": "OK", "distance": { "meters": 8420 } }
}
```

路线服务失败时**仍然是 201**（请求已创建），只是 `suggestedPrice: null`：

```json
{
  "request": { "requestId": "REQ-20261202-0007", "parcelName": "Laptop charger", "parcelType": "ELECTRONICS",
    "weightKg": 2, "dimensionsCm": { "length": 20, "width": 15, "height": 8 }, "specialHandling": [],
    "pickup": { "latitude": 3.0738, "longitude": 101.5183, "label": "Sunway Pyramid" },
    "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
    "expectedPickupWindow": { "start": "2026-12-03T09:00:00Z", "end": "2026-12-03T13:00:00Z" },
    "createdAt": "2026-12-01T07:30:00Z" },
  "order": { "orderId": "MY-2026-1201-0007", "requestId": "REQ-20261202-0007", "status": "PENDING",
    "hasCandidates": false, "carrierId": null, "senderId": "U-a1b2c3d4",
    "createdAt": "2026-12-01T07:30:00Z", "suggestedPrice": null },
  "routeStatus": { "result": "FAILED", "reason": "TIMEOUT", "retryable": true }
}
```

### 业务规则

按下表顺序判定：

| # | 判定 | 不通过时 |
|---|---|---|
| 1 | 鉴权（5 步，见 `01`） | `401 UNAUTHENTICATED` |
| 2 | body 可解析、必填字段齐全 | `400 VALIDATION_FAILED` + `fieldErrors` |
| 3 | `parcelName` 1–80、`weightKg` 1–500、`dimensionsCm` 每维 1–300 | 400，逐字段 |
| 4 | 坐标范围合法；`pickup != destination` | 400 |
| 5 | `expectedPickupWindow.start` 晚于当前时间；`end > start` | 400 |
| 6 | `userOfferedPrice.cents ≥ 0`（若存在） | 400 |
| 7 | 生成 `requestId` / `orderId`（**并发安全**） | 500 |
| 8 | 同一事务内：插 `requests`、插 `orders`（`PENDING`）、插第一条时间线事件 | 500（整体回滚） |
| 9 | 异步/同步调用路线服务算距离与建议价 | **仍 201**，`routeStatus.FAILED`，`suggestedPrice: null` |
| 10 | 返回 201 | — |

**编号必须并发安全**：`MY-YYYYMMDD-NNNN` / `REQ-YYYYMMDD-NNNN` 的序号**不得**用 `SELECT COUNT(*) + 1`（两个并发请求会拿到同一个号 → 唯一键冲突或错号）。用数据库序列、自增列、或带唯一索引的重试。

**创建后自动触发匹配**：第 9 步算路线、写入匹配记录。客户端随后用 `GET /delivery-requests/{id}` 取 `matchResult`。

### 错误码

| 状态 | `code` | 触发 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段缺失 / 越界 / 时间窗非法 / 坐标越界 |
| 401 | `UNAUTHENTICATED` | 无/坏/过期 token |
| 500 | `INTERNAL_ERROR` | 未预期异常（含编号生成失败） |

---

## GET /delivery-requests/available — 可接任务列表

承运方浏览「顺路的可接任务」（27 页）。**只返回适合列表展示的摘要**，不含寄件人全名与电话（那些在 28 详情页逐步给）。

### 请求

| 参数 | 类型 | 必填 | 范围 / 枚举 | 默认 | 说明 |
|---|---|---|---|---|---|
| `page` | integer | 否 | ≥1 | 1 | 页码 |
| `pageSize` | integer | 否 | 1–20 | 20 | **超过 20 按 20 截断** |
| `sort` | string | 否 | `distance` / `price` / `time` / `createdAt` | `distance` | 排序字段 |
| `vehicleCategory` | string | 否 | 见 `10-data-dictionary.md` | 不筛选 | 按车型过滤 |
| `minCapacityKg` | integer | 否 | ≥0 | 不筛选 | 容量下限 |
| `windowStart` / `windowEnd` | string | 否 | ISO 8601 UTC | 不筛选 | 时间窗相交过滤 |

**本期支持**的就是上表；其余筛选参数（如按可承接类型）本期不支持，传了**静默忽略**。

### 响应

**200 OK**

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `items` | array | 否 | 可为空数组（**空不是错误**） |
| `page` | integer | 否 | 回显 |
| `pageSize` | integer | 否 | 实际生效值（被截断时回显 20）。**服务端必返**；客户端当前不读它（`AvailableResponseBody` 只有 `items`/`page`/`total`），但不得因此省略 |
| `total` | integer | 否 | 过滤后总条数。**服务端必填**；客户端解码为 `Int?`，缺失时按 `0` 处理（容错），但服务端不应省略 |

`items[]` 元素：

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `orderId` | string | 否 | 订单号 |
| `requestId` | string | 否 | 请求号 |
| `status` | string | 否 | 恒为 `PENDING`（被接走的单不出现在这里） |
| `hasCandidates` | boolean | 否 | 派生标志，不是状态 |
| `carrierId` | string | 是 | 本接口**恒为 `null`** |
| `senderId` | string | 否 | 寄件方 ID（别人的 ID，仅 ID 不给人名） |
| `createdAt` | string | 否 | ISO 8601 UTC 带 `Z` |
| `suggestedPrice` | object | 是 | `{cents,currencyCode}`；路线失败时 `null` |
| `totalAmount` | object | 是 | 订单金额；`PENDING` 时为 `null`（尚无人接受） |
| `deliveredAt` | string | 是 | **字段必有**，未送达为 `null`（不要省略键） |
| `request` | object | 否 | 请求快照：`requestId`、`parcelName`、`parcelType`、`weightKg`、`pickup{lat,lon,label?}`、`destination{...}`、`createdAt` |

```json
{
  "items": [
    {
      "orderId": "MY-2026-1201-0001",
      "requestId": "REQ-20261202-0001",
      "status": "PENDING",
      "hasCandidates": true,
      "carrierId": null,
      "senderId": "U-a1b2c3d4",
      "createdAt": "2026-12-01T02:15:00Z",
      "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
      "totalAmount": null,
      "deliveredAt": null,
      "request": {
        "requestId": "REQ-20261202-0001",
        "parcelName": "Contract envelope",
        "parcelType": "DOCUMENT",
        "weightKg": 1,
        "pickup":      { "latitude": 3.139,  "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
        "createdAt": "2026-12-01T02:15:00Z"
      }
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

### 业务规则

1. **鉴权**：必须带 token（`401`）。
2. **角色**：本接口面向承运方。寄件方调用返回 **200 + 空列表**（不返回 403；空列表已表达「你没有可接的任务」，且避免因角色判断泄露「有没有单」）。
3. **过滤**：只返回 `status = PENDING`、`carrier_id IS NULL`、未被取消、未过期的订单。
4. **裁剪**：**不返回**寄件人姓名、电话、详细地址行、备注。只给坐标、标签、包裹信息、金额。
5. **排序**：`sort` 指定字段；同值时按 `orderId` 升序保证稳定分页。
6. **分页**：`pageSize` 上限 20，超过截断并回显 20。
7. **空结果**：`200` + `items: []` + `total: 0`。**不得返回 404 或 204。**

### 错误码

| 状态 | `code` | 触发 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | `page < 1`、`pageSize < 1`、枚举值非法 |
| 401 | `UNAUTHENTICATED` | 无/坏/过期 token |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

---

## GET /delivery-requests/{id} — 任务详情

**两个用途共用这一个接口**：寄件方看自己请求的匹配候选（B8），承运方看任务详情决定是否接单（C3）。
响应内容**按调用方角色裁剪**。

### 请求

| 参数 | 位置 | 类型 | 必填 | 说明 |
|---|---|---|---|---|
| `id` | path | string | 是 | `requestId`（`REQ-…`） |

### 响应

**200 OK**（字段全集；按角色裁剪后某些字段可能省略）

> **「客户端」列的含义**：`已接` = 客户端当前真的解码并使用它；`待接` = 契约已定义、客户端尚未接入（28 任务详情 / 29 进行中任务页仍用 Sample 数据）。**后端应按本表全部实现**，标注只是避免误以为「没标已接的可以不做」。

| 字段 | 类型 | 可空 | 客户端 | 说明 |
|---|---|---|---|---|
| `requestId` | string | 否 | 待接 | |
| `orderId` | string | 否 | 待接 | 对应订单号 |
| `status` | string | 否 | 待接 | 订单状态（`PENDING` / `ACCEPTED` / …） |
| `cargoName` | string | 否 | 待接 | = `parcelName` |
| `specText` | string | 否 | 待接 | 展示用规格摘要，如 `1 kg · 30×22×3 cm`（服务端拼好，客户端不拼） |
| `serviceType` | string | 否 | 待接 | `EXPRESS` / `SAME_DAY` / `SCHEDULED` / `OPEN_BID` / `PRIORITY` |
| `pickup` | object | 否 | 待接 | `{label, addressLine, latitude, longitude, contactName?, note?}` |
| `dropoff` | object | 否 | 待接 | 同上 |
| `pickupDistanceMeters` | integer | 是 | 待接 | 承运方到取件点的距离；寄件方调用时为 `null` |
| `window` | object | 否 | 待接 | `{start, end}` ISO 8601 UTC 带 `Z` |
| `fitsRoute` | boolean | 是 | 待接 | 是否顺路（承运方有已发布路线时）；否则 `null` |
| `detourMeters` | integer | 是 | 待接 | 绕行距离 |
| `offeredPrice` | object | 是 | 待接 | `{cents,currencyCode}` |
| `totalAmount` | object | 是 | 待接 | 订单金额；`PENDING` 为 `null` |
| `sender` | object | 否 | 待接 | `{displayName}` —— **不含电话**。对方电话只从 `counterpartyPhone` 取（下方），避免两处电话字段一真一假 |
| `carrier` | object \| null | 待接 | 是 | 承运方展示信息；**未接单时为 `null`**。见下表 |
| `counterpartyPhone` | string | 是 | 待接 | **唯一**的对方电话字段：**掩码**，如 `+60 12-*** 6789`；**接单前省略**（Q6）。寄件方看到的是承运方电话，承运方看到的是寄件方电话 |
| `matchResult` | object | 是 | **已接** | 匹配结果，四态；见下 |
| `createdAt` | string | 否 | 待接 | ISO 8601 UTC 带 `Z` |

`carrier`（`object | null`，未接单为 `null`）：

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `userId` | string | 否 | `U-xxxxxxxx` |
| `displayName` | string | 否 | 承运方姓名（进度卡 S2 / C2 用） |
| `vehicleModel` | string | 是 | 车型名称，如 `Cold Van 4.2m`（第二级具体型号） |
| `plateNumber` | string | 是 | 车牌；步行类无车牌时为 `null` |
| `phone` | string | 是 | **掩码**，同 `counterpartyPhone` 的口径；**接单后才出现**，且不得与 `counterpartyPhone` 矛盾 |

> `counterpartyPhone` 与 `carrier.phone` 是**同一个号码**的两种位置（前者是通用字段、后者挂在对象上）。两者要么都出现且值相同，要么都不出现 —— 不得一个有值一个没有。

`matchResult`：

| 字段 | 类型 | 出现条件 | 说明 |
|---|---|---|---|
| `type` | string | 必有 | `CANDIDATES` / `NO_ELIGIBLE_CANDIDATE` / `ROUTE_SERVICE_FAILED` |
| `candidates` | array | 仅 `CANDIDATES` | 元素见 `04-matching.md`（`requestId`、`carrierId`、`score`、`detour?`、`timeWindowFit?` + 展示字段） |
| `reason` | string | 仅 `ROUTE_SERVICE_FAILED` | `TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED`（与 `04-matching.md`、客户端 `FailureReason` 一致） |
| `retryable` | boolean | 仅 `ROUTE_SERVICE_FAILED` | |

**不返回 `breakdown`**（Q5）：只给 `score` + `detour` + `timeWindowFit`，不下发四个打分分量。

```json
{
  "requestId": "REQ-20261202-0001",
  "orderId": "MY-2026-1201-0001",
  "status": "PENDING",
  "cargoName": "Contract envelope",
  "specText": "1 kg · 30×22×3 cm",
  "serviceType": "EXPRESS",
  "pickup":    { "label": "KL Sentral",    "addressLine": "Jalan Stesen Sentral, KL", "latitude": 3.139,  "longitude": 101.6869 },
  "dropoff":   { "label": "Bangsar South", "addressLine": "Jalan Kerinchi, KL",       "latitude": 3.1073, "longitude": 101.6649 },
  "pickupDistanceMeters": 2400,
  "window": { "start": "2026-12-02T08:00:00Z", "end": "2026-12-02T12:00:00Z" },
  "fitsRoute": true,
  "detourMeters": 1200,
  "offeredPrice": { "cents": 1500, "currencyCode": "MYR" },
  "totalAmount": null,
  "sender": { "displayName": "Meng" },
  "carrier": null,
  "matchResult": {
    "type": "CANDIDATES",
    "candidates": [
      { "requestId": "REQ-20261202-0001", "carrierId": "U-b2c3d4e5", "score": 0.82,
        "detour": { "meters": 1200 }, "timeWindowFit": 0.9 }
    ]
  },
  "createdAt": "2026-12-01T02:15:00Z"
}
```

路线服务失败：

```json
{ "type": "ROUTE_SERVICE_FAILED", "reason": "TIMEOUT", "retryable": true }
```

### 业务规则

| # | 判定 | 结果 |
|---|---|---|
| 1 | 鉴权 | `401 UNAUTHENTICATED` |
| 2 | 按 `id` 查请求 | 查不到 → `404 REQUEST_NOT_FOUND` |
| 3 | 关系校验：调用方是寄件方本人，或是该请求对应的承运方/候选承运方 | 都不是 → **`404 REQUEST_NOT_FOUND`**（与「不存在」同码同文案） |
| 4 | 按角色裁剪字段 | 见下表 |
| 5 | 返回 200 | — |

**为什么越权是 404 不是 403**：403 等于确认「这个 ID 真实存在」，攻击者可据此枚举、统计业务量。404 把「不存在」与「无权」压成同一个响应。代价是排障分不清两者——用服务端日志的 `traceId` 区分，**不要把区别暴露在响应里**。

**角色裁剪表**：

| 字段 | 寄件方本人 | 匹配/接单承运方 | 接单前 | 接单后 |
|---|---|---|---|---|
| `matchResult` | ✅ | ✅（只给自己的那条） | ✅ | ✅ |
| `sender.displayName` | ✅ | ✅ | ✅ | ✅ |
| `counterpartyPhone` / `carrier.phone` | 对方电话 | 对方电话 | ❌ **省略** | ✅ 掩码（两者同值） |
| `carrier` 对象 | ✅ | ✅ | ❌ **`null`** | ✅ |
| `pickup.contactName` | ✅ | ✅ | ✅ | ✅ |
| `pickupDistanceMeters` / `fitsRoute` / `detourMeters` | `null` | ✅ | ✅ | ✅ |

**电话硬要求（Q6）**：接单前**任何字段都不得出现真实或掩码电话**；接单后只给**掩码**（`+60 12-*** 6789`），不下发完整号码。候选列表里只给脱敏或干脆不给。

**`matchResult` 的出现时机**：创建请求时同步（或近同步）算好并落库，所以本接口**总是即时可读**，不需要 `CALCULATING` 中间态（客户端四态里也没有这个态）。若路线服务失败，返回 `ROUTE_SERVICE_FAILED` + `retryable`，客户端显示重试按钮（重试=服务端后台重跑，客户端仍调本接口读结果）。

### 错误码

| 状态 | `code` | 触发 |
|---|---|---|
| 401 | `UNAUTHENTICATED` | 无/坏/过期 token |
| 404 | `REQUEST_NOT_FOUND` | 不存在**或**无权查看（刻意不区分） |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

---

## 调用时序

### 寄件：提交 → 匹配 → 候选

```
寄件方                                 服务端
  │ POST /delivery-requests              │
  ├─────────────────────────────────────►│ 校验 → 事务(requests+orders+history)
  │                                      │ → 路线服务 → 匹配
  │  201 {request, order, routeStatus}    │
  │◄─────────────────────────────────────┤
  │ GET /delivery-requests/{id}           │
  ├─────────────────────────────────────►│
  │  200 {…, matchResult}                │
  │◄─────────────────────────────────────┤
  │  CANDIDATES → 候选列表               │
  │  NO_ELIGIBLE_CANDIDATE → 空态(不可重试)│
  │  ROUTE_SERVICE_FAILED → 错误+重试     │
```

### 承运：27 列表 → 28 详情 → 接单

```
承运方                                 服务端
  │ GET /delivery-requests/available     │
  ├─────────────────────────────────────►│
  │  200 {items:[摘要], page, total}      │   ← 无寄件人姓名/电话
  │◄─────────────────────────────────────┤
  │ GET /delivery-requests/{id}          │
  ├─────────────────────────────────────►│ 关系校验 → 裁剪
  │  200 {详情, fitsRoute, matchResult}   │
  │◄─────────────────────────────────────┤
  │ POST /delivery-requests/{id}/accept   │  → 见 05-accept.md
  ├─────────────────────────────────────►│
  │  200 / 409 / 404                     │
  │◄─────────────────────────────────────┤
```

---

## 依赖

| 依赖 | 用途 |
|---|---|
| `01-auth-session.md` | 鉴权、401、身份派生 |
| `04-matching.md` | `matchResult` 与候选字段的完整定义（本文只引用） |
| `05-accept.md` | 接单（409 / 404） |
| `06-orders.md` | `order` 摘要、状态机、时间线 |
| `10-data-dictionary.md` | `parcelType`、`specialHandling`、`serviceType`、车型 |
| `12-testing.md` | 本域的验收用例 |
