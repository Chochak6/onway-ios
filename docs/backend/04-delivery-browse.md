# 浏览可接任务 / 请求详情

| 项 | 值 |
|---|---|
| 接口 | `GET /delivery-requests/available`、`GET /delivery-requests/{id}` |
| 优先级 | P0 |
| 依赖 | M-01 注册登录；详情页还依赖 M-08 匹配（没跑过一次匹配就看不到候选） |
| 前端对应 | 承运首页 `CarryHomeView` 的「顺路任务」入口（列表页未建）；详情消费方是 `OrderRepository.fetchOrderDetail(id:)`，`mobile_app/Sources/OnwayUI/Protocols/OrderRepository.swift:95` 仍是 `fatalError` 空壳 |
| 权威定义 | `docs/api/BACKEND-SPEC.md` §7.5、§7.6 |

承运方看「有哪些顺路的单能接」，以及点进去看这一单的包裹信息、匹配候选、路线状态。

---

## 1. 功能实现说明

### 1.1 职责边界

| 做 | 不做 |
|---|---|
| `available` 返回**别人的、还是 `PENDING`、还没被接**的请求 | 不返回自己发的请求（服务端过滤，见 1.3） |
| `available` 返回摘要 + 内嵌 `request` 子对象 | 不返回匹配候选（候选只在详情） |
| 详情返回 `request` + `order` + `matchResult` + `routeStatus` | 不改变任何状态；这是只读接口 |
| 详情区分「有候选 / 没合格候选 / 路线服务失败」三种形态 | 不把「没候选」和「系统算不出来」合并成空数组 |
| 用 `matchResult.type` 判别形态 | 不用「数组是否为空」判别 |

**「没合格候选」不是错误。** 系统正常算过、硬过滤把候选全淘汰了，用户该看到
「放宽条件」，而不是「出错了，请重试」。把它做成 404 / 空数组都是错的。

### 1.2 调用时序

```
承运方打开承运首页
    → GET /delivery-requests/available?page=1&pageSize=20
    → 渲染列表（含 request 子对象，够列表展示）
    → 点某一单
    → GET /delivery-requests/{id}
    → 按 matchResult.type 渲染三态之一
         CANDIDATES            → 候选卡片列表（按 score 降序）
         NO_ELIGIBLE_CANDIDATE → 空态 +「放宽条件 / 稍后再试 / 取消请求」
         ROUTE_SERVICE_FAILED  → 错误态 +「重试」
```

**列表页不逐条请求详情。** 列表项已经内嵌 `request` 子对象，够展示包裹摘要；
逐条打详情会让一屏翻页变成 N+1 次请求。

### 1.3 业务规则

**`GET /delivery-requests/available`**

- [ ] 返回集必须**同时**满足：`orders.status = 'PENDING'`、`orders.carrier_user_id IS NULL`、
      `orders.sender_user_id <> 当前用户ID`
- [ ] **自己的请求必须由服务端排除**，不是靠客户端过滤。
      漏了这条会出现「自己接自己的单」，是评审必查项
- [ ] 排序 `created_at DESC`；`created_at` 相同时按 `order_id DESC` 兜底，
      否则翻页会出现同一条重复出现或漏掉
- [ ] 分页参数 `page`（默认 1，≥1）、`pageSize`（默认 20，**上限 20**）。
      `pageSize > 20` 由服务端**截断为 20**，不报错
- [ ] 空结果是 **`200` + `items: []` + `total: 0`**，不是 404、不是 204
- [ ] `total` 是**过滤后**的总条数，不是全表条数
- [ ] 页码超出末页 → `200` + 空 `items`，`total` 仍是过滤后的真实总数

**`GET /delivery-requests/{id}`**

- [ ] 权限：必须是该请求的 **sender** 或该订单的 **carrier**；Admin 只读
- [ ] 非本人非承运方 → **404 `REQUEST_NOT_FOUND`，不是 403**（理由见 1.5）
- [ ] 请求确实不存在 → 同样 404 同一个 code（两种情况对外不可区分）
- [ ] 必须返回三种形态之一，用 `matchResult.type` 区分：
      `CANDIDATES` / `NO_ELIGIBLE_CANDIDATE` / `ROUTE_SERVICE_FAILED`
