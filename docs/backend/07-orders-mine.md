# 我的订单 / 历史

返回当前用户参与的全部订单（我发的 + 我接的），支持按关系与状态组服务端过滤，页码分页，最新在前。

## 接口清单

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/orders/mine` | 当前用户参与的订单列表，`created_at` 倒序分页；含已取消的订单 |

**相关但不在本文件**：`PATCH /orders/{id}/status`、`POST /orders/{id}/cancel` 见 `06-order-status.md`。本接口只读，不写任何表。

**时间格式**：本文所有时间一律 ISO 8601 **UTC，带 `Z`**（`BACKEND-SPEC.md` §5.3）。**禁止返回本地时区偏移**（如 `+08:00`）或 Unix 时间戳数字——偏移写法与 `Z` 都能被客户端解析成同一时刻，但语义只有一个是对的：出现偏移就分不清服务端存的是本地时间还是 UTC。

## GET /orders/mine — 我的订单

### 请求

**鉴权**：必须登录，`Authorization: Bearer <access_token>`。

| 字段 | 类型 | 必填 | 说明 | 约束 |
|---|---|---|---|---|
| `relationship` | string | 否 | 关系过滤 | `all` / `sent` / `carried`，大小写敏感；默认 `all` |
| `group` | string | 否 | 状态组过滤 | `all` / `pending` / `active` / `completed`，大小写敏感；默认 `all` |
| `page` | integer | 否 | 页码 | ≥ 1，从 1 开始；默认 1 |
| `pageSize` | integer | 否 | 每页条数 | 1–20，默认 20；**> 20 时强制截断为 20，不报错** |

```
GET /orders/mine?relationship=sent&group=completed&page=2&pageSize=20
Authorization: Bearer <access_token>
```

**本接口不接受** `userId` / `senderId` / `carrierId` 之类的身份参数；传了也**静默忽略**。「我是谁」只能从 token 推导（§4.4）——客户端能指定查别人，就是越权漏洞。

`relationship` 的语义：

| 值 | 条件 |
|---|---|
| `sent` | `sender_user_id = 当前用户`，我发布的单 |
| `carried` | `carrier_user_id = 当前用户`，我接的单 |
| `all` | 两者任一成立（`OR`）；省略时的等价行为 |

`group` 与 `status` 的映射，后端按这张表过滤，不要自己重新定义：

| 值 | 含哪些状态 |
|---|---|
| `pending` | `PENDING` |
| `active` | `ACCEPTED`、`PICKED_UP`、`IN_TRANSIT` |
| `completed` | `DELIVERED`、`CANCELLED` |
| `all` | 全部六个 |

> **`CANCELLED` 属于 `completed`，不属于 `pending`。** 已取消的订单结束了，它不是在等什么；放进 `pending` 会让「待处理」列表堆满已结束的单，用户永远清不掉。

### 响应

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
      "totalAmount": null,
      "deliveredAt": null,
      "request": {
        "requestId": "1",
        "parcelName": "Contract envelope",
        "parcelType": "DOCUMENT",
        "weightKg": 1,
        "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
        "specialHandling": ["NO_FRAGILE"],
        "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
        "expectedPickupWindow": { "start": "2026-12-02T08:00:00Z", "end": "2026-12-02T12:00:00Z" },
        "createdAt": "2026-12-01T02:15:00Z"
      }
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

空结果同样是 `200`：

```json
{ "items": [], "page": 1, "pageSize": 20, "total": 0 }
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `items` | array | 列表项。可为空数组，**空数组不是错误** |
| `page` | integer | ≥ 1，回显请求值 |
| `pageSize` | integer | 1–20，硬上限；被截断时回显 20 |
| `total` | integer | 满足 `relationship` + `group` 条件的总条数（不是本页条数），≥ 0 |
| `items[].orderId` / `items[].requestId` | string | 订单 ID / 请求 ID |
| `items[].status` | string | 六个状态值之一 |
| `items[].hasCandidates` | boolean | 派生标志：`EXISTS (SELECT 1 FROM matching_records WHERE request_id = ...)`。不是状态，不参与流转判断 |
| `items[].carrierId` | string \| null | `PENDING` / `CANCELLED` 时为 `null`，其余必非空 |
| `items[].senderId` | string | 服务端派生，客户端不可提交 |
| `items[].createdAt` | string | ISO 8601 UTC |
| `items[].suggestedPrice` | object \| null | `{cents, currencyCode}` 整数分；路线服务失败或未定价时为 `null` |
| `items[].totalAmount` | object \| null | **订单金额** `{cents, currencyCode}`，口径同权威 §5.4。**`PENDING` 时必为 `null`**；非空时等于 `suggestedPrice`。为 `null` 时**不得当 `0`**，也不得用 `suggestedPrice` 顶替。承运方侧同名，**字段名不得叫 `earnings`** |
| `items[].deliveredAt` | string \| null | 送达时刻，ISO 8601 UTC；未送达为 `null`（字段必有，值可空） |
| `items[].request` | object | 请求实体，字段见下表 |
| `request.parcelName` | string | 包裹名称 |
| `request.parcelType` | string | `DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL` |
| `request.weightKg` | integer | 重量（kg），> 0 |
| `request.dimensionsCm` | object | `{length, width, height}`，单位 cm，三者均 > 0 |
| `request.specialHandling` | string[] | 该包裹**不能承受**的条件：`NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT`；可为空数组 |
| `request.pickup` / `request.destination` | object | `{latitude, longitude, label}`，`label` 可选 |
| `request.expectedPickupWindow` | object | `{start, end}`，ISO 8601 UTC，`end > start` |
| `request.createdAt` | string | ISO 8601 UTC |

