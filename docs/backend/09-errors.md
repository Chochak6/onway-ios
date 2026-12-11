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
    { "field": "email", "code": "INVALID_FORMAT", "message": "Enter a valid email address." }
  ],
  "traceId": "req-8f3e9a2c"
}
```

| 字段 | 必填 | 说明 |
|---|---|---|
| `status` | 是 | HTTP 状态码，**必须与响应行一致** |
| `code` | 是 | 稳定错误码（见 §2） |
| `message` | 是 | 给用户看的安全文案 |
| `fieldErrors` | 否 | 仅 400；每项含 `field` + `code` + 可选 `message` |
| `traceId` | 否 | 排查用，前端不展示 |

### 绝对不允许出现的字段

`stackTrace`、`exception`、`className`、`sql`、`serverPath`、内部主机名、
数据库连接串、文件路径。

**500 响应尤其要注意**：前端拿到 500 只会显示「服务异常，请稍后重试」，
返回堆栈既没用又危险。

---

## 2. 顶层错误码（`code`）

### 客户端错误（4xx）

| HTTP | code | 触发条件 | 前端表现 |
|---|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段不合法 | 逐字段行内错误 |
| 401 | `UNAUTHENTICATED` | 没 token / token 无效 / 过期 | **清 token，回登录页** |
| 401 | `INVALID_CREDENTIALS` | 登录时邮箱或密码错 | 表单顶部错误，不清 token |
| 403 | `FORBIDDEN` | 有 token 但无权做这件事 | 提示无权，不跳转 |
| 404 | `NOT_FOUND` | 资源不存在，**或无权查看** | 显示「找不到」 |
| 409 | `EMAIL_ALREADY_EXISTS` | 注册时邮箱已占用 | 邮箱字段行内错误 |
| 409 | `ORDER_NOT_EDITABLE` | 改一个已接单的订单 | 提示「订单已开始，无法修改」 |
| 409 | `ORDER_NOT_CANCELLABLE` | 取消一个已取件的订单 | 提示不可取消 |
| 409 | `ILLEGAL_STATUS_TRANSITION` | 状态跳变（如 ACCEPTED → DELIVERED） | 提示操作不合法 |
| 429 | `RATE_LIMITED` | 请求太频繁 | 提示稍后再试 |

### 服务端错误（5xx）

| HTTP | code | 触发条件 | 前端表现 |
|---|---|---|---|
| 500 | `INTERNAL_ERROR` | 未预期异常 | 「服务异常，请稍后重试」 |
| 503 | `SERVICE_UNAVAILABLE` | 依赖不可用（数据库挂了） | 「服务暂时不可用」 |

### 业务校验码（400 专用）

这些是**字段级**错误，出现在 `fieldErrors[].code` 里：

| `code` | 含义 | 客户端枚举 |
|---|---|---|
| `REQUIRED` | 必填项为空 | `FieldErrorCode.required` |
| `INVALID_FORMAT` | 格式不对（邮箱、时间、坐标） | `.invalidFormat` |
| `TOO_SHORT` | 字符数少于下限 | `.tooShort` |
| `TOO_LONG` | 字符数超过上限 | `.tooLong` |
| `TOO_LONG_BYTES` | UTF-8 字节数超上限（密码 72 字节） | `.tooLongBytes` |
| `MISMATCH` | 两次输入不一致 | `.mismatch` |
| `ALREADY_REGISTERED` | 邮箱已占用（409 的字段投影） | `.alreadyRegistered` |

**⚠️ 这张表必须与客户端 `FieldErrorCode` 一一对应。**

客户端代码在 `Sources/OnwayDomain/MatchResult.swift` 的 `FieldErrorCode`。
后端加了新码，客户端要同步加，否则那条错误会被静默丢掉（客户端认不出 code 就不显示）。

---

## 3. `isRetryable` 推导表（写死，不由接口自定义）

前端根据 `category` 推导「要不要给用户重试按钮」，**不逐接口配置**：

| HTTP | category | isRetryable | shouldClearSession | shouldRefresh |
|---|---|---|---|---|
| 400 | `VALIDATION` | true | false | false |
| 401 | `UNAUTHENTICATED` | **false** | **true** | false |
| 403 | `FORBIDDEN` | false | false | false |
| 404 | `NOT_FOUND` | false | false | false |
| 409 | `CONFLICT` | true | false | **true** |
| 429 | `CONFLICT` | true | false | false |
| 500 | `SERVER` | true | false | false |
| 503 | `SERVER` | true | false | false |
| 网络失败 | `NETWORK` | true | false | false |

**为什么 401 不可重试**：token 已经无效，重试一百次还是 401。
正确做法是清 token 让用户重新登录。

**为什么 409 要 refresh**：冲突说明本地数据过期了（比如订单已经被别人接走），
刷新才能看到最新状态。

---

## 4. 响应结构的容错（后端可能不完美时客户端怎么办）

| 情况 | 客户端处理 |
|---|---|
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
- [ ] 400 带 `fieldErrors`，每项有 `field` 和 `code`
- [ ] `fieldErrors[].field` 与请求字段名**逐字一致**
- [ ] 查别人订单返回 404 `NOT_FOUND`（不是 403）
- [ ] 空列表返回 200 + `items: []`（不是 404）
- [ ] `fieldErrors[].code` 的取值在 §2 的表里，没有自造值
