# Onway 四流程重设计 FLOW-REDESIGN

| 项 | 值 |
|---|---|
| 版本 | v1.0（2026-12-13） |
| 作者 | 交互设计师 |
| 上游 | `INTERACTION-AUDIT.md`（PR #124）——那份说「哪里不对」，这份说「改成什么样」 |
| 范围 | 审计里的 4 条阻塞：P1 订单详情接线 / P2 寄件已发布 / P3 承运已发布 / P4 地图选点 |
| 边界 | 只出方案，不改代码；文案给的是**建议值**，落地需加 L10n key（我会标出 key 名） |
| 不重复 | 问题成因见审计文档，本文只写方案 |

## 0. 一句话总纲

4 条阻塞里 3 条是同一个病：**主流程走完没有终点屏**。

所以本文的核心不是「设计 4 个页面」，是**给两条主流程补上终点，并让终点能回答三个问题**：

1. 我的东西**发出去了吗**？
2. 现在**在等什么**？
3. 我**现在能做什么**？

---

## 1. P1 · 订单详情：把已有的接上，并决定「哪些操作在列表、哪些在详情」

### ① 现在的流程

寄件方或承运方在订单列表看到一张单 → 点下去 → **什么也没发生**（`OrdersListView.swift:507` 有手势，但 `OnwayApp.swift:181` 传的是无参构造，`onSelectOrder` 走默认空闭包）。

### ② 用户的真实期望

> 「这单现在怎么样了？我要不要做点什么？」

用户点卡片时的心理不是「打开一个详情页」，是**「我想知道要不要行动」**。所以他期待的下一屏必须**先给状态，再给动作**，而不是先给一堆字段。

### ③ 新流程

```
屏 O1：Orders（已存在）
┌──────────────────────────────────────────┐
│ Active | Completed            （分段）   │
│                                          │
│ ┌──────────────────────────────────────┐ │
│ │ GP-2614               [In transit]   │ │
│ │ Pavilion KL → Mid Valley Megamall    │ │
│ │ Arriving today, 16:20            ›   │ │  ← 新增：右侧 chevron（告诉用户「可点」）
│ └──────────────────────────────────────┘ │
└──────────────────────────────────────────┘
        ↓ 点整张卡片（不是只点 chevron）
屏 B9：Order detail（已存在，接线即可）
┌──────────────────────────────────────────┐
│ ‹  GP-2614                               │
│                                          │
│ ┌ 状态头 ──────────────────────────────┐ │
│ │ In transit                           │ │
│ │ Arriving today, 16:20                │ │
│ │ ●────────●────────●────────○         │ │
│ │ Published Accepted Picked up Delivered│ │
│ └──────────────────────────────────────┘ │
│ ┌ 路线 ────────────────────────────────┐ │
│ │ Pick up    Pavilion KL               │ │
│ │ Deliver    Mid Valley Megamall       │ │
│ │ Distance   9.4 km                    │ │
│ │ Window     Today 14:00–18:00         │ │
│ └──────────────────────────────────────┘ │
│ ┌ 货物 / 承运人 / 价格 ────────────────┐ │
│ │ …（已有）                            │ │
│ └──────────────────────────────────────┘ │
│                                          │
│ [ View timeline ]        ← 次按钮（已有） │
│ [ Cancel order ]         ← 危险按钮（已有，仅 PENDING/ACCEPTED 出现）
└──────────────────────────────────────────┘
        ↓ 点 Cancel order（仅可取消时）
屏 B10：取消确认（已存在）
┌──────────────────────────────────────────┐
│ Cancel this order?                       │
│ This cannot be undone. You would need to  │
│ publish a new request.                    │
│ Repeated cancellations can affect your    │
│ rating.                                   │
│                                          │
│ Reason                                   │
│ ( ) Changed my mind                       │
│ ( ) Waiting too long                      │
│ ( ) Wrong details                         │
│ (•) Other                                 │
│                                          │
│ [ Cancel order ]（危险）  [ Keep order ]  │
└──────────────────────────────────────────┘
        ↓ 确认
返回 B9，状态头变 Cancelled + 「This order was cancelled」
```

**用户每步看到什么**

