# 我的订单 / 历史

一个读接口：`GET /orders/mine` 返回当前用户参与的全部订单（我发的 + 我接的），支持按关系、状态组服务端过滤，按页码分页，最新在前。

> **依据**：`docs/api/BACKEND-SPEC.md` §7.10、§5.6（分页与列表项结构）、§5.6.1、附录 C（订单摘要不变式）。
> 本文件是它的展开，冲突时以 `BACKEND-SPEC.md` 为准。
> 相关但**不是本文件**的接口：`PATCH /orders/{id}/status`、`POST /orders/{id}/cancel` 见 [`06-order-status.md`](06-order-status.md)。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | /orders/mine | 当前用户参与的全部订单，按 `createdAt` 倒序分页 |

---

## GET /orders/mine

### 请求

**鉴权**：必须登录，`Authorization: Bearer <access_token>`。**成功**：`200`。

#### 查询参数

| 参数 | 类型 | 必填 | 默认 | 取值 |
|---|---|---|---|---|
| `relationship` | string | 否 | `all` | `all` / `sent` / `carried`（大小写敏感，小写） |
| `group` | string | 否 | `all` | `all` / `pending` / `active` / `completed`（大小写敏感，小写） |
| `page` | integer | 否 | 1 | ≥ 1 |
| `pageSize` | integer | 否 | 20 | 1–20 |

```
GET /orders/mine?relationship=sent&group=completed&page=2&pageSize=20
Authorization: Bearer <access_token>
```

**本接口不接受** `userId` / `senderId` / `carrierId` 之类的身份参数。传了也**静默忽略**——「我是谁」只能从 token 推导（§4.4）。客户端能指定查别人，就是越权漏洞。

#### `relationship` 的语义

| `relationship` | 含义 |
|---|---|
| `sent` | `sender_user_id = 当前用户` —— 我发布的单 |
| `carried` | `carrier_user_id = 当前用户` —— 我接的单 |
| `all` | 两者任一成立（`OR`） |

- 省略时等价于 `all`，返回该用户参与的全部订单。
- **为什么三个值都支持**：列表页顶部是 Sender / Carrier 两个 tab，两个 tab 分别对应 `sent` / `carried`；`all` 用于「全部订单」汇总或通知跳转。
- 注意 `carried` 与状态有关：取消会把 `carrier_user_id` 置回 `NULL`（见 `06-order-status.md`），所以**一单从 `ACCEPTED` 被取消后，它就不再出现在原承运方的 `carried` 列表里**，但仍出现在寄件方的 `sent` 列表里（`status = CANCELLED`）。归属历史在 `order_status_history` 里，不在 `orders.carrier_user_id` 上。

#### `group` 与 `status` 的映射

| `group` | 含哪些状态 |
|---|---|
| `pending` | `PENDING` |
| `active` | `ACCEPTED`、`PICKED_UP`、`IN_TRANSIT` |
| `completed` | `DELIVERED`、`CANCELLED` |
| `all` | 全部六个 |

> **`CANCELLED` 属于 `completed`，不属于 `pending`。** 已取消的订单结束了，它不是在等什么。把 `CANCELLED` 放进 `pending` 会让「待处理」列表里堆满已经结束的单，用户永远清不掉。
>
> 这条同时说明：**取消不删记录**。`GET /orders/mine` 必须能查到 `status = CANCELLED` 的订单，`group=completed` 要能把它筛出来。

两个参数都必须**服务端过滤**，不能只靠客户端分组后再筛：分页发生在服务端，客户端先取一页再筛会让 `total` 与页内容对不上。省略时都等价于 `all`。

#### 分页

- 页码分页，不是游标：`page`（从 1 开始）、`pageSize`（1–20，默认 20）。
- **`pageSize > 20` 时服务端强制截断为 20，不返回错误**（§5.6）。响应里回显的是截断后的值（`pageSize: 20`），客户端据此校正本地状态。
- `page < 1`、`pageSize < 1`、非整数（`1.5`）→ 400 `VALIDATION_FAILED`（按 §5.9 通用校验规则）。
- `page` 超过末页不是错误：返回 `items: []`、`total` 不变，仍是 `200`。

### 响应

#### 成功响应 `200`

