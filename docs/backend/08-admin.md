# 管理员只读视图

| 项 | 值 |
|---|---|
| 接口 | `GET /admin/users`、`GET /admin/orders` |
| 优先级 | P2（最低，最后做） |
| 依赖 | M-01 注册登录、M-04 寄件请求 |
| 前端对应 | **无**。客户端没有管理员界面，这是给运维排查用的 |
| 权威定义 | `docs/api/BACKEND-SPEC.md` §7.11 |

管理员查看全站用户与订单。**只读**，没有任何写操作。

---

## 1. 功能实现说明

### 1.1 职责边界

| 做 | 不做 |
|---|---|
| 列出全部用户 / 全部订单 | **不改任何数据**。没有写接口 |
| 支持分页 | 不支持搜索、筛选、排序参数 |
| 鉴权：`users.is_admin = 1` | 不做角色管理。`is_admin` 只能手工在库里改 |

**「不做角色管理」是刻意的**：本期没有「授予管理员」的接口。
谁想当管理员，直接改数据库。加一个授予接口意味着要做审批流、审计日志、
防越权 —— 那些都不是本期范围。

### 1.2 调用时序

不是用户流程，是运维场景：

```
运维发现某笔订单异常
    → 查订单表拿到 orderId
    → GET /admin/orders?page=N 翻到那一条
    → 或者直接查库
```

**这两个接口的价值是「不让人直接连数据库」** —— 生产库通常不对外开放，
而运维需要一个能看的入口。

### 1.3 业务规则

- [ ] 必须登录**且** `users.is_admin = 1`
- [ ] 非管理员（含未登录）一律 **403 `FORBIDDEN`**
- [ ] 分页：`page` 从 1 开始，`pageSize` 上限 20
- [ ] 按 `createdAt` **倒序**（新的在前）
- [ ] 排序必须稳定：`createdAt` 相同按 `id` 兜底，否则翻页会看到重复项

### 1.4 错误分支

| 触发条件 | HTTP | code |
|---|---|---|
| 没登录 | 401 | `UNAUTHENTICATED` |
| 有 token 但 `is_admin = 0` | 403 | `FORBIDDEN` |
| `pageSize > 20` | 200 | （截断为 20，不报错） |
| `page = 0` 或负数 | 400 | `VALIDATION_FAILED` |

### 1.5 403 与 404 的选择

这两个接口用 **403**，不是 404。

**为什么和订单详情不一样**：订单详情用 404 是为了不泄露「这个订单存在」。
而 `/admin/users` 这个路径**本身是公开的**（谁都知道它存在），
假装 404 只会让排障的人困惑「路径是不是写错了」。

403 在这里更诚实：**路径对，但你没权限**。

---

## 2. 字段说明

### 2.1 查询参数（两个接口相同）

| 参数 | 类型 | 必填 | 范围 | 默认 |
|---|---|---|---|---|
| `page` | integer | 否 | ≥ 1 | 1 |
| `pageSize` | integer | 否 | 1–20 | 20 |

`pageSize > 20` 时**截断为 20，不返回 400**。
理由：翻页参数写大了不该让整个请求失败，用户只是想多看几条。

`page < 1` 返回 400 —— 这个是真的错，夹到 1 会掩盖客户端 bug。

### 2.2 响应：`/admin/users`

| 字段 | 类型 | 必有 | 说明 |
|---|---|---|---|
| `userId` | string | 是 | `U-` + 8 位 |
| `displayName` | string | 是 | 1–50 字符 |
| `email` | string | 是 | 归一化后的完整邮箱 |
| `isAdmin` | boolean | 是 | |
| `createdAt` | string | 是 | ISO 8601 |

**管理员能看到完整邮箱**，不是掩码。这是运维排障必需的。

### 2.3 响应：`/admin/orders`

| 字段 | 类型 | 必有 | 说明 |
|---|---|---|---|
| `orderId` | string | 是 | `MY-YYYY-MMDD-NNNN` |
| `requestId` | string | 是 | 本期等于 `orderId` |
| `status` | string | 是 | 六值之一 |
| `senderId` | string | 是 | |
| `carrierId` | string \| null | 是 | 未接单为 `null` |
| `hasCandidates` | boolean | 是 | |
| `totalAmount` | object | 是 | **订单金额** `{cents, currencyCode}`，口径同权威 §5.4。**不是字符串** |
| `createdAt` | string | 是 | |
| `deliveredAt` | string \| null | 是 | 字段必有，值可为 `null` |

### 2.4 分页信封

两个接口都是：

```json
{
  "items": [],
  "page": 1,
  "pageSize": 20,
  "total": 0
}
```

---

## 3. 完整示例

### 3.1 `GET /admin/users?page=1&pageSize=20`

```http
GET /admin/users?page=1&pageSize=20 HTTP/1.1
Authorization: Bearer <admin-token>
```

```json
{
  "items": [
    {
      "userId": "U-a1b2c3d4",
      "displayName": "Siti Aminah",
      "email": "siti.aminah@example.com",
      "isAdmin": false,
      "createdAt": "2026-12-01T10:00:00+08:00"
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

### 3.2 非管理员访问

```json
{
  "status": 403,
  "code": "FORBIDDEN",
  "message": "You do not have permission to access this resource."
}
```

---

## 4. 验证清单

- [ ] 管理员访问两个接口都返回 200
- [ ] 普通用户访问 → 403 `FORBIDDEN`（不是 404，也不是 200 空列表）
- [ ] 未登录 → 401 `UNAUTHENTICATED`
- [ ] `pageSize=21` → 返回 20 条，`pageSize` 字段也是 20
- [ ] `pageSize=0` 或负数 → 400
- [ ] `page=0` → 400
- [ ] 翻到最后一页后 `nextCursor` 不存在但 `total` 正确（页码分页没有 cursor）
- [ ] 列表按 `createdAt` 倒序
- [ ] `createdAt` 相同的两条，两次请求顺序一致
- [ ] `/admin/users` 返回的 `email` 是完整邮箱（管理员需要）
- [ ] `/admin/orders` 的 `deliveredAt` 字段一定存在，未送达时为 `null` 而不是省略

---

## 5. 已知限制

| 没做 | 为什么 |
|---|---|
| 管理员写操作（封号、改单） | 写操作涉及审计与权限，需要单独设计 |
| 授予/撤销管理员 | 直接改库。加接口要做审批流与审计日志 |
| 按状态/日期筛选 | 权威 spec §7.11 只定义分页参数 |
| 单个用户的详情页 | 只有列表。要看详情直接查库 |
| 操作日志 | 本期没有管理操作，也就没有日志 |

**这两个接口是给运维的临时入口，不是正式的管理后台。**
如果将来要做管理后台，需要重新设计：权限分级、操作审计、
写操作的幂等与回滚。那是一个独立模块，不是给这里加几个接口。
