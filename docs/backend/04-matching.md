# 04 · 匹配规则与候选字段

> **依据**：产品 M-08（智能匹配与建议价）、客户端 `OnwayDomain/MatchResult.swift`、审计 `T1051` §3②/③、客户端需求 `T1052` §B8/B9/G2。
> **本文件负责**：匹配何时算、`matchResult` 子对象、候选与展示字段、`GET /carriers/{id}` 候选人详情、排序阈值、四态语义。
> **本文件不负责**：`GET /delivery-requests/{id}` 的完整请求/响应（归 `02-sender-requests.md`，本文件只定义其中 `matchResult` 子对象）。

## 接口清单

| # | 方法 | 路径 | 说明 | 成功 | 受控失败 |
|---|---|---|---|---|---|
| 1 | GET | `/carriers/{id}` | 候选人详情（匹配列表点卡进入） | 200 | 401, 404 |

**本清单之外的路径不存在**：不设独立 `/match` 接口 —— 匹配结果只作为 `GET /delivery-requests/{id}` 的 `matchResult` 返回；也没有 `POST /matches`、`GET /matches/{id}`。

## 匹配何时计算

| 时机 | 行为 |
|---|---|
| 创建寄件请求成功后 | 服务端异步计算一次，结果写 `matching_records`。**不改变订单状态、不写 `carrier_id`** |
| 调用 `GET /delivery-requests/{id}` | 读取已算好的结果；超过缓存有效期（建议 60 秒）则重算一次 |
| 承运方新发布路线 | 不主动重算（避免「没人发单时也去算」）。下次读取时按需重算 |
| 承运方接单成功 | 该单从其他候选列表移除（`hasCandidates` 随之变化） |

匹配**只写匹配记录**，绝不写订单归属。写归属只有接单接口。

## `matchResult` 子对象（在 `GET /delivery-requests/{id}` 响应内）

### 形状一：有候选

```json
{
  "type": "CANDIDATES",
  "evaluatedAt": "2026-12-01T02:16:10Z",
  "candidateLimit": 20,
  "candidates": [
    {
      "requestId": "REQ-20261202-0001",
      "carrierId": "U-b2c3d4e5",
      "displayName": "Ahmad Faizal",
      "vehicleModel": "Cold Van 4.2m",
      "plateNumber": "WQK 8184",
      "vehicleCategory": "VAN",
      "score": 0.8700,
      "matchPercent": 87,
      "detour": { "meters": 1200 },
      "timeWindowFit": 0.9200,
      "price": { "cents": 18900, "currencyCode": "MYR" },
      "etaMinutes": 18
    }
  ]
}
```

### 形状二：无合格候选（正常业务结果）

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

### 形状三：路线服务失败（可重试）

```json
{
  "type": "ROUTE_SERVICE_FAILED",
  "reason": "TIMEOUT",
  "retryable": true,
  "failedAt": "2026-12-01T07:31:05Z",
  "attemptCount": 2
}
```

### 形状四：输入非法

wire 上是 **400** + `fieldErrors`（如 `pickup.latitude` 越界），响应里**不出现** `matchResult.type`。客户端据 `code = VALIDATION_FAILED` 走表单错误分支。

### 字段表

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `type` | string | 否 | `CANDIDATES` / `NO_ELIGIBLE_CANDIDATE` / `ROUTE_SERVICE_FAILED` |
| `evaluatedAt` | string | 是 | 计算时刻，形状一、二有 |
| `candidateLimit` | integer | 是 | 仅形状一，默认 20 |
| `candidates` | array | 是 | 仅形状一 |
| `candidates[].requestId` | string | 否 | 被匹配的请求 |
| `candidates[].carrierId` | string | 否 | 承运方用户 ID |
| `candidates[].displayName` | string | 否 | 姓名，直接上屏（**新增**） |
| `candidates[].vehicleModel` | string | 否 | 具体型号（**新增**） |
| `candidates[].plateNumber` | string | 否 | 车牌，线下认车（**新增**） |
| `candidates[].vehicleCategory` | string | 否 | 10 值之一（**新增**，见 10 字典 §4） |
| `candidates[].score` | number | 否 | 0.0–1.0，4 位小数，**排序与阈值用它** |
| `candidates[].matchPercent` | integer | 否 | 0–100，服务端算好（**新增**）。`round(score×100)` |
| `candidates[].detour` | object | 是 | `{meters}`，> 0 |
| `candidates[].timeWindowFit` | number | 是 | 0.0–1.0，时间兼容度 |
| `candidates[].price` | Money | 是 | 该候选的报价（**新增**；不是建议价） |
| `candidates[].etaMinutes` | integer | 是 | 到取件点分钟数（**新增**） |
| `evaluatedCandidateCount` | integer | 是 | 仅形状二 |
| `rejectedByHardFilter` | object | 是 | 仅形状二；键为闭集，值为条数，可为 0 |
| `reason` | string | 是 | 仅形状三：`TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED`。客户端 `FailureReason` 只认前三值，`QUOTA_EXCEEDED` 会走默认分支；客户端内部值 `network` **wire 不出现**。详见 `10-data-dictionary.md` §11 |
| `retryable` | boolean | 是 | 仅形状三，恒 `true` |
| `failedAt` | string | 是 | 仅形状三 |
| `attemptCount` | integer | 是 | 仅形状三 |

**候选里没有 `phone`**：接单前不给对方电话（Q6）。候选只有脱敏展示信息。

### 不下发打分分量（Q5 定稿）

