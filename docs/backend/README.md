# 后端文档索引（当前唯一权威）

> **本目录是后端接口契约的唯一权威。** `docs/api/BACKEND-SPEC.md` 已归档为 v1 历史（见其文件顶部横幅），不再维护；两处冲突时以本目录为准。

## 这是给谁看的

| 读者 | 怎么用 |
|---|---|
| 后端实现者 | 从本索引进，按接口找对应文件。每份文档是一份可独立开工的施工图 |
| 客户端开发者 | 查字段、错误码、状态机；`00-conventions.md` 是通用约定 |
| 产品 / 评审 | 查「这个功能后端到底提供什么」，以及待确认项 |

## 阅读顺序

1. `00-conventions.md`（通用约定，所有接口共用）
2. `10-data-dictionary.md`（枚举真源）
3. `_TEMPLATE.md`（写新文档前先读）
4. 按业务域读 `01`–`09`
5. `11-admin.md`（P2）、`12-testing.md`（验收）

## 文件索引（14 份）

| 文件 | 职责 | 包含的接口 |
|---|---|---|
| `README.md` | 索引、接口总表、v1 映射、口径摘要 | — |
| `_TEMPLATE.md` | 功能文档模板（不为后端提供接口） | — |
| `00-conventions.md` | 传输、鉴权、时间、金额、ID、分页、错误信封、并发幂等、重试、错误码总表 | 全部接口通用 |
| `01-auth-session.md` | 注册、登录、会话、资料读写 | `POST /auth/register`、`POST /auth/login`、`GET /users/me`、`PATCH /users/me` |
| `02-sender-requests.md` | 寄件发布、可接列表、请求详情（含 `matchResult`） | `POST /delivery-requests`、`GET /delivery-requests/available`、`GET /delivery-requests/{id}` |
| `03-carrier-routes.md` | 承运路线发布、我的路线、路线详情、关闭、保存 | `POST /routes`、`GET /routes/mine`、`GET /routes/{id}`、`POST /routes/{id}/close`、`POST /routes/{id}/save`、`DELETE /routes/{id}/save` |
| `04-matching.md` | 匹配规则、`matchResult` 四态、候选字段、候选人详情 | `GET /carriers/{id}` |
| `05-accept.md` | 原子接单、并发 409、双向闭环 | `POST /delivery-requests/{id}/accept` |
| `06-orders.md` | 我的订单、订单详情、时间线、状态推进、取消 | `GET /orders/mine`、`GET /orders/{id}`、`GET /orders/{id}/history`、`PATCH /orders/{id}/status`、`POST /orders/{id}/cancel` |
| `07-carrier-tasks.md` | 进行中任务、承运收益汇总 | `GET /orders/mine?group=active`、`GET /carriers/me/earnings?from&to` |
| `08-progress-card.md` | 统一进度卡 S1–S4 / C1–C4（聚合文档，无新接口） | 复用 02/06/07 |
| `09-profile-settings.md` | 通知、支付方式、常用地址、设置 | `GET /notifications`、`POST /notifications/{id}/read`、`GET /payment-methods`、`GET/POST/PATCH/DELETE /addresses` |
| `10-data-dictionary.md` | 枚举真源（状态、车型、品类、限制、四态…） | — |
| `11-admin.md` | 管理员只读视图（P2） | `GET /admin/users`、`GET /admin/orders` |
| `12-testing.md` | 验收标准、快照、并发、错误分支用例 | — |

## 接口总表

> 路径**不带 `/api` 前缀**（客户端 `baseURL` 为 `http://localhost:8080`，拼相对段）。除注册/登录外全部需要 `Authorization: Bearer <accessToken>`。
> 优先级：**P0** 不写就无法联调；**P1** 本期要定契约；**P2** 可延后。

