# M-01 注册与登录

> 依赖：无 · 优先级：P0 · 所有其它模块的前置

---

## 接口

| 方法 | 路径 | 说明 | 认证 |
|---|---|---|---|
| POST | `/auth/register` | 注册 | 否 |
| POST | `/auth/login` | 登录 | 否 |

**本期不做**：找回密码、改密、第三方登录、邮箱验证。

> PRD M-02 §4.2 / §4.3 明确：截图里画了 `Reset password` 页，但契约没有对应接口。
> **没有接口的功能不画入口**——前端也没画。不要实现。

---

## POST /auth/register

### 请求

```json
{
  "email": "meng@example.com",
  "password": "Onway1234",
  "displayName": "Meng"
}
```

| 字段 | 类型 | 必填 | 规则 |
|---|---|---|---|
| `email` | String | 是 | 合法邮箱，≤254 字符；**服务端要归一化**（见下） |
| `password` | String | 是 | 8–64 字符，UTF-8 编码后 ≤72 字节 |
| `displayName` | String | 是 | 1–50 字符，首尾空白要 trim |

### 邮箱归一化（必做）

```
输入 "  Meng@Example.COM " → 存储 "meng@example.com"
```

规则：trim + 全部小写。

**为什么必须归一化**：不归一化会出现 `Meng@x.com` 和 `meng@x.com` 两个账号，用户自己都分不清用哪个登录。

### 密码规则

| 项 | 值 | 说明 |
|---|---|---|
| 最短 | 8 字符 | 前端已按这个校验 |
| 最长 | 64 字符 | 防止 DoS（bcrypt 有 72 字节上限） |
| 允许字符 | 任意 | **不强制大小写/数字/符号混合** |
| 存储 | bcrypt(cost≥10) 或 argon2id | **禁止明文、MD5、SHA1、SHA256 裸哈希** |

**为什么不做复杂度强制**：强制混合字符会导致 `Password1!` 这种可预测密码。长度比复杂度有效。

### 响应 201

```json
{
  "user": {
    "id": "U-a1b2c3d4",
    "email": "meng@example.com",
    "displayName": "Meng",
    "createdAt": "2026-12-12T10:00:00+08:00"
  },
  "accessToken": "eyJhbGciOiJIUzI1NiIs...",
  "expiresAt": "2026-12-19T10:00:00+08:00"
}
```

| 字段 | 说明 |
|---|---|
| `user.id` | 服务端生成，格式 `U-` + 8 位 |
| `user.email` | **归一化之后**的邮箱 |
| `accessToken` | JWT，有效期 7 天 |
| `expiresAt` | token 过期时间，前端可用来提前判断 |

### 错误

| 状态 | code | 触发条件 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段格式不对，带 `fieldErrors` |
| 409 | `EMAIL_ALREADY_EXISTS` | 邮箱已注册 |

**400 的 `fieldErrors` 长这样**：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "Please check the highlighted fields.",
  "fieldErrors": [
    { "field": "email", "message": "Enter a valid email address." },
    { "field": "password", "message": "Use at least 8 characters." }
  ]
}
```

`field` 的取值必须与请求字段名**完全一致**（`email` / `password` / `displayName`）——前端靠它把错误挂到对应输入框下面。

### 并发注册同一邮箱

两个请求同时注册 `meng@example.com`：

- 数据库对 `email` 加 **UNIQUE 约束**
- 后到的那个捕获唯一键冲突 → 返回 409 `EMAIL_ALREADY_EXISTS`

**不要先 SELECT 再 INSERT**——两个请求都查到"不存在"时就都插进去了。

---

## POST /auth/login

### 请求

```json
{
  "email": "meng@example.com",
  "password": "Onway1234"
}
```

邮箱同样要归一化后再查。

### 响应 200

结构与注册**完全一致**：

```json
{
  "user": { "id": "U-a1b2c3d4", "email": "meng@example.com", "displayName": "Meng", "createdAt": "..." },
  "accessToken": "eyJhbGciOiJIUzI1NiIs...",
  "expiresAt": "2026-12-19T10:00:00+08:00"
}
```

### 错误

| 状态 | code | 触发条件 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段为空或格式不对 |
| 401 | `INVALID_CREDENTIALS` | 邮箱不存在**或**密码错误 |

**关键：邮箱不存在和密码错误必须返回同一个 code。**

否则攻击者可以枚举「哪些邮箱注册过」——先用不存在的邮箱试，得到 `USER_NOT_FOUND` 就知道换下一个；得到 `WRONG_PASSWORD` 就知道这个邮箱是真的。

响应时间也要尽量一致（密码校验失败时不要提前返回）。

---

## 认证中间件（所有需要认证的接口都要）

从 `Authorization: Bearer <token>` 取 token：

```
1. 没有 Authorization 头        → 401 UNAUTHENTICATED
2. 格式不是 "Bearer xxx"        → 401 UNAUTHENTICATED
3. token 签名不对 / 已过期      → 401 UNAUTHENTICATED
4. token 有效但用户已被删除     → 401 UNAUTHENTICATED
5. 通过 → 把 user 挂到 request context
```

**错误响应用统一的 401 结构**：

```json
{
  "status": 401,
  "code": "UNAUTHENTICATED",
  "message": "Your session has expired. Please sign in again."
}
```

前端收到 401 会**清掉本地 token 并回登录页**（见 M-12 §6.3 的 `shouldClearSession`）。

### JWT payload 建议

```json
{
  "sub": "U-a1b2c3d4",
  "iat": 1765521600,
  "exp": 1766126400
}
```

**不要在 JWT 里放邮箱、displayName**——用户改了资料之后 token 里的就是旧的。需要资料时查库。

---

## 验证清单

- [ ] 注册返回 201，`user.email` 是归一化后的
- [ ] 用 `Meng@Example.COM` 注册后，用 `meng@example.com` 能登录
- [ ] 重复注册返回 409 `EMAIL_ALREADY_EXISTS`
- [ ] 密码错误返回 401 `INVALID_CREDENTIALS`
- [ ] **邮箱不存在也返回 401 `INVALID_CREDENTIALS`**（不是 404，不是 400）
- [ ] 密码 7 字符 → 400 + `fieldErrors` 指向 `password`
- [ ] 数据库里存的是 bcrypt 哈希，不是明文
- [ ] 注册返回的 token 能直接用来访问 `/users/me`
- [ ] token 乱写 → 401 不是 500
- [ ] 过期 token → 401
