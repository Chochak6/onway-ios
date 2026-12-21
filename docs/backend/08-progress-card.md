# 08 · 统一进度卡（寄件 S1–S4 / 承运 C1–C4）

> **依据**：客户端 `OnwayUI/Home/HomeContent.swift`（`HomeSampleOrder`）、`OnwayUI/Carry/CarryHomeView.swift`（`CarryHomeSampleData`）、审计 `T1051` §3④、客户端需求 `T1052`。
> **本文件是聚合文档**：不新增接口。它规定每格「显示什么、字段从哪来、什么时候刷新、点了去哪」。
> **依赖**：`02-sender-requests.md`（`GET /delivery-requests/{id}`）、`06-orders.md`（`GET /orders/{id}`、`/history`、`PATCH status`）、`07-carrier-tasks.md`（`GET /orders/mine`、`/carriers/me/earnings`）。

## 接口清单

**无新增接口。** 本文件只规定字段来源与展示规则。

| 进度卡 | 数据来源 |
|---|---|
| 寄件 S1 | `GET /delivery-requests/{id}`（候选数量、建议价）+ `GET /orders/mine?group=pending` |
| 寄件 S2–S4 | `GET /orders/{id}`（状态、承运方、金额、时间） |
| 承运 C1 | `GET /routes/mine`（已发布路线）+ `GET /delivery-requests/available`（可接数量） |
| 承运 C2–C4 | `GET /orders/{id}`（承运方视角） |

## 四步映射（唯一依据：`status`）

| 步 | 标题 | `OrderStatus` |
|---|---|---|
| 1 | 已发布 | `PENDING` |
| 2 | 已接单 | `ACCEPTED` |
| 3 | 已取件 / 运送中 | `PICKED_UP`、`IN_TRANSIT` |
| 4 | 已送达 | `DELIVERED` |

`CANCELLED` 不在这四步内：卡片切换为「已取消」终态样式，进度条不再显示。

```
step(status):
  PENDING   -> 1
  ACCEPTED  -> 2
  PICKED_UP -> 3
  IN_TRANSIT-> 3
  DELIVERED -> 4
  CANCELLED -> 终态（无步）
```

## 寄件侧 S1–S4

| 格 | 标题 | 字段 | 来源 | 可空 | 点击目标 |
|---|---|---|---|---|---|
| **S1** | 正在匹配订单 | 单号、路线摘要（取件地→送达地）、出发时间、候选数量 badge | `GET /delivery-requests/{id}.matchResult.candidates.length`；单号/路线/时间取 `GET /orders/mine` 的摘要 | 候选数可为 0（显示「匹配中」） | 匹配列表（同 `GET /delivery-requests/{id}` 数据） |
| **S2** | 司机已接单 | 司机姓名、车型车牌、预计取件时间、建议价 | `GET /orders/{id}`：`carrier.displayName`、`carrier.vehicleModel`、`carrier.plateNumber`、`expectedPickupWindow.start`、`suggestedPrice` | 车型/车牌可空（显示「承运方」兜底） | 订单详情 `GET /orders/{id}` |
| **S3** | 已取件 · 运送中 | 路线、预计送达、当前状态胶囊 | `GET /orders/{id}`：`status`、`route`、`deliveredAt`（未送达为 null → 显示预计） | `deliveredAt` 必空 | 同上 |
| **S4** | 已送达 | 路线、送达时间、金额 | `GET /orders/{id}`：`deliveredAt`、`totalAmount` | `totalAmount` 可为 null（显示「金额待定」，不得当 0） | 同上 |

## 承运侧 C1–C4

| 格 | 标题 | 字段 | 来源 | 可空 | 点击目标 |
|---|---|---|---|---|---|
| **C1** | 正在匹配订单 | 已发布路线摘要（出发时间、车型、载重）、可接任务数 | `GET /routes/mine`（路线摘要）+ `GET /delivery-requests/available.total` | 无进行中接单时才显示 | 可接任务列表 `GET /delivery-requests/available` |
| **C2** | 已接单 | 单号、寄件人姓名（脱敏）、前往取件时间窗、对方掩码电话 | `GET /orders/{id}`：`sender.displayName`（脱敏）、`expectedPickupWindow`、`counterpartyPhone`（掩码） | `counterpartyPhone` 接单后才有 | 进行中任务 `GET /orders/{id}` |
| **C3** | 已取件 · 运送中 | 路线、送往送达点、当前状态 | `GET /orders/{id}`：`status`、`request.pickup/destination` | — | 同上 |
| **C4** | 已送达 | 路线、应收现金金额 | `GET /orders/{id}`：`totalAmount`（应收）；为 null 时显示「金额待定」，**不得显示 RM 0.00** | `totalAmount` 可空 | 同上 |

**`counterpartyPhone`（Q6）**：只在接单后的订单详情/任务详情下发，掩码形如 `+60 12-*** 6789`。接单前（候选、可接列表）**不出现该字段**。