只回 `score`（总分）+ `detour` + `timeWindowFit`。**不返回** `breakdown`（`routeSimilarity` / `capacityMatch` / `timeCompatibility` / `detourPenalty`）。

理由：分量是调参用的内部数据；下发后客户端会自己加权，与服务端算法漂移。客户端 `MatchScoreBreakdown`（`MatchResult.swift:525-532`）需随之删除展开区。

## 匹配算法（硬过滤 + 加权）

**硬过滤（任一命中即淘汰，不参与打分）**

| # | 条件 | 淘汰键 |
|---|---|---|
| 1 | 包裹长/重/体积任一超过车辆上限 | `INSUFFICIENT_CAPACITY` |
| 2 | 需冷链但车辆不支持，或违反车辆限制标签 | `GOODS_RESTRICTION` |
| 3 | 承运方时段与取件时间窗无交集 | `TIME_WINDOW_UNSATISFIABLE` |
| 4 | 承运方 = 寄件方本人 | —（资格排除，不计数） |

**加权打分（只对通过硬过滤者）**

```
score = 0.40 × routeSimilarity + 0.30 × capacityMatch + 0.30 × timeCompatibility − detourPenalty
```

- 各分量先归一化到 0–1；总分钳制到 `[0, 1]`。
- 权重 `0.40/0.30/0.30`、最低分阈值（建议 `0.60`）、`candidateLimit`（20）**都是服务端配置**，客户端不得硬编码（门禁 G-04）。
- 低于阈值不进列表；阈值调高只减少条数，不报错。

**排序**：`score` 严格降序；同分按 `carrierId` 升序（稳定）。客户端不得重排。

## GET /carriers/{id} — 候选人详情

**鉴权**：必须登录。**成功**：`200`。

### 请求

| 字段 | 类型 | 必填 | 说明 | 校验 |
|---|---|---|---|---|
| `id` | string | 是 | 路径参数，承运方 `carrierId` | 必须存在 |

无请求体。

### 响应

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `carrierId` | string | 否 | 承运方 ID |
| `displayName` | string | 否 | 姓名 |
| `avatarUrl` | string | 是 | 头像地址（无头像时省略或 null） |
| `rating` | number | 否 | 平均评分 0.0–5.0，1 位小数 |
| `completedOrders` | integer | 否 | 已完成订单数（`DELIVERED` 计数） |
| `onTimeRate` | number | 否 | 准时率 0.0–1.0 |
| `vehicleModel` | string | 否 | 具体型号 |
| `vehicleCategory` | string | 否 | 10 值之一 |
| `plateNumber` | string | 否 | 车牌 |
| `capacityKg` | integer | 否 | 最大载重 kg（由车型带出） |
| `acceptedRestrictions` | string[] | 否 | 可承接类型（`restrictionTags` 的反向表达），空数组 = 不限制 |
| `tags` | string[] | 否 | 展示标签（如 `Top rated`、`Cold chain`） |
| `reviews` | array | 是 | 最近评价 `[{rating, comment, at}]`，无则 `[]` |

```json
{
  "carrierId": "U-b2c3d4e5",
  "displayName": "Ahmad Faizal",
  "avatarUrl": null,
  "rating": 4.8,
  "completedOrders": 132,
  "onTimeRate": 0.96,
  "vehicleModel": "Cold Van 4.2m",
  "vehicleCategory": "VAN",
  "plateNumber": "WQK 8184",
  "capacityKg": 2000,
  "acceptedRestrictions": [],
  "tags": ["Top rated"],
  "reviews": []
}
```

**没有电话字段**：候选人详情也不给电话（接单后才给，Q6）。

### 业务规则

1. 鉴权：无 token → 401 `UNAUTHENTICATED`。
2. 取承运方：不存在 → 404 `CARRIER_NOT_FOUND`。
3. 只读：不返回任何可写字段；不改变匹配或订单状态。

### 错误分支

| HTTP | code | 触发条件 | 处理建议 |
|---|---|---|---|
| 401 | `UNAUTHENTICATED` | 无/无效 token | 清会话回登录 |
| 404 | `CARRIER_NOT_FOUND` | 承运方不存在 | 回匹配列表刷新 |
| 500 | `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 重试 |

## 空态与失败语义

| 情形 | 响应 | 客户端 |
|---|---|---|
| 无合格候选 | 200 形状二 | 中性空态 + 三个操作（放宽条件 / 稍后再试 / 取消请求）。**不用错误样式** |
| 路线服务失败 | 200 形状三 | 「路线计算失败」+ Retry。**文案与图标必须与空态不同** |
| 输入非法 | 400 | 表单字段错误 |

**不得把形状二和形状三合并成空数组**：用户会看到「没有顺路的人」，而实际是系统挂了。

## 性能与缓存

- 匹配结果可缓存在 Redis，**只作加速层**：缓存丢失必须能回源 MySQL 重算，不得成为唯一数据源。
- 缓存键：`match:{requestId}:{algorithmVersion}`；TTL 建议 60 秒。
- 权重或算法变更时递增 `algorithmVersion`，旧键自然失效。

## 依赖

- `02-sender-requests.md`：`GET /delivery-requests/{id}` 的完整响应里包含本文件的 `matchResult`；本文件只定义该子对象
- `10-data-dictionary.md`：车型、`MatchResult` 四态、限制枚举
- `03-carrier-routes.md`：候选来源是已发布路线
- `05-accept.md`：接单成功后候选失效
- 上游约定：[后端总览](README.md)