```json
{
  "items": [
    {
      "orderId": "1",
      "requestId": "1",
      "status": "PENDING",
      "hasCandidates": true,
      "carrierId": null,
      "senderId": "1",
      "createdAt": "2026-12-01T02:15:00Z",
      "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
      "request": {
        "requestId": "1",
        "parcelName": "Contract envelope",
        "parcelType": "DOCUMENT",
        "weightKg": 1,
        "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
        "specialHandling": ["NO_FRAGILE"],
        "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
        "expectedPickupWindow": {
          "start": "2026-12-02T08:00:00Z",
          "end": "2026-12-02T12:00:00Z"
        },
        "createdAt": "2026-12-01T02:15:00Z"
      }
    },
    {
      "orderId": "2",
      "requestId": "2",
      "status": "ACCEPTED",
      "hasCandidates": true,
      "carrierId": "2",
      "senderId": "1",
      "createdAt": "2026-12-01T03:40:00Z",
      "suggestedPrice": { "cents": 2400, "currencyCode": "MYR" },
      "request": {
        "requestId": "2",
        "parcelName": "Laptop charger",
        "parcelType": "ELECTRONICS",
        "weightKg": 2,
        "dimensionsCm": { "length": 20, "width": 15, "height": 8 },
        "specialHandling": [],
        "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 2.7456, "longitude": 101.7072, "label": "KLIA Terminal 1" },
        "expectedPickupWindow": {
          "start": "2026-12-02T09:00:00Z",
          "end": "2026-12-02T15:00:00Z"
        },
        "createdAt": "2026-12-01T03:40:00Z"
      }
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 2
}
```

**排序**：`created_at DESC`（最新在前）。

#### 空结果 `200`

```json
{ "items": [], "page": 1, "pageSize": 20, "total": 0 }
```

> 空历史是正常状态，不是错误。必须返回 `200`。
>
> **「没有订单」和「用户不存在」是两件事**：前者是 `200 + items: []`（一个刚注册的用户本来就没有单）；后者根本走不到这个接口——token 里的用户不存在就是 `401 UNAUTHENTICATED`。返回 `404` 会让客户端把「新用户」当成「出错」，无谓地弹错误提示。

#### 分页信封与列表项字段

信封固定 4 个字段，任何列表接口都一样（§5.6）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `items` | array | 可为空数组。**空数组不是错误** |
| `page` | integer | ≥ 1，从 1 开始；回显请求值 |
| `pageSize` | integer | 1 ≤ pageSize ≤ **20**（硬上限，服务端强制；被截断时回显 20） |
| `total` | integer | 满足 `relationship` + `group` 条件的总条数，≥ 0；不是本页条数 |

`items` 元素 = **订单摘要**（8 个字段，与创建响应、状态更新响应完全一致，§5.6.1 / 附录 C）+ **`request` 子对象**：

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `orderId` | string | 否 | 订单 ID |
| `requestId` | string | 否 | 对应的寄件请求 ID |
| `status` | string | 否 | 六个状态值之一 |
| `hasCandidates` | boolean | 否 | **派生标志**，不是状态：`EXISTS (SELECT 1 FROM matching_records WHERE request_id = ...)` |
| `carrierId` | string | **是** | `PENDING` / `CANCELLED` 时为 `null`，其余必非空 |
| `senderId` | string | 否 | 服务端派生，客户端不可提交 |
| `createdAt` | string | 否 | ISO 8601 UTC，如 `2026-12-01T02:15:00Z` |
| `suggestedPrice` | object | **是** | `{cents, currencyCode}`，路线服务失败或未定价时为 `null` |
| `request` | object | 否 | 请求实体，字段见下表 |

`request` 子对象（结构见 `BACKEND-SPEC.md` §7.3 的 `request`）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `requestId` | string | 请求 ID |
| `parcelName` | string | 包裹名称 |
| `parcelType` | string | `DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL` |
| `weightKg` | integer | 重量（kg），> 0 |
| `dimensionsCm` | object | `{length, width, height}`，单位 cm，三者均 > 0 |
| `specialHandling` | string[] | 该包裹**不能承受**的条件：`NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT`；可为空数组 |
| `pickup` | object | `{latitude, longitude, label}`，`label` 可选 |
| `destination` | object | `{latitude, longitude, label}`，`label` 可选 |
| `expectedPickupWindow` | object | `{start, end}`，ISO 8601 UTC，`end > start` |
| `createdAt` | string | ISO 8601 UTC |

不变式（实现与测试都必须成立，附录 C）：

