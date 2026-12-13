# 浏览可接任务 / 请求详情

承运方看「有哪些顺路的单能接」（列表），以及点进去看这一单的包裹信息、匹配候选与路线状态（详情）。两个接口都只读，不改任何状态。

> **依据**：`docs/api/BACKEND-SPEC.md` §7.5、§7.6（另有 §5.6 分页、§3.3 `hasCandidates` 派生）。本文件是它的展开，冲突时以 `BACKEND-SPEC.md` 为准。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | /delivery-requests/available | 别人的、仍是 `PENDING` 且未被接走的请求，分页列表；空结果 `200` |
| GET | /delivery-requests/{id} | 单条请求详情 + 匹配结果，三种形态都用 `200` |

**列表页不逐条请求详情。** 列表项已内嵌 `request` 子对象，够展示包裹摘要；逐条打详情会把一屏翻页变成 N+1 次请求。

## GET /delivery-requests/available — 浏览可接任务

**鉴权**：必须登录。**成功**：`200`。

### 请求

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `page` | integer | 否 | 页码 | ≥ 1，从 1 开始；默认 1；`0` 或负数 → `400`（不静默夹到 1） |
| `pageSize` | integer | 否 | 每页条数 | 1–20，默认 20；**> 20 由服务端截断为 20，不报错** |

请求示例：

```http
GET /delivery-requests/available?page=1&pageSize=20
Authorization: Bearer <access_token>
```

**本接口不接受**任何筛选参数（没有 `q` / `type` / `distance` / `status`）。契约只有分页两个参数，多传的忽略。

### 响应

| 字段 | 类型 | 说明 |
|---|---|---|
| `items[].orderId` | string | 订单 ID |
| `items[].requestId` | string | 请求 ID |
| `items[].status` | string | 六个状态值之一；本接口只可能出现 `PENDING` |
| `items[].hasCandidates` | boolean | 派生标志：`matching_records` 是否存在对应行；不是状态，不参与流转判断 |
| `items[].carrierId` | null | 本接口恒为 `null`（被接走的单不会出现在这里） |
| `items[].senderId` | string | 寄件方 ID（别人的 ID） |
| `items[].createdAt` | string | ISO 8601 UTC（如 `2026-12-01T02:15:00Z`） |
| `items[].suggestedPrice` | object \| null | `{cents, currencyCode}` 整数分；路线服务失败时为 `null` |
| `items[].totalAmount` | object \| null | **订单金额** `{cents, currencyCode}` 整数分，口径同 §5.4。**`PENDING` 时必为 `null`**（尚未与承运方确定金额）；非空时等于 `suggestedPrice`。与 `suggestedPrice` 的区别在语义而非可空性：后者是系统估的价，前者是这单已定的金额 |
| `items[].deliveredAt` | string \| null | 送达时刻，ISO 8601 UTC；**字段必有，未送达时为 `null`**（不要省略这个键） |
| `items[].request` | object | 请求实体，结构与 `02-delivery-create.md` 的 `request` 完全一致 |
| `page` | integer | 当前页，回显请求值 |
| `pageSize` | integer | 实际生效的页大小（被截断时回显 20） |
| `total` | integer | **过滤后**的总条数，不是全表条数 |

`items` 元素 = 订单摘要字段 + `request` 子对象，字段集由 **§5.6.1** 统一规定（`available` 与 `GET /orders/mine` 共用同一套），本接口不另立形状。
`totalAmount` / `deliveredAt` 是 §5.6.1 要求的**必备**字段：前者是卡片金额，后者是「Delivered on …」副文案的数据源。**不要用 `suggestedPrice` 顶替 `totalAmount`** —— 建议价可空，拿它加总会把「还没定的价」算成收入。`totalAmount` 为 `null` 时（`PENDING`、`CANCELLED`、或该单未定价）客户端**不得当 `0`**，应显示「金额待定」。

有数据时：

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
        "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
        "specialHandling": ["NO_FRAGILE"],
        "pickup":      { "latitude": 3.139,  "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
        "expectedPickupWindow": {
          "start": "2026-12-02T08:00:00Z",
          "end":   "2026-12-02T12:00:00Z"
        },
        "createdAt": "2026-12-01T02:15:00Z"
      }
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