| 步 | 用户看到 | 用户在想的 |
|---|---|---|
| 点卡片 | 状态头大字 + 里程碑条 | 「哦，在路上，16:20 到」 |
| 看到 Cancel | 只有可取消时才出现 | 「还能退」 |
| 点 Cancel | 弹层带后果 + 原因 | 「退了会怎样」→ 文案回答了他 |
| 确认 | 回到详情，状态已变 | 「退掉了，要重发得新建」 |

### ④ 为什么这样设计

| 设计点 | 依据 |
|---|---|
| 点整张卡片而不是只点 chevron | **判断**。卡片本身已经是可点语义（代码里已有 `onTapGesture` + `.contentShape`），加 chevron 只是补**可见性**；把可点区域缩成 24pt 的箭头会违反 44pt 触控最小面积（HIG 转述：`ios-design-guidelines` §1.1） |
| 破坏性操作（取消）**只放详情，不进列表行** | **判断 + 审计结论**。列表行内滑动取消在物流单场景误触代价高（取消不可撤销），而且我们已经有 B10 二次确认；多一层入口只会让误触概率上升 |
| 操作只放两个（时间线 / 取消） | **判断**。承运方的「推进状态」属于 C8，不该混进详情；把推进放详情会让寄件方也看到不该他做的按钮 |
| 取消弹层带**原因选择** | 已有实现（`order.cancel.reason.*` 四个原因），保留。理由：原因能为「重复取消影响评分」提供解释上下文 |

### ⑤ 与现有代码的差距

| 项 | 状态 |
|---|---|
| `OrderDetailContent` / `OrderDetailView`（`OrderDetailView.swift:114-453`） | ✅ **已写好**：状态头 + 里程碑 + 路线 + 货物 + 承运人 + 价格 + 两个动作齐全，`canCancel` 已按状态控制 |
| `CancelOrderSheet`（`CancelOrderSheet.swift`） | ✅ **已写好**：原因 + 不可逆提示 + 评分警告 |
| `TimelineView`（`TimelineView.swift`） | ✅ **已写好** |
| `OrdersListView` 的导航 | ❌ 缺：文件内注释自己写了「将来接订单详情时在这里加 `path` + `.navigationDestination`」（`OrdersListView.swift:592`） |
| `OnwayApp.swift:181` 的构造 | ❌ 缺：`OrdersListView()` 没传 `onSelectOrder` |
| 首页订单卡 | ❌ 缺：`HomeContent` 的 `onSelectOrder` 由 `HomeView` 传空闭包 |
| 卡片右侧 chevron | ❌ 缺：视觉新增（一行） |

**结论：P1 是「接线 + 一个 chevron」，不是设计新页面。预计改动 3–4 个文件（`OrdersListView` / `OnwayApp` / `HomeView` / 卡片 chevron）、无新增 L10n key。**

---

## 2. P2 + P3 · 已发布屏（共用一套模板）

### 2.0 先回答「该不该共用」

**该共用。** 理由不是「省事」，是两者回答的是**同一个问题**：

| | P2 寄件 | P3 承运 |
|---|---|---|
| 刚做了什么 | `Submit request` | `Publish route` |
| 用户此刻的疑问 | 发出去了吗 / 在等什么 / 我能做什么 | 一样 |
| 等的对象 | 承运方来接单 | 寄件方来发单 |
| 主操作 | 看这单 | 看沿途可接的单 |

**结构完全相同，只有名词与主操作不同** —— 这正是团队规则里「同一版式、同一信息层次、仅文案或主动作按角色分叉 → 一个组件 + 角色参数」的情形。
做成两屏的代价是：以后改「等待中」的措辞要改两处，必然漂。

**所以：一个 `PublishResultScreen`，入参 `object: .request(id) | .route(id)`。**

### ① 现在的流程

提交/发布成功 → **直接回首页**（`HomeView.swift:282` / `:301`），首页只显示进行中的订单 → 用户看到「什么都没发生」。

### ② 用户的真实期望

> 「我按了提交，它到底收没收到？现在是不是该等？我要不要关掉 App？」

真实期望是**一句确认**，而不是回到一个和刚才一样的首页。

### ③ 新流程（共用模板）