- `carrierId !== null` ⟺ `status ∈ {ACCEPTED, PICKED_UP, IN_TRANSIT, DELIVERED}`
- `carrierId === null` ⟺ `status ∈ {PENDING, CANCELLED}`
- `hasCandidates === true` **不蕴含**任何状态变化；`PENDING` + `hasCandidates=true` 是正常组合
- `status === 'DELIVERED'` 或 `'CANCELLED'` ⟹ 不可再流转

### 业务规则

1. **鉴权**：无 token / token 无效或过期 → 401 `UNAUTHENTICATED`。
2. **参数校验**：`page` / `pageSize` 非整数或越界 → 400 `VALIDATION_FAILED`；`pageSize > 20` **不报错**，截断为 20。
3. **身份只从 token 推导**：所有过滤都以 `JWT.sub` 为当前用户；不接受查询参数里的任何用户 ID。
4. **强制过滤**（安全底线，§7.10）：

   ```sql
   WHERE (sender_user_id = :currentUserId OR carrier_user_id = :currentUserId)
   ```

   再加 `relationship` 与 `group` 的条件。**绝不能**返回与该用户无关的订单，即使请求里夹带了别人的 ID。
5. **排序必须稳定**：`ORDER BY created_at DESC, order_id DESC`。

   - 权威文档只写了 `created_at DESC`；但 `created_at` 是 `DATETIME(3)`，**同一毫秒创建的多条订单时间戳可能完全相同**（批量导入、并发创建、测试数据）。
   - 只按 `created_at` 排序时，数据库对「相等行」的返回顺序不保证稳定：第 1 页和第 2 页的边界可能把同一行算两次、或漏掉一行，客户端翻页就会看到重复项或丢项。
   - 因此**必须**加唯一列兜底：`order_id DESC`（或 `id DESC`）。`order_id` 唯一，组合排序得到全序，翻页才是可重复的。
   - 索引按这个组合建，别让排序走 filesort：`(created_at DESC, order_id DESC)`。