- [ ] 候选按 `score` **严格降序**；同分按 `carrierId` 升序，保证稳定
- [ ] `score` / `timeWindowFit` 取值 0.0–1.0，保留 4 位小数
- [ ] `detour.meters` 必须 > 0
- [ ] `candidateLimit` 为候选集上限，默认 20
- [ ] 形态二 `NO_ELIGIBLE_CANDIDATE`：HTTP **200**，**不含 `retryable`**
- [ ] 形态三 `ROUTE_SERVICE_FAILED`：HTTP **200**，`retryable: true`，
      **不出现 `distance` 字段**，**不得把距离写成 0**

### 1.4 错误分支

| 接口 | 触发条件 | HTTP | code | 客户端处理 |
|---|---|---|---|---|
| available | 没登录 / token 无效 | 401 | `UNAUTHENTICATED` | 清 token 回登录页 |
| available | 路线服务不可用 | 503 | `ROUTE_SERVICE_UNAVAILABLE` | 错误态 +「重试」 |
| detail | 没登录 / token 无效 | 401 | `UNAUTHENTICATED` | 清 token 回登录页 |
| detail | 请求不存在，**或**无权查看 | 404 | `REQUEST_NOT_FOUND` | 「这个请求已不存在」+ 回列表 |
| 两者 | 未预期异常 | 500 | `INTERNAL_ERROR` | 通用提示 + 重试 |

**空结果不是错误分支**：available 的空结果是 `200`，详情三形态都是 `200`。

### 1.5 为什么越权返回 404 而不是 403

403 等于确认「这个请求存在，只是你不能看」。拿到一个 403，攻击者就知道自己猜中了
一个真实 ID，可以继续枚举、统计、推断业务量。404 把「不存在」和「无权」压成同一个响应，
拿不到任何额外信息。

代价是排障时看不出是「路径写错」还是「没权限」——用 `traceId` 在服务端日志里区分，
不要把区别暴露在响应里。

> 这与 `BACKEND-SPEC.md` §7.6 / 附录 A 的 `403 FORBIDDEN` 不同。本期按本文执行；
> 客户端 mock 也只有 `detail_404`、没有 `detail_403`（`assets/mock/delivery_requests/`）。
> SPEC 下一版需吸收这条，见 §5。

### 1.6 分页语义

| 字段 | 类型 | 说明 |
|---|---|---|
| `page` | integer | ≥ 1，从 1 开始 |
| `pageSize` | integer | 1–20，**硬上限 20** |
| `items` | array | 可为空数组，**空不是错误** |
| `total` | integer | 过滤后的总条数，≥ 0 |

页码分页（不是游标）：`offset = (page - 1) * pageSize`。
`total` 与 `items` 必须在**同一个快照**里取，否则前端算「还有没有下一页」会错。

---

## 2. 字段说明

### 2.1 查询参数（available）

| 参数 | 类型 | 必填 | 默认 | 校验规则 |
|---|---|---|---|---|
| `page` | integer | 否 | 1 | ≥ 1；`0` 或负数按 1 处理或 400（二选一，实现须固定） |
| `pageSize` | integer | 否 | 20 | 1–20；超过 20 截断为 20，不报错 |

### 2.2 响应（available）

| 字段 | 类型 | 必有 | 说明 |
|---|---|---|---|
| `items[].orderId` | string | 是 | 订单 ID |
| `items[].requestId` | string | 是 | 请求 ID |
| `items[].status` | string | 是 | 六值之一；本接口只可能出现 `PENDING` |
| `items[].hasCandidates` | boolean | 是 | 派生标志 |
| `items[].carrierId` | string \| null | 是 | 本接口固定 `null` |
| `items[].senderId` | string | 是 | 别人的 ID |
| `items[].createdAt` | string | 是 | ISO 8601 |
| `items[].suggestedPrice` | object \| null | 是 | `{cents, currencyCode}` |
| `items[].request` | object | 是 | 结构同 `02-delivery-create.md` §2.3 的 `request` |
| `page` | integer | 是 | 当前页 |
| `pageSize` | integer | 是 | 实际生效的页大小 |
| `total` | integer | 是 | 过滤后总数 |

### 2.3 响应（detail）

