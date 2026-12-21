# 12 · 测试与验收（Testing）

> 负责：后端实现者的自测与联调验收标准。
> 本文是**可执行清单**：每条都是「怎么造、期望什么、为什么」。

**权威关系**：本目录为当前唯一权威。
**通用约定**见 `README.md` / `00-conventions.md`。

---

## 职责边界

| 本文件负责 | 不负责 |
|---|---|
| 环境门槛、测试数据要求 | 各接口的字段定义（见各功能文档） |
| 每域的必测清单 | 客户端单元测试（在 `mobile_app/`） |
| 并发、事务、安全用例 | CI 流水线配置 |
| 契约示例校验方式 | 性能压测方案（只给建议） |

---

## 1. 环境门槛（不满足就别开始测）

| 项 | 要求 | 为什么 |
|---|---|---|
| 数据库 | **MySQL ≥ 8.0.16** | 低于此版本 `CHECK` 约束被**静默忽略**，`ck_orders_carrier_state` 之类等于不存在，测试会假绿 |
| 集成测试 DB | **真实 MySQL**（本地实例或 Testcontainers） | **不要用 H2**：H2 不校验 `CHECK`、`ENUM`、唯一索引的语义差异、`ON UPDATE CURRENT_TIMESTAMP`，测出来的通过不算数 |
| 字符集 | `utf8mb4` / `utf8mb4_0900_ai_ci` | 邮箱大小写不敏感判重、中文备注 |
| 时区 | 服务端进程 `TZ=UTC`，DB 连接 `time_zone='+00:00'` | 否则 `DATETIME` 读出来带本地偏移，序列化时又加一次 |
| JVM / 运行时 | 按项目实现语言固定版本 | — |
| Redis | 6+（若做限流/缓存） | 非权威数据源，丢了不能影响正确性 |

**验证 MySQL 版本真的支持 CHECK**：

```sql
SELECT VERSION();                       -- 必须 >= 8.0.16
INSERT INTO orders (...) VALUES (...);   -- 故意违反 ck_orders_carrier_state
-- 期望：ERROR 3819 (HY000): Check constraint 'ck_orders_carrier_state' is violated.
```

> 如果这条 INSERT **成功了**，说明 CHECK 没生效（版本低或表建法不对）——**这时所有依赖约束的测试都是假的**，先修环境。

---

## 2. 测试数据与隔离

- 每个测试用独立事务或独立库，**不共享状态**。
- 固定种子数据（用户、请求、订单、路线各若干），ID 用可预期的格式便于断言。
- **时间用可控时钟**（注入 `Clock`），不要 `sleep`；测试里禁止真实等待。
- 每个用例断言**具体值**，不只断言「不崩溃」。

---

## 3. 每域必测清单

### 3.1 认证（`01-auth-session.md`）

- [ ] 注册成功 → 201，**无 `token` 字段**，`email` 已归一化（大写输入 → 小写回显）
- [ ] 注册重复邮箱 → 409 `EMAIL_ALREADY_REGISTERED`
- [ ] 注册缺字段 / 密码太短 / 邮箱格式错 → 400 + `fieldErrors`，每项只有 `field` + `message`
- [ ] 注册密码 72 字节边界：71 字节通过、73 字节 400
- [ ] 注册字段格式错且邮箱已存在 → **400（格式先于查重）**，不是 409
- [ ] 并发注册同一邮箱（两线程）→ 恰好 1 个 201、1 个 409，**不出现 500**
- [ ] 登录成功 → 200，含 `token` / `userId` / `displayName`
- [ ] 登录邮箱不存在 vs 密码错 → **两条响应体逐字节相同**，且**耗时差异 < 阈值**（见下）
- [ ] token 缺失 / 乱写 / 过期 / 用户已删 → 全部 401 `UNAUTHENTICATED`，码与文案一致

**防枚举的耗时测试**（最容易做成假测试）：

```
对同一邮箱：100 次「密码错」 vs 100 次「邮箱不存在」，比较中位耗时
期望：差异在 20% 以内（dummy hash 让两条路径都跑一次 BCrypt）
```

如果「邮箱不存在」明显更快，就是漏了 dummy hash 比对。

### 3.2 寄件（`02-sender-requests.md`）

