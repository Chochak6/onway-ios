# Onway 后端 API 规格

> 版本 v1.0 · 2026-12-12
> 用途：交给后端实现。**照着这份文档做，不需要再看别的。**
> 前端仓库：https://github.com/Chochak6/onway-ios

---

---

## ⚠️ 先读这段：仓库里有两份后端文档

`docs/` 下同时存在两份后端规范。**它们不是互补关系，是两代版本。**

| | `docs/api/BACKEND-SPEC.md` | 本目录（`docs/backend/`） |
|---|---|---|
| 行数 | 2183 行 | 约 1800 行（八份合计） |
| 接口数 | 11 个 | 8 个 |
| 分页口径 | **页码分页**（`page` / `pageSize` / `total`） | **游标分页**（`limit` / `cursor`） |
| 自称 | 「本文是唯一权威定义」 | 本文件 |
| 覆盖 | 含 `/available`、`/{id}/accept`、管理员只读视图 | 缺这三个 |

### 两份都保留，但要知道冲突在哪

按项目决定，两份**都保留**，不删除。原因是它们各自有价值：
`BACKEND-SPEC.md` 覆盖更全（含并发事务、外部路线服务、测试要求），
本目录的八份更细（字段约束、错误码对应关系、建表脚本带 CHECK 与触发器）。

**但有两处必须统一，交给后端时要说清楚：**

1. **分页**：`BACKEND-SPEC.md` §5.6 用页码分页，本目录用游标分页。
   PRD M-11 §6.1 写的是 `limit` + `cursor`。
   **实现方按 `BACKEND-SPEC.md` 的页码分页做**——它是权威文档，
   而且客户端的 `Page<T>` 类型已经是页码分页。本目录的游标写法作废，
   保留仅作参考。

2. **接口覆盖**：`/delivery-requests/available`、`/delivery-requests/{id}/accept`、
   `/admin/*` 三个接口**只写在 `BACKEND-SPEC.md` 里**，本目录没有。
   实现时以 `BACKEND-SPEC.md` §7.5 / §7.7 / §7.11 为准。

### 交给后端时怎么交

给两样东西，并说明顺序：

1. `docs/api/BACKEND-SPEC.md` —— **权威，先读，以它为准**
2. `docs/backend/` 八份 —— 补充细节：字段取值范围、错误码与客户端枚举的对应、
   建表脚本、各接口的验证清单

**冲突时一律以 `BACKEND-SPEC.md` 为准。**

## 怎么读这份文档

| 文件 | 内容 | 什么时候看 |
|---|---|---|
| `README.md`（本文件） | 通用约定、认证、分页、时间、错误 | **先读这个**，所有接口都依赖它 |
| `api-01-auth.md` | 注册、登录 | 第一件事 |
| `api-02-account.md` | 当前用户资料 | 第二件 |
| `api-04-delivery.md` | 发布寄件请求 | 核心写接口之一 |
| `api-06-routes.md` | 发布承运路线 | 核心写接口之二 |
| `api-11-orders.md` | 我的订单列表、订单详情 | 核心读接口 |
| `api-12-errors.md` | 错误码全集 | 所有接口共用 |
| `data-dictionary.md` | 全部枚举值与字段说明 | 实现时对照 |
| `db-schema.sql` | 建议的表结构 | 直接可用 |

**实现顺序建议**：M-01 → M-02 → M-04 → M-06 → M-11。
前面不通，后面的接口测不了。

---

## 技术栈建议

**没有强制要求。** 下面只是建议：

| 项 | 建议 | 理由 |
|---|---|---|
| 语言 | Node.js + TypeScript / Go / Swift Vapor | 团队熟悉哪个用哪个 |
| 数据库 | PostgreSQL | 需要 PostGIS 做距离计算（M-08 匹配要用） |
| 认证 | JWT（access token） | 无状态，前端已按 Bearer 实现 |
| 密码哈希 | bcrypt(cost≥10) 或 argon2id | **不允许明文、不允许 MD5/SHA1** |

**如果暂时不想上 PostgreSQL**：SQLite 也能跑通前四个模块，但 M-08 的距离计算要自己写。

---

## 通用约定（所有接口都遵守）

### 1. Base URL

```
开发：http://localhost:8080
生产：待定
```

前端目前把 baseURL 写在 `AuthRepositoryLive` 里，接上后改一处即可。

### 2. 请求头

```
Content-Type: application/json
Authorization: Bearer <access_token>    ← 除注册/登录外，全部需要
Accept-Language: en | zh-Hans            ← 可选，决定错误文案语言
```

### 3. 时间格式

**全部用 ISO 8601 带时区偏移**：

```
2026-12-12T15:30:00+08:00
```

- 不允许 `2026-12-12`（没有时间）
- 不允许 `2026-12-12 15:30:00`（没有 T，没有时区）
- 时区固定 `Asia/Kuala_Lumpur`（+08:00），因为产品在马来西亚

### 4. 金额

**单位 RM（马币），字符串传，两位小数**：

```json
{ "offeredPrice": "18.00" }
```

**为什么用字符串而不是浮点**：`0.1 + 0.2 = 0.30000000000000004`，钱不能这样。
前端显示时直接当字符串用。

### 5. ID 格式

| 实体 | 格式 | 示例 |
|---|---|---|
| 用户 | `U-` + 8 位 | `U-a1b2c3d4` |
| 订单 | `MY-YYYY-MMDD-NNNN` | `MY-2026-1212-1842` |
| 路线 | `R-` + 8 位 | `R-7f3e9a2c` |

订单号格式照抄产品文档（PRD M-04 §5.3），日期段是**创建日**，末四位是当日自增序号。