没有可接任务时**也是 `200`**：

```json
{ "items": [], "page": 1, "pageSize": 20, "total": 0 }
```

### 业务规则

按下列顺序判定：

1. **鉴权**：无 token / token 无效或过期 → `401 UNAUTHENTICATED`。
2. **取当前用户**：`userId` 只从 JWT 的 `sub` 取；查询参数里的任何用户 ID 一律忽略。
3. **参数校验**：`page < 1`、`pageSize < 1`、任一带小数 → `400 VALIDATION_FAILED`，指向具体参数。`pageSize > 20` **不报错**，截断为 20 后继续。
   > `page < 1` 归 400 是本节取的固定口径：权威 §7.5 只定义了 401 与 503，未写页码越界；按 §5.9「整数格式非法 → 400」处理，与 `08-admin.md` 保持一致。不要静默夹到 1——那会掩盖客户端的 bug。
4. **强制过滤（安全底线）**：返回集必须**同时**满足
   - `orders.status = 'PENDING'`
   - `orders.carrier_user_id IS NULL`
   - `orders.sender_user_id <> 当前用户ID`

   第 3 条是硬要求：**自己的请求必须由服务端排除**，不能靠客户端过滤。漏了会出现「自己接自己的单」，是评审必查项。
5. **排序（必须稳定）**：`ORDER BY created_at DESC, order_id DESC`。只按 `created_at` 排时，同一毫秒创建的多条记录顺序不保证稳定，翻页会重复或漏项；`order_id` 兜底成全序，索引按这个组合建。
6. **计数**：`total` 用 `COUNT(*)` 配**与列表完全相同的 `WHERE`**（同用户、同状态条件），且与 `items` 在同一快照内取；两者条件不一致会出现「总共 3 条却翻不到第 3 条」。
7. **分页**：页码分页（不是游标），`offset = (page - 1) * pageSize`。页码超过末页**不是错误**——返回 `200` + 空 `items`，`total` 仍是过滤后的真实总数。
8. **空结果不是错误**：`200` + `items: []` + `total: 0`。**不得返回 404 或 204。**「没有顺路的单」是正常业务结果。
9. **派生 `hasCandidates`**：实时用 `EXISTS (SELECT 1 FROM matching_records WHERE request_id = ...)` 计算，不读冗余列。
10. **本接口明确不做**（已知限制，不要自行扩展）：
    - 按距离 / 类型 / 时间窗筛选：契约只有 `page` / `pageSize`；
    - 关键字搜索：没有 `q` 参数；
    - 列表返回距离：距离只在详情的 `routeStatus` 里。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `VALIDATION_FAILED` | `page < 1`、`pageSize < 1`、参数带小数 | 按 `fieldErrors` 修；页码超末页**不是** 400 |
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清本地会话，回登录页 |
| `ROUTE_SERVICE_UNAVAILABLE` | 路线服务不可用，算不出距离 | 渲染错误态 +「重试」按钮；与「空结果」语义完全不同 |
| `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 重试；响应体不含堆栈、SQL、类名 |

## GET /delivery-requests/{id} — 请求详情 + 匹配结果

**鉴权**：必须登录。**权限**：必须是该请求的 `sender` 或该订单的 `carrier`；Admin 只读。**成功**：`200`。

### 请求

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `id` | string | 是 | 路径参数，`requestId` | 必须存在；**不是 `orderId`** |

没有请求体。客户端传的任何身份、`page`、`status` 参数一律忽略。

请求示例：

```http
GET /delivery-requests/REQ-20261202-0001
Authorization: Bearer <access_token>
```

### 响应

三个形态共用 `request` + `order` + `matchResult` + `routeStatus` 四个顶层字段，**靠 `matchResult.type` 判别形态**。

| 字段 | 类型 | 说明 |
|---|---|---|
| `request` | object | 请求实体，结构与 `02-delivery-create.md` 的 `request` 完全一致 |
| `order` | object | 订单摘要（含 `suggestedPrice`），8 个字段与创建响应一致 |
| `matchResult.type` | string | `CANDIDATES` / `NO_ELIGIBLE_CANDIDATE` / `ROUTE_SERVICE_FAILED` |
| `matchResult.evaluatedAt` | string | ISO 8601 UTC（如 `2026-12-01T02:16:10Z`）；形态一、二有 |
| `matchResult.candidates` | array | 仅形态一：候选列表 |
| `matchResult.candidates[].requestId` | string | 被匹配的请求 |
| `matchResult.candidates[].carrierId` | string | 候选承运方 ID |
| `matchResult.candidates[].displayName` | string | 承运方姓名，直接上屏 |
| `matchResult.candidates[].vehicleModel` | string | 车型，如 `Cold Van` |
| `matchResult.candidates[].plateNumber` | string | 车牌，如 `WQK 8184` |
| `matchResult.candidates[].score` | number | 0.0–1.0，保留 4 位小数；用于排序与阈值判定 |
| `matchResult.candidates[].matchPercent` | integer | 0–100，**展示用百分比**；与 `score` 两个都要给 |
| `matchResult.candidates[].priceRM` | object | `{cents, currencyCode}`，该候选的报价 |
| `matchResult.candidates[].etaMinutes` | integer | 到取件点的预计分钟数 |
| `matchResult.candidates[].detour` | object | `{meters}`，必须 > 0 |
| `matchResult.candidates[].timeWindowFit` | number | 0.0–1.0 |
| `matchResult.candidateLimit` | integer | 仅形态一：候选集上限，默认 20 |
| `matchResult.evaluatedCandidateCount` | integer | 仅形态二：一共算了几个候选 |
| `matchResult.rejectedByHardFilter` | object | 仅形态二：淘汰原因 → 条数 |
| `matchResult.reason` | string | 仅形态三：四个路线失败原因之一 |
| `matchResult.retryable` | boolean | 仅形态三：`true` |
| `matchResult.failedAt` | string | 仅形态三：ISO 8601 UTC（如 `2026-12-01T07:31:05Z`） |
| `matchResult.attemptCount` | integer | 仅形态三：已重试次数 |
| `routeStatus.result` | string | `OK` / `FAILED` |
| `routeStatus.distance` | object | 仅 `OK`：`{meters}`，必须 > 0 |
| `routeStatus.duration` | object | 仅 `OK`：`{seconds}`，必须 > 0 |

**候选为什么要带承运方展示字段**：接口清单里没有 `GET /carriers/{id}`，客户端拿不到承运方资料，无法自行 join——姓名、车牌、百分比、报价只能由本接口一并返回。
**`score` 与 `matchPercent` 都要给**：前者用于排序，后者直接上屏；让客户端乘 100 会引入「谁负责四舍五入」的歧义。

**`rejectedByHardFilter` 的键是闭集**：`INSUFFICIENT_CAPACITY` / `GOODS_RESTRICTION` / `TIME_WINDOW_UNSATISFIABLE`。值是条数，可为 0；不要新增未定义的键。

形态一 —— 有候选（`request` 与创建响应逐字相同，此处展开一次便于对照）：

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
    "hasCandidates": true,
    "carrierId": null,
    "senderId": "U-a1b2c3d4",
    "createdAt": "2026-12-01T02:15:00Z",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" }
  },
  "matchResult": {
    "type": "CANDIDATES",
    "evaluatedAt": "2026-12-01T02:16:10Z",
    "candidates": [
      {
        "requestId": "REQ-20261202-0001",
        "carrierId": "U-b2c3d4e5",
        "displayName": "Ahmad Faizal",
        "vehicleModel": "Cold Van",
        "plateNumber": "WQK 8184",
        "score": 0.8700,
        "matchPercent": 87,
        "priceRM": { "cents": 18900, "currencyCode": "MYR" },
        "etaMinutes": 18,
        "detour": { "meters": 1200 },
        "timeWindowFit": 0.9200
      }
    ],
    "candidateLimit": 20
  },
  "routeStatus": {
    "result": "OK",
    "distance": { "meters": 8450 },
    "duration": { "seconds": 1620 }
  }
}
```

