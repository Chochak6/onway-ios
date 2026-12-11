# 01 · 注册与登录

一句话：本文件定义注册与登录两个匿名接口的字段、校验、错误码与 JWT 签发，以及所有受保护接口共用的认证中间件。

> **唯一依据**：[BACKEND-SPEC.md](../api/BACKEND-SPEC.md) 的 §7.1（注册）、§7.2（登录）、§4.1（JWT 规范）、§4.2（校验流程）、§4.3（401 与 403 分界）、§5.7（统一错误信封）、§5.9（字段通用校验）。
> **本文与 SPEC 冲突时，以 SPEC 为准**，并回报本目录维护者。

---

## 0. 覆盖什么

### 0.1 接口清单

| # | 方法 | 路径 | 鉴权 | 成功 | 受控失败 |
|---|---|---|---|---|---|
| 1 | POST | `/auth/register` | 匿名 | 201 | 400, 409 |
| 2 | POST | `/auth/login` | 匿名 | 200 | 400, 401 |

两个接口都可能返回 500（未预期异常），见 §3.8。

### 0.2 本文负责

- 注册：字段校验、邮箱归一化、密码哈希、唯一性冲突。
- 登录：字段校验、凭证比对、防邮箱枚举、JWT 签发。
- 认证中间件：所有受保护接口共用的 token 解析与 401 判定。
- 这两个接口用到的错误码、响应字段集、JWT Claim 结构。

### 0.3 本文不负责

| 不做的事 | 依据 |
|---|---|
| 不定义 `/users/me`、`/logout`、`/auth/refresh`、找回密码、改密、第三方登录 | SPEC §7.0 末尾：**本清单之外的路径不存在** |
| 不定义限流、邮箱验证 | SPEC 未定义（见 §5 已知限制） |
| 不定义 403 的具体错误码 | 属各业务接口；本文只写 401 与 403 的分界 |
| 注册接口**不签发 token** | SPEC §7.1 成功响应只有 `userId` / `displayName` / `email` / `isAdmin`；token 仅在登录时签发（§4.1） |

---

## 1. 功能实现说明

### 1.1 邮箱归一化（必做，且全链路只用一个函数）

**规则**：`normalizeEmail(raw) = raw.trim().toLowerCase()`。校验格式、查库、写库三处**必须调用同一个函数**，不允许某处漏做。

顺序：先归一化，再校验格式，再查库/写库。响应里回显的 `email` 是归一化后的值。

**为什么必须做**（这不是风格问题，是数据正确性问题）：

1. **不归一化会出现两个账号。** `Siti@Example.com` 与 `siti@example.com` 在字符串上不相等，唯一索引 `uk_users_email` 就拦不住，同一个人能注册两次。之后他自己分不清该用哪个账号登录，两个账号的数据（订单、承运记录）也不互通。
2. **不归一化会导致「注册成功却登不进去」。** 注册时按原样存大写、登录时按规则转小写查库，查不到 → 401，用户会以为密码错了。
3. **不归一化会让防枚举失效。** 登录按小写查，而库里可能同时存在大写行，查不到的那一支会被当成「邮箱不存在」，暴露了「这个邮箱没注册过」的错误结论。

数据库层：`email VARCHAR(254) NOT NULL` + `UNIQUE KEY uk_users_email (email)`，存小写归一化后的值（SPEC §3.1）。唯一索引是邮箱唯一性的**最终保证**，应用层的「先查再插」不能替代它。

### 1.2 注册：按顺序判定

