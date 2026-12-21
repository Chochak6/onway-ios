# 01 · 认证与会话（Auth / Session）

> 负责：注册、登录、token 语义与登出。
> 本文件是 `POST /auth/register`、`POST /auth/login` 的唯一权威定义，会话相关的横切口径也在这里。

**权威关系**：本目录（`docs/backend/`）为当前唯一权威；`docs/api/BACKEND-SPEC.md` 是 v1 历史归档，仅供对照。
**通用约定**（时间 / 金额 / 分页 / 错误信封 / 静默忽略）见 `README.md` 与 `00-conventions.md`，本文不重复。

---

## 职责边界

| 本文件负责 | 不负责（见别处） |
|---|---|
| `POST /auth/register`、`POST /auth/login` | 用户资料读写 → `09-profile-settings.md` |
| token 的形态、生命周期、携带方式 | 订单 / 寄件业务 → `02-sender-requests.md`、`06-orders.md` |
| 401 的语义与客户端处理 | 错误码全集 → `00-conventions.md` |
| 密码策略与哈希 | 权限矩阵（谁是谁）→ `04-matching.md`、`05-accept.md`、`11-admin.md` |

**关键边界**：认证只回答「你是谁」，不回答「你能对这条记录做什么」。后者是鉴权（authorization），由各业务接口文档负责（例如 `GET /delivery-requests/{id}` 的越权返回 404 而非 403）。

---

## 接口清单

| # | 方法 | 路径 | 说明 | 成功 | 需 token |
|---|---|---|---|---|---|
| 1 | POST | `/auth/register` | 注册新用户 | 201 | 否 |
| 2 | POST | `/auth/login` | 登录换取 access token | 200 | 否 |
| — | GET/PATCH | `/users/me` | **资料读写定义在 `09-profile-settings.md`**，本文件不重复 | 200 | 是 |

**除这两个接口外，全部接口都需要** `Authorization: Bearer <accessToken>`。

**没有的接口**（刻意不做，实现方不要自行添加）：

| 不存在的接口 | 为什么 |
|---|---|
| `POST /auth/logout` | 无服务端会话状态可清。客户端删本地 token 即可（Q：卡面「登出无后端接口」）。客户端确认框是本地 UI。 |
| `POST /auth/refresh` | 本期不发 refresh token（见「会话与 token」）。 |
| `POST /auth/forgot-password` / `reset-password` | 本期不做；密码只能由管理员在后台重置。 |
| `DELETE /users/me`（注销账号） | 本期不做。 |

---

## POST /auth/register — 注册

创建用户。**不返回 token**：注册成功后客户端回到登录页（或自动跳到登录），必须再调 `/auth/login` 拿 token。

### 请求

`Content-Type: application/json`

| 字段 | 类型 | 必填 | 范围 / 枚举 | 默认 | 校验 / 说明 |
|---|---|---|---|---|---|
| `displayName` | string | 是 | 1–80 字符（trim 后） | — | trim 后非空；超过 80 → 400。`field` = `displayName` |
| `email` | string | 是 | ≤254 字符 | — | 必须含 `@` 与域名点号；服务端 **trim + 转小写**后存储与判重。`field` = `email` |
| `password` | string | 是 | 8–64 字符，且 UTF-8 ≤72 字节 | — | 至少含一个字母、一个数字；72 字节上限是 BCrypt 的硬限制（超了必须 400，不能静默截断）。`field` = `password` |

**客户端不发的字段**（`ConfirmPassword` 确认密码只在前端比对，不进请求体）。

**服务端忽略的字段**：客户端若传 `userId` / `isAdmin` / `rating` / `createdAt` 等，**静默忽略**，不报错，也绝不落库（见下文「安全」）。

```json
{
  "displayName": "Meng",
  "email": "meng@example.com",
  "password": "Passw0rd123"
}
```

### 响应

**201 Created**

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `userId` | string | 否 | 形如 `U-a1b2c3d4`（不透明，客户端只透传） |
| `displayName` | string | 否 | 回显入库值（已 trim） |
| `email` | string | 否 | 回显**归一化后**的邮箱（trim + 小写） |
| `isAdmin` | boolean | 否 | 只读回显；客户端不解码、不使用 |

```json
{
  "userId": "U-a1b2c3d4",
  "displayName": "Meng",
  "email": "meng@example.com",
  "isAdmin": false
}
```