- [ ] 创建成功 → 201，`request` + `order`（`status=PENDING`）+ `routeStatus`
- [ ] 客户端伪造 `senderId` / `status` / `suggestedPrice` → **被静默忽略**，落库值仍由服务端定
- [ ] 时间窗 `end <= start` → 400；`start` 在过去 → 400
- [ ] 坐标越界（纬度 91）→ 400
- [ ] 路线服务失败 → **仍 201**，`suggestedPrice: null`，`routeStatus.result = FAILED` + `reason` + `retryable`
- [ ] 并发创建 10 条 → `orderId` / `requestId` **全部唯一**（编号并发安全）
- [ ] `available` 列表：只能看到 `PENDING` 且 `carrierId` 为空
- [ ] `available` 列表**不含**寄件人姓名/电话/详细地址行
- [ ] `available` 空结果 → 200 + `items: []`（**不是 404 / 204**）
- [ ] `available` `pageSize=50` → 实际返回 ≤20 且 `pageSize` 回显 20
- [ ] 详情：本人可看、无关方 → **404 `REQUEST_NOT_FOUND`**（不是 403）
- [ ] 详情：接单前 `counterpartyPhone` **不存在**；接单后才出现且是**掩码**

### 3.3 匹配四态（`04-matching.md` + `02`）

- [ ] `CANDIDATES`：有候选、按 `score` 严格降序（同分按 `carrierId` 升序）
- [ ] `NO_ELIGIBLE_CANDIDATE`：空态、`isRetryable=false`（**不是错误**）
- [ ] `ROUTE_SERVICE_FAILED`：四类 `reason` 各一例（`TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED`），均可重试
- [ ] 未知 `type` → 客户端报错（服务端不得返回四态之外的值）
- [ ] 候选**不含** `breakdown`（Q5：不下发打分分量）
- [ ] 候选**不含**真实电话

### 3.4 路线（`03-carrier-routes.md`）

- [ ] 发布成功 → 201，`status=ACTIVE`，`transportMode` 由 `vehicleCategory` 映射
- [ ] 同时传 `vehicleCategory` 与旧 `transportMode` → 以 `vehicleCategory` 为准
- [ ] `arrivalWindow.start < departureTime` → 400
- [ ] `departureTime` 在过去 → 400
- [ ] `capacityLiters = 0` / `5001` → 400
- [ ] `transportMode=bicycle` / `walking` → **400 `VALIDATION_FAILED`**，`fieldErrors[0].field = transportMode`
- [ ] `GET /routes/mine` 只返回自己的（传别人的 `carrierId` 被忽略）
- [ ] 关闭路线 → 200 `CLOSED`；**再关一次仍 200**（幂等）
- [ ] 别人关闭我的路线 → **403 `NOT_ROUTE_OWNER`**
- [ ] 收藏 → 200 `saved:true`；**再收藏仍 200 且 `savedAt` 不变**（幂等）
- [ ] 取消收藏 → 200 `saved:false`；**没收藏过也 200**（幂等）

### 3.5 接单并发（`05-accept.md`）

- [ ] 两个承运方同时接同一单 → **恰好一个 200，一个 409 `ORDER_ALREADY_ACCEPTED`**
- [ ] 409 响应带 `currentState`（如 `ACCEPTED`）
- [ ] 接不存在的请求 → 404
- [ ] 接自己的单 → **403 `CANNOT_ACCEPT_OWN_REQUEST`**
- [ ] 已取消的单 → 409
- [ ] 重复接单（同一人两次）→ 第二次 409（不是 200）

### 3.6 状态机（`06-orders.md`）

**6 对合法**必须全部通过：

- [ ] `PENDING → ACCEPTED`（由接受触发）
- [ ] `PENDING → CANCELLED`（寄件方）
- [ ] `ACCEPTED → PICKED_UP`（被指派承运方）
- [ ] `ACCEPTED → CANCELLED`（寄件方）
- [ ] `PICKED_UP → IN_TRANSIT`（被指派承运方）
- [ ] `IN_TRANSIT → DELIVERED`（被指派承运方）

**非法对**必须 409（不是 400、不是 500）：

- [ ] `PENDING → PICKED_UP`、`PENDING → DELIVERED`、`ACCEPTED → IN_TRANSIT`
- [ ] 跳级：`ACCEPTED → DELIVERED`
- [ ] 回退：`IN_TRANSIT → PICKED_UP`
- [ ] 同态：`ACCEPTED → ACCEPTED`
- [ ] 终态：`DELIVERED → *`、`CANCELLED → *`

**越权**必须 403：

- [ ] 非被指派承运方推进 → `403 NOT_ASSIGNED_CARRIER`
- [ ] 非寄件方取消 → `403 NOT_ORDER_SENDER`

- [ ] 已取件后取消 → 409
- [ ] 推进成功返回最新 `OrderDetailDTO` + 新 `history` 条目