### 6. 分页

**游标分页，不是 offset 分页。**

```
GET /orders/mine?limit=20&cursor=<opaque>
```

响应：

```json
{
  "items": [ ... ],
  "nextCursor": "eyJpZCI6...",   // null 表示没有更多
  "hasMore": true
}
```

**为什么不用 offset**：用户翻到第 3 页时如果前面有新订单插入，offset 分页会重复或跳过。游标不会。

`cursor` 对客户端是**不透明字符串**——服务端怎么编码都行，客户端只负责原样回传。

`limit` 默认 20，最大 100。

### 7. 幂等

**两个写接口支持幂等**（防止用户网络抖动重复提交）：

```
POST /delivery-requests
POST /routes
```

请求头带：

```
Idempotency-Key: <客户端生成的 UUID>
```

服务端行为：
- 第一次见到这个 key → 正常处理，把结果存起来
- 再次见到同一个 key → **直接返回第一次的结果**，不重复创建

TTL 建议 24 小时。

**如果暂时不实现幂等**：至少保证同一个用户 5 秒内重复提交同样内容时，返回第一次的结果而不是创建两条。否则用户会看到两条一样的订单。

### 8. 错误响应（所有接口统一）

**任何非 2xx 都返回同一个结构**：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "Please check the highlighted fields.",
  "fieldErrors": [
    { "field": "pickupTimeExact", "code": "INVALID_FORMAT", "message": "Pickup time cannot be in the past." }
  ],
  "traceId": "req-8f3e9a2c"
}
```

| 字段 | 必填 | 说明 |
|---|---|---|
| `status` | 是 | HTTP 状态码，**必须与响应行一致** |
| `code` | 是 | 稳定错误码，**前端靠它判断分支，不靠 message** |
| `message` | 是 | 给用户看的安全文案，不含内部细节 |
| `fieldErrors` | 否 | 仅 400 用；每项含 `field` + `code`（+ 可选 `message`） |
| `traceId` | 否 | 排查用，前端**不展示** |

**绝对不允许返回**：`stackTrace`、`exception`、`className`、`sql`、`serverPath`、内部主机名。

完整错误码见 `api-12-errors.md`。

### 9. 认证流程

```
1. POST /auth/register  → 返回 { user, accessToken }
2. POST /auth/login     → 返回 { user, accessToken }
3. 之后每个请求带 Authorization: Bearer <accessToken>
4. token 过期 → 401 + code=UNAUTHENTICATED → 前端清 token 回登录页
```

**本期不做 refresh token。** token 有效期建议 7 天，过期就重新登录。

**为什么不做 refresh**：产品还没有「保持登录」的强需求，加 refresh 会让前端多一层状态机。等有需求再说。

### 10. CORS

如果前端从浏览器（不是 iOS App）调用，需要：

```
Access-Control-Allow-Origin: *
Access-Control-Allow-Headers: Content-Type, Authorization, Idempotency-Key
Access-Control-Allow-Methods: GET, POST, PATCH, DELETE, OPTIONS
```

iOS App 不需要 CORS，但加上方便调试。

---

## 接口总览

| # | 方法 | 路径 | 说明 | 认证 |
|---|---|---|---|---|
| 1 | POST | `/auth/register` | 注册 | 否 |
| 2 | POST | `/auth/login` | 登录 | 否 |
| 3 | GET | `/users/me` | 当前用户资料 | 是 |
| 4 | POST | `/delivery-requests` | 发布寄件请求 | 是 |
| 5 | GET | `/delivery-requests/{id}` | 寄件请求详情 | 是 |
| 6 | PATCH | `/delivery-requests/{id}` | 修改寄件请求 | 是 |
| 7 | POST | `/delivery-requests/{id}/cancel` | 取消寄件请求 | 是 |
| 8 | POST | `/routes` | 发布承运路线 | 是 |
| 9 | GET | `/routes/{id}` | 承运路线详情 | 是 |
| 10 | GET | `/routes/mine` | 我发布的路线 | 是 |
| 11 | POST | `/routes/{id}/close` | 关闭路线 | 是 |
| 12 | GET | `/orders/mine` | 我的订单列表 | 是 |
| 13 | GET | `/orders/{id}` | 订单详情 | 是 |
| 14 | GET | `/health` | 健康检查 | 否 |

**本期不做**（前端没画入口，不要实现）：
- 修改密码
- 上传头像
- 推送通知
- 在线支付（产品明确「现金线下结算」）

---

## 一条最重要的约束

**`senderId` / `carrierUserId` / `status` / `orderId` / `createdAt` 这些字段，客户端提交了也要忽略。**

身份必须**从 token 推导**，不能信客户端传的 ID。这不是防御性编程，是唯一的正确做法——否则任何人改一个 ID 就能冒充别人下单。

PRD M-04 §5.2 和 M-06 §6.3 都明确写了这条。

---

## 验证清单（交付前自查）

- [ ] 注册后能登录，返回的 token 能访问 `/users/me`
- [ ] 不带 token 访问 `/users/me` → 401 + `UNAUTHENTICATED`
- [ ] token 乱写 → 401，不是 500
- [ ] 提交寄件请求缺必填字段 → 400 + `fieldErrors` 指明哪个字段
- [ ] 客户端传 `senderId` 被忽略（数据库里是 token 对应的用户）
- [ ] 订单列表分页：第一页返回 `nextCursor`，用它请求第二页不重复
- [ ] 同一条订单，用户 A 查不到用户 B 的（越权测试）
- [ ] 500 响应里没有堆栈信息
- [ ] 金额返回是字符串 `"18.00"` 不是数字 `18`
- [ ] 时间返回带 `+08:00`
