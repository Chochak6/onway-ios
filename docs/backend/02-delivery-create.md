# 发布寄件请求

寄件人把包裹信息、取送地点、期望取件时间窗发过来，服务端在**同一事务**内建请求 + `PENDING` 订单 + 首条状态历史，把建议价一并返回。

> **依据**：`docs/api/BACKEND-SPEC.md` §7.3（另有 §3.1 建表、§5.4 金额、§8.6 重试）。本文件是它的展开，冲突时以 `BACKEND-SPEC.md` 为准。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | /delivery-requests | 创建寄件请求与 `PENDING` 订单，同步返回建议价；成功 `201` |

本清单之外的路径不存在：**没有**独立估价接口（`POST /quotes`），**没有** `PUT` / `PATCH /delivery-requests/{id}`（编辑已发布请求未定义），也**没有** `/match`（匹配由本接口成功后自动触发，不是独立接口）。

**单字段地址（定稿）**：`pickup` 与 `destination` 是**两个独立单字段**，逐格选、逐格填，改一格不连带另一格，不存在「一处操作同填两格」。两格共用同一坐标对象结构（见下「坐标对象」）；寄件与承运共用同一组件形态（行旁地图键选点、点行出联想），实现方不得为两个格子写两套解析逻辑。任一格缺失/越界只报该格字段（`pickup.latitude` 之类点号路径），不要把两格错误合并成一个笼统提示。


## 创建寄件请求

**鉴权**：必须登录。**成功**：`201`。

### 请求

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `parcelName` | string | 是 | 包裹名称 | trim 后长度 1–80；空白串按缺失处理 |
| `parcelType` | string | 是 | 包裹类型 | 枚举 `DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL`；大小写敏感 |
| `weightKg` | integer | 是 | 重量 | 单位 **kg**；1 ≤ x ≤ 500；`1.5` 返回 400（不四舍五入） |
| `dimensionsCm` | object | 是 | 尺寸 | 三个子字段都必填，见下 |
| `dimensionsCm.length` | integer | 是 | 长 | 单位 **cm**；1 ≤ x ≤ 300 |
| `dimensionsCm.width` | integer | 是 | 宽 | 单位 **cm**；1 ≤ x ≤ 300 |
| `dimensionsCm.height` | integer | 是 | 高 | 单位 **cm**；1 ≤ x ≤ 300 |
| `specialHandling` | string[] | 否 | 包裹**不能承受**的条件 | 元素 ∈ `NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT`；最多 4 项；省略时按 `[]` 存 |
| `pickup` | object | 是 | 取件地坐标 | 见「坐标对象」 |
| `destination` | object | 是 | 送达地坐标 | 见「坐标对象」 |
| `expectedPickupWindow` | object | 是 | 期望取件时间窗 | 见下两行 |
| `expectedPickupWindow.start` | string | 是 | 最早取件 | ISO 8601 UTC；**必须晚于当前时间** |
| `expectedPickupWindow.end` | string | 是 | 最晚取件 | ISO 8601 UTC；**必须晚于 `start`**（相等也拒） |
| `userOfferedPrice` | object | 否 | 寄件人自报价 | `{cents, currencyCode}`，`cents ≥ 0` 整数；**只落库记录，不参与建议价计算** |
| `otherNote` | string | 否 | 货物选「其他」时的手输说明（U-3） | ≤ 500 字符；**仅当 `parcelType` 选「其他」时必填，未选时整字段不出现、不传**（见下方 U-3 两栏） |

**坐标对象**（`pickup` / `destination` 共用）：

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `latitude` | number | 是 | 纬度 | −90 ~ 90，WGS84 十进制度 |
| `longitude` | number | 是 | 经度 | −180 ~ 180 |
| `label` | string | 否 | 地点名 | 长度 ≤ 120 |

**客户端提交这些字段一律静默忽略、不报错**（前端常把详情对象整体回传）：

| 字段 | 为什么忽略 |
|---|---|
| `senderId` / `senderUserId` | 身份从 JWT 的 `sub` 派生 |
| `orderId` / `requestId` | 数据库自增生成 |
| `status` | 创建即 `PENDING`，没有任何入口能指定 |
| `hasCandidates` | 派生字段，不是列 |
| `carrierId` | 接单成功那一刻才写入 |
| `suggestedPrice` | 服务端算，客户端自报价不得影响它 |
| `createdAt` / `updatedAt` | 服务端时间 |