形态二 —— 无合格候选（**正常业务结果**，`200`）。`request` / `order` 同上，只列 `matchResult`：

```json
{
  "matchResult": {
    "type": "NO_ELIGIBLE_CANDIDATE",
    "evaluatedAt": "2026-12-01T07:31:05Z",
    "evaluatedCandidateCount": 6,
    "rejectedByHardFilter": {
      "INSUFFICIENT_CAPACITY": 4,
      "GOODS_RESTRICTION": 1,
      "TIME_WINDOW_UNSATISFIABLE": 1
    }
  },
  "routeStatus": {
    "result": "OK",
    "distance": { "meters": 15200 },
    "duration": { "seconds": 2400 }
  }
}
```

注意此时 `routeStatus.result` **仍是 `OK`** —— 路线算出来了，只是没人顺路。这是两个独立判断。
**不含 `retryable`**：这不是失败，客户端该渲染空态 +「放宽条件 / 稍后再试 / 取消请求」。

形态三 —— 路线服务失败（可重试故障，**仍是 `200`**）：

```json
{
  "matchResult": {
    "type": "ROUTE_SERVICE_FAILED",
    "reason": "TIMEOUT",
    "retryable": true,
    "failedAt": "2026-12-01T07:31:05Z",
    "attemptCount": 2
  },
  "routeStatus": {
    "result": "FAILED",
    "reason": "TIMEOUT",
    "retryable": true
  }
}
```

