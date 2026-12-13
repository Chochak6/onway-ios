# M-12 统一结果表达

> 所有接口共用。**这是前后端对齐的关键文档，码值必须逐字一致。**

后端返回的 `code` 是稳定标识符，前端靠它判断分支，**不靠 `message` 文案**。
文案改了不影响逻辑，码改了就会断。

---

## 1. 错误响应结构

任何非 2xx 响应都是这个形状：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "Please check the highlighted fields.",
  "fieldErrors": [
    { "field": "email", "message": "Enter a valid email address." }
  ]
}
```

409 冲突多带一个 `currentState`：

```json
{
  "status": 409,
  "code": "ORDER_ALREADY_ACCEPTED",
  "message": "Another carrier has already accepted this request.",
  "currentState": "ACCEPTED"
}
```

| 字段 | 必填 | 说明 |
|---|---|---|
| `status` | 是 | HTTP 状态码，**必须与响应行一致** |
| `code` | 是 | 稳定错误码（见 §2），**机器判断只认这个** |
| `message` | 是 | 给用户看的安全文案 |
| `fieldErrors` | 否（仅 400） | 每项含 `field` + `message`，**没有 code** |
| `currentState` | 否（仅 409） | 订单当前真实状态：`PENDING` / `ACCEPTED` / `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` / `CANCELLED` 六个值之一 |

> **本信封以 `BACKEND-SPEC.md` §5.7 为准，字段集是穷举的，没有 `traceId`。**
> SPEC §5.7 原文「所有 4xx / 5xx 响应体都是这一种结构，无例外」，字段表只列上面五个。
> §5.8.1 更进一步要求 500 响应体**逐字节等于**三字段样例，多一个字段就过不了那个快照测试。
> 排查用的 trace id 属于**服务端日志**（§5.8.1 第 4 条），不进响应体。
>
> **`currentState` 是必须的，不是可选装饰**：客户端拿不到它，只能退化成整页重拉；
> 有了它才能做 §5.8 要求的「刷新为最新状态」这个局部动作。

**为什么 409 必须带 `currentState`**：冲突的本质是「你以为的状态不是现在的状态」。
只说「已被别人接走」而不说「现在是 `ACCEPTED`」，客户端只能猜。

### 绝对不允许出现的字段

`stackTrace`、`exception`、`className`、`sql`、`serverPath`、内部主机名、
数据库连接串、文件路径。

**500 响应尤其要注意**：前端拿到 500 只会显示「服务异常，请稍后重试」，
返回堆栈既没用又危险。

---

## 2. 顶层错误码（`code`）

**这 16 个就是全部**，与 `BACKEND-SPEC.md` 附录 A「错误码全表」逐字一致。
清单外的码值一律不认 —— 收到就往 §4 的畸形响应兜底走，不要自己猜分支。

### 客户端错误（4xx）

| HTTP | code | 触发条件 | 所属接口 | 前端表现 |
|---|---|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段缺失、格式非法、越界、枚举值不在允许集合 | 全部带请求体的接口 | 逐字段行内错误 |
| 401 | `UNAUTHENTICATED` | 无 token、token 无效、token 过期、用户不存在 | 全部受保护接口 | **清会话**（清 token）回登录页、不弹二次确认；重复 401 只跳转一次 |
| 401 | `INVALID_CREDENTIALS` | 邮箱不存在或密码错误（合并返回，不区分） | `/auth/login` | 表单顶部错误，不清 token |
| 403 | `CANNOT_ACCEPT_OWN_REQUEST` | 试图接受自己发布的请求 | `.../accept` | 提示「不能接自己的单」；**不重试、不改本地状态、与 409 文案不同** |
| 403 | `NOT_ASSIGNED_CARRIER` | 非该订单被指派的承运方 | `PATCH /orders/{id}/status` | 提示无权，留在原页；**不重试、不清会话、不改本地状态** |
| 403 | `NOT_ORDER_SENDER` | 非该订单的寄件方（含承运方试图取消） | `POST /orders/{id}/cancel` | 提示无权，留在原页；**不重试、不清会话、不改本地状态** |
| 403 | `ADMIN_ONLY` | 非管理员访问管理接口 | `/admin/**` | 提示无权，留在原页；**不重试、不清会话** |
| 403 | `FORBIDDEN` | 与该资源无关系（**本期无接口返回它**，见下） | — | 提示无权，留在原页；**不重试、不清会话**（防御性处理，见 §2.1） |
| 404 | `REQUEST_NOT_FOUND` | 请求不存在**或无权查看** | detail / accept | 显示「该内容已不存在」+ **回列表**入口；不重试 |
| 404 | `ORDER_NOT_FOUND` | 订单不存在**或无权查看** | status / cancel | 显示「该内容已不存在」+ **回列表**入口；不重试 |
| 409 | `EMAIL_ALREADY_REGISTERED` | 邮箱已存在（含唯一键冲突） | `/auth/register` | 邮箱字段行内错误 |
| 409 | `ORDER_ALREADY_ACCEPTED` | 订单已被他人接受 | `.../accept` | 提示「已被接单」留在当前页 + **先重拉再算按钮**（自动刷新失败则手动刷新入口） |
| 409 | `ILLEGAL_STATUS_TRANSITION` | 非法状态流转（终态、跳步、回退、同状态） | `PATCH /orders/{id}/status` | 用 `currentState` **先重拉再算按钮**，显示最新状态（不重发原请求）；自动刷新失败→手动刷新入口 |
| 409 | `CANCELLATION_NOT_ALLOWED` | 当前状态不允许取消（`PICKED_UP` 及之后） | `POST /orders/{id}/cancel` | 提示「已取件/已送达，无法取消」+ 用 `currentState` **先重拉再算按钮**（不重发） |

> **`FORBIDDEN` 保留但本期没有接口会返回它。**
> 原来 `GET /delivery-requests/{id}` 越权返回 403，现在统一改成 404（理由见 §2.1）。
> 码值是稳定契约，删了以后要再加回来就违规，所以留在表里、标「本期无接口使用」。
> **客户端仍然要能处理它** —— 别因为「现在不会出现」就把它从 switch 里删掉。

### 服务端错误（5xx）

| HTTP | code | 触发条件 | 前端表现 |
|---|---|---|---|
| 500 | `INTERNAL_ERROR` | 未预期异常 | 列表区域内可重试块；**不清空已加载内容/已填表单**；响应不含堆栈/SQL/类名 |
| 503 | `ROUTE_SERVICE_UNAVAILABLE` | 路线服务不可用 | 错误态 +「重试」按钮（与空结果 200 严格区分）；不清空已有列表 |

### 2.0 逐码客户端动作映射（M-12 对齐，逐码可核对）

上表「前端表现」是简写；本节是逐码终核口径，与产品 `M-12-统一结果表达.md` §5.1/§5.4/§6.3/§8 对齐。**动作只认 `code`，不认 `message` 文案**；重试与否只由 §3 的 `isRetryable` 推导，任何接口不得自改。

| HTTP | code | 客户端动作（终核） | 保留 / 清理规则 | 可重试 |
|---|---|---|---|---|
| 400 | `VALIDATION_FAILED` | 按 `fieldErrors[].field` 点号路径**贴字段**行内提示；表单级错误放表单顶/底，不遮挡输入；改完重提 | **已填内容全保留**（逐字段）；不刷新状态 | 是（改完重提） |
| 401 | `UNAUTHENTICATED` | **清会话**（清 token）并直接跳登录页，**不弹二次确认**；连续多个 401 只执行一次跳转 | 不保留需鉴权页面的本地态 | 否 |
| 401 | `INVALID_CREDENTIALS` | 表单顶部提示「邮箱或密码错误」 | **不清 token**，已填邮箱保留、密码不回显；不区分邮箱不存在/密码错 | 登录页内可再试（不算接口重试） |
| 403 | `CANNOT_ACCEPT_OWN_REQUEST` | 提示「不能接自己的单」，留在当前页 | **不重试、不改本地状态**；文案与 409 不同 | 否 |
| 403 | `NOT_ASSIGNED_CARRIER` | 提示无权，留在原页 | **不重试、不清会话、不改本地状态** | 否 |
| 403 | `NOT_ORDER_SENDER` | 提示无权，留在原页（承运方试图取消同此） | **不重试、不清会话、不改本地状态**；不得为承运方自造退出入口 | 否 |
| 403 | `ADMIN_ONLY` | 提示无权，留在原页 | **不重试、不清会话** | 否 |
| 403 | `FORBIDDEN` | 本期无接口返回；防御性按 403 处理（提示无权、不清会话） | 不重试 | 否 |
| 404 | `REQUEST_NOT_FOUND` | 显示「该内容已不存在」+ **回列表**入口 | 不重试；不区分「不存在/无权」（§2.1） | 否 |
| 404 | `ORDER_NOT_FOUND` | 显示「该内容已不存在」+ **回列表**入口 | 不重试；不区分「不存在/无权」 | 否 |
| 409 | `EMAIL_ALREADY_REGISTERED` | 邮箱字段行内错误 | **已填内容保留**；不自动重提 | 改邮箱后可再提交 |
| 409 | `ORDER_ALREADY_ACCEPTED` | 留在当前页提示「已被接单」；用 `currentState` **先重拉再算按钮**（自动刷新；失败→手动刷新入口） | 不重发原请求；按钮以最新状态重算（通常禁用） | 刷新后按新状态 |
| 409 | `ILLEGAL_STATUS_TRANSITION` | 用 `currentState` **先重拉再算按钮** | 不重发原请求；改完目标状态以最新状态为准 | 刷新后按新状态 |
| 409 | `CANCELLATION_NOT_ALLOWED` | 提示「已取件/已送达，无法取消」+ 用 `currentState` **先重拉再算按钮** | 不重发取消请求 | 刷新后按新状态 |
| 500 | `INTERNAL_ERROR` | 列表区域内放**可重试块**（表单类放表单区）；通用文案「服务异常，请稍后重试」 | **不清空已有列表条数、不清已填表单**；丢弃堆栈/SQL/类名等内部字段 | 是 |
| 503 | `ROUTE_SERVICE_UNAVAILABLE` | 错误态 +「重试」按钮；**不得画成空态**（有候选计算失败 ≠ 无候选） | 不清空已有列表 | 是 |
| — | `NETWORK`（网络失败/超时，非 HTTP 码） | 「网络连接失败」+ 重试；写操作超时标记「处理中」，**不提前改本地状态** | 已加载内容不清空 | 是 |
| — | 畸形响应（无 `code`/非 JSON/2xx 解不开） | 按 §4：无码/非 JSON 按 500；2xx 解不开抛 `createdButUnreadable` 不骗重试 | 不出现空白页；注册 201 畸形按「已创建，请直接登录」 | 见 §4 |

> 409 的动作顺序固定为 **先重拉（用 `currentState` 定位差异并拉最新状态）再算按钮**，顺序反了就会拿旧状态算出可点按钮、再撞一次 409。自动刷新失败时落到「状态已变化，请手动刷新」+ 手动入口（M-12 §8 第 9 条），不要停在旧状态假装成功。

### 2.1 越权为什么是 404 而不是 403

**403 等于确认「这个记录存在，只是你不能看」。** 拿到 403 就知道猜中了一个真实 ID，
可以继续枚举、统计、推断业务量。404 把「不存在」与「无权」压成同一个响应，拿不到额外信息。

代价是排障时分不清「ID 写错」和「没权限」—— 用服务端日志的 trace id 区分，**不要把区别暴露在响应里**。

> **注意范围**：这条只适用于「**查看**一个与己无关的资源」。
> `CANNOT_ACCEPT_OWN_REQUEST` / `NOT_ASSIGNED_CARRIER` / `NOT_ORDER_SENDER` 仍然是 403 ——
> 它们描述的是「**你与这单的关系不对**」，发生在写操作上，不是「这条记录存不存在」的问题。

### `fieldErrors` 没有 code —— 客户端怎么知道是哪种错

**契约只给 `field` 和 `message`，不给 code。**

```json
{ "field": "expectedPickupWindow.start", "message": "Pickup window cannot start in the past." }
```

客户端要做两件事：
1. 用 `field`（点号路径）把错误挂到对应输入框下面
2. 从 `message` **反推** `FieldErrorCode`，再渲染成本地化文案

反推表在 `AuthRepositoryLive.swift` 的 `fieldError(fromWire:)` 里。
反推不出时落到 `.invalidFormat` 兜底 —— 位置仍然对，只是文案变「输入无效」。

**所以后端改 `message` 文案会让反推失效。** 文案要保持稳定，
且每个 `code` 对应的 `message` 用词固定。

## 3. `isRetryable` 推导表（写死，不由接口自定义）

前端根据 `category` 推导「要不要给用户重试按钮」，**不逐接口配置**：

| HTTP | category | isRetryable | shouldClearSession | shouldRefresh |
|---|---|---|---|---|
| 400 | `VALIDATION` | true | false | false |
| 401 | `UNAUTHENTICATED` | **false** | **true** | false |
| 403 | `FORBIDDEN` | false | false | false |
| 404 | `NOT_FOUND` | false | false | false |
| 409 | `CONFLICT` | true | false | **true** |
| 429 | `RATE_LIMITED` | true | false | false |
| 500 | `SERVER` | true | false | false |
| 503 | `SERVER` | true | false | false |
| 网络失败 | `NETWORK` | true | false | false |

> **429 这一行是防御性的，不是本 API 的契约。**
> `BACKEND-SPEC.md` 附录 A 里没有 429，也没有任何接口声明限流错误码。
> 429 只可能来自网关/反向代理层（LIMIT 计数在 Redis，见 SPEC §3「缓存」）。
> 保留这一行是为了**客户端在网关限流时不要当成未知错误**；但不要为它引入 `RATE_LIMITED` 这个码值 —— 本 API 不返回它。

**为什么 401 不可重试**：token 已经无效，重试一百次还是 401。
正确做法是清 token 让用户重新登录。

**为什么 409 要 refresh**：冲突说明本地数据过期了（比如订单已经被别人接走），
刷新才能看到最新状态。

> **503 的归类**：`ROUTE_SERVICE_UNAVAILABLE` 是本 API 的真实错误码（§2），客户端 category 归 `SERVER`（`isRetryable = true`、`shouldClearSession = false`、`shouldRefresh = false`）——给重试入口，但不自动整页刷新、不清会话。它与「空结果 200」严格区分：前者是算不出距离/候选，后者是算完了没有合格候选。

> **403 与 404 三列完全相同** —— 这也是「越权从 403 改 404」不需要改客户端任何分支的原因：
> 两者都是「不重试、不清会话、不刷新」。改的只是语义与人看到的状态码，客户端行为不变。

---

## 4. 响应结构的容错（后端可能不完美时客户端怎么办）

| 情况 | 客户端处理 |
|---|---|
| 列表请求 500 / 网络失败 | 列表区域内错误块 + 重试；**已加载条数不减**（AC-M12-13） |
| 写操作超时（`NETWORK`） | 标记「处理中」，**不提前把本地状态改成目标态**；结果以重拉为准（AC-M12-12） |
| 409 后自动刷新失败 | 「状态已变化，请手动刷新」+ 手动刷新入口，不停留在旧状态 |
| 有 `code` 但无 `message` | 用 `category` 的默认文案 |
| **无 `code`**（畸形响应） | 按 500 处理，用通用文案，**不出现空白页** |
| `status` 与响应行不一致 | 以**响应行**为准 |
| 响应体不是 JSON | 按 `SERVER`(500) 处理 |
| 2xx 但响应体解不开 | 抛 `createdButUnreadable`，**不骗用户重试** |

最后一条值得解释：注册接口返回 201 但 body 畸形时，**账号其实已经创建了**。
如果客户端报「注册失败」让用户重试，用户会撞 409 然后困惑「我不是没成功吗」。
所以这种情况要单独处理成「已创建，请直接登录」。

---

## 5. 空态与错误态的区分

**这两件事不能混。**

| 情况 | 200 + 空数组 | 错误 |
|---|---|---|
| 含义 | 请求成功，就是没有数据 | 请求失败，不知道有没有数据 |
| 界面 | 空态（`No orders yet`） | 错误态（`Something went wrong` + Retry） |

**后端职责**：查询成功但没结果时返回 `200 + { items: [], ... }`，**不要返回 404**。

**为什么**：「这个用户还没有订单」和「这个用户不存在」是两件事。
返回 404 会让前端显示错误态，用户以为出故障了。

---

## 6. 验证清单

- [ ] 所有 4xx/5xx 都是一个结构（`status` / `code` / `message`）
- [ ] 401 的 code 是 `UNAUTHENTICATED`，不是 `UNAUTHORIZED`
- [ ] 401 有两种：`UNAUTHENTICATED`（token 问题）和 `INVALID_CREDENTIALS`（密码错）
- [ ] 邮箱不存在登录时返回 `INVALID_CREDENTIALS`（不是 `USER_NOT_FOUND`）
- [ ] 500 响应里没有堆栈、类名、SQL
- [ ] `fieldErrors` 元素只有 `field` 与 `message`，**没有 `code`**
- [ ] `fieldErrors[].field` 用点号路径，与请求体路径逐字一致（`pickup.latitude` 不是 `pickupLat`）
- [ ] 查别人的订单返回 404 `ORDER_NOT_FOUND`（不是 403 `FORBIDDEN`）
- [ ] 查别人的取件请求返回 404 `REQUEST_NOT_FOUND`（不是 403 `FORBIDDEN`）
- [ ] 409 必带 `currentState`，值是六个状态之一
- [ ] 空列表返回 200 + `items: []`（不是 404）
- [ ] 出现的 code 都在 §2 那 16 个里面（多一个就是自造码）