| # | 方法 | 路径 | 说明 | 文档 | 优先级 | 状态 |
|---|---|---|---|---|---|---|
| 1 | POST | `/auth/register` | 注册 | 01 | P0 | 保留 |
| 2 | POST | `/auth/login` | 登录 | 01 | P0 | 保留 |
| 3 | GET | `/users/me` | 当前用户资料 | 01 | P1 | **新增** |
| 4 | PATCH | `/users/me` | 改资料 | 01 | P1 | **新增** |
| 5 | POST | `/delivery-requests` | 发布寄件请求 | 02 | P0 | 保留 |
| 6 | GET | `/delivery-requests/available` | 可接任务列表 | 02 | P0 | 保留 |
| 7 | GET | `/delivery-requests/{id}` | 请求详情 + `matchResult` | 02 / 04 | P0 | **扩展**（原只回摘要，现含完整任务详情与匹配） |
| 8 | POST | `/delivery-requests/{id}/accept` | 接单（原子） | 05 | P0 | 保留 |
| 9 | GET | `/orders/mine` | 我的订单 | 06 | P0 | 保留 |
| 10 | GET | `/orders/{id}` | 订单详情 | 06 | P0 | **新增**（客户端已在调） |
| 11 | GET | `/orders/{id}/history` | 状态时间线 | 06 | P0 | **新增** |
| 12 | PATCH | `/orders/{id}/status` | 推进状态 | 06 | P0 | 保留 |
| 13 | POST | `/orders/{id}/cancel` | 取消 | 06 | P0 | 保留 |
| 14 | POST | `/routes` | 发布承运路线 | 03 | P0 | 保留 |
| 15 | GET | `/routes/mine` | 我发布的路线 | 03 | P1 | **新增** |
| 16 | GET | `/routes/{id}` | 路线详情 | 03 | P1 | **新增** |
| 17 | POST | `/routes/{id}/close` | 关闭路线 | 03 | P1 | **新增** |
| 18 | POST | `/routes/{id}/save` | 保存路线 | 03 | P1 | **新增** |
| 19 | DELETE | `/routes/{id}/save` | 取消保存 | 03 | P1 | **新增** |
| 20 | GET | `/carriers/{id}` | 候选人详情 | 04 | P0 | **新增** |
| 21 | GET | `/carriers/me/earnings` | 收益汇总 `?from&to` | 07 | P0 | **新增** |
| 22 | GET | `/notifications` | 通知列表 | 09 | P1 | **新增** |
| 23 | POST | `/notifications/{id}/read` | 标记已读 | 09 | P1 | **新增** |
| 24 | GET | `/payment-methods` | 支付方式列表 | 09 | P1 | **新增** |
| 25 | GET | `/addresses` | 常用地址列表 | 09 | P1 | **新增** |
| 26 | POST | `/addresses` | 新增地址 | 09 | P1 | **新增** |
| 27 | PATCH | `/addresses/{id}` | 改地址 | 09 | P1 | **新增** |
| 28 | DELETE | `/addresses/{id}` | 删地址 | 09 | P1 | **新增** |
| 29 | GET | `/admin/users` | 全站用户 | 11 | P2 | 保留 |
| 30 | GET | `/admin/orders` | 全站订单 | 11 | P2 | 保留 |

**合计 30 条**（去重路径 30）。P0 = 15 条，P1 = 13 条，P2 = 2 条。

> **两个容易混的详情接口**：`GET /delivery-requests/{id}`（第 7 条）返回**请求实体 + 匹配结果**，是「这一单的包裹信息与候选承运方」，寄件方用来看候选、承运方用来做接单前的任务判断；`GET /orders/{id}`（第 10 条）返回**订单实体 + 状态时间线**，是「这一单成交后的状态、承运方、金额与历史」，接单之后才有承运方信息。前者按 `requestId` 查，后者按 `orderId` 查；两者一一对应但不是同一个资源，不要互相替代。

## 客户端已接 / 待接 / 不用（对照 `6c0dcb0`）