`items` 元素 = 订单摘要（8 个字段，与创建响应、状态更新响应完全一致，附录 C）+ `request` 子对象；不会有第二个形状。

### 业务规则

按下列顺序判定，任一不通过即返回对应错误码，不再往下判：

1. **鉴权**：无 token / token 无效或过期 / 用户不存在 → `401 UNAUTHENTICATED`。
2. **参数格式校验**：`page < 1`、`pageSize < 1`、任一带小数（`1.5`）→ `400 VALIDATION_FAILED`，`fieldErrors` 指向具体参数。`pageSize > 20` **不报错**，截断为 20 后继续。
3. **取当前用户**：`userId` 只从 JWT 的 `sub` 取；查询参数里的任何用户 ID 一律忽略，不报错。
4. **强制过滤（安全底线）**：基础条件是

   ```sql
   WHERE (o.sender_user_id = :currentUserId OR o.carrier_user_id = :currentUserId)
   ```

   再叠加 `relationship` 与 `group` 的条件。**绝不能**返回与该用户无关的订单——即使请求里夹带了别人的 ID。这条只能由 SQL 完成，不能先取全量再由客户端过滤。
5. **状态组条件**：`group=pending` → `status = 'PENDING'`；`active` → `status IN ('ACCEPTED','PICKED_UP','IN_TRANSIT')`；`completed` → `status IN ('DELIVERED','CANCELLED')`；`all` → 不加条件。关系与分组条件是 `AND` 关系。
6. **排序（必须稳定）**：`ORDER BY o.created_at DESC, o.order_id DESC`。
   - 权威文档只写 `created_at DESC`，但 `created_at` 是毫秒精度，**同一毫秒创建的多条订单时间戳可能完全相同**（并发创建、批量导入、测试数据）。
   - 只按 `created_at` 排序时，数据库对相等行的返回顺序不保证稳定：第 1 页与第 2 页的边界可能把同一行算两次、或漏掉一行，客户端翻页就会看到重复项或丢项。
   - 因此必须加唯一列兜底 `order_id DESC`，组合成全序，翻页才可重复；索引按这个组合建，别让排序走 filesort。
7. **总数**：`total` 用 `COUNT(*)` 配**与列表完全相同的 `WHERE`**（同用户、同 `relationship`、同 `group`）。两条 SQL 条件不一致时会出现「总共 3 条却翻不到第 3 条」。
8. **分页**：`LIMIT :pageSize OFFSET (:page - 1) * :pageSize`。`page` 超过末页不是错误——返回 `items: []`、`total` 不变，仍是 `200`。
9. **派生 `hasCandidates`**：实时按 §3.3 的 `EXISTS` 计算，不读冗余列、不读缓存。它必须与 `matching_records` 一致，且**只用于显示**。
10. **只读**：本接口不写表、不加锁、不触发状态流转；数据源只认 MySQL，Redis 只能是带 TTL、丢了能穿透回 MySQL 的加速层（§8.7）。

### 错误码

| 码 | 触发条件 | 处理建议 |
|---|---|---|
| `VALIDATION_FAILED` | `page < 1`、`pageSize < 1`、带小数等格式非法 | 按 `fieldErrors` 修；页码超过末页**不是** 400 |
| `UNAUTHENTICATED` | 无 token / token 无效 / 过期 / 用户不存在 | 清本地会话，回登录页 |
| `INTERNAL_ERROR` | 未预期异常 | 通用提示 + 重试；响应体不含堆栈、SQL、类名 |

`200` 不是「错误码」，但两条行为要明确：**空结果返回 `200 + items: []`**，不是 `404`；**`pageSize` 超限截断返回 `200`**，不是 `400`。

## 依赖