```
屏 R：已发布（新）
┌──────────────────────────────────────────┐
│                    ✓                     │  ← 成功态图标（大）
│            Request published             │  ← 标题
│  GP-2614 · Pavilion KL → Mid Valley       │  ← 对象摘要（一行）
│                                          │
│ ┌ 等待区 ──────────────────────────────┐ │
│ │ （三种状态之一，见 2.1）              │ │
│ └──────────────────────────────────────┘ │
│                                          │
│ [ View order ]        ← 主操作（P2）      │
│   或 [ See jobs on this route ]  ←（P3）  │
│                                          │
│ Back to home          ← 次操作（文字按钮） │
└──────────────────────────────────────────┘
```

**承运方版（P3）文案差异**

| 位置 | P2 寄件 | P3 承运 |
|---|---|---|
| 标题 | `Request published` | `Route published` |
| 摘要 | `GP-2614 · Pavilion KL → Mid Valley` | `Pavilion KL → Mid Valley · Today 14:00–18:00` |
| 主操作 | `View order` | `See jobs on this route` |
| 等待区标题 | `No carrier yet` | `No requests along your route yet` |

### 2.1 等待区的三态（这是这一屏的主体）

**A. 刚发布 · 还没人响应（最常见）**

```
┌──────────────────────────────────────┐
│ 🔍 No carrier yet                    │
│ We're notifying carriers along your  │
│ route. You'll get a notification     │
│ when someone matches.                │
│                                      │
│ Cancel request        ← 文字按钮     │
└──────────────────────────────────────┘
```

- P3 对应：`No requests along your route yet` / `We'll notify you when a sender publishes along this route.` / 次操作 `Edit route`
- **为什么给「取消请求」**：等待态最怕的是「我发错了但没法退」。IPA 里寄件方在 PENDING 可取消（IA-FLOW §0 第 5 条），所以这里必须有出口。

**B. 有响应了（有人接单 / 有单可接）**

```
┌──────────────────────────────────────┐
│ 📦 2 carriers matched                │  ← P3：3 requests along your route
│ Aiman R. · 4.9 ★ · RM 18.00          │
│ Farid K. · 4.8 ★ · RM 20.00          │
│                                      │
│ [ See all matches ]                  │
└──────────────────────────────────────┘
```
- 直接复用 B5（`MatchesView`）的候选卡；**这里只显示前 2 条**，更多走主操作进 B5。
- P3 复用 C4（`CarryAvailableView`）的任务卡。

**C. 加载中**

```
┌──────────────────────────────────────┐
│ ▨▨▨▨▨▨▨▨                             │  ← 骨架（复用 EmptyStateView 之外的骨架条）
│ ▨▨▨▨▨                                │
└──────────────────────────────────────┘
```
- 规则：**发布后的第一帧必须是「已发布」标题**，等待区用骨架，不要整屏转圈（HIG 转述 §8.2：skeleton 而不是 blocking spinner）。

### 2.2 失败态（发布/提交本身失败，没进入已发布）

```
┌──────────────────────────────────────┐
│ ⚠ Couldn't publish your request      │
│ Check your connection and try again. │
│ Your details are still here.         │  ← 关键：告诉用户草稿还在
│                                      │
│ [ Try again ]      [ Edit details ]  │
└──────────────────────────────────────┘
```
- **不要**在失败时 `path.removeAll()`：草稿必须留在栈上，否则用户要重填四步。
- 失败态**留在 B4 / C3 原地**（不跳新屏），用行内错误块。

### 2.3 「已发布」之后回来还能看到吗

这是模板能否成立的关键：**用户关掉 App 再进来，首页必须显示这张单**。
- P2：提交后订单进 PENDING，首页「In progress」区应出现它（首页数据源接上后自动成立）。
- P3：Carry 段必须从「发布引导」变成「路线卡 + 沿途 N 单」（审计 P13）——**否则已发布屏只是一次性安慰**。

### ④ 为什么这样设计