> **为什么没有 `token`**：注册不等于登录。若注册返回 token，客户端就得处理「token 已给但用户还没确认邮箱」这类分叉；本期干脆不给，一律走登录。

### 业务规则

按下表顺序判定，**任一不通过即返回，不再往下判**：

| # | 判定 | 不通过时 |
|---|---|---|
| 1 | `Content-Type` 是 JSON、body 可解析 | `400 VALIDATION_FAILED` |
| 2 | 三个必填字段都存在且非空 | `400 VALIDATION_FAILED` + `fieldErrors` |
| 3 | `displayName` trim 后 1–80 | `400 VALIDATION_FAILED`，`field=displayName` |
| 4 | `email` 格式合法、≤254 | `400 VALIDATION_FAILED`，`field=email` |
| 5 | `password` 8–64 字符、≤72 字节、含字母数字 | `400 VALIDATION_FAILED`，`field=password` |
| 6 | 归一化后的 `email` 未被占用 | `409 EMAIL_ALREADY_REGISTERED` |
| 7 | 用 BCrypt 哈希密码（cost ≥ 10），写用户行 | `500 INTERNAL_ERROR` |
| 8 | 返回 201，**不带 token** | — |

**顺序很重要**：格式校验（3–5）**先于**判重（6）。否则攻击者能用「409 还是 400」区分「这个邮箱存在但密码格式不对」与「邮箱不存在」，等于免费获得账号枚举能力。

**并发注册同一邮箱**：靠 `users.email` 的 **UNIQUE 约束**兜底，不能只用「先 select 再 insert」——两个请求同时通过第 6 步时，只有数据库唯一索引能挡住。捕获唯一键冲突 → 同样返回 `409 EMAIL_ALREADY_REGISTERED`（不要漏成 500）。

### 错误码