请求示例：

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
  }
}
```

### 响应

| 字段 | 类型 | 说明 |
|---|---|---|
| `request.requestId` | string | 请求 ID，服务端生成 |
| `request.parcelName` | string | 原样回显 |
| `request.parcelType` | string | 五个枚举值之一 |
| `request.weightKg` | integer | 单位 kg |
| `request.dimensionsCm` | object | `{length, width, height}`，单位 cm |
| `request.specialHandling` | string[] | 无则 `[]`，**不返回 `null`** |
| `request.pickup` / `request.destination` | object | 同请求的坐标结构 |
| `request.expectedPickupWindow` | object | `{start, end}` |
| `request.createdAt` | string | ISO 8601 UTC（如 `2026-12-01T02:15:00Z`） |
| `order.orderId` | string | 订单 ID，服务端生成 |
| `order.requestId` | string | 与 `request.requestId` 相同 |
| `order.status` | string | 恒为 `PENDING` |
| `order.hasCandidates` | boolean | 创建时恒 `false` |
| `order.carrierId` | null | 创建时恒 `null` |
| `order.senderId` | string | 从 JWT 派生 |
| `order.createdAt` | string | 与 `request.createdAt` 相同 |
| `order.suggestedPrice` | object \| null | `{cents, currencyCode}` 整数分；路线服务失败时为 `null` |
| `routeStatus.result` | string | **只有 `OK` / `FAILED`** |
| `routeStatus.distance` | object | 仅 `OK` 出现：`{meters}`，必须 > 0 |
| `routeStatus.duration` | object | 仅 `OK` 出现：`{seconds}`，必须 > 0 |
| `routeStatus.reason` | string | 仅 `FAILED` 出现：`TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED` |
| `routeStatus.retryable` | boolean | 仅 `FAILED` 出现，恒 `true` |

**`routeStatus` 不叫 `status`**：订单状态是 `PENDING`，路线状态是 `OK` / `FAILED`，两个维度不能共用一个字段名。

建议价与路线都正常时：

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
      "start": "2026-12-02T08:00:00Z",
      "end":   "2026-12-02T12:00:00Z"
    },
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
  "routeStatus": {
    "result": "OK",
    "distance": { "meters": 8450 },
    "duration": { "seconds": 1620 }
  }
}
```

路线服务失败时**仍是 `201`**，只少了距离、建议价变 `null`。下面的 `request` 结构与成功样例逐字相同，只换了内容，故省略：

```json
{
  "request": {
    "requestId": "REQ-20261203-0007",
    "parcelName": "Boxed books",
    "parcelType": "GENERAL",
    "weightKg": 8,
    "dimensionsCm": { "length": 45, "width": 35, "height": 30 },
    "specialHandling": ["NO_LIQUID"],
    "pickup":      { "latitude": 3.0738, "longitude": 101.5183, "label": "Sunway Pyramid" },
    "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
    "expectedPickupWindow": {
      "start": "2026-12-03T09:00:00Z",
      "end":   "2026-12-03T13:00:00Z"
    },
    "createdAt": "2026-12-01T07:30:00Z"
  },
  "order": {
    "orderId": "MY-2026-1201-0007",
    "requestId": "REQ-20261203-0007",
    "status": "PENDING",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "U-a1b2c3d4",
    "createdAt": "2026-12-01T07:30:00Z",
    "suggestedPrice": null
  },
  "routeStatus": {
    "result": "FAILED",
    "reason": "TIMEOUT",
    "retryable": true
  }
}
```

**时间格式**：本文所有时间一律 ISO 8601 **UTC，带 `Z`**（`BACKEND-SPEC.md` §5.3）。**禁止返回本地时区偏移**（如 `+08:00`）或 Unix 时间戳数字。原先这里是本地时区偏移写法，属于违反 §5.3，已统一改正。