6. **`total` 与页内容用同一组条件**：`total` 用 `COUNT(*)` 配 **与列表相同的 `WHERE`**（同 `relationship`、同 `group`、同用户）。两条 SQL 条件不一致时，界面会出现「总共 3 条，但翻不到第 3 条」。
7. **`hasCandidates` 实时派生**，不读冗余列、不缓存：它必须与 `matching_records` 一致，且**只用于显示**，不参与任何状态判断。
8. **数据源只认数据库**：`GET /orders/mine` 不能以 Redis 为数据源（§8.7）。缓存只能是带 TTL、丢了也能回源 MySQL 的加速层。
9. **只读**：本接口不写任何表，不加锁，不触发状态流转。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| 200 | 查询成功（含空列表） | 渲染；空列表显示空态，不弹错误 |
| 400 `VALIDATION_FAILED` | `page < 1`、`pageSize < 1`、非整数（`1.5`）等格式非法 | 按 `fieldErrors` 修；页码越界（超过末页）**不是** 400 |
| 401 `UNAUTHENTICATED` | 无 token、token 无效/过期、用户不存在 | 清本地会话，回登录页 |
| 500 `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 重试；响应体不含堆栈、SQL、类名 |

`GET /orders/mine` 在权威文档里的受控失败**只有 401**（§7.0）。非法枚举值（如 `relationship=foo`）的处理未在权威文档写明，见「已知限制」。

```json
{ "status": 401, "code": "UNAUTHENTICATED", "message": "Missing or invalid authentication token." }
```

---

## 数据一致性

| 机制 | 要求 | 为什么 |
|---|---|---|
| 过滤在服务端 | `WHERE sender = me OR carrier = me` 由 SQL 完成 | 客户端过滤 = 数据先泄漏再隐藏 |
| 同条件计数 | 列表与 `COUNT(*)` 用同一组 `WHERE` | 否则 `total` 与可翻页数不匹配 |
| 稳定排序 | `created_at DESC, order_id DESC` | 时间戳相等时翻页会重复/漏项 |
| 取消后仍可见 | 取消只改 `status`，不删行 | 历史必须可查；`group=completed` 能筛出 `CANCELLED` |
| 派生字段不落库 | `hasCandidates` 实时 `EXISTS` | 冗余列会与 `matching_records` 漂移 |
| 归属与状态一致 | `carrierId` 与 `status` 满足附录 C 不变式 | 取消置空 `carrier_user_id` 后，`CANCELLED` 一定 `carrierId = null` |
| 唯一权威是 MySQL | Redis 只做可穿透缓存 | 缓存丢失后系统必须仍正确 |

## 验证清单

- [ ] 不传任何参数：返回该用户参与的全部订单，`page=1`、`pageSize=20`
- [ ] `relationship=sent` 只含我发的；`carried` 只含我接的；`all` 是两者并集
- [ ] `group=pending` 只含 `PENDING`；`active` 含 `ACCEPTED`/`PICKED_UP`/`IN_TRANSIT`；`completed` 含 `DELIVERED`/`CANCELLED`
- [ ] **`CANCELLED` 不出现在 `pending`，出现在 `completed`**
- [ ] 新用户：`200` + `items: []` + `total: 0`（**不是 404**）
- [ ] 构造 A、B 两个用户各 3 单：A 的响应里 B 的订单 0 条；请求里加 `?userId=B` 也不出现
- [ ] `pageSize=50` → 返回最多 20 条，且响应 `pageSize = 20`；`pageSize=0` → 400
- [ ] 造 25 单：`page=1` 20 条、`page=2` 5 条、`page=3` 空数组且 `total = 25`
- [ ] **同一毫秒创建 3 单**：连续翻页两次结果一致，无重复无遗漏（排序兜底生效）
- [ ] 取消一单后：`group=completed` 能查到它，`status = CANCELLED`、`carrierId = null`
- [ ] `carried` 列表里，被取消的单（原承运方视角）已不出现；寄件方的 `sent` 里仍在
- [ ] 响应元素字段集与创建响应/状态更新响应**完全一致**（快照锁定，不用 `containsAll`）
- [ ] 金额是 `{cents, currencyCode}` 整数分，时间是 UTC 带 `Z`，不是浮点、不是本地时区
- [ ] 无 token → 401 `UNAUTHENTICATED`；token 乱写 → 401，不是 500
- [ ] 空结果与有结果共用同一响应结构（`items` / `page` / `pageSize` / `total`）

## 已知限制

- **`counterpartyPhone`（对方电话）不在本接口的权威契约里。** `BACKEND-SPEC.md` §7.10 的 `items` 元素只有订单摘要 + `request`，没有任何姓名或电话字段；`db-schema.sql` 的 `orders.contact_phone_encrypted` 注释写着「API 返回时解密；日志与错误响应里绝不出现」，但没说在哪个接口返回。两份文档之间缺了落点。
  - **本接口不得自行加这个字段**——加字段就是改契约，归契约负责人（Lead 后端）。
  - 若产品确需展示对方电话，正确顺序是：先写进 `BACKEND-SPEC.md` §7.10，再实现；且**只允许掩码形态** `011****5390`（保留前 3 位与后 4 位，中间固定 4 个 `*`），**任何响应、日志、错误文案都不允许出现完整号码**。完整号码只在服务端需要拨号时解密，且不随列表返回。
  - 在契约更新前，客户端拿不到对方电话；不要用「客户端自己拼」或「另一个接口偷偷带」绕过去。
- **非法枚举值（`relationship=foo`、`group=Foo`）的处理未在权威文档定义。** 建议按 §5.9 返回 400 `VALIDATION_FAILED` 并指向具体参数，但需先补进 `BACKEND-SPEC.md` 再实现，否则就是自造契约。
- 没有关键字搜索、时间范围筛选、状态精确筛选：当前接口只支持 `relationship` / `group` / 分页。`docs/backend/api-11-orders.md` 里的 `keyword` / `from` / `to` / `cursor` 那一套属于旧稿，**不在权威契约内**，不要照它实现。
- 没有订单详情接口聚合：时间线（`order_status_history`）没有对外查询接口，列表只给当前状态。

## 依赖

- [`06-order-status.md`](06-order-status.md)：取消后订单仍出现在本列表，`CANCELLED` 归 `completed`；状态变更会改变 `group` 归属。
- [`05-delivery-accept.md`](05-delivery-accept.md)：接单写入 `carrier_user_id` 后，该单才进入承运方的 `carried` 列表。
- [`db-schema.sql`](db-schema.sql)：`orders` 表与 `(sender_user_id, created_at)`、`(carrier_user_id, created_at)`、`(created_at DESC, id DESC)` 索引；`matching_records` 用于派生 `hasCandidates`。
- 上游约定：[后端总览](README.md) · 权威定义 [`BACKEND-SPEC.md`](../api/BACKEND-SPEC.md) §5.6 / §7.10 / 附录 C
