# Onway 后端规格

> 交给后端实现团队。照着做，不需要看别的。
>
> **本目录是分文件的功能规格。** 一个功能一份，不合并成单一长文档 ——
> 改一处只看那一份，review 时也分得清边界。

---

## 权威文档与本目录的关系

仓库里另有一份 `docs/api/BACKEND-SPEC.md`（2183 行）。两者定位不同：

| | `docs/api/BACKEND-SPEC.md` | 本目录 |
|---|---|---|
| 形态 | 单一长文档 | 一个功能一份 |
| 作用 | **权威定义**，冲突时以它为准 | 按功能拆开，便于分工与 review |
| 覆盖 | 12 个接口 + 并发/外部依赖/测试要求 | 同样 12 个接口，逐个展开字段与校验 |

**冲突时一律以 `BACKEND-SPEC.md` 为准。**
本目录是它的分文件展开，不是另一套标准。

---

## 接口总表（12 个，与权威文档一致）

| # | 接口 | 本文档 |
|---|---|---|
| 1 | `POST /auth/register` | [01-auth.md](01-auth.md) |
| 2 | `POST /auth/login` | [01-auth.md](01-auth.md) |
| 3 | `POST /delivery-requests` | [02-delivery-create.md](02-delivery-create.md) |
| 4 | `POST /routes` | [03-routes.md](03-routes.md) |
| 5 | `GET /delivery-requests/available` | [04-delivery-browse.md](04-delivery-browse.md) |
| 6 | `GET /delivery-requests/{id}` | [04-delivery-browse.md](04-delivery-browse.md) |
| 7 | `POST /delivery-requests/{id}/accept` | [05-delivery-accept.md](05-delivery-accept.md) |
| 8 | `PATCH /orders/{id}/status` | [06-order-status.md](06-order-status.md) |
| 9 | `POST /orders/{id}/cancel` | [06-order-status.md](06-order-status.md) |
| 10 | `GET /orders/mine` | [07-orders-mine.md](07-orders-mine.md) |
| 11 | `GET /admin/users` | [08-admin.md](08-admin.md) |
| 12 | `GET /admin/orders` | [08-admin.md](08-admin.md) |

**本表之外的路径不存在。** 特别提醒：

- 没有 `POST /logout` —— 客户端清本地 token 即可
- 没有 `POST /match` —— 匹配由服务端在创建请求后自动触发
- 没有 `PUT /order/{id}/status` —— 状态更新是 `PATCH`
- 没有 `GET /users/me` —— 用户资料随登录/注册响应返回

---

## 通用约定（所有接口共用）

### 请求头

```http
Content-Type: application/json
Authorization: Bearer <access_token>    ← 除注册/登录外全部需要
```

### 时间

**ISO 8601 UTC，带 `Z` 后缀**：`2026-12-12T07:30:00Z`

服务端内部统一存 UTC，对外一律返回 `Z` 形式。**禁止返回本地时区偏移（东八区写法）或 Unix 时间戳数字**——偏移写法与 `Z` 都能被客户端解析成同一个时刻值，但语义只有一个是对的：出现偏移就分不清服务端存的是本地时间还是 UTC，联调时双方各自都能自证「我按文档做的」。

精确到秒即可；带毫秒（`2026-12-12T07:30:00.000Z`）也合法，客户端两种都解。

### 金额

**整数分，对象形态**：

```json
{ "amount": { "cents": 1800, "currencyCode": "MYR" } }
```

`cents` 是整数分（18.00 RM = 1800 分），`currencyCode` 为 ISO 4217 三位码。

**不用浮点数，也不用字符串。** 权威定义见 `BACKEND-SPEC.md` §5.4 与 §5.6.1。
客户端 `Money` 类型就是 `{ cents, currencyCode }`，与这个形态一一对应。

### ID 格式

| 实体 | 格式 | 示例 |
|---|---|---|
| 用户 | `U-` + 8 位 | `U-a1b2c3d4` |
| 订单 | `MY-YYYY-MMDD-NNNN` | `MY-2026-1212-0001` |

### 分页

**页码分页**（不是游标）：

```
GET /orders/mine?page=1&pageSize=20
```