| 状态 | `code` | 触发 | `fieldErrors` |
|---|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段缺失 / 格式非法 / 超长 | 有，元素 `{field, message}` |
| 409 | `EMAIL_ALREADY_REGISTERED` | 邮箱（归一化后）已存在 | 无 |
| 500 | `INTERNAL_ERROR` | 未预期异常 | 无 |

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "Please check the highlighted fields.",
  "fieldErrors": [
    { "field": "email", "message": "Enter a valid email address." },
    { "field": "password", "message": "Password must be 8-64 characters and contain a letter and a digit." }
  ],
  "traceId": "req-8f3e9a2c"
}
```

> `fieldErrors` 元素**只有 `field` 与 `message`，没有 `code`**。客户端按 `message` 反推字段错误码（`WireErrorTranslator`），所以**文案必须稳定**，不要随手改。

---

## POST /auth/login — 登录

### 请求

| 字段 | 类型 | 必填 | 范围 / 枚举 | 默认 | 校验 / 说明 |
|---|---|---|---|---|---|
| `email` | string | 是 | ≤254 | — | trim + 小写后比对 |
| `password` | string | 是 | 1–64 字符 | — | 只判非空；**不在此处套注册时的复杂度规则**（旧账号可能不合新规） |

```json
{ "email": "meng@example.com", "password": "Passw0rd123" }
```

### 响应

**200 OK**

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `userId` | string | 否 | `U-xxxxxxxx` |
| `displayName` | string | 否 | |
| `token` | string | 否 | access token（JWT），客户端存 `AuthTokenStore` |
| `isAdmin` | boolean | 否 | 只读回显；客户端不解码不使用 |

```json
{
  "userId": "U-a1b2c3d4",
  "displayName": "Meng",
  "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9....",
  "isAdmin": false
}
```

> 字段名是 **`token`**（不是 `accessToken`）—— 与客户端 `LoginResponseBody` 的 Codable key 逐字一致。响应头不额外下发 token。

### 业务规则

| # | 判定 | 不通过时 |
|---|---|---|
| 1 | body 可解析、两字段非空 | `400 VALIDATION_FAILED` |
| 2 | 按归一化邮箱查用户 | `401 INVALID_CREDENTIALS` |
| 3 | BCrypt 比对密码 | `401 INVALID_CREDENTIALS` |
| 4 | 签发 JWT（见下），返回 200 | `500 INTERNAL_ERROR` |

**防枚举（硬要求）**：

- 第 2、3 步**必须返回完全相同的响应**：同一个 `401`、同一个 `code`、**同一个 `message`**、同一组响应头。
- 「邮箱不存在」时**也要跑一次 BCrypt 比对**（对一个固定的 dummy hash），否则「不存在」比「密码错」快一个数量级，攻击者用响应时间就能判断邮箱是否存在。
- **不得**返回 `USER_NOT_FOUND`、`WRONG_PASSWORD` 之类的细分码。

| 状态 | `code` | 触发 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段缺失 / 空 |
| 401 | `INVALID_CREDENTIALS` | 邮箱不存在**或**密码错（两者不可区分） |
| 429 | `RATE_LIMITED` | 可选：同一 IP/邮箱短时间多次失败（若不做，不要返回这个码） |
| 500 | `INTERNAL_ERROR` | 未预期异常 |

> **客户端当前行为差异（待办，不是后端问题）**：客户端把所有 401 统一映射成 `.unauthenticated`
> （`AppError.shouldForceLogout == true`），所以**登录失败也会被当成会话失效、清掉本地会话**。
> 期望行为是「表单顶部提示、不清 token」（见上表）。
> **后端仍必须用不同的 `code` 区分**：登录失败 = `INVALID_CREDENTIALS`，token 失效 = `UNAUTHENTICATED`
> —— 这是客户端将来能分开处理的唯一依据，不要为了迁就现状把两者合并。
> **客户端待办**：登录接口的 401 按 `INVALID_CREDENTIALS` 走表单提示，不清会话。

---

## 会话与 token

### token 形态

| 项 | 口径 |
|---|---|
| 类型 | JWT，`HS256` |
| 头部 | `Authorization: Bearer <accessToken>`（除注册/登录外全部接口） |
| claims | `sub`（userId）、`iat`、`exp`、`jti`（可选但建议，便于日志追溯） |
| **不放**的 claim | 邮箱、姓名、`isAdmin`、评分等**任何会变的资料**——资料从数据库读，不从 token 读（否则改了昵称旧 token 还带老值） |
| 有效期 | 默认 24 小时（可配置）。过期即无效，**无 refresh** |
| 签名密钥 | 环境变量注入，不得进仓库 |

### 校验顺序（每个受保护接口都走这 5 步）

| # | 检查 | 失败返回 |
|---|---|---|
| 1 | `Authorization` 头存在且形如 `Bearer <token>` | `401 UNAUTHENTICATED` |
| 2 | 验签与算法（拒绝 `alg: none`，只接受 `HS256`） | `401 UNAUTHENTICATED` |
| 3 | `exp` 未过期 | `401 UNAUTHENTICATED` |
| 4 | 按 `sub` 查用户存在 | `401 UNAUTHENTICATED` |
| 5 | 进入业务鉴权（各接口自己的 404 / 403 规则） | 见各文档 |

**前 4 步一律 401**，绝不区分「token 过期」与「用户被删」——区分会泄露用户是否存在。

### 401 / 403 / 404 的分界

| 情况 | 状态码 | 客户端行为 |
|---|---|---|
| 无 token / 无效 / 过期 / 用户不存在 | **401** | 清本地会话，回登录页 |
| **查看**与己无关的记录 | **404** | 显示「找不到」（刻意不区分「不存在」与「无权」，避免 ID 枚举） |
| 对记录做**写操作**但关系不对 | **403** | 留在原页提示无权，**不清会话** |
| 非管理员访问 admin 接口 | **403** `ADMIN_ONLY` | 提示无权 |

**403 绝不可写成 401**：401 会把用户踢下线，而 403 只是「你没这个权限」，用户仍是正常登录状态。

### 登出

**没有后端接口。** 客户端清掉本地 token 即完成（`InMemoryAuthTokenStore` / Keychain）。
服务端**不做 token 黑名单**（本期）：JWT 无状态，主动吊销需要额外的黑名单存储与查询，本期不引入。代价是「token 在过期前仍然有效」——已知并接受（有效期 24 小时）。

### 密码存储

- 只存哈希：**BCrypt**（cost ≥ 10）或 Argon2id，绝不明文、绝不可逆。
- **任何响应都不返回** `password` / `passwordHash` / `token` 之外的敏感字段。
- 日志里不得出现密码、token 原文（token 只打 `redacted`）。

---

## 调用时序

### 注册 → 登录 → 后续请求

```
客户端                                     服务端
  │ POST /auth/register                      │
  │  {displayName,email,password}            │
  ├────────────────────────────────────────►│ 校验 → 查重 → BCrypt → INSERT
  │                                         │
  │  201 {userId,displayName,email,isAdmin}  │  (无 token)
  │◄────────────────────────────────────────┤
  │                                         │
  │ POST /auth/login                        │
  │  {email,password}                       │
  ├────────────────────────────────────────►│ 查用户 → BCrypt 比对 → 签发 JWT
  │                                         │
  │  200 {userId,displayName,token,isAdmin}  │
  │◄────────────────────────────────────────┤
  │  (token 存 AuthTokenStore)               │
  │                                         │
  │ GET /orders/mine                        │
  │  Authorization: Bearer <token>          │
  ├────────────────────────────────────────►│ 5 步校验 → 业务
  │  200 {items,...}                        │
  │◄────────────────────────────────────────┤