**不得退化成空数组，不得把距离写成 0**——响应里根本不出现 `distance` 键。

三种形态的判别式：

| 维度 | 形态一 | 形态二 | 形态三 |
|---|---|---|---|
| `matchResult.type` | `CANDIDATES` | `NO_ELIGIBLE_CANDIDATE` | `ROUTE_SERVICE_FAILED` |
| 是否错误 | 否 | **否** | 是 |
| `retryable` | 不出现 | **不出现** | `true` |
| 有无 `distance` | 有 | 有 | **无** |
| 客户端主操作 | 查看候选 | 放宽条件 | 重试 |

**时间格式**：两个接口的所有时间一律 ISO 8601 **UTC，带 `Z`**（`BACKEND-SPEC.md` §5.3）。**禁止返回本地时区偏移**（如 `+08:00`）或 Unix 时间戳数字；原先的本地时区偏移写法已统一改正。

> 本文件示例里的 `expectedPickupWindow`（`2026-12-02T08:00:00Z` / `2026-12-02T12:00:00Z`）与 `02-delivery-create.md`、`BACKEND-SPEC.md` §7.3 的同场景示例逐字一致——那是按权威文档**订正**的值，不是偏移换算的结果；理由见 `02-delivery-create.md` 的「时间格式」一节。其余时间字段都是正常的偏移换算。

### 业务规则

按下列顺序判定：

1. **鉴权**：无 token / token 无效或过期 → `401 UNAUTHENTICATED`。
2. **取请求与订单**：按 `requestId` 查；查不到 → `404 REQUEST_NOT_FOUND`。
3. **关系校验**：必须是该请求的 `sender` 或该订单的 `carrier`。**非本人非承运方同样返回 `404 REQUEST_NOT_FOUND`，与「不存在」用同一个 code 和文案**——理由见下。
4. **形态判定**：必须返回三种形态之一，用 `matchResult.type` 区分。**不得用「数组是否为空」判别**：把形态二和形态三合并成空数组，用户会看到「没有顺路的人」而实际是系统挂了。
5. **候选排序**：按 `score` **严格降序**；同分按 `carrierId` 升序，保证稳定次序。客户端不得自行重排——重排会让「同分按 carrierId」失效。
6. **形态二的语义**：系统正常算过、硬过滤把候选全淘汰。HTTP `200`，**不含 `retryable`**，**绝不可映射成任何错误码**。
7. **形态三的语义**：外部依赖故障、系统没算出来。HTTP `200`，`retryable: true`，响应里**不出现 `distance`**。
8. **`score` / `timeWindowFit` 取值** 0.0–1.0 保留 4 位小数；`detour.meters` 必须 > 0；`candidateLimit` 默认 20。
9. **越权为什么用 404 而不是 403**：403 等于确认「这个请求存在，只是你不能看」；拿到 403 就知道猜中了一个真实 ID，可以继续枚举、统计、推断业务量。404 把「不存在」与「无权」压成同一个响应，拿不到额外信息。代价是排障分不清「路径写错」还是「没权限」——用 `traceId` 在服务端日志里区分，不要把区别暴露在响应里。

   > **与权威文档冲突（已知差异，待契约负责人裁定）**：`BACKEND-SPEC.md` §7.6 的失败响应写的是 `403 FORBIDDEN`（与该请求/订单无关时），附录 A 也把它挂在 `GET /delivery-requests/{id}` 上。本文件按**不泄露存在性**执行 404，客户端 mock 也只有 `detail_404`、没有 `detail_403`。要改成 403 必须先同步 SPEC 与客户端，不能只改这一行。