| 设计点 | 依据 |
|---|---|
| 独立「已发布」屏，而不是回首页 + Toast | **判断**。Toast 会消失，而用户的问题是**持续性的**（「在等谁」），需要可回看的落点。同理：招车类 App 在发出请求后进入「正在为你寻找」屏，而不是回首页——**这一条我没有本轮抓取原文，属我的判断** |
| P2/P3 共用组件 | 团队规则（同版式 + 仅文案/主动作按角色分叉 → 一个组件 + 角色参数）；结构依据见 2.0 表格 |
| 等待态给「取消请求」出口 | 产品裁定：PENDING 可取消（IA-FLOW §0 第 5 条） |
| 失败态不进「已发布」屏 | 语义：没发出去就不是「已发布」。混在一起会让用户以为发出去了 |
| 骨架而非转圈 | HIG 转述 §8.2（`ios-design-guidelines`） |

### ⑤ 与现有代码的差距

| 项 | 状态 |
|---|---|
| `SendReviewView` 提交按钮 + `isSubmitting`（`SendReviewView.swift:83-84, 189-199`） | ✅ 已写好：`Submit request` / `Submitting…`，加载态已接 |
| `CarryRestrictionsView` 发布按钮（`:152-153, 284+`） | ✅ 已写好：`Publish route` / `Publishing…` |
| `MatchesView`（B5）候选列表 + `.noMatch` / `.routeFailure` 两态 | ✅ 已写好（`MatchesView.swift:235-259`） |
| `CarryAvailableView`（C4）任务列表 + `.noData` / `.routeFailure` | ✅ 已写好（`CarryAvailableView.swift:300-316`） |
| `PublishResultScreen` | ❌ **要新做**（约 1 个文件，两个 role 分支） |
| `HomeView` 路由（`.publishResult(...)`） | ❌ 要加 1 个 case |
| L10n | ❌ 需新增约 **8 个 key**（见 §5） |

---

## 3. P4 · 地图选点页的完整交互

### ① 现在的流程

B2 选地址 → 点「在地图上选点」→ 地图，**没有任何输入框**，只能点/拖地图落点 → 确认 → **同时写回取件与送达两个地址**。

### ② 用户的真实期望

> 「我知道那地方叫什么（Pavilion 三楼星巴克），但不知道在图上的哪一格。」

用户不期待「学会用地图」，他期待**能打字**。当他真的打字失败时，才愿意拖地图。

### ③ 新流程

```
屏 M3：选点（改造后）
┌──────────────────────────────────────────┐
│ ‹  Set drop-off  （标题随 role：pickup/drop-off）│
│ ┌──────────────────────────────────────┐ │
│ │ 🔍 Search a place or address         │ │ ← 新增：顶部搜索条（点开=地址搜索面板）
│ └──────────────────────────────────────┘ │
│ ┌──────────────────────────────────────┐ │
│ │                                      │ │
│ │        [ 地图 · 保留地名 ]            │ │ ← 改：POI 不再全关
│ │              P                       │ │
│ │                                      │ │
│ │  ┌────────────────────────────────┐  │ │
│ │  │ Tap the map to drop a pin      │  │ │ ← 已有（仅未落点时显示）
│ │  └────────────────────────────────┘  │ │
│ └──────────────────────────────────────┘ │
│                                          │
│ 📍 Use my current location   ← 已有      │
│                                          │
│ [ Confirm ]              ← 已有          │
│ ‹ Back                   ← 已有（文字）  │
└──────────────────────────────────────────┘
      ↓ 点搜索条
屏 S：地址搜索（已存在，直接复用）
┌──────────────────────────────────────────┐
│ Cancel   ┌────────────────────────────┐  │
│          │ Pavilion KL                │  │
│          └────────────────────────────┘  │
│  Pavilion KL, Bukit Bintang              │
│  Pavilion KL, Level 3 · Starbucks        │
│  …                                       │
└──────────────────────────────────────────┘
      ↓ 选中
回到 M3：图钉移到该点，地址条显示地名 → 用户可再拖微调 → Confirm
```

**用户每步看到什么**

| 步 | 用户看到 | 说明 |
|---|---|---|
| 进页 | 标题「Set drop-off」+ 搜索条 + 地图 | 一眼看出「这里能打字」 |
| 打字 | 建议列表（已有组件） | 与 B2 完全一致，不用学第二套 |
| 选中 | 图钉落位 + 地址名 | 用户确认「就是这个」 |
| 拖微调 | 图钉跟手，地址实时反查 | 已有能力 |
| 确认 | 回 B2，**只改当前这一格** | 关键修复 |

### 3.1 定位失败的三档（这部分现在只有一档）