| 字段 | 类型 | 必有 | 说明 |
|---|---|---|---|
| `request` | object | 是 | 结构同 `02-delivery-create.md` §2.3 |
| `order` | object | 是 | 订单摘要（含 `suggestedPrice`） |
| `matchResult.type` | string | 是 | `CANDIDATES` / `NO_ELIGIBLE_CANDIDATE` / `ROUTE_SERVICE_FAILED` |
| `matchResult.evaluatedAt` | string | 是 | ISO 8601 |
| `matchResult.candidates` | array | 仅形态一 | 候选列表；`type = CANDIDATES` 时才出现 |
| `matchResult.candidates[].requestId` | string | 是 | 被匹配的请求 |
| `matchResult.candidates[].carrierId` | string | 是 | 候选承运方 |
| `matchResult.candidates[].score` | number | 是 | 0.0–1.0，4 位小数 |
| `matchResult.candidates[].detour` | object | 是 | `{meters}`，必须 > 0 |
| `matchResult.candidates[].timeWindowFit` | number | 是 | 0.0–1.0 |
| `matchResult.candidateLimit` | integer | 仅形态一 | 默认 20 |
| `matchResult.evaluatedCandidateCount` | integer | 仅形态二 | 一共算了几个候选 |
| `matchResult.rejectedByHardFilter` | object | 仅形态二 | 淘汰原因 → 条数 |
| `matchResult.reason` | string | 仅形态三 | 四个路线失败原因之一 |
| `matchResult.retryable` | boolean | 仅形态三 | `true` |
| `matchResult.failedAt` | string | 仅形态三 | ISO 8601 |
| `matchResult.attemptCount` | integer | 仅形态三 | 已重试次数 |
| `routeStatus.result` | string | 是 | `OK` / `FAILED` |
| `routeStatus.distance` | object | 仅 `OK` | `{meters}`，必须 > 0 |
| `routeStatus.duration` | object | 仅 `OK` | `{seconds}`，必须 > 0 |

**`rejectedByHardFilter` 的键是闭集**：`INSUFFICIENT_CAPACITY` / `GOODS_RESTRICTION` /
`TIME_WINDOW_UNSATISFIABLE`。值是条数，可为 0；不要新增未定义的键。

### 2.4 客户端不得提交

| 字段 | 为什么 |
|---|---|
| 无请求体 | 两个接口都是 `GET`，没有 body |
| 客户端过滤自己发的单 | 服务端必须已经排除；客户端再过滤等于给漏写兜底，掩盖缺陷 |
| 自己拼 `score` / `detour` 排序 | 服务端已按 score 降序；客户端重排会让「同分按 carrierId」失效 |

### 2.5 单位与格式

| 维度 | 正确写法 | 错误写法 |
|---|---|---|
| 距离 | `{ "meters": 8450 }`，必须 > 0 | ~~用 0 表示失败~~ ~~km~~ |
| 时长 | `{ "seconds": 1620 }`，必须 > 0 | ~~分钟~~ |
| 金额 | 整数分 `{cents, currencyCode}` | ~~`18.50` 浮点~~ |
| 分数 | 0.0–1.0 小数，4 位 | ~~百分数 87~~ |
| 时间 | ISO 8601（示例用 `+08:00`） | ~~时间戳~~ |

---

## 3. 完整示例

### 3.1 可接任务 `200`

```http
GET /delivery-requests/available?page=1&pageSize=20 HTTP/1.1
Authorization: Bearer <token>
```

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
      "createdAt": "2026-12-01T10:15:00+08:00",
      "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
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
      }
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

### 3.2 没有可接任务 `200`

```json
{ "items": [], "page": 1, "pageSize": 20, "total": 0 }
```

### 3.3 路线服务不可用 `503`

```json
{
  "status": 503,
  "code": "ROUTE_SERVICE_UNAVAILABLE",
  "message": "Route calculation is temporarily unavailable. Please retry.",
  "traceId": "req-8f3e9a2c"
}
```