```json
{
  "items": [],
  "page": 1,
  "pageSize": 20,
  "total": 0
}
```

`page` 从 1 开始，`pageSize` 上限 20，超过截断为 20。

### 错误响应

所有非 2xx 都是同一个结构：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "Please check the highlighted fields.",
  "fieldErrors": [
    { "field": "email", "message": "Enter a valid email address." }
  ],
  "traceId": "req-8f3e9a2c"
}
```

**`fieldErrors` 元素只有 `field` 与 `message`，没有 `code`。**
`field` 用点号路径指向具体字段（`pickup.latitude`、`expectedPickupWindow.start`），
数组字段用方括号（`specialHandling[0]`）。只有一个错误时也返回数组，不退化成对象。

客户端按 `message` 反推本地化的 `FieldErrorCode` —— 这条约定写在
`AuthRepositoryLive.swift` 的注释里。**后端改文案会让反推落到兜底**，
所以文案要稳定。

完整错误码见 [09-errors.md](09-errors.md)。

**绝对不允许返回**：`stackTrace`、`exception`、`className`、`sql`、`serverPath`、内部主机名。

### 安全底线

**客户端提交的身份、状态、ID、时间戳一律忽略。**

| 字段 | 为什么 |
|---|---|
| `senderId` / `senderUserId` | 从 token 推导 |
| `carrierId` / `carrierUserId` | 从 token 推导 |
| `status` | 服务端状态机决定 |
| `orderId` / `createdAt` / `updatedAt` | 服务端生成 |

传了**静默忽略**，不报错 —— 前端常把详情接口返回的对象整体回传。

---

## 目录

| 文件 | 内容 |
|---|---|
| [_TEMPLATE.md](_TEMPLATE.md) | 新增功能文档时复制这份 |
| [01-auth.md](01-auth.md) | 注册、登录 |
| [02-delivery-create.md](02-delivery-create.md) | 发布寄件请求 |
| [03-routes.md](03-routes.md) | 发布承运路线 |
| [04-delivery-browse.md](04-delivery-browse.md) | 浏览可接任务、请求详情 |
| [05-delivery-accept.md](05-delivery-accept.md) | 接受任务（原子抢占） |
| [06-order-status.md](06-order-status.md) | 更新订单状态、取消订单 |
| [07-orders-mine.md](07-orders-mine.md) | 我的订单 / 历史 |
| [08-admin.md](08-admin.md) | 管理员只读视图 |
| [09-errors.md](09-errors.md) | 错误码全集 |
| [10-data-dictionary.md](10-data-dictionary.md) | 枚举值速查（完整定义见 `BACKEND-SPEC.md` §3.4） |
| 建表脚本 | **见 `docs/api/BACKEND-SPEC.md` §3.1**，不在这里重复 |

---

## 实现顺序

必须按这个顺序，前面不通后面测不了：

```
1. 01-auth        注册登录，拿到 token
2. 07-orders-mine 最简单的一个读接口，验证认证链路
3. 02-delivery-create  第一个写接口
4. 04-delivery-browse  读接口
5. 05-delivery-accept  第一个有并发要求的接口
6. 06-order-status     状态机
7. 03-routes      需要外部路线服务
8. 08-admin       最后做，优先级最低
```

---

## 交付前自查

- [ ] 12 个接口全部实现，路径与本文档逐字一致
- [ ] 不带 token 访问受保护接口 → 401 `UNAUTHENTICATED`
- [ ] token 乱写 → 401，不是 500
- [ ] 客户端传 `senderId` 被忽略（查库确认）
- [ ] 查别人的订单 → 404，不是 403
- [ ] 分页：`page=2` 返回的确实是第二页
- [ ] 空列表 → `200 + items: []`，不是 404
- [ ] 金额是 `{cents, currencyCode}` 整数分对象（如 `{"cents": 1800, "currencyCode": "MYR"}`），不是字符串、不是浮点
- [ ] 时间是 ISO 8601 UTC 带 `Z`（如 `2026-12-01T02:15:00Z`），不是东八区偏移写法
- [ ] 500 响应里没有堆栈
- [ ] `fieldErrors` 元素只有 `field` 与 `message`，**没有 `code`**（与上面「错误响应」一致，权威定义见 §5.7）