`6c0dcb0` 是审计基线。全量逐接口差异见 `~/.dsh/evidence/T1083/backend-spec-audit.md`；这里只给后端开工时最容易误判的三类。

| 类别 | 含义 | 当前清单 |
|---|---|---|
| **已接** | 客户端 Live 已在调用，后端必须按规格实现 | `POST /auth/register`、`POST /auth/login`、`POST /delivery-requests`、`GET /delivery-requests/available`、`GET /delivery-requests/{id}`、`POST /delivery-requests/{id}/accept`、`POST /routes`、`GET /orders/mine`、`GET /orders/{id}`、`POST /orders/{id}/cancel`、`PATCH /orders/{id}/status` |
| **待接** | 规格已定义、客户端还没接（后端可先做，但要标清） | `GET /orders/{id}/history`（客户端目前用详情内嵌 `history`）、`GET /routes/mine`、`GET /routes/{id}`、`POST /routes/{id}/close`、`POST/DELETE /routes/{id}/save`、`GET /users/me`、`PATCH /users/me`、`GET /carriers/{id}`、`GET /carriers/me/earnings`、`GET /notifications`、`POST /notifications/{id}/read`、`GET /payment-methods`、`GET/POST/PATCH/DELETE /addresses` |
| **不用** | 移动端无入口（保留给后端/运维） | `GET /admin/users`、`GET /admin/orders` |

> **不要因为「十值是权威」就只实现 `vehicleCategory`**：客户端 `RouteRepositoryLive` 现在发的是 `transportMode`，服务端必须接受 `car`/`motorcycle`/`van`（`bicycle`/`walking` 本期 400）。详见 `10-data-dictionary.md` §4。

## v1 → 当前映射（`docs/api/BACKEND-SPEC.md`，12 接口）

| v1 接口 | 现状 | 说明 |
|---|---|---|
| `POST /auth/register` | 保留 | 字段不变 |
| `POST /auth/login` | 保留 | 字段不变 |
| `POST /delivery-requests` | 保留 + 扩展 | 增 `otherNote` 等字段 |
| `POST /routes` | 保留 + 扩展 | 车型改 `vehicleCategory` 十值；旧 `transportMode` 只兼容 `car`/`motorcycle`/`van`，`bicycle`/`walking` 返回 400 |
| `GET /delivery-requests/available` | 保留 | — |
| `GET /delivery-requests/{id}` | **扩展** | 原只回请求摘要 + 匹配结果；现在含完整任务详情，`matchResult` 归 04 |
| `POST /delivery-requests/{id}/accept` | 保留 | 并发 409 |
| `PATCH /orders/{id}/status` | 保留 | 状态机 6 对合法 |
| `POST /orders/{id}/cancel` | 保留 | 仅 PENDING/ACCEPTED |
| `GET /orders/mine` | 保留 | `group`/`relationship` 语义不变 |
| `GET /admin/users` | 保留（P2） | 客户端暂不调用 |
| `GET /admin/orders` | 保留（P2） | 同上 |
| — | **新增** | `GET /users/me`、`PATCH /users/me`、`GET /orders/{id}`、`GET /orders/{id}/history`、`GET /routes/mine`、`GET /routes/{id}`、`POST /routes/{id}/close`、`POST/DELETE /routes/{id}/save`、`GET /carriers/{id}`、`GET /carriers/me/earnings`、通知/支付/地址 7 条 |
| `/match`（独立匹配接口） | **不设** | 匹配只作为 `GET /delivery-requests/{id}` 的 `matchResult` |

## 本版已定口径摘要（Q1–Q8）