10. **终态订单的匹配结果**：`DELIVERED` / `CANCELLED` 是终态。详情接口对终态单**不再返回候选**：形态二（无合格候选）或直接不带候选列表，`hasCandidates` 按实际值回显但不触发重算。下单侧选人入口在 `PENDING` 才有，终态进详情无「查看匹配」按钮（见 `07-orders-mine.md` 错误码段附注）。

#### 匹配算法（打分公式 + 硬过滤四条 + 双向接单）

匹配只在**创建寄件请求成功后异步计算**（`02-delivery-create.md` 规则 15），结果只写 `matching_records`，**不改变 `orders.status`、不写 `carrier_user_id`**。本接口两个读接口（`available` 排序、`{id}` 详情候选）共用同一套分数、两个方向呈现，不要混成一个列表。

**硬过滤四条**（任一命中即淘汰，不参与打分；淘汰条数回显在形态二的 `rejectedByHardFilter`）：

| # | 条件 | 淘汰键（`rejectedByHardFilter`） |
|---|---|---|
| 1 | **容量**：包裹长/重/体积任一超过车辆上限（`capacityLengthMeters.max` / `capacityLoadTons.max` / `capacityVolumeM3.max`） | `INSUFFICIENT_CAPACITY` |
| 2 | **温度/限制**：包裹需冷链（`temperature = COLD/FROZEN`）但车辆不支持，或包裹违反车辆货物限制标签（`restrictionTags`） | `GOODS_RESTRICTION` |
| 3 | **时间窗**：承运方时段与期望取件时间窗无交集 | `TIME_WINDOW_UNSATISFIABLE` |
| 4 | **自单排除**：承运方就是寄件方本人（`carrierId = senderId`）——列表直接不展示、打分名单里也没有；不计入 `rejectedByHardFilter`（这是资格排除，不是能力淘汰） | —（资格排除，不计数） |

**加权打分**（只对通过硬过滤者算，各分量先归一 0–1）：

```
score = 0.40 × routeSimilarity + 0.30 × capacityMatch + 0.30 × timeCompatibility − detourPenalty
```

| 分量 | 含义 | 备注 |
|---|---|---|
| `routeSimilarity` | 承运路线与取送路线的相似度（0–1） | 需路线服务；失败走形态三 |
| `capacityMatch` | 三维「是否都满足 + 余量比例」归一分（0–1） | 不是单值比值；三维有一维超限已在硬过滤淘汰 |
| `timeCompatibility` | 时间窗重合度（0–1） | 与 `timeWindowFit` 同源；`EXPRESS`/`PRIORITY` 严格、窄窗权重更高，`SCHEDULED` 宽松 |
| `detourPenalty` | 绕路惩罚，≥ 0，从总分扣除 | 单位与前三项同为 0–1 标尺；实现时归一并钳制总分 ∈ [0, 1] |