```
1. 取请求体 displayName / email / password 三个字段。
   请求 DTO 里不存在 isAdmin；客户端传了也丢弃（新用户恒 is_admin = 0）。
2. email ← normalizeEmail(email)
3. 逐字段校验（SPEC §7.1 + §5.9），任一不通过 → 400 VALIDATION_FAILED
     · displayName：trim 后长度 1–80，且不得为纯空白
     · email：长度 ≤ 254，匹配 ^[^@\s]+@[^@\s]+\.[^@\s]+$
     · password：长度 8–64，且至少 1 个字母与 1 个数字
   fieldErrors 一次返回全部出错字段，不只报第一个。
4. password_hash ← BCrypt(password, cost ≥ 10)
5. INSERT INTO users (display_name, email, password_hash, is_admin)
        VALUES (?, ?, ?, 0)
6. 捕获唯一键冲突（uk_users_email）→ 409 EMAIL_ALREADY_REGISTERED
7. 成功 → 201，响应体只有 userId / displayName / email / isAdmin
```

**并发要求**：两个请求同时注册同一邮箱时，一个 201、另一个必须捕获唯一键冲突返回 409，**不得返回 500**（SPEC §7.1 原文要求）。不要用「先 SELECT 判断存在再 INSERT」作为唯一手段——那一段有竞态窗口，唯一索引才是兜底。

**响应体绝不含**：`password`、`password_hash`、`token`、任何内部字段。这条要按字段集逐一断言（见 §4）。

### 1.3 登录：按顺序判定

```
1. email ← normalizeEmail(email)
2. 字段缺失或为空 → 400 VALIDATION_FAILED
     · email 非空
     · password 非空
3. 按归一化后的 email 查 users（account = SELECT * FROM users WHERE email = ?）
4. 无论查到与否，都执行一次 BCrypt 比对：
     · 查到     → BCrypt.verify(password, account.password_hash)
     · 查不到   → BCrypt.verify(password, FIXED_DUMMY_HASH)
   FIXED_DUMMY_HASH 是进程启动时生成一次的合法 BCrypt 哈希，cost 与真实哈希一致。
5. 比对失败（含邮箱不存在）→ 401 INVALID_CREDENTIALS，响应体与状态码完全相同
6. 成功 → 签发 JWT（全系统唯一签发点）→ 200，响应 userId / displayName / token
```

密码在两端处理必须一致：注册时哈希什么、登录时就比什么。**不得在登录侧额外 trim 或做大小写转换**，否则用户能注册却登不进去。

### 1.4 防邮箱枚举（强制）

邮箱不存在与密码错误必须返回**完全相同**的 401：同一个 `status`、同一个 `code`、同一份 `message`、同一个字段集（没有 `fieldErrors`）。文案必须是合并说法（如「邮箱或密码错误」），不得出现 `USER_NOT_FOUND` / `WRONG_PASSWORD` / 「该邮箱未注册」这类区分。

**为什么**：两种错误只要可区分，攻击者就能用任意邮箱列表做分类——返回 A 的说明没注册，返回 B 的说明注册过。这泄露的不是密码，而是**「哪些人的邮箱在本平台有账号」这一用户数据**，可直接用于定向钓鱼与撞库。所以这不是「猜密码」问题，是数据泄露问题。

**时序要求**：邮箱不存在时也要走一次 BCrypt（对固定假哈希），使两条路径的耗时可比，避免用响应时间差反推用户是否存在。SPEC 的措辞是「时间可比」，不是「绝对恒定」——见 §5 已知限制。

### 1.5 密码存储

| 项 | 要求 |
|---|---|
| 长度 | 8–64 字符 |
| 组成 | 至少 1 个字母 + 1 个数字（SPEC §7.1） |
| 哈希 | BCrypt，cost ≥ 10 |
| 列 | `users.password_hash VARCHAR(72)`（BCrypt 固定 60 字符，留余量） |
| 禁止 | 明文、MD5、SHA1、自研哈希、任何位置回传哈希 |

### 1.6 JWT 签发（仅登录成功时）

| 项 | 要求 |
|---|---|
| 算法 | HS256（对称）；**禁止**接受 `alg: none`，必须显式校验算法 |
| 密钥 | 从环境变量读取（如 `JWT_SECRET`），**不得硬编码**，长度 ≥ 32 字节 |
| 有效期 | 24 小时：`exp = iat + 86400` |
| 签发时机 | **仅在登录成功时**；注册不签发 |

Claim 结构：

