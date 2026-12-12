# 发布承运路线

承运人告诉系统「我什么时间、开什么车、从哪到哪、能带多少」，这条记录进匹配池后被寄件请求命中。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | /routes | 创建一条承运能力记录，状态置为 ACTIVE |

**时间格式**：本文所有时间一律 ISO 8601 **UTC，带 `Z`**（`BACKEND-SPEC.md` §5.3）。**禁止返回本地时区偏移**（如 `+08:00`）或 Unix 时间戳数字——偏移写法与 `Z` 都能被客户端解析成同一时刻，但语义只有一个是对的：出现偏移就分不清服务端存的是本地时间还是 UTC。

## 创建承运路线

### 请求

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `origin` | object | 是 | 出发地 | 见「坐标对象」 |
| `destination` | object | 是 | 目的地 | 见「坐标对象」；经纬度不得与 `origin` 完全相同 |
| `departureTime` | string | 是 | 出发时刻 | ISO 8601 UTC（如 `2026-12-12T07:30:00Z`）；**不得早于当前时刻** |
| `arrivalWindow` | object | 是 | 预计到达的时间窗 | 见下两行 |
| `arrivalWindow.start` | string | 是 | 最早到达 | ISO 8601 UTC；`>= departureTime` |
| `arrivalWindow.end` | string | 是 | 最晚到达 | ISO 8601 UTC；**严格大于** `arrivalWindow.start` |
| `transportMode` | string | 是 | 运输方式 | 枚举 `car` / `motorcycle` / `van` / `bicycle` / `walking`；大小写敏感 |
| `capacityLiters` | integer | 是 | 可用容积 | 单位**升**；1 ≤ x ≤ 5000 |
| `restrictions` | string[] | 否 | 不接受的处理项 | 元素来自 §3.4 枚举；默认 `[]` 表示什么都接 |

**坐标对象**（`origin` / `destination` 共用）：

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `latitude` | number | 是 | 纬度 | −90 ~ 90，WGS84 十进制度 |
| `longitude` | number | 是 | 经度 | −180 ~ 180 |
| `label` | string | 是 | 地点名 | 1–200 字符 |

请求体**绝不含**任何用户 ID 字段。归属由 JWT 派生。

### 响应

| 字段 | 类型 | 说明 |
|---|---|---|
| `routeId` | string | 承运能力唯一标识，形如 `R-7f3e9a2c` |
| `carrierUserId` | string | 承运方用户 ID，从 JWT 派生 |
| `status` | string | 恒为 `ACTIVE` |
| `createdAt` | string | 服务端时间，ISO 8601 UTC（如 `2026-12-12T02:30:00Z`） |

### 业务规则

按下列顺序判定，任一不通过即返回对应错误码，不再往下判：

1. **鉴权**：无有效 JWT → `401 UNAUTHENTICATED`。
2. **归属派生**：`carrierUserId` 从 JWT 的 `sub` 取。客户端若传了任何用户 ID 字段，**静默忽略**，不报错。
3. **必填校验**：缺任一必填字段 → `400 VALIDATION_FAILED`，`fieldErrors` 指明字段名。
4. **枚举校验**：`transportMode` 不在五个值内 → `400`。
   **不接受未定义值，也不默认成某个值** —— 默认成 `car` 会让「面包车」被当成轿车进匹配池。
5. **时间校验**：
   - `departureTime < now` → `400`，指向 `departureTime`。
   - `arrivalWindow.start < departureTime` → `400`，指向 `arrivalWindow.start`。
   - `arrivalWindow.end <= arrivalWindow.start` → `400`，指向 `arrivalWindow.end`。
     **相等也拒** —— 零长度的到达窗在匹配时无法判断「能不能赶上」。
6. **容量校验**：`capacityLiters` 不在 1–5000 → `400`。
7. **坐标校验**：`origin` 与 `destination` 经纬度完全相同 → `400`。
   取送同点没有意义，前端虽已拦，接口不能靠前端。
8. **写入**：生成 `routeId`，`status = ACTIVE`，落库。
9. **不做匹配**：本接口**不触发**任何匹配计算。匹配发生在寄件请求创建时（另一侧）。
   在这里算会导致「没人发请求时也去算一遍」，白烧 CPU。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `VALIDATION_FAILED` | 任一字段不合法 | 按 `fieldErrors[].field` 逐字段行内显示 |
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清本地 token，回登录页 |
| `INTERNAL_ERROR` | 服务端异常 | 提示「服务异常，请稍后重试」，可重试 |

## 依赖

- `01-auth.md`：本接口需有效 JWT；`carrierUserId` 从 token 派生
- 上游约定：[后端总览](README.md)
- 权威定义：`docs/api/BACKEND-SPEC.md` §7.4（冲突时以它为准）

---

## 附：本功能未覆盖的部分

正规模板不含此节，但以下缺口必须让实现方知道，否则会去猜：

| 没做 | 原因 |
|---|---|
| 修改已发布路线 | 权威定义只有创建。修改会变更匹配池，需单独设计 |
| 关闭路线 | 契约没有对应接口 |
| 路线查询接口 | 没有 `GET /routes/{id}`；承运人首页的路线是固定数据 |
| 服务区域型路线 | PRD M-06 要求 `ROUTE` / `SERVICE_AREA` 二选一，但权威 §7.4 只定义了点对点。**按权威实现，不要自己加 `publishType`** —— 加了前端也发不出来，因为协议里没有 |