> **一处例外：`expectedPickupWindow` 的示例值不是偏移换算的结果。**
> 本文示例的 `2026-12-02T08:00:00Z` / `2026-12-02T12:00:00Z` 与 `2026-12-03T09:00:00Z` / `2026-12-03T13:00:00Z`，与 `BACKEND-SPEC.md` §7.3 两个同场景示例（同名包裹、同一组坐标）**逐字相同**。
> 原文档写的是「同样的数字 + 东八区偏移」，说明当初是把 SPEC 的 UTC 数字抄过来、又给后缀加了偏移——两件事各自发生。
> 所以这里按**订正为与权威一致**处理，而不是把它当成「本地时间减 8 小时」的换算（按那种算法会得到 `00:00Z` / `04:00Z` 与 `01:00Z` / `05:00Z`，与权威文档不一致）。
> 其余所有时间字段都是正常的偏移换算。

### 业务规则

按下列顺序判定，任一不通过即返回对应错误码，**不再往下判**：

1. **鉴权**：无 token / token 无效或过期 → `401 UNAUTHENTICATED`。
2. **归属派生**：`senderId` 从 JWT 的 `sub` 取。客户端若传了 `senderId` / `orderId` / `status` / `suggestedPrice` 等上表列出的字段，**静默忽略**，不报错。
3. **必填校验**：`parcelName` / `parcelType` / `weightKg` / `dimensionsCm` 三项 / `pickup` / `destination` / `expectedPickupWindow.start` / `expectedPickupWindow.end` 任一缺失 → `400 VALIDATION_FAILED`，`fieldErrors` 一次给出**全部**出错字段（不是只报第一个）。
4. **`parcelName` 校验**：trim 后长度不在 1–80 → `400`，指向 `parcelName`。
5. **`parcelType` 枚举校验**：不在五个值内 → `400`，指向 `parcelType`。
   **不默认成 `GENERAL`**：默认值会把「写错类型」悄悄变成「通用件」，用户拿到错误的价格与匹配结果，却以为提交成功了。
6. **数值校验**：`weightKg` 不在 1–500，或三个尺寸任一不在 1–300，或任一带小数 → `400`（`1.5` 直接拒，不四舍五入）。
7. **`specialHandling` 校验**：元素不在四个值内，或超过 4 项 → `400`，指向 `specialHandling` 或 `specialHandling[n]`。
8. **坐标校验**：纬度不在 −90~90，或经度不在 −180~180 → `400`，指向 `pickup.latitude` 这种点号路径；`label` 超过 120 字符同样 `400`。
9. **时间窗校验**：`start` 早于或等于当前时间 → `400` 指向 `expectedPickupWindow.start`；`end` 早于或等于 `start` → `400` 指向 `expectedPickupWindow.end`。**相等也拒**，零长度窗口在匹配时无法判断「赶不赶得上」。
10. **`userOfferedPrice` 校验**（若传）：`cents` 必须是 ≥ 0 的整数。它**只落库记录**，绝不影响服务端算出的 `suggestedPrice`。
11. **建单（同一事务）**：依次 `INSERT delivery_requests` → `INSERT orders`（`status = 'PENDING'`、`carrier_user_id = NULL`）→ `INSERT order_status_history`（`from_status = NULL`、`to_status = 'PENDING'`）。三者要么全成功、要么全回滚——中途失败留下「有请求没订单」是最难排查的脏数据。
12. **唯一性**：一张请求只能对应一张订单，由 `uk_orders_request` 兜底。撞唯一键 → `500`（正常路径不该出现，出现即代码缺陷）。
13. **算建议价（事务之外）**：事务提交后再调路线服务拿距离/时长/建议价。**不要在事务里等外部 HTTP**——路线服务超时会把数据库连接一起拖住，高峰期直接拖垮建单。
14. **路线服务失败不是错误**：仍返回 `201`，`routeStatus.result = "FAILED"`、`suggestedPrice = null`、订单已落库不回滚。**丢单比没有建议价严重得多。**
15. **异步触发匹配**：写 `matching_records`，**不改变订单状态、不写 `carrier_user_id`**。本接口**不返回匹配结果**，候选只在 `GET /delivery-requests/{id}`。
16. **编号生成必须并发安全**：用数据库自增主键（`orders.order_id` / `delivery_requests.request_id` 都是 `BIGINT UNSIGNED AUTO_INCREMENT`），JSON 里转字符串返回。
    **禁止 `SELECT COUNT(*) + 1`**：两个并发事务读到同一个 count 就拿到同一个号，轻则唯一键冲突 500，重则写入同号订单。
    需要可读编号时用独立的计数器行 `UPDATE id_sequences SET next_val = LAST_INSERT_ID(next_val + 1)`（行锁天然串行），或分布式场景用 UUIDv7。不论哪种，**唯一性最终由数据库约束保证**，撞号必须直接失败而不是静默覆盖。