```json
{
  "sub": "1",
  "iat": 1796083200,
  "exp": 1796169600,
  "jti": "9f2c1e7a-4b3d-4c8e-9a10-5b6c7d8e9f01"
}
```

| Claim | 必填 | 说明 |
|---|---|---|
| `sub` | 是 | 用户 ID，十进制字符串。**唯一的身份来源** |
| `iat` | 是 | 签发时间戳 |
| `exp` | 是 | 过期时间戳 |
| `jti` | 是 | 令牌唯一 ID，用于可选的黑名单 |

**JWT 里不得放**：密码、密码哈希、邮箱、显示名、是否管理员。

**为什么不放邮箱和昵称**：token 是客户端手里的一份 24 小时快照。用户改了资料之后，token 里的邮箱/昵称就是旧值——拿它做展示会显示过期信息，拿它做判断（比如「是不是同一个人」）会得出错误结论。需要这些信息时按 `sub` 查库，库里永远是最新的。

**为什么不放 `is_admin`**：角色一旦变更，旧 token 仍然带着旧权限直到过期，等于把一份过期授权随身带着。是否管理员必须每次从 `users.is_admin` 现查（SPEC §4.4 也把 `is_admin` 列入「必须由服务端派生、绝不接受客户端提供」的字段）。

### 1.7 认证中间件（所有受保护接口共用）

```
1. 读取 Authorization 头
2. 校验格式：必须是 "Bearer <token>"
3. 校验签名与算法（显式断言 alg == HS256）
4. 校验 exp
5. 按 sub 查用户；查不到即失败
6. 通过 → 把 userId（= sub）挂到请求上下文
```

**5 种失败情况，全部 401 `UNAUTHENTICATED`**：

| # | 失败情况 | 状态 | code |
|---|---|---|---|
| 1 | 没有 `Authorization` 头 | 401 | `UNAUTHENTICATED` |
| 2 | 有头但格式不是 `Bearer <token>`（缺前缀 / 空 token / 多段） | 401 | `UNAUTHENTICATED` |
| 3 | 签名不对，或算法不是 HS256（含 `alg: none`） | 401 | `UNAUTHENTICATED` |
| 4 | `exp` 已过期 | 401 | `UNAUTHENTICATED` |
| 5 | 签名有效但 `sub` 对应用户不存在（已被删除） | 401 | `UNAUTHENTICATED` |

**401 与 403 的分界**（SPEC §4.3，实现方最容易混淆）：

| 情况 | 状态 | code | 客户端行为 |
|---|---|---|---|
| 没有 token / token 无效 / token 过期 / 用户不存在 | **401** | `UNAUTHENTICATED` | 清本地会话，回登录页 |
| 有有效 token，但用户与目标资源无关 | **403** | 各接口具体码 | **留在原页**，提示无权，**不清会话** |

**403 绝不可返回成 401。** 401 会让客户端把用户踢下线，而 403 只是「你没这条资源的权限」，用户仍是正常登录状态。

### 1.8 统一错误信封

