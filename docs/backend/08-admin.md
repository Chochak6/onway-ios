# 管理员只读视图

管理员查看全站用户与订单。**只读**，没有任何写操作；这两个接口是给运维排障用的临时入口，不是管理后台。

> **依据**：`docs/api/BACKEND-SPEC.md` §7.11（接口与鉴权）、§5.6.1（列表项字段 `totalAmount` / `deliveredAt`）、§5.6（分页）、附录 A（错误码）。本文件是它的展开，冲突时以 `BACKEND-SPEC.md` 为准。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | /admin/users | 全站用户列表，分页，含完整邮箱 |
| GET | /admin/orders | 全站订单列表，分页，按创建时间倒序 |

**只读铁律**：`/admin/**` 下**不得有任何写操作**。没有 `DELETE`、`PATCH`、`PUT`——管理员不能改订单状态、不能取消订单、不能封号。也没有「单个用户详情」「操作日志」。

**时间格式**：本文所有时间一律 ISO 8601 **UTC，带 `Z`**（`BACKEND-SPEC.md` §5.3）。**禁止返回本地时区偏移**（如 `+08:00`）或 Unix 时间戳数字——偏移写法与 `Z` 都能被客户端解析成同一时刻，但语义只有一个是对的：出现偏移就分不清服务端存的是本地时间还是 UTC。

## GET /admin/users — 全站用户

**鉴权**：必须登录**且** `users.is_admin = 1`。**成功**：`200`。

### 请求

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `page` | integer | 否 | 页码 | ≥ 1，从 1 开始；默认 1；`0` 或负数 → `400`（不静默夹到 1） |
| `pageSize` | integer | 否 | 每页条数 | 1–20，默认 20；**> 20 截断为 20，不报错** |

请求示例：

```http
GET /admin/users?page=1&pageSize=20
Authorization: Bearer <admin-token>
```

不支持搜索、筛选、排序参数；契约只有分页两个参数。

### 响应

| 字段 | 类型 | 说明 |
|---|---|---|
| `items[].userId` | string | 用户 ID，`U-` + 8 位 |
| `items[].displayName` | string | 显示名，1–80 字符 |
| `items[].email` | string | **归一化后的完整邮箱**，不是掩码 |
| `items[].isAdmin` | boolean | 是否管理员 |
| `items[].createdAt` | string | ISO 8601 UTC（如 `2026-12-01T02:00:00Z`） |
| `page` | integer | 当前页 |
| `pageSize` | integer | 实际生效的页大小（被截断时回显 20） |
| `total` | integer | 总条数 |

**管理员能看到完整邮箱，不是掩码**——这是运维排障必需的（要按邮箱定位账号）。
**响应体绝不含** `password`、`password_hash`、`token`、缓存键，以及与列表无关的关系字段。

```json
{
  "items": [
    {
      "userId": "U-a1b2c3d4",
      "displayName": "Siti Aminah",
      "email": "siti.aminah@example.com",
      "isAdmin": false,
      "createdAt": "2026-12-01T02:00:00Z"
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

### 业务规则

按下列顺序判定：

1. **鉴权**：无 token / token 无效或过期 → `401 UNAUTHENTICATED`。
2. **管理员校验**：`users.is_admin = 1` 不成立（含已登录的普通用户）→ `403 ADMIN_ONLY`。判定必须**查库现取**，不读 JWT 里的任何角色字段（token 不放 `isAdmin`，见 `01-auth.md`）。
3. **参数校验**：`page < 1`、`pageSize < 1`、任一带小数 → `400 VALIDATION_FAILED`，指向具体参数。`pageSize > 20` 不报错，截断为 20 后继续。
   > `page < 1` 归 400 是本节取的固定口径：权威 §7.11 只写「`page`、`pageSize`（同上）」，未定义页码越界；按 §5.9 处理，与 `04-delivery-browse.md` 一致。不要静默夹到 1。
4. **排序（必须稳定）**：`ORDER BY created_at DESC, user_id DESC`。只按 `created_at` 排时同一毫秒创建的多条顺序不稳定，翻页会重复或漏项。
5. **计数**：`total` 用 `COUNT(*)` 配与列表完全相同的 `WHERE`，且与 `items` 同一快照。
6. **分页**：页码分页（不是游标）。页码超过末页返回 `200` + 空 `items`，`total` 仍是真实总数；**响应里没有 `nextCursor`**。
7. **为什么用 403 不假装 404**：`/admin/users` 这个路径本身是公开的，谁都知道它存在，假装 404 只会让排障的人怀疑「路径是不是写错了」。403 在这里更诚实：**路径对，但你没权限**。（订单详情用 404 是为了不泄露「这条订单存在」，场景不同，见 `04-delivery-browse.md`。）
8. **本接口明确不做**（已知限制，不要自行扩展）：
    - 单个用户详情：只有列表，要看详情直接查库；
    - 按邮箱 / 状态 / 日期筛选：契约只定义分页；
    - 授予 / 撤销管理员：直接改库。加接口意味着要做审批流、审计日志、防越权，那是独立模块；
    - 操作日志：本期没有管理写操作，也就没有日志。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `VALIDATION_FAILED` | `page < 1`、`pageSize < 1`、参数带小数 | 按 `fieldErrors` 修；`pageSize > 20` **不是** 400 |
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清本地会话，回登录页 |
| `ADMIN_ONLY` | 已登录但 `is_admin = 0` | 提示无权限，**不清会话**（用户仍是正常登录状态） |
| `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 重试；响应体不含堆栈、SQL、类名 |