```

### token 过期

```
  │ GET /orders/mine  (过期 token)          │
  ├────────────────────────────────────────►│ exp 已过
  │  401 UNAUTHENTICATED                    │
  │◄────────────────────────────────────────┤
  │ 客户端：清 token → 回登录页             │
```

---

## 错误分支与返回码

| 场景 | 状态 | `code` | 客户端 |
|---|---|---|---|
| 注册：字段缺失/格式错 | 400 | `VALIDATION_FAILED` | 逐字段红字 |
| 注册：邮箱已存在 | 409 | `EMAIL_ALREADY_REGISTERED` | 「该邮箱已注册」+ 给登录入口 |
| 注册：并发同邮箱 | 409 | `EMAIL_ALREADY_REGISTERED` | 同上（唯一索引兜底） |
| 登录：字段空 | 400 | `VALIDATION_FAILED` | 提示 |
| 登录：邮箱不存在 | 401 | `INVALID_CREDENTIALS` | 统一「邮箱或密码错误」 |
| 登录：密码错 | 401 | `INVALID_CREDENTIALS` | 同上，**文案与耗时都相同** |
| 任意受保护接口：无/坏/过期 token | 401 | `UNAUTHENTICATED` | 清会话回登录 |
| 服务端异常 | 500 | `INTERNAL_ERROR` | 通用提示 + 重试 |

---

## 安全要点（实现方必读）

1. **身份只从 token 派生**：请求体里的 `userId` / `senderId` / `carrierId` / `role` / `isAdmin` 一律**忽略**（静默，不报错）。
2. **不泄露账号存在性**：注册用 409 是必须的（用户需要知道换邮箱），但登录必须合并成 401；且「不存在」也要跑 dummy BCrypt。
3. **密码不进日志、不进响应、不进 token。**
4. **限流建议**：登录按 IP + 邮箱计数（如 10 次/分钟），注册按 IP。若实现限流，返回 `429 RATE_LIMITED`。
5. **HTTPS 才能发 Bearer token**：本地 `http://localhost` 例外。

---

## 依赖

| 依赖 | 用途 |
|---|---|
| `README.md` / `00-conventions.md` | 错误信封、时间、金额、分页等通用约定 |
| `09-profile-settings.md` | 登录后读资料 `GET /users/me` |
| `10-data-dictionary.md` | 用户相关枚举（角色等） |
| `12-testing.md` | 认证域的验收用例清单 |

---

## 示例汇总

### 注册成功

```json
{ "userId": "U-a1b2c3d4", "displayName": "Meng", "email": "meng@example.com", "isAdmin": false }
```

### 注册 409

```json
{ "status": 409, "code": "EMAIL_ALREADY_REGISTERED", "message": "This email is already registered.", "traceId": "req-1a2b3c4d" }
```

### 登录成功

```json
{ "userId": "U-a1b2c3d4", "displayName": "Meng", "token": "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJVLWExYjJjM2Q0In0.signature", "isAdmin": false }
```

### 登录失败（邮箱不存在与密码错共用）

```json
{ "status": 401, "code": "INVALID_CREDENTIALS", "message": "Incorrect email or password.", "traceId": "req-2b3c4d5e" }
```

### token 无效

```json
{ "status": 401, "code": "UNAUTHENTICATED", "message": "Authentication required.", "traceId": "req-3c4d5e6f" }
```