所有 4xx / 5xx 响应体统一为 SPEC §5.7 的结构，无例外：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "One or more fields are invalid.",
  "fieldErrors": [
    { "field": "email", "message": "Email format is invalid." }
  ]
}
```

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `status` | integer | 是 | 与 HTTP 状态码完全一致 |
| `code` | string | 是 | 稳定错误码，机器判断只认这个 |
| `message` | string | 是 | 面向用户的安全文案；不得含堆栈、类名、SQL、路径 |
| `fieldErrors` | array | 否（仅 400） | 逐字段错误；只有一个错误时也是数组 |

`field` 用点号路径指向具体字段，数组元素用方括号（如 `specialHandling[0]`）。

---

## 2. 字段说明

### 2.1 `POST /auth/register` — 请求与响应字段

**请求**：

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `displayName` | string | 是 | 显示名 | 去首尾空白后长度 1–80；不得为纯空白 |
| `email` | string | 是 | 登录邮箱 | 长度 ≤ 254；匹配 `^[^@\s]+@[^@\s]+\.[^@\s]+$`；**校验、查库、写库前统一 trim + 转小写** |
| `password` | string | 是 | 明文密码（仅传输，不落库） | 长度 8–64；至少 1 个字母与 1 个数字 |

请求体里**不存在** `isAdmin`；客户端若提交则忽略，新用户一律 `is_admin = 0`（SPEC §7.1）。

**成功响应 `201`**：

| 字段 | 类型 | 说明 |
|---|---|---|
| `userId` | string | 新用户 ID（JSON 里是字符串，避免大整数精度问题） |
| `displayName` | string | 显示名，原样回显 |
| `email` | string | **归一化后**的邮箱 |
| `isAdmin` | boolean | 只读回显，恒为 `false` |

响应体**绝不含** `password`、`password_hash`、`token`。注册成功不返回 token，客户端需再调登录接口。

### 2.2 注册错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `400` `VALIDATION_FAILED` | 任一字段缺失、为空或格式不符 | 逐字段提示，保留用户已填内容；`fieldErrors` 指向具体字段 |
| `409` `EMAIL_ALREADY_REGISTERED` | 归一化后邮箱已存在（含并发唯一键冲突） | 提示「该邮箱已注册，请直接登录」；`fieldErrors` 指向 `email` |
| `500` `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 可重试 |

> **错误码逐字校对过**：SPEC §7.1 写的是 `EMAIL_ALREADY_REGISTERED`，**不是** `EMAIL_ALREADY_EXISTS`。同目录旧文档 `api-01-auth.md` 里的 `EMAIL_ALREADY_EXISTS` 是错的，不要照抄。

### 2.3 `POST /auth/login` — 请求与响应字段

**请求**：

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `email` | string | 是 | 登录邮箱 | 非空；trim + 转小写后查库 |
| `password` | string | 是 | 密码 | 非空；原样参与 BCrypt 比对 |

**成功响应 `200`**：

| 字段 | 类型 | 说明 |
|---|---|---|
| `userId` | string | 用户 ID |
| `displayName` | string | 显示名 |
| `token` | string | JWT，结构见 §2.4 与 SPEC §4.1 |

**注意**：登录响应**不含** `email`、`isAdmin`、`expiresAt`。需要资料时按 `sub` 查库；token 过期时间从 JWT 的 `exp` 解出，不额外下发字段。

### 2.4 登录错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `400` `VALIDATION_FAILED` | `email` 或 `password` 缺失/为空 | 逐字段提示；`fieldErrors` 指向对应字段 |
| `401` `INVALID_CREDENTIALS` | 邮箱不存在**或**密码错误 | 提示「邮箱或密码错误」；**两种原因不可区分** |
| `500` `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 可重试 |

### 2.5 JWT 字段

| Claim | 类型 | 必填 | 说明 |
|---|---|---|---|
| `sub` | string | 是 | 用户 ID，十进制字符串，唯一身份来源 |
| `iat` | number | 是 | 签发时间戳（秒） |
| `exp` | number | 是 | 过期时间戳（秒），`exp = iat + 86400` |
| `jti` | string | 是 | 令牌唯一 ID（UUID），可用于可选黑名单 |

### 2.6 数据库字段与 JSON 字段映射

| 数据库列（`users`） | JSON 字段 | 说明 |
|---|---|---|
| `user_id` | `userId` | BIGINT → JSON 字符串 |
| `display_name` | `displayName` | |
| `email` | `email` | 存小写归一化值 |
| `password_hash` | — | **不出现在任何 JSON** |
| `is_admin` | `isAdmin` | 只读；注册响应恒 `false` |
| `created_at` / `updated_at` | — | 这两个接口不返回 |

JSON 层一律 camelCase，数据库列一律 snake_case，映射在 DTO 层完成（SPEC §5.1）。

### 2.7 认证中间件的 401 响应

| 字段 | 值 |
|---|---|
| `status` | `401` |
| `code` | `UNAUTHENTICATED` |
| `message` | 面向用户的安全文案；SPEC 未锁定具体文案，示例 `Your session has expired. Please sign in again.` |

以下都不得出现：`fieldErrors`、具体失败原因（「签名错误」「已过期」「用户不存在」）。

---

## 3. 完整示例

### 3.1 注册成功 `201`

请求：`POST` `/auth/register`，`Content-Type: application/json`

```json
{
  "displayName": "Siti Aminah",
  "email": "  Siti.Aminah@Example.COM  ",
  "password": "Str0ngPassphrase"
}
```

响应：

```json
{
  "userId": "1",
  "displayName": "Siti Aminah",
  "email": "siti.aminah@example.com",
  "isAdmin": false
}
```

注意 `email` 已被归一化（去空白 + 转小写），`displayName` 原样回显。

### 3.2 注册字段非法 `400`

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "One or more fields are invalid.",
  "fieldErrors": [
    { "field": "email", "message": "Email format is invalid." },
    { "field": "password", "message": "Password must be at least 8 characters." }
  ]
}
```