| # | 口径 | 落点 |
|---|---|---|
| Q1 | 车型 **10 值 `vehicleCategory` 为权威**；旧 `transportMode` 仅 3 个有等价映射（`car`/`motorcycle`/`van`），`bicycle`/`walking` → **400** 不保存 | `10-data-dictionary.md` §4 |
| Q2 | **不做**寄件方指定承运人/邀请；寄件方只读等待 | `04-matching.md`、`08-progress-card.md` |
| Q3 | 本期**不提供**寄件请求编辑接口（客户端走取消 + 重发） | `02-sender-requests.md` |
| Q4 | 建议价/预算为**单值 `Money`**（非区间） | `10-data-dictionary.md` §15、`02` |
| Q5 | 匹配候选**不下发打分分量 `breakdown`**，只回 `score` + `detour` + `timeWindowFit` | `04-matching.md` |
| Q6 | **接单后**订单详情才下发掩码 `counterpartyPhone`；候选页无电话 | `06-orders.md`、`08-progress-card.md` |
| Q7 | admin 两接口**保留（P2）**，客户端暂不调用 | `11-admin.md` |
| Q8 | 通知/支付方式/保存路线/常用地址 **P1 定契约** | `09-profile-settings.md`、`03-carrier-routes.md` |

## 通用约定速查

| 项 | 约定 |
|---|---|
| 路径前缀 | 无 `/api` |
| 鉴权 | `Authorization: Bearer <accessToken>` |
| 时间 | ISO 8601 UTC 带 `Z`（秒精度，毫秒可选；禁止时区偏移与 Unix 时间戳）|
| 金额 | `{cents, currencyCode}` 整数分（`null` = 未知/未定价，**不得当 0**）|
| 分页 | `page`(1 起) / `pageSize`(默认 20，上限 20，超过截断不报错) / `{items,page,pageSize,total}`；空结果 `200` 不是 404 |
| 错误信封 | `{status, code, message, fieldErrors?, currentState?, traceId?}`。`traceId` 可选、仅 4xx 排障用；**500 `INTERNAL_ERROR` 必须严格等于三字段样例**（`{status, code, message}`），**不得带 `traceId`** —— 见 `00-conventions.md` §7 |
| 状态 | 六值，见 `10-data-dictionary.md` §1 |

细节见 `00-conventions.md`。

## 跨端待办 / 已知差异

| # | 项 | 后端口径 | 客户端现状 | 待办 |
|---|---|---|---|---|
| 1 | 车型枚举 | 10 值 `vehicleCategory` 权威；`transportMode` 仅 `car`/`motorcycle`/`van` 可映射，`bicycle`/`walking` 返回 400 `VALIDATION_FAILED`（`fieldErrors` 指向 `transportMode`） | `mobile_app/Sources/OnwayDomain/Repositories.swift:400-402` 仍是五值 `TransportMode`（含 `bicycle`/`walking`） | **客户端本期需移除/禁用 步行、骑行 两个选项**（这是客户端迁移，不是后端兼容项） |
| 2 | 匹配候选分量 | 只回 `score` + `detour` + `timeWindowFit`，不下发 `breakdown`（Q5） | `MatchResult.swift:525-532` 仍有 `MatchScoreBreakdown` 展开区 | 客户端删除展开区 |
| 3 | 订单摘要字段 | 列表项必有 `totalAmount` / `deliveredAt`（值可空） | `OrderSummary` 未含这两字段 | 客户端补字段 |

## 待确认（不阻塞本期开发）

| # | 问题 | 本版默认值 |
|---|---|---|
| 1 | `GET /orders/{id}/history` 的分页（时间线可能很长） | 不分页，返回全部；超过 200 条时只回最近 200 条 + `truncated: true` |
| 2 | 通知是否要未读数汇总接口 | 暂用 `GET /notifications` 响应里的 `unreadCount` |
| 3 | 支付方式是否真实支付 | 本期只展示（线下现金），接口只读 |
| 4 | `counterpartyPhone` 掩码规则 | `+60 12-*** 6789`（保留国家码与前 2 位） |
| 5 | admin 是否长期保留 | 保留但 P2，移动端无入口 |

## 文件命名约定

`NN-<域>.md`，两位数字前缀表示阅读顺序，不是依赖顺序。新增域取下一个空号；删除文件必须同步更新本索引。