| 情形 | 现在 | 改成 |
|---|---|---|
| 用户还没授权 | 提示 + `Enable location` | 保留，但**同时**在搜索条下方给 `Search instead`（不让用户以为必须授权） |
| 已拒绝（denied） | 只给「去设置」 | 加 `Try again`（从设置回来点一下即可），并且**页面其余部分照常可用**（能搜、能拖） |
| 定位失败 / 超时 | `Retry`（仅可重试时给） | 保留 |
| 精度不足 | 一句提示 | 保留 |

文案建议：
- `Location is off. You can still search or tap the map.`（替代现在只有「去开启」的压迫感）
- `Try again`
- `Finding address…`（反查中）

### ④ 为什么这样设计

| 设计点 | 依据 |
|---|---|
| 搜索条放**顶部**、压在地图上 | **调研**：Grab 的选点页把地址栏放顶部，**点地址栏即可输入完整地址**，同时可以拖地图微调（[Grab 帮助中心](https://grabpassengerhelp.zendesk.com/hc/es/articles/360001392648-Setting-your-pickup-and-destination#1)）；Lalamove 主页也是「先填地址或在地图上 pinpoint」（[Lalamove 指南](https://www.lalamove.com/en-my/blog/a-guide-to-booking-a-house-moving-service-with-lalamove#1)）。**结论：搜索与地图是并列的两条路，搜索在上** |
| 不用系统 `.searchable` 而是点开搜索面板 | **判断**。`.searchable` 会把搜索框吸进导航栏并在聚焦时顶掉地图，选点场景需要「一边看地图一边搜」，所以复用 B2 的面板（且它与 B2 行为一致，用户不用学两次） |
| 保留地名（POI 不全关） | **判断 + 现有代码反证**：现在 `.pointsOfInterest: .excludingAll`（`MapPickerView.swift:727`）让地图上没有任何名字，用户在陌生区域无从判断「这是哪」。建议只关掉商业 POI、保留交通与地标 |
| 「定位不可用也要能选点」 | **调研**：Uber 在无定位权限时仍允许手动输入上/下车点（[Uber 位置说明](https://help.uber.com/lv-LV/ubereats/restaurants/article/how-uber-uses-location-information)）。我们的 8.3 边界（只读地图 + P/D 标记）不受影响 |
| 一次只改一格 | **判断**。这是审计 P6 的修复；技术上需要给 `MapPickerView` 加单点模式（见 ⑤） |

### ⑤ 与现有代码的差距

| 项 | 状态 |
|---|---|
| `LocationBanner` 四档提示（`MapPickerView.swift:197-330`） | ✅ 已写好，只需补 denied 的 `Try again` |
| 轻点落点 + 长按拖动微调（`:740-770`） | ✅ 已写好（T319 修的） |
| `AddressSearchSheet`（`SendPlaceView.swift:716-930`） | ✅ 已写好，可直接复用 |
| 搜索条 + 单点模式 | ❌ **要新做**：`MapPickerView` 现在只有 `(pickup, dropoff)` 双点回调（`SendPlaceView.swift:492-505` 的调用方注释也写了这件事） |
| POI 策略 | ❌ 改一行（`.excludingAll` → 过滤后保留交通/地标） |
| 标题随 role 变化 | ❌ 要新做（现在没有单点模式，就没有「Set drop-off」标题的概念） |

---

## 4. 落地顺序与难度

| 顺位 | 项 | 改动面 | 难度 | 为什么 |
|---|---|---|---|---|
| 1 | **P1 接线** | 3 文件，0 新 key | ★☆☆ | 页面全在，只缺路由 |
| 2 | **P2/P3 已发布屏** | 1 新文件 + 2 路由 + ~8 key | ★★☆ | 组件共用；难点是「回来还能看到」（首页/Carry 段数据） |
| 3 | **P4 选点搜索** | 1 文件 + 组件加单点模式 + POI 一行 | ★★★ | **最难**：要动 `MapPickerView` 的回调契约，而它同时被 B2 与 C1 使用，改契约必须两边一起验收 |

**最难落地的是 P4**，原因不是设计复杂，是**契约耦合**：单点模式一加，B2（只想改一格）与 C1（要两个点）就得走不同入参，`SendPlaceView` 与 `CarryRouteView` 两个调用方都要改，且 C1 的「一次填两点」体验会被拆开。这值得单独一张卡。

---

## 5. 需要新增的 L10n key（建议值）

> 只列**新文案**；已有复用的不列。key 名按现有命名风格（`模块.场景.语义`）。

| key | en | 用在哪 |
|---|---|---|
| `publish.result.request.title` | `Request published` | P2 标题 |
| `publish.result.request.waiting.title` | `No carrier yet` | P2 等待态 |
| `publish.result.request.waiting.message` | `We're notifying carriers along your route. You'll get a notification when someone matches.` | P2 等待态 |
| `publish.result.route.title` | `Route published` | P3 标题 |
| `publish.result.route.waiting.title` | `No requests along your route yet` | P3 等待态 |
| `publish.result.route.waiting.message` | `We'll notify you when a sender publishes along this route.` | P3 等待态 |
| `publish.result.action.viewOrder` | `View order` | P2 主操作 |
| `publish.result.action.seeJobs` | `See jobs on this route` | P3 主操作 |
| `publish.result.action.home` | `Back to home` | 两屏次操作 |
| `publish.failed.title` | `Couldn't publish your request` | 失败态（P3 用 `Couldn't publish your route`，共用一个 key + 参数也可） |
| `publish.failed.keepDraft` | `Your details are still here.` | 失败态 |
| `map.picker.searchPlaceholder` | `Search a place or address` | P4 搜索条 |
| `map.picker.location.deniedAlt` | `Location is off. You can still search or tap the map.` | P4 拒权 |
| `map.picker.location.tryAgain` | `Try again` | P4 拒权重试 |
| `map.picker.title.pickup` / `.dropoff` | `Set pickup` / `Set drop-off` | P4 标题 |

---

## 6. 明确不做的

| 不做 | 为什么 |
|---|---|
| 列表行内滑动取消 | 破坏性 + 误触代价高；详情里已有二次确认 |
| 详情页放「推进状态」 | 承运方推进是 C8 的事，混进来会让寄件方看到不该做的按钮 |
| 「已发布」屏做成 Toast | 用户的问题是持续性的（在等谁），Toast 会消失 |
| 新造第 27 个页面做 P3 | Carry 段加「路线卡 + 沿途 N 单」即可（审计 P13），复用 C4 |

---

## 7. 依据分级汇总

| 结论 | 级别 |
|---|---|
| 搜索与地图是并列两条路，搜索在上（选点） | **调研**（Grab 帮助中心、Lalamove 指南） |
| 无定位权限仍须能手动选点 | **调研**（Uber 位置说明）+ 我们自己的 STATE-MATRIX B2 |
| 骨架优先于 blocking spinner | **调研**（HIG 转述 `ios-design-guidelines` §8.2） |
| 卡片整块可点 + chevron 只做可见性 | **判断** |
| 已发布屏该独立存在、不该用 Toast | **判断**（本轮未抓竞品原文，仅按「用户问题具有持续性」推理） |
| P2/P3 共用一套模板 | **团队规则** + 结构对照表（§2.0） |
| 等待态要给取消出口 | **产品裁定**（IA-FLOW §0，PENDING 可取消） |
| POI 保留交通与地标 | **判断** |
| 取消只放详情 | **判断**（审计已论证误触成本） |

---

## 8. 待产品确认

| # | 分支 | 选项 | 我的倾向 |
|---|---|---|---|
| 1 | 已发布屏的「取消请求」是否直达取消，还是先回详情再取消 | 直达（少一步）/ 走 B10 确认（多一层） | 走 B10，保持取消只有一条路径 |
| 2 | P3 已发布屏的主操作是「看沿途单」还是「编辑路线」 | 看单 / 编辑 | 看单（编辑是低频） |
| 3 | 选点页 POI 保留范围 | 全关 / 全开 / 只留交通与地标 | 只留交通与地标 |
| 4 | 已发布屏是否允许「分享这条路线」 | 做 / 不做 | 不做（无分享接口） |
| 5 | 发布成功后要不要自动弹通知授权 | 弹 / 不弹 | 不弹，在等待态文案里说明「会通知你」，授权入口放设置页 |