## 业务规则

按顺序判定，决定显示哪一格：

1. **先定角色方向**：本卡属于寄件（S）还是承运（C），由入口决定（首页 Send / Carry 分段），不由数据推断。
2. **取当前单**：同一账号可多单并存，卡片显示「最近更新的一单」；排序 `updatedAt DESC, orderId DESC`（稳定）。
3. **按 `status` 定步**：见「四步映射」。`CANCELLED` 直接进终态样式，不再显示步条。
4. **缺字段就隐藏该行**，不显示 `-`、`null`、`0.00`。
5. **金额为 `null` 时显示「金额待定」**，绝不显示 `RM 0.00`，也不用 `suggestedPrice` 顶替。
6. **多单提示**：若该账号还有其它进行中订单，卡片副标题显示「另有 N 单进行中」，点击进订单列表而不是覆盖当前单。
7. **只读**：进度卡本身不发写请求；所有写操作在点击进入的详情页完成。

## 错误分支与返回码

| HTTP | code | 触发条件 | 卡片表现 |
|---|---|---|---|
| 401 | `UNAUTHENTICATED` | token 失效 | 隐藏卡片并跳登录 |
| 404 | `ORDER_NOT_FOUND` / `REQUEST_NOT_FOUND` | 单不存在**或无权查看**（查看类越权统一 404，与 `02`/`06` 一致；不用 403，避免确认该单存在） | 隐藏卡片（不显示错误） |
| 409 | `CONFLICT` | 仅点击后的详情页写操作 | 卡片不受影响；详情页用 `currentState` 刷新 |
| 500 | `INTERNAL_ERROR` | 服务端异常 | 卡片区故障态 + Retry，**不清空已有内容** |
| 503 | `ROUTE_SERVICE_UNAVAILABLE` | 路线服务不可用 | S1 候选数显示「暂不可用」，不显示 0 |

**不是错误的情形**：候选数为 0（仍在匹配）、`totalAmount` 为 null（金额待定）、无进行中订单（不显示卡片）。

## 刷新时机

| 触发 | 动作 |
|---|---|
| 回到首页（`onAppear`） | 重拉当前卡片数据 |
| 进程回到前台 | 重拉 |
| 状态更新成功后 | 本地立即用响应的 `order` 更新，再重拉一次兜底 |
| 下拉刷新 | 重拉 |
| 推送 | **本期无推送**（APNs/WebSocket 均未实现）。任何「实时更新」都是重拉的结果 |

## 退化与失败

| 情形 | 表现 |
|---|---|
| 加载中 | 骨架屏（条目轮廓），不是整屏转圈 |
| 无网络 | 显示上次缓存 + 「离线」提示；不得清空已有卡片 |
| 500 | 卡片区故障态 + Retry，**不清空已有内容** |
| 401 | 清会话回登录 |
| 数据缺失（如 S2 无车型） | 该行隐藏，不显示占位符 `-` 或 `null` |

## 无障碍文案

四步条读屏文案由 `status` 推导：

```
第 {step} 步，共 4 步：{标题}
```

例：`第 2 步，共 4 步：已接单`。`PICKED_UP` 与 `IN_TRANSIT` 同为第 3 步，标题分别是「已取件」「运送中」，不得合并。

## 与 02/06/07 的引用关系

| 字段 | 定义在哪 | 本文件如何使用 |
|---|---|---|
| `status`、`currentState` | `06-orders.md` / `10-data-dictionary.md` §1 | 四步映射的唯一依据 |
| `carrier` 展示字段 | `02-sender-requests.md`（详情）与 `06-orders.md`（订单） | S2/C2 直接取，不另定义 |
| `matchResult` 候选数 | `04-matching.md` | S1 的 badge |
| `totalAmount` | `10-data-dictionary.md` §15（Money） | S4/C4 金额；null 不得当 0 |
| `counterpartyPhone` | `06-orders.md`（接单后掩码） | C2 显示 |

**需 02/06 补的字段**（若尚未提供，本文件不能自造）：

| 字段 | 应在哪个文件定义 | 用途 |
|---|---|---|
| `carrier.displayName` / `vehicleModel` / `plateNumber` | `06-orders.md` 订单详情 | S2 卡片 |
| `route` 摘要（起终点文本） | `06-orders.md` | S1/S3/S4 路线行 |
| `expectedPickupWindow` | `06-orders.md` | S2 预计取件 |
| `sender.displayName`（脱敏） | `06-orders.md` | C2 |
| `counterpartyPhone` | `06-orders.md` | C2 |

## 依赖

- `02-sender-requests.md`：S1 的候选数、S2–S4 的订单字段
- `06-orders.md`：`GET /orders/{id}`、`GET /orders/{id}/history`、`PATCH /orders/{id}/status`
- `07-carrier-tasks.md`：C1 的路线列表与可接任务数
- `10-data-dictionary.md`：状态与 group 映射
- 上游约定：[后端总览](README.md)