- 权重 `0.40 / 0.30 / 0.30` 为服务端配置（如环境变量/配置中心），**客户端不得硬编码**（门禁 G-04）；调权只需改服务端配置，客户端无感（换权重后排序变化即可验收）。
- 低于最低分阈值（也服务端配置，如 `0.60`）的候选不进列表；阈值调高只减少条数、不报错。
- `matchPercent = round(score × 100)`，服务端算好下发；`score` 保留 4 位小数。排序键就是 `score` 本身（降序），百分比只是展示，**不得用百分比反推排序**（两位整数会把并列关系压掉）。
- `candidateLimit` 默认 20；商品侧「高于阈值的候选」截断时按 `score` 降序取前 N，同分按 `carrierId` 升序。

**双向接单（定稿，M-08 §9.3）**：同一份分数两个方向成环，交点只有承运方在任务详情点 **Accept** 一处写归属。

| 方向 | 路径 | 终点 |
|---|---|---|
| 承运向环 | 发路线（`03-routes.md`）→ 本文件 `available` 看可接任务 → 详情点 **Accept** | `POST /delivery-requests/{id}/accept` 原子抢占（`05-delivery-accept.md`）；失败 `409` 留页提示「已被接单」并刷新，不跳页、不假成功 |
| 寄件向环 | 发单（`02-delivery-create.md`）→ 本文件详情只读看候选（无 Request/Accept） | 司机 Accept 后订单变 `ACCEPTED`，寄件人刷新可见；司机未 Accept 前本页不写任何归属 |

三硬规则在本文件的落点：① 禁自接——`available` 已排除本人单、详情无 Accept 入口、Accept 接口再以 `403 CANNOT_ACCEPT_OWN_REQUEST` 兜底；② `409` 留页——见 `05-delivery-accept.md`；③ 承运只推进状态、寄件只取消——见 `06-order-status.md` 状态机。本期**无推送**，状态变化靠进页重拉（`available` / 详情 / 候选页进入即拉最新）。

**U-4 候选字段定稿**：候选卡片只保留四样可上屏信息外加两样排序字段，恰好六个，不多不少——

| 字段 | 出现位置 | 取值 |
|---|---|---|
| `displayName` | 候选卡姓名 | 承运方姓名（`carrierDisplayName` 同义，线下认人） |
| `vehicleModel` + `plateNumber` | 车型·车牌 | 如 `Cold Van` · `WQK 8184`（线下认车，必填） |
| `etaMinutes` | 「N min away」 | 到取件点的预计分钟（`etaToPickupMinutes` 同义） |
| `matchPercent` | 「N% match」 | 0–100 整数，服务端算好下发 |
| `score` | 排序与阈值判定 | 0.0–1.0，4 位小数 |
| `priceRM` | 候选报价 | `{cents, currencyCode}`；**不是**建议价（建议价在 `order.suggestedPrice`） |

> 分数构成（路线/容量/时间三分量 + 绕路罚分）**不对寄件方展开**：接口只回总分 `score`/`matchPercent`，不回分量。需要调参排障时看服务端日志，不进响应体。`timeWindowFit` 是时间兼容度的同源分，保留回显便于对账，但不单独成卡片元素。

11. **本接口明确不做**（已知限制，不要自行扩展）：
    - 搜索 / 筛选：契约只有路径参数；
    - 状态历史：契约没有 `history` 字段，历史只落库；
    - 已取消 / 已完成的单仍可看：只要关系成立就能看，状态不限制可见性。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清本地会话，回登录页 |
| `REQUEST_NOT_FOUND` | 请求不存在，**或**调用者既非 sender 也非 carrier | 「这个请求已不存在」+ 回列表；**两种情况对外不可区分** |
| `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 重试；响应体不含堆栈、SQL、类名 |

**形态二、三都不是错误码**：它们走 `200` + `matchResult.type`，不进这张表。

## 依赖

- `01-auth.md`：两个接口都需要有效 JWT，`userId` 从 `sub` 派生
- `02-delivery-create.md`：本文件返回的 `request` / `order` 与创建响应结构完全一致（快照锁定）
- `05-delivery-accept.md`：接单成功后该请求从 `available` 消失，详情仍可看
- `08-admin.md`：Admin 对详情只读
- 权威定义：`docs/api/BACKEND-SPEC.md` §7.5 / §7.6（冲突时以它为准）
- 上游约定：[后端总览](README.md)
