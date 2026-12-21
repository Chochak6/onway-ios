# 11 · 管理后台接口（Admin）

> 负责：管理员查看全站用户与订单。
> 接口：`GET /admin/users`、`GET /admin/orders`。
> **优先级 P2**：客户端本期**不调用**这两个接口（移动端没有管理界面）。保留契约是为了后续运维入口。

**权威关系**：本目录为当前唯一权威。
**通用约定**见 `README.md` / `00-conventions.md`。

---

## 职责边界

| 本文件负责 | 不负责 |
|---|---|
| 两个只读管理接口、权限、脱敏 | 用户资料自助读写 → `09-profile-settings.md` |
| 管理员角色如何判定 | 普通用户的订单查询 → `06-orders.md` |

**只读铁律**：`/admin/**` 下**不得有任何写操作**。没有 `DELETE`、`PATCH`、`PUT` —— 管理员不能改订单状态、不能取消订单、不能封号、不能改价。本期也没有「单个用户详情」「操作日志」接口。

---

## 接口清单

| # | 方法 | 路径 | 说明 | 成功 |
|---|---|---|---|---|
| 1 | GET | `/admin/users` | 全站用户列表（分页，含完整邮箱） | 200 |
| 2 | GET | `/admin/orders` | 全站订单列表（分页，按创建时间倒序） | 200 |

---

## 权限模型

| 项 | 口径 |
|---|---|
| 管理员角色 | `users.is_admin = true`（数据库列）。**不从请求参数或 token claim 读** |
| 判定 | token 校验通过后，按 `sub` 查库，`is_admin` 为真才放行 |
| 非管理员 | `403 ADMIN_ONLY`（**不是 401**，也不是 404） |
| 无 token / 坏 token | `401 UNAUTHENTICATED` |
| 角色如何授予 | 本期**没有接口**授予管理员；由 DBA 直接改库或部署脚本写入 |

**为什么 403 而不是 404**：管理接口的路径本身是公开的（`/admin/users` 不揭示任何资源 ID），403 只说明「你没有管理员权限」，不泄露业务数据。这与「查看别人的订单用 404」不同 —— 那里 403 会确认某个 ID 存在。

---

## GET /admin/users — 全站用户

### 请求

| 参数 | 类型 | 必填 | 范围 | 默认 | 说明 |
|---|---|---|---|---|---|
| `page` | integer | 否 | ≥1 | 1 | |
| `pageSize` | integer | 否 | 1–20 | 20 | 超过按 20 截断 |
| `q` | string | 否 | ≤80 | — | 按邮箱/显示名模糊搜索 |
| `isAdmin` | boolean | 否 | | 不筛选 | 按角色过滤 |

### 响应

**200 OK** `{ items: [AdminUser], page, pageSize, total }`

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `userId` | string | 否 | |
| `email` | string | 否 | **完整邮箱**（管理需要），但见下方脱敏要求 |
| `displayName` | string | 否 | |
| `phone` | string | 是 | **脱敏**：`+60 12-*** 6789` |
| `isAdmin` | boolean | 否 | |
| `completedOrders` | integer | 否 | |
| `createdAt` | string | 否 | ISO 8601 UTC 带 `Z` |

```json
{
  "items": [
    { "userId": "U-a1b2c3d4", "email": "meng@example.com", "displayName": "Meng",
      "phone": "+60 12-*** 6789", "isAdmin": false, "completedOrders": 18,
      "createdAt": "2026-12-01T02:00:00Z" }
  ],
  "page": 1, "pageSize": 20, "total": 1
}
```

### 业务规则

1. 鉴权 → `401`。
2. 非管理员 → `403 ADMIN_ONLY`。
3. 排序：`createdAt` 降序，同值按 `userId` 升序。
4. 分页上限 20。
5. **脱敏硬要求**：绝不返回 `password` / `passwordHash` / `token` / 完整电话。邮箱可完整（管理用途），电话必须掩码。

### 错误码

400 `VALIDATION_FAILED`（分页/参数非法）、401、403 `ADMIN_ONLY`、500。

---

## GET /admin/orders — 全站订单

### 请求

| 参数 | 类型 | 必填 | 范围 | 默认 | 说明 |
|---|---|---|---|---|---|
| `page` | integer | 否 | ≥1 | 1 | |
| `pageSize` | integer | 否 | 1–20 | 20 | 超过按 20 截断 |
| `status` | string | 否 | 六状态之一 | 不筛选 | `PENDING` / `ACCEPTED` / `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` / `CANCELLED` |
| `senderId` | string | 否 | | 不筛选 | 按寄件方过滤 |
| `carrierId` | string | 否 | | 不筛选 | 按承运方过滤 |

### 响应

**200 OK** `{ items: [AdminOrder], page, pageSize, total }`

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `orderId` | string | 否 | |
| `requestId` | string | 否 | |
| `status` | string | 否 | 六状态之一 |
| `senderId` | string | 否 | |
| `carrierId` | string | 是 | 未接单为 `null` |
| `hasCandidates` | boolean | 否 | 派生标志 |
| `totalAmount` | object | 是 | `{cents,currencyCode}`；`PENDING` / `CANCELLED` 为 `null` |
| `suggestedPrice` | object | 是 | 路线失败时为 `null` |
| `createdAt` | string | 否 | ISO 8601 UTC 带 `Z` |
| `deliveredAt` | string | 是 | **字段必有**，未送达 `null` |

```json
{
  "items": [
    { "orderId": "MY-2026-1201-0001", "requestId": "REQ-20261202-0001", "status": "DELIVERED",
      "senderId": "U-a1b2c3d4", "carrierId": "U-b2c3d4e5", "hasCandidates": true,
      "totalAmount": { "cents": 1850, "currencyCode": "MYR" },
      "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
      "createdAt": "2026-12-01T02:15:00Z", "deliveredAt": "2026-12-02T06:20:00Z" }
  ],
  "page": 1, "pageSize": 20, "total": 1
}
```

### 业务规则

1. 鉴权 `401`；非管理员 `403 ADMIN_ONLY`。
2. 排序：`createdAt` 降序，同值按 `orderId` 升序。
3. `totalAmount` 口径见 `06-orders.md` / `09`：有承运方且已定价才非空。
4. 分页上限 20。

### 错误码

400、401、403 `ADMIN_ONLY`、500。

---

## 审计建议（非本期强制）

- 管理接口每次调用记录 `adminUserId`、路径、query、时间、结果条数到独立审计表／日志。
- 不回传被查用户的敏感字段到日志（邮箱部分掩码、电话掩码）。
- 若将来加写操作，必须带审计与二次确认；**本期不加**。

---

## 依赖

| 依赖 | 用途 |
|---|---|
| `01-auth-session.md` | 鉴权、401 |
| `06-orders.md` | 订单字段与 `totalAmount` 口径 |
| `09-profile-settings.md` | 用户字段定义 |
| `10-data-dictionary.md` | 状态枚举 |
| `12-testing.md` | 401/403 验收用例 |