### 3.7 订单列表（`06`）

- [ ] `group=pending` 只含 `PENDING`
- [ ] `group=active` 含 `ACCEPTED` / `PICKED_UP` / `IN_TRANSIT`
- [ ] `group=completed` 含 `DELIVERED` **与 `CANCELLED`**（取消归 completed）
- [ ] `relationship=sent` / `carried` / `all` 三态正确
- [ ] 分页：`page=2` 真的是第二页，不重复不丢项；`pageSize>20` 截断
- [ ] `total` 是过滤后的总数，不是全表数
- [ ] 排序：`createdAt` 降序、同值 `orderId` 升序

### 3.8 详情与时间线（`06`）

- [ ] `GET /orders/{id}`：本人（寄件/承运）可看；无关方 → 404
- [ ] `GET /orders/{id}/history`：时间线只追加、按时间升序、字段 `{fromStatus,toStatus,at,actorId?,note?}`
- [ ] 接单前 `carrier` 为 `null` 且无任何电话；接单后 `carrier.phone` 与 `counterpartyPhone` 同为掩码且值一致
- [ ] 取消原因是否写入 history `note`（口径需固定并断言）

### 3.9 进度卡数据来源（`08-progress-card.md`）

- [ ] 寄件 S1–S4：每格字段与实际订单一致（`status` / `hasCandidates` / `suggestedPrice` / `totalAmount` / `deliveredAt` / `carrierId`）
- [ ] 承运 C1–C4：同上 + 路线信息
- [ ] `milestoneIndex` 映射：`PENDING 0` / `ACCEPTED 1` / `PICKED_UP 2` / `IN_TRANSIT 2` / `DELIVERED 3`
- [ ] `IN_TRANSIT` 与 `PICKED_UP` **同为第 3 段**（不是 4）
- [ ] 进度卡与详情页对同一订单显示一致（取同一数据源，不是两套计算）

### 3.10 资料 / 通知 / 支付 / 地址（`09-profile-settings.md`）

- [ ] `GET /users/me` 不返回 `password` / `passwordHash` / `token`
- [ ] `PATCH /users/me` 改 `email` → 400；改 `isAdmin`（非管理员）→ 403
- [ ] `PATCH /users/me` 空 body `{}` → 200 原样
- [ ] 通知只返回自己的；别人的 `/read` → 404
- [ ] `/read` 幂等：`readAt` 不变
- [ ] 支付方式**不含完整卡号/CVV**（用正则扫响应体，断言没有 13–19 位连续数字）
- [ ] 地址：新增/改/删；别人的地址 → 404；`isDefault` 唯一
- [ ] 地址数超上限 → 400

### 3.11 Admin（`11-admin.md`）

- [ ] 非管理员 → 403 `ADMIN_ONLY`
- [ ] 无 token → 401
- [ ] 管理员 → 200；响应**不含** `password` / `token` / 完整电话
- [ ] `/admin/**` 下不存在任何写方法（用 `OPTIONS` 或路由清单断言）

---

## 4. 并发与事务用例

| 用例 | 造法 | 期望 |
|---|---|---|
| 两承运同时接单 | 两个线程对同一 `requestId` 同时 `POST /accept` | 1×200 + 1×409；订单只有一条承运方 |
| 重复推进状态 | 同一 `PATCH` 并发两次 | 1×200 + 1×409（不能两次都 200） |
| 取消与接单竞争 | 寄件方 `cancel` 与承运方 `accept` 同时 | 只有一个成功，另一个 409；**不能出现「已取消却仍有承运方」** |
| 注册同邮箱 | 两线程注册 | 1×201 + 1×409，无 500 |
| 创建请求并发 | 10 线程创建 | 编号全唯一，无死锁 |

**判定标准**：看**数据库最终状态**（不只看 HTTP 码）。例如接单竞争后：

```sql
SELECT order_id, carrier_user_id, status FROM orders WHERE order_id = '...';
-- 期望：恰好一行，carrier_user_id 非空，status = 'ACCEPTED'
```

---

## 5. 安全用例（客户端伪造）

对每个写接口都试一遍：请求体里塞 `senderId` / `carrierId` / `status` / `suggestedPrice` / `totalAmount` / `isAdmin` / `userId`。

- [ ] 全部被**静默忽略**（不报错、不落库）
- [ ] 落库值与服务端派生一致
- [ ] 用别人的 token 拿到的永远是别人的数据（不能通过传 ID 越权）
- [ ] 越权查看 → 404；越权写 → 403

---

## 6. 契约与格式用例