### 3.3 邮箱已注册 `409`

```json
{
  "status": 409,
  "code": "EMAIL_ALREADY_REGISTERED",
  "message": "This email is already registered. Try signing in instead.",
  "fieldErrors": [
    { "field": "email", "message": "Email already in use." }
  ]
}
```

并发注册同一邮箱时，后到者返回的也是这一份响应，不是 500。

### 3.4 登录成功 `200`

请求：`POST` `/auth/login`，`Content-Type: application/json`

```json
{ "email": "siti.aminah@example.com", "password": "Str0ngPassphrase" }
```

响应：

```json
{
  "userId": "1",
  "displayName": "Siti Aminah",
  "token": "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.signature"
}
```

### 3.5 登录字段为空 `400`

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "One or more fields are invalid.",
  "fieldErrors": [
    { "field": "email", "message": "Email must not be empty." },
    { "field": "password", "message": "Password must not be empty." }
  ]
}
```

### 3.6 登录凭证错误 `401`（两种原因必须完全一致）

请求 A（邮箱不存在）：

```json
{ "email": "nobody@example.com", "password": "Whatever123" }
```

请求 B（邮箱存在、密码错误）：

```json
{ "email": "siti.aminah@example.com", "password": "WrongPass123" }
```

两次响应**逐字节相同**：

```json
{
  "status": 401,
  "code": "INVALID_CREDENTIALS",
  "message": "Email or password is incorrect."
}
```

### 3.7 认证失败 `401`

```json
{
  "status": 401,
  "code": "UNAUTHENTICATED",
  "message": "Your session has expired. Please sign in again."
}
```

无论缺头、格式错、签名错、过期、用户已删，响应体都是这一份。

### 3.8 未预期异常 `500`

```json
{
  "status": 500,
  "code": "INTERNAL_ERROR",
  "message": "Something went wrong. Please retry."
}
```

`message` 是固定文案，不得拼接异常信息；完整异常只进服务端日志（含 traceId）。

---

## 4. 验证清单

每条都要能跑出可核对的结果，不能只写「测过了」。

**注册**

- [ ] 用 `"  Siti.Aminah@Example.COM  "` 注册，响应 `email` 严格等于 `siti.aminah@example.com`；`SELECT email FROM users` 也是小写
- [ ] 用 `siti.aminah@example.com` 能登录成功（大小写不影响）
- [ ] 同一邮箱换大小写再注册 → 409，`code` 严格等于 `EMAIL_ALREADY_REGISTERED`（不是 `_EXISTS`）
- [ ] 两个并发请求注册同一邮箱 → 一个 201、一个 409，**没有 500**
- [ ] 密码 7 字符 → 400，`fieldErrors[].field == "password"`；65 字符 → 400
- [ ] 纯字母（无数字）密码 → 400；纯数字（无字母）密码 → 400
- [ ] `displayName` 为 `"   "` → 400；81 字符 → 400；80 字符 → 201
- [ ] `SELECT password_hash FROM users` 以 `$2a$`/`$2b$` 开头，cost ≥ 10，且 ≠ 请求里的明文
- [ ] 注册响应字段集严格等于 `{userId, displayName, email, isAdmin}`；不含 `token`、`password`、`password_hash`
- [ ] 请求体里塞 `"isAdmin": true` → 落库 `is_admin = 0`，响应 `isAdmin = false`

**登录**

- [ ] 邮箱不存在 + 任意密码 → 401 `INVALID_CREDENTIALS`
- [ ] 邮箱存在 + 错密码 → 401 `INVALID_CREDENTIALS`
- [ ] 上面两条的响应体**逐字节相同**（含 `message`、无 `fieldErrors`），不含 `not found` / `password` 字样
- [ ] 两条失败路径的响应时间在同一量级（同一台机器各跑 100 次，中位数差 < 2 倍）
- [ ] 登录响应字段集严格等于 `{userId, displayName, token}`
- [ ] 解出的 JWT 含 `sub` / `iat` / `exp` / `jti`，`exp - iat == 86400`；解码后的明文不含邮箱、显示名、`isAdmin`
- [ ] 注册接口返回体里没有 token（注册后不自动登录）

**认证中间件**

- [ ] 无 `Authorization` 头 → 401 `UNAUTHENTICATED`
- [ ] `Authorization: Bearer`（空 token）/ `Authorization: abc` → 401
- [ ] 篡改签名 → 401，不是 500
- [ ] `alg: none` 的 token → 401，不能因「无签名」而放行
- [ ] 过期 token → 401
- [ ] 签名有效但 `sub` 对应用户已删除 → 401
- [ ] 以上六种失败共用同一份 401 响应体

**错误信封与安全**

- [ ] 400 响应带 `fieldErrors` 数组，多个字段错误一次返回
- [ ] 500 响应 `code == "INTERNAL_ERROR"`，响应体不含 `Exception`、`java.`、`SELECT`、文件路径
- [ ] 任何响应体都不出现 `password_hash` 字段名

---

## 5. 已知限制

1. **注册不签发 token。** 客户端注册成功后必须再调一次登录接口才能拿到 token，多一次往返。这是 SPEC §7.1 的既定形态，未改契约。
2. **注册 409 会明确告诉对方「该邮箱已注册」。** 登录侧做了防枚举，注册侧没有——因为注册必须让用户知道换邮箱。这意味着任何人可以用注册接口批量探测哪些邮箱在本平台有账号。SPEC §7.1 就是这么定的，没有改成模糊返回；要真正解决只能上邮箱验证流程（本期没有）。
3. **没有 refresh token。** token 固定 24 小时，过期后只能重新登录；过期瞬间正在提交的请求会收到 401 并被迫回登录页，用户正在填的表单会丢。
4. **没有 logout / 吊销接口。** `jti` 是给「可选黑名单」留的位，但 SPEC 未定义对应接口，服务端无法主动作废未过期的 token（除非自建黑名单表并在中间件里查）。
5. **没有内建限流与邮箱验证。** SPEC 未定义这两项，登录密码可被在线暴力破解，账号也无法证明邮箱归属。上线前需在网关/反向代理层补限流，否则本文件其它防护都是纸面上的。
6. **时序防护是「可比」不是「恒定」。** 假哈希只消除了「用户不存在时直接返回」这条最明显的差异；网络抖动、连接复用、日志写入仍可能掩盖或放大耗时差异，HTTP 层做不到严格常量时间。

---

## 依赖

- 权威契约：[BACKEND-SPEC.md](../api/BACKEND-SPEC.md) §7.1、§7.2、§4.1、§4.2、§4.3、§5.7、§5.9
- 表结构：`users` 表（SPEC §3.1），本目录 [db-schema.sql](db-schema.sql) 是同结构的本地副本
- 上游约定：[后端总览](README.md)
- 后续接口：`/users/me` 等资料接口不在本文件范围，见 SPEC 其它小节
