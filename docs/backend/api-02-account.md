# M-02 我的账号

> 依赖：M-01 · 优先级：P0

---

## 接口

| 方法 | 路径 | 说明 | 认证 |
|---|---|---|---|
| GET | `/users/me` | 当前登录用户资料 | 是 |

**就这一个。**

---

## 本期不实现（重要）

PRD M-02 §4.2 / §4.3 明确写了这一段，**照着做**：

> 截图里明明白白画了 `Profile` 编辑页和 `Reset password` 页，看起来像是要做的。
> 但契约只有 `POST /auth/register` 与 `POST /auth/login`，没有任何
> `PATCH /users/{id}` 或 `POST /auth/reset-password`。
> **没有接口的功能不画入口**，不是置灰、不是「暂未开放」，是元素不存在。

所以：

| 功能 | 为什么不实现 |
|---|---|
| 改昵称 | 没有 `PATCH /users/me` 契约，前端也没画编辑入口 |
| 改邮箱 | 邮箱注册后不可改（PRD M-01：`Email cannot be changed after account creation`） |
| 改密码 | 没有接口，前端没入口 |
| 上传头像 | 没有接口，`displayName` 首字母就是头像 |
| 删除账号 | 涉及数据删除，需要专门设计，本期不做 |

**如果后端觉得"顺手就做了"**：请不要。前端不会调用，做了也是死代码，而且会让人误以为这些功能可用。

---

## GET /users/me

### 请求

无参数。只带 `Authorization` 头。

### 响应 200

```json
{
  "id": "U-a1b2c3d4",
  "email": "meng@example.com",
  "displayName": "Meng",
  "createdAt": "2026-12-12T10:00:00+08:00"
}
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | String | `U-` + 8 位 |
| `email` | String | 归一化后的邮箱 |
| `displayName` | String | 1–50 字符 |
| `createdAt` | ISO 8601 | 注册时间 |

**不要返回 `passwordHash`**——即使前端不显示，也不该出现在响应里。

### 错误

| 状态 | code | 触发条件 |
|---|---|---|
| 401 | `UNAUTHENTICATED` | 没 token / token 无效 / 过期 |
| 401 | `UNAUTHENTICATED` | token 有效但用户已被删（原因同上，不暴露账号是否存在） |

---

## 与注册/登录的字段一致性

`/users/me` 返回的 `user` 对象，必须与 `POST /auth/register` 和
`POST /auth/login` 响应里的 `user` **结构完全一致**。

**为什么要一致**：前端有一个 `User` 类型，三个接口共用它解析。
如果注册返回的 user 有 `createdAt`、`/users/me` 返回的没有，前端解码就会失败。

建议：**共用一个序列化函数**，不要每个接口各写一份。

---

## 验证清单

- [ ] 带有效 token 请求返回 200 和用户资料
- [ ] 不带 token 返回 401 `UNAUTHENTICATED`
- [ ] token 属于别的用户 → 返回的是该 token 的用户，不是 query 参数里的
- [ ] 响应里没有 `passwordHash`
- [ ] `user` 对象结构与 `/auth/login` 返回的一致（字段名、字段数都一样）
- [ ] `email` 是归一化后的小写形式