### 3.4 详情形态一：有候选 `200`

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
    "hasCandidates": true,
    "carrierId": null,
    "senderId": "U-a1b2c3d4",
    "createdAt": "2026-12-01T10:15:00+08:00",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" }
  },
  "matchResult": {
    "type": "CANDIDATES",
    "evaluatedAt": "2026-12-01T10:16:10+08:00",
    "candidates": [
      {
        "requestId": "REQ-20261202-0001",
        "carrierId": "U-b2c3d4e5",
        "score": 0.8700,
        "detour": { "meters": 1200 },
        "timeWindowFit": 0.9200
      },
      {
        "requestId": "REQ-20261202-0001",
        "carrierId": "U-c3d4e5f6",
        "score": 0.7400,
        "detour": { "meters": 3100 },
        "timeWindowFit": 0.8100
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

### 3.5 形态二：无合格候选 `200`（同一形态的 `request`/`order` 与上例逐字相同，只列 `matchResult`）

```json
{
  "matchResult": {
    "type": "NO_ELIGIBLE_CANDIDATE",
    "evaluatedAt": "2026-12-01T15:31:05+08:00",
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

### 3.6 形态三：路线服务失败 `200`（同上，只列变化部分）

```json
{
  "matchResult": {
    "type": "ROUTE_SERVICE_FAILED",
    "reason": "TIMEOUT",
    "retryable": true,
    "failedAt": "2026-12-01T15:31:05+08:00",
    "attemptCount": 2
  },
  "routeStatus": {
    "result": "FAILED",
    "reason": "TIMEOUT",
    "retryable": true
  }
}
```

### 3.7 无权 / 不存在 `404`

```json
{
  "status": 404,
  "code": "REQUEST_NOT_FOUND",
  "message": "This delivery request no longer exists.",
  "traceId": "req-8f3e9a2c"
}
```

---

## 4. 验证清单

- [ ] 自己发的单出现在 `available` 里 → **失败**（服务端过滤漏了）
- [ ] 已被接走（`carrier_user_id` 非空）的单不在 `available` 里
- [ ] 非 `PENDING` 的单不在 `available` 里
- [ ] `pageSize=50` → 返回 20 条，`pageSize` 字段回 20，不报错
- [ ] `page=2&pageSize=20` 返回的确实是第 21–40 条，且与第一页无重叠
- [ ] 造两条 `created_at` 相同的单 → 翻页两次，不重不漏
- [ ] `total` 等于过滤后的条数（不是全表）
- [ ] 无单时 → `200` + `items: []` + `total: 0`
- [ ] 详情：本人（sender）能看；承运方（carrier）能看
- [ ] 详情：第三者 → **404 `REQUEST_NOT_FOUND`**，不是 403、不是 200
- [ ] 详情：不存在的 id → 与越权**同一个** 404 code 与文案
- [ ] 详情：`matchResult.type` 三值都覆盖到，且形态二/三都是 `200`
- [ ] 形态二没有 `retryable` 字段
- [ ] 形态三没有 `distance` 字段（不是 `distance: {meters: 0}`，是没有这个键）
- [ ] 候选按 score 降序；两条同分时按 `carrierId` 升序
- [ ] 列表接口与详情接口对同一条单的 `request` / `order` 字段逐字一致
- [ ] 500 响应里没有堆栈、类名、SQL

---

## 5. 已知限制

| 没做 | 为什么 | 什么时候 |
|---|---|---|
| 按距离/类型/时间窗筛选可接任务 | 契约只有 `page` / `pageSize` 两个参数 | 待产品定义 |
| 搜索 | 同上，没有 `q` 参数 | 不做 |
| 列表返回距离 | 列表项不含 `distance`；距离在详情 `routeStatus` | 不做 |
| 详情返回状态历史 | 契约没有 `history` 字段；历史只落库 | 待 M-13 扩展 |
| 已取消/已完成的单在详情可见 | 只要关系成立就能看；状态不限制可见性 | 不做 |

**两处口径差异（已确认，以待同步）：**

1. **详情越权 404 而非 403**：见 §1.5。`BACKEND-SPEC.md` §7.6 的失败响应写了
   `403 FORBIDDEN`，附录 A 也把它归到 `GET /delivery-requests/{id}`。
   本期以本文为准（不泄露存在性），SPEC 需按 §1.5 的结论改；
   `docs/backend/08-admin.md` §1.5 也已按「订单详情用 404」写了，两处一致。
2. **详情形态三是 `200` 不是 `503`**：`docs/api/BACKEND-SPEC-DELIVERY.md` §5.3 的表格
   把「路线服务失败」写成 `503`，与 `BACKEND-SPEC.md` §7.6 的 `200` 冲突。
   本期按 §7.6：详情返回 `200` + `matchResult.type = ROUTE_SERVICE_FAILED`；
   只有 `available` 才用 `503 ROUTE_SERVICE_UNAVAILABLE`。
   客户端 mock 也是这个分法（`detail_200_route_failed.json` / `available_503_route_failed.json`）。