17. **非幂等**：重复提交会产生多条请求与订单。防重复点击是客户端的责任（§8.6），服务端**不加**幂等键。
18. **本接口明确不做**（已知限制，不要自行扩展）：
    - 幂等键（`Idempotency-Key`）：契约未定义，重复提交靠客户端防抖；
    - 独立估价接口：建议价随创建返回；
    - 创建即返回候选：匹配异步，候选从详情接口取；
    - 编辑已发布请求：契约只有创建，编辑会改动匹配池。

#### 货物「其他」（U-3）与建议价（U-5）

**U-3 两栏定稿**（与 `03-routes.md` 的「限制其他」共用同一字段形态）：

| 栏 | 方案 | 说明 |
|---|---|---|
| **推荐定稿** | `parcelType` 是「其他」时必填独立文本字段 `otherNote`（≤ 500）；`parcelType` 枚举不变 | 枚举封闭、文本可变；「其他」具体是什么只由 `otherNote` 承载，回显与草稿都读它 |
| 备选 | 给 `parcelType` 扩一个 `OTHER` 枚举值 | 枚举发布后不可删，且「其他」仍需另带文本，最终是枚举+文本双写，比推荐多一层 |

校验口径（推荐定稿）：`parcelType` 为「其他」、且 `otherNote` 缺失/空白/超 500 → `400 VALIDATION_FAILED`，`fieldErrors[].field = "otherNote"`；未选「其他」却传了 `otherNote` → **静默忽略**（不落库、不回显）。

**客户端口径（T743 落地）**：iOS 的 B1 品类只有五项（Documents / Parcel / Box / Fragile / Other），
与 `parcelType` 五枚举**不是一一对应**，所以客户端用一张显式映射表收敛，
**不把 UI 的 `rawValue` 直接发上去**（`parcel` / `box` / `fragile` / `other` 都不是合法值，会 400）：

| UI 品类 | 发出的 `parcelType` | 理由 |
|---|---|---|
| Documents | `DOCUMENT` | 语义一一对应 |
| Parcel | `GENERAL` | 契约无「包裹」品类；parcel 是包装形态，归通用件 |
| Box | `GENERAL` | 同上（箱子是包装，不是货物类别） |
| Fragile | `GENERAL` | 契约无「易碎」品类；易碎是处理要求（见 `specialHandling`），不是货物类别 |
| Other | `GENERAL` | 枚举保持封闭、不新增 `OTHER`；「其他」的语义由 `otherNote` 承载 |

`ELECTRONICS` / `FOOD` / `APPAREL` 本期 UI 没有对应入口，因此客户端不会产出这三个值（不是漏映射）。
`parcelName` 与 `otherNote` 是**两个字段、两套约束**，客户端按 spec 的分工装配：

- `parcelName`（trim 后 1–80）= **包裹名称**，恒取本地化品类标签（`Documents` / `Parcel` / `Box` /
  `Fragile` / `Other`），因此天然落在 1–80，不把用户手输的长文本塞进这个字段。
- `otherNote`（≤ 500）= 「其他」的**手输说明**，仅当用户选「Other」时发出；**其余四类整字段不出现**
  （客户端用 `encodeIfPresent` 保证不传 `null`/空串，而不是依赖服务端的静默忽略）。
- 本地校验：手输说明空白或 > 500 时在客户端拦下不发请求；`parcelName` 在装配层按 1–80 校验，
  编码层再对称兜底一次（超长/空白降级为空串，由后端按必填失败明确报错，**不静默截断用户数据**）。