- `06-order-status.md`：取消只改状态不删行，所以本接口仍能查到 `CANCELLED`；状态变更会改变 `group` 归属
- `05-delivery-accept.md`：接单写入 `carrier_user_id` 后，该单才进入承运方的 `carried` 列表
- 权威建表语句：`docs/api/BACKEND-SPEC.md` §3.1（`orders` 表与索引）
- 上游约定：[后端总览](README.md)
- 权威定义：`docs/api/BACKEND-SPEC.md` §5.6 / §7.10 / 附录 C（冲突时以它为准）

---

## 附：实现方必须知道但模板容纳不下的内容

正规模板不含此节，但以下三块必须让实现方知道，否则会去猜。

**一、数据一致性要求**

| 机制 | 要求 | 为什么 |
|---|---|---|
| 过滤在服务端 | `WHERE sender = me OR carrier = me` 由 SQL 完成 | 客户端过滤 = 数据先泄漏再隐藏 |
| 同条件计数 | 列表与 `COUNT(*)` 用同一组 `WHERE` | 否则 `total` 与可翻页条数对不上 |
| 稳定排序 | `created_at DESC, order_id DESC` | 时间戳相等时翻页会重复/漏项 |
| 取消后仍可见 | 取消只改 `status`，不删行 | 历史必须可查，`group=completed` 能筛出 `CANCELLED` |
| 派生字段不落库 | `hasCandidates` 实时 `EXISTS` | 冗余列会与 `matching_records` 漂移 |
| 归属与状态一致 | `carrierId` / `status` 满足附录 C 不变式 | 取消置空 `carrier_user_id` 后，`CANCELLED` 一定 `carrierId = null` |

**二、验收自测清单**

- [ ] 不传参数：返回该用户参与的全部订单，`page=1`、`pageSize=20`
- [ ] `relationship=sent` 只含我发的、`carried` 只含我接的、`all` 是两者并集
- [ ] `group=pending` 只含 `PENDING`；`active` 含三个中间状态；`completed` 含 `DELIVERED` / `CANCELLED`
- [ ] **`CANCELLED` 不出现在 `pending`，出现在 `completed`**
- [ ] 新用户：`200 + items: [] + total: 0`（不是 404）
- [ ] 构造 A、B 两个用户各 3 单：A 的响应 0 条属于 B；请求加 `?userId=B` 也不出现
- [ ] `pageSize=50` → 最多 20 条且响应 `pageSize=20`；`pageSize=0` → 400
- [ ] 25 单：`page=1` 20 条、`page=2` 5 条、`page=3` 空数组且 `total=25`
- [ ] **同一毫秒创建 3 单**：连续翻页两次结果一致，无重复无遗漏
- [ ] 取消一单后 `group=completed` 能查到它，`status=CANCELLED`、`carrierId=null`
- [ ] 被取消的单不再出现在原承运方的 `carried` 里，仍在寄件方的 `sent` 里
- [ ] 响应元素字段集与创建响应/状态更新响应完全一致（快照锁定，不用 `containsAll`）
- [ ] 金额是 `{cents, currencyCode}` 整数分，时间是 UTC 带 `Z`
- [ ] 无 token → 401；token 乱写 → 401，不是 500
- [ ] 空结果与有结果共用同一信封（`items` / `page` / `pageSize` / `total`）

**终态与「查看匹配」入口**：`DELIVERED` / `CANCELLED` 是终态，本接口仍返回它们（`group=completed`），但详情匹配入口只在 `PENDING` 存在——终态单进详情**没有**「查看匹配」按钮，历史候选也不回放。`group` / `relationship` 非法枚举值（`group=Foo`、`relationship=foo`）本期按 `400 VALIDATION_FAILED` 处理（指向参数本身），与分页参数越界同口径；此口径须与 SPEC §5.6 同步，见文末「未覆盖」表既有条目。

**三、未覆盖 / 待契约确认**

| 项 | 说明 |
|---|---|
| `counterpartyPhone`（对方电话） | **权威契约里没有这个字段**：§7.10 的 `items` 只有订单摘要 + `request`，不含任何姓名/电话；`BACKEND-SPEC.md` 全文也没有任何电话字段。**本接口不得自行加**。若产品确需，先写进 §7.10 再实现，且只允许掩码形态 `011****5390` —— 任何响应、日志、错误文案都不许出现完整号码 |
| 非法枚举值（`relationship=foo`、`group=Foo`） | 权威文档的受控失败只有 401，未定义该情形。建议按 §5.9 返回 `400 VALIDATION_FAILED` 并指向具体参数，但需先补进 SPEC 再实现，否则就是自造契约 |
| 关键字搜索 / 时间范围 / 状态精确筛选 | 当前契约只支持 `relationship` / `group` / 分页。`api-11-orders.md` 里的 `keyword` / `from` / `to` / `cursor` 是旧稿，**不在权威契约内**，不要照它实现 |
| 订单详情 / 状态时间线 | 没有 `GET /orders/{id}`，也没有历史查询接口；列表只给当前状态 |