- [ ] **所有 JSON 示例可解析**：把文档里的每个 ```json 块抽出来 `json.loads`，全部成功
- [ ] 时间值全部匹配 `^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$`（**不接受 `+08:00` / `+00:00` / 无后缀**）
- [ ] 金额全部是 `{cents: int, currencyCode: str}` 对象（**不是** `"18.00"`、不是 `18.5`）
- [ ] 分页响应含 `items` / `page` / `pageSize` / `total`
- [ ] 错误信封：非 2xx 全部含 `status` / `code` / `message`；`fieldErrors` 元素**只有** `field` + `message`
- [ ] 500 响应**不含**堆栈、SQL、类名、文件路径
- [ ] `pageSize > 20` 一律截断为 20 并回显 20

**可直接用的示例校验脚本**：

```python
import json, re, pathlib

TS = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$")
bad = []
for f in pathlib.Path("docs/backend").glob("*.md"):
    for i, block in enumerate(re.findall(r"```json\n(.*?)```", f.read_text(), re.S), 1):
        try:
            json.loads(block)
        except json.JSONDecodeError as e:
            bad.append(f"{f}:{i} 解析失败 {e}")
print(bad or "全部 JSON 示例可解析")
```

---

## 7. 真机联调（`AppEnvironment` 切 `.live`）

客户端**默认 `.mock`**，必须显式改才走真后端：

| 项 | 做法 |
|---|---|
| 开关 | `AppEnvironment.mode = .live`（`OnwayApp/AppEnvironment.swift`） |
| baseURL | `BackendConfig` 指向 `http://localhost:8080`（或局域网 IP） |
| token | 登录后存 `AuthTokenStore`；**当前是内存实现**，App 重启即需重登 |
| 网络 | 本地 http 需允许明文（仅调试）；真机连同一 WiFi 用局域网 IP |
| 验证顺序 | 注册 → 登录 → 创建请求 → 看匹配 → 接单 → 推进 → 取消 |

**联调时的常见假象**：

- 返回 401 但后端日志说 token 有效 → 客户端没带 `Bearer` 前缀或 token 是空的（内存 store 被重启清掉）。
- 列表一直是空 → 客户端还在 mock 模式，或 `pageSize` 传了 0。
- 时间差 8 小时 → 服务端返回了本地偏移而非 `Z`。

---

## 8. 性能与限流建议（非强制）

| 项 | 建议 |
|---|---|
| 可接列表 | `(status, carrier_id)` 与空间索引（若有距离排序）；目标 P95 < 300ms |
| 订单列表 | `(sender_id, created_at)` / `(carrier_id, created_at)` 复合索引 |
| 登录 | 按 IP + 邮箱限流，10 次/分钟；超限 `429 RATE_LIMITED` |
| 创建请求 | 按用户限流，如 30 次/分钟 |
| 匹配 | 异步算，不阻塞创建响应（但详情要即时可读） |

---

## 9. 验收清单（可勾选）

**功能**

- [ ] 认证：注册/登录/401/防枚举（耗时）
- [ ] 寄件：创建/校验/安全忽略/可接列表/详情裁剪
- [ ] 匹配：四态齐全，未知态不静默
- [ ] 路线：发布/列表/详情/关闭/收藏 全部幂等项
- [ ] 接单：并发 409 + `currentState`、403 自接、404 不存在
- [ ] 状态机：**6 对合法全过、非法对全 409、越权全 403**
- [ ] 取消：仅 `PENDING`/`ACCEPTED`，之后 409
- [ ] 订单列表：`group` / `relationship` / 分页 / 排序
- [ ] 详情 + 时间线：权限、字段、追加性
- [ ] 进度卡：字段来源一致、`milestoneIndex` 映射
- [ ] 资料/通知/支付/地址：各自白名单与脱敏
- [ ] Admin：401/403/脱敏/无写方法

**非功能**

- [ ] 并发五用例全过（且核了数据库最终状态）
- [ ] 安全伪造用例全过
- [ ] 契约格式：JSON 可解析、时间全 `Z`、金额全整数分、分页齐全、信封形状
- [ ] MySQL ≥ 8.0.16 且 CHECK 实测生效
- [ ] 真机 `.live` 联调走通一条完整链路
- [ ] 无 H2、无 `sleep` 型测试、无「只断言不崩溃」

---

## 依赖

| 依赖 | 用途 |
|---|---|
| 全部 `01`–`11` 功能文档 | 每条用例的字段与错误码来源 |
| `10-data-dictionary.md` | 枚举取值 |
| `README.md` / `00-conventions.md` | 通用约定 |