> 为什么 `.other` 不让 `parcelName` 也取手输全文：那会把「说明」挤进一个 80 上限的字段，
> 要么越界 400、要么被迫把 500 的额度浪费掉。名称与说明分开，两个约束才都成立。
实现位置：`HomeView.makeRequestDraft`（映射表 `HomeView.parcelType(for:)`）、
`RequestRepositoryLive.CreateRequestBody`（编码）。

**U-2 同单编辑：本期无编辑接口（定稿）**。产品 M-05-04 要求「仅 `PENDING` 可编辑、已接单后入口消失」，但权威契约只有创建，**没有** `PATCH`/`PUT /delivery-requests/{id}`。本卡按**无编辑接口**定稿，不新增端点：

| 维度 | 定稿 |
|---|---|
| 端点 | 无。`PUT`/`PATCH /delivery-requests/{id}` 一律不存在，调用方收到的是标准 `404`（或网关 404），不得自创 |
| 改单方式 | 寄件人只能**取消**（`POST /orders/{id}/cancel`，见 `06-order-status.md`）后重新发布；「编辑」按钮在本期不得渲染为可点入口，要么不画、要么点了直接走取消重发 |
| 时机窗口 | 即使将来补编辑，也只允许 `PENDING`（无承运方归属）时改 `delivery_requests` 的可变列；`ACCEPTED` 之后一律 `409`（建议价已成单、匹配池已算），且必须重算建议价与匹配，否则出现「改了目的地却按旧价接单」 |

> 若产品坚持本期要编辑入口，正确做法是**先在本文件和 SPEC §7.3 立端点再实现**，不能前端先行、后端补票。

**建议价口径（U-5，两栏）**：建议价由服务端按「距离 + 时效」算出，嵌入本接口响应（无独立估价接口）；路线服务失败时 `suggestedPrice = null`、仍返回 `201`（规则 13–14）。

| 栏 | 形态 | 适用 |
|---|---|---|
| **推荐定稿** | `suggestedPrice` 为单一值对象 `{cents, currencyCode}`，可空 | 与 `totalAmount` 同形（整数分），客户端不做区间解析；区间语义如需可另加 `suggestedPriceRange`，不要塞进单值字段 |
| 备选 | `{lowCents, highCents, currencyCode}` 区间对象 | 表达「建议区间」，但要同时改 `totalAmount` 的取值定义（接单后取哪一端），牵动 04/07/08 三处，成本高一档 |

> 推荐单一值的理由：建议价的唯一用途是「给寄件人一个预期、给承运人一个底价锚点」，接单后它就变成 `totalAmount`（见 `04-delivery-browse.md`）。区间要多定义「取上限还是下限成交」，是纯增复杂度；真需要区间时加新字段，不要改单值字段的形状。

**分页与幂等（本接口）**：本接口无分页；**非幂等**（规则 17），无幂等键，重复提交产生多单，靠客户端防抖。`Idempotency-Key` 若将来加，必须走 SPEC §8.6 立项后同步本文件，不能先支持一半。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `VALIDATION_FAILED` | 任一字段缺失、格式错、越界、枚举非法；时间窗 `start` 已过去或 `end ≤ start` | 按 `fieldErrors[].field` 逐字段行内显示，保留用户已填内容 |
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清本地 token，回登录页 |
| `INTERNAL_ERROR` | 未预期异常（含唯一键冲突等代码缺陷） | 提示「服务异常，请稍后重试」，可重试；响应体不得含堆栈、类名、SQL |

**本接口没有 409。** 字段冲突在这里一律归 400；409 是状态机接口（接单 / 改状态 / 取消）的语义。
**路线服务失败不是错误码**：不进这张表，仍返回 `201`。

## 依赖

- `01-auth.md`：本接口需要有效 JWT，`senderId` 从 `sub` 派生
- `04-delivery-browse.md`：本接口创建的 `PENDING` 请求进入 `available` 列表；详情接口返回本接口写入的 `request` 与匹配结果
- `05-delivery-accept.md`：`PENDING → ACCEPTED` 由接单接口完成，本接口不参与
- 权威定义：`docs/api/BACKEND-SPEC.md` §7.3（冲突时以它为准）
- 上游约定：[后端总览](README.md)