非管理员访问时：

```json
{ "status": 403, "code": "ADMIN_ONLY", "message": "This endpoint requires administrator privileges." }
```

## GET /admin/orders — 全站订单

**鉴权**：必须登录**且** `users.is_admin = 1`。**成功**：`200`。

### 请求

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `page` | integer | 否 | 页码 | ≥ 1，默认 1；`0` 或负数 → `400` |
| `pageSize` | integer | 否 | 每页条数 | 1–20，默认 20；**> 20 截断为 20，不报错** |

### 响应

| 字段 | 类型 | 说明 |
|---|---|---|
| `items[].orderId` | string | 订单 ID，`MY-YYYY-MMDD-NNNN` |
| `items[].requestId` | string | 对应的请求 ID（与 `orderId` 一对一，但两者是不同实体，不要互相替代） |
| `items[].status` | string | 六个状态值之一 |
| `items[].senderId` | string | 寄件方 ID |
| `items[].carrierId` | string \| null | 未接单为 `null` |
| `items[].hasCandidates` | boolean | 派生标志，实时算 |
| `items[].totalAmount` | object \| null | **订单金额，整数分对象**：`{cents, currencyCode}`，口径同 §5.4。**不是字符串、不是浮点数**。**`PENDING` / `CANCELLED` 时为 `null`**（无成交金额）；非空时等于 `suggestedPrice` |
| `items[].createdAt` | string | ISO 8601 UTC（如 `2026-12-01T02:15:00Z`） |
| `items[].deliveredAt` | string \| null | ISO 8601 UTC（如 `2026-12-02T06:20:00Z`）；**字段必有**，未送达时为 `null`（不要省略这个键） |
| `page` | integer | 当前页 |
| `pageSize` | integer | 实际生效的页大小 |
| `total` | integer | 总条数 |

`totalAmount` 与 `deliveredAt` **不是本接口自创的字段**：字段定义在 **§5.6.1**（列表项结构，`GET /delivery-requests/available`、`GET /orders/mine` 共用同一套），§5.6.1 的注释说明了它们为什么必须是列表必备项。§7.11 只给了 `/admin/users` 的响应样例，`/admin/orders` 的字段按 §5.6.1 的列表项结构补齐。

```json
{
  "items": [
    {
      "orderId": "MY-2026-1201-0001",
      "requestId": "REQ-20261202-0001",
      "status": "DELIVERED",
      "senderId": "U-a1b2c3d4",
      "carrierId": "U-b2c3d4e5",
      "hasCandidates": true,
      "totalAmount": { "cents": 1850, "currencyCode": "MYR" },
      "createdAt": "2026-12-01T02:15:00Z",
      "deliveredAt": "2026-12-02T06:20:00Z"
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

### 业务规则

1. **鉴权**：无 token / token 无效或过期 → `401 UNAUTHENTICATED`。
2. **管理员校验**：`is_admin = 1` 不成立 → `403 ADMIN_ONLY`，查库现取。
3. **参数校验**：同 `/admin/users`（`page < 1` / `pageSize < 1` / 小数 → `400`；`pageSize > 20` 截断）。
4. **排序（必须稳定）**：`ORDER BY created_at DESC, order_id DESC`。
5. **计数**：`total` 与 `items` 同 `WHERE`、同快照。
6. **`totalAmount` 非 `null` 时必须是 `{cents, currencyCode}` 对象**：金额用整数分，杜绝浮点误差；`"18.50"` 这种字符串或 `18.5` 这种浮点都算契约违约。`PENDING` / `CANCELLED` 时为 `null`，客户端**不得当 `0`**，也不得用 `suggestedPrice` 顶替。
7. **`deliveredAt` 必有键**：未送达时为 `null`。省略键会让客户端区分不出「没送达」和「字段没实现」。
8. **`hasCandidates` 实时算**：不读冗余列，避免与 `matching_records` 漂移。
9. **本接口明确不做**（已知限制，不要自行扩展）：按状态 / 日期筛选、订单详情、历史时间线都没有对应接口。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `VALIDATION_FAILED` | `page < 1`、`pageSize < 1`、参数带小数 | 按 `fieldErrors` 修 |
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 | 清本地会话，回登录页 |
| `ADMIN_ONLY` | 已登录但 `is_admin = 0` | 提示无权限，不清会话 |
| `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 重试 |

## 依赖

- `01-auth.md`：两个接口都需要有效 JWT；管理员判定来自 `users.is_admin`，不来自 token
- `02-delivery-create.md`：`/admin/orders` 的行来自寄件请求创建
- `06-order-status.md`：`/admin/orders` 的 `status` / `deliveredAt` 随状态流转变化
- `09-errors.md`：错误码全集（`ADMIN_ONLY` 在此登记）
- 权威定义：`docs/api/BACKEND-SPEC.md` §7.11（接口与鉴权）+ §5.6.1（列表项字段）+ §5.6（分页），冲突时以它为准
- 上游约定：[后端总览](README.md)
