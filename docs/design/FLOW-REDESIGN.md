# Onway 四流程重设计 FLOW-REDESIGN

| 项 | 值 |
|---|---|
| 版本 | **v2.0（2026-12-13 返工）** —— v1.0 的 P4 前提（「地图没有输入框」）已过时，T338 的搜索早已合并 |
| 作者 | 交互设计师 |
| 上游 | `INTERACTION-AUDIT.md`（PR #124）——那份说「哪里不对」，这份说「改成什么样」 |
| 返工依据 | 评审 8 条（PR #128 review）：P4 前提过时 / P1 归 #122 / P2P3 契约不足 / 取消理由自相矛盾 / 依据分级要收紧 |
| 边界 | 只出方案，不改代码。**本文每条「缺」都附 grep / 源码行号**；跟不上的已降级为【判断】 |

## 0. 版本说明：v1.0 错在哪

| v1.0 写的 | 实际（最新 `origin/onway-ios`） |
|---|---|
| P4「地图没有任何输入框」 | `MapPickerView.swift` 有 `searchEntry`（body `:708`、定义 `:738`）+ `AddressSearchPanel`（`:718`）+ `applySearchResult`（`:723` 调用、`:798` 定义）。**搜索已上线** |
| §5 把 `map.picker.search.placeholder` 当新 key | 已存在：`en.lproj/Localizable.strings:497`，值 `Search for a place` |
| §5 把 `map.picker.title.pickup/.dropoff` 当新 key | **不需要**：角色标签已有（`MapPickerCopy.pickup` = `Pick up`、`.dropoff` = `Deliver to`，用法在 `MapPickerView.swift:99-100`） |
| §3⑤ POI 在 `:727` | **行号错**：`.excludingAll` 在 **`:919`** |
| §1「`OnwayApp.swift:181` 要改」 | **不用改**：#122 在 `OrdersListView` 内部自带 `@State path` + `NavigationStack` + `.navigationDestination` |
| §1「chevron 一行新增」 | #122 里 `chevron` **零命中**（`gh pr diff 122 \| grep -c chevron` → 0），可点性靠既有 `contentShape` 成立 |

**根因**：v1.0 读的是切分支时的旧代码，而 T338/T356 的搜索是在那之后合并的。
**教训**：凡「某功能不存在」的结论，必须在**最新主干**上 grep 一次再写，否则就是在报旧账。

## 0.1 一句话总纲

主流程走完没有终点屏 → 用户不知道东西发出去了没有。
本文的核心是：**给两条主流程补终点，并让终点回答三个问题**（发出去了吗 / 在等什么 / 我能做什么）。

---

## 1. P1 · 订单详情：实现归 #122，本文只补一个待定视觉决定

**P1 的实现不在本文范围。** #122 正在做，且已覆盖：

| 你需要的 | #122 状态（`gh pr diff 122` 核过） |
|---|---|
| `@State private var path: [OrdersListRoute]` | ✅ 已有 |
| `NavigationStack(path: $path)` | ✅ 已有 |
| `.navigationDestination(for: OrdersListRoute.self)` | ✅ 已有 |
| 点行 → B9：`onSelectOrder: { id in path.append(.orderDetail(id)) }` | ✅ 已有 |
| 时间线入口：`onViewTimeline: { path.append(.orderTimeline(id)) }` | ✅ 已有 |
| 改 `OnwayApp.swift:181` | ❌ **不需要**（#122 只动 4 个文件，不含 `OnwayApp`） |

**三页本体确实都写好了**（我核过行数：`OrderDetailView` 545 / `CancelOrderSheet` 361 / `TimelineView` 470），

```
grep -c "" mobile_app/Sources/OnwayUI/Orders/OrderDetailView.swift      → 545
grep -c "" mobile_app/Sources/OnwayUI/Orders/CancelOrderSheet.swift     → 361
grep -c "" mobile_app/Sources/OnwayUI/Orders/TimelineView.swift         → 470
```

### 留给本文的唯一决定：列表卡要不要加可视 chevron

**现状**：`gh pr diff 122 | grep -c chevron` → **0**，可点性只靠 `contentShape` + `onTapGesture`（肉眼看不到「可点」）。

**【判断】**：加 chevron 是**可选的可见性增强**，不是修复。理由：iOS 列表行本来就有「点整行进详情」的惯例，缺 chevron 会降低可发现性，但不阻断任务。

**裁决（按 Lead）：chevron 单独开卡**，不塞进 #122 —— 那是返工卡，混新需求会让「返工是否完成」无法判定。

**操作布局（本文保留结论，不重复实现）**：详情页只放两个动作（`View timeline` 次按钮 / `Cancel order` 危险按钮，且后者仅在 `canCancel` 时出现）；承运方推进仍归 C8。

---

## 2. P2 + P3 · 已发布屏（共用一套模板）

### 2.0 为什么共用

两者回答同一个问题（发出去了吗 / 在等什么 / 我能做什么），七个槽位一一对应：

| 槽位 | P2 寄件 | P3 承运 | 差异性质 |
|---|---|---|---|
| 标题 | `Request published` | `Route published` | 文案 |
| 摘要 | `GP-2614 · Pavilion KL → Mid Valley` | `Pavilion KL → Mid Valley · Today 14:00–18:00` | 文案 |
| **等待卡** | **B5 候选卡**（姓名/评分/报价） | **C4 任务卡**（取件地/绕路/报酬） | 🔴 **不同实体** |
| 等待卡次操作 | `Cancel request`（有落点：走 B10） | `Edit route`（有落点：回 C1） | 🔴 **第二个动作位** |
| 主操作 | `View order` | `See jobs on this route` | 文案 + 落点 |
| 次操作 | `Back to home` | `Back to home` | 相同 |
| 失败文案 | `Couldn't publish your request` | `Couldn't publish your route` | 文案（可合并成一个 key + 参数） |

**前两行是纯文案，第三、四行不是。** 所以契约不能是 `object: .request(id) | .route(id)` —— 纯文案参数表达不了「一块结构不同的卡 + 一个带落点的次操作」。

### 2.1 契约（按评审要求改）

```swift
struct PublishResultScreen<WaitingCard: View>: View {
    let kind: PublishKind                 // 只用来取文案，不承载结构
    let summary: String
    @ViewBuilder let waitingCard: () -> WaitingCard   // 两种实体卡由调用方注入
    let primaryTitle: String
    let onPrimary: () -> Void
    let secondaryTitle: String?           // Cancel request / Edit route
    let onSecondary: (() -> Void)?
    let onBackHome: () -> Void
}
```

**为什么这样切**：`kind` 只喂文案（标题、等待区标题、失败文案），**结构差异全部走 `@ViewBuilder` + 闭包**。
这样实现不会分叉成两个私有 view —— 而如果按 v1.0 的 `object:` 签名，实现到「等待卡里嵌 B5 候选卡还是 C4 任务卡」时**必然**退化成两个分支。

**结构证据**：`grep -rn "PublishResult" mobile_app/Sources/` → **0**（该组件不存在，需新建）。

### 2.2 新流程

```
屏 R：已发布（新）
┌──────────────────────────────────────────┐
│                    ✓                     │
│            Request published             │
│  GP-2614 · Pavilion KL → Mid Valley       │
│ ┌ 等待区（三态之一，见 2.3）────────────┐ │
│ │ …                                     │ │
│ └───────────────────────────────────────┘ │
│ [ View order ]                            │
│ Back to home                              │
└──────────────────────────────────────────┘
```

### 2.3 等待区三态

**A. 刚发布 · 没人响应**

```
No carrier yet
We're notifying carriers along your route.
You'll get a notification when someone matches.
                                    （次操作）Cancel request
```
P3 对应：`No requests along your route yet` / `We'll notify you when a sender publishes along this route.` / `Edit route`

**B. 有响应**：等待卡换成本体（P2 → B5 候选卡前 2 条 + `See all matches`；P3 → C4 任务卡前 2 条 + 主操作）。

**C. 加载中**：等待区出骨架条，**标题区立刻显示**（不要让整屏空着）。

### 2.4 失败态（没发出去，不算「已发布」）

```
Couldn't publish your request
Check your connection and try again.
Your details are still here.
[ Try again ]  [ Edit details ]
```
**留在 B4 / C3 原地**，不跳新屏。关键是把草稿留住 —— 失败后 `path.removeAll()` 会让用户重填四步。

### 2.5 与现有代码的差距（每条带 grep）

| 项 | 证据 |
|---|---|
| `SendReviewView` 提交 + 加载态已就绪 | `SendReviewView.swift:83-84`（`Submit request` / `Submitting…`）、`:189-199` |
| `CarryRestrictionsView` 发布 + 加载态已就绪 | `CarryRestrictionsView.swift:152-153`（`Publish route` / `Publishing…`）、`:284+` |
| B5 候选列表 + 两态已就绪 | `MatchesView.swift:235-259`（`.noMatch` / `.routeFailure`） |
| C4 任务列表 + 两态已就绪 | `CarryAvailableView.swift:300-316` |
| **`PublishResultScreen`** | ❌ 缺 → `grep -rn "PublishResult" mobile_app/Sources/` = **0** |
| **`HomeView` 路由** | ❌ 缺 → `grep -c "publishResult" HomeView.swift` = **0** |
| L10n | ❌ 缺 6 个 key（见 §5） |

---

## 3. P4 · 地图选点：只剩「单点模式 + POI」两件

### 3.0 先纠正 v1.0

**搜索已经做好了，不是要做。**

```
git show origin/onway-ios:.../MapPickerView.swift | grep -n "searchEntry"
  708:                searchEntry          ← body 里在用
  738:    private var searchEntry: some View  ← 长得像输入框，实际是按钮（点开面板）
grep -n "AddressSearchPanel\|applySearchResult"
  718:            AddressSearchPanel(
  723:                    applySearchResult(result)
  798:    private func applySearchResult(_ result: AddressSearchResult)
```

配套 key 也已存在（`en.lproj/Localizable.strings:495/497`）：

```
map.picker.search.hint         Type a place name to find it on the map.
map.picker.search.placeholder  Search for a place
```

**所以 v1.0 §3③「新增顶部搜索条」、§3④「不用 .searchable 是判断」、§5 的两个 search/title key，全部作废。**

另外 v1.0 说 POI 在 `:727` 是错的：

```
grep -n "excludingAll" → 919
```

### 3.1 现在真正缺的两件

| # | 缺什么 | 证据 |
|---|---|---|
| ① | **单点模式**：`onConfirm` 是双点 `(MapPickerPoint, MapPickerPoint)` | `MapPickerView.swift:672`（声明）、`:681`（init 默认值）；全文件该签名出现 **2** 次 |
| ② | **POI 全关**：地图上没有任何地名 | `:919` `.mapStyle(... pointsOfInterest: .excludingAll)` |

**这两件之外，选点页的搜索、定位提示条、轻点落点、长按微调、反查，全部已就绪。**

### 3.2 单点模式：为什么必须改契约

现在 B2 点「在地图上选点」→ 回调一次给两个点 → 两个地址**一起被覆盖**：

```
SendPlaceView.swift:517-521
  MapPickerView(locationProvider:) { pickupPoint, dropoffPoint in
      applyMapPoint(pickupPoint, to: .pickup)
      applyMapPoint(dropoffPoint, to: .dropoff)
```

用户只想改送达地，取件地被静默改掉。**这是 v1.0 审计 P6，也是 P4 现在唯一的真缺口。**

**改法（建议）**：给 `MapPickerView` 加一个只回单点的入口，例如

```swift
MapPickerView(locationProvider:, role: .dropoff) { point in ... }   // 单点
MapPickerView(locationProvider:) { pickup, dropoff in ... }          // 双点（保留给 C1）
```

`role` 已存在（`MapPickerRole: .pickup/.dropoff`，`MapPickerView.swift:61`），且角色标签已在用（`MapPickerCopy.pickup` = `Pick up`、`.dropoff` = `Deliver to`，`:99-100`），**不需要新增标题 key**。

### 3.3 POI：一行改动，但要产品定范围

```
现在：.pointsOfInterest: .excludingAll        （:919）
建议：保留交通与地标，关掉商业 POI
```

**【判断】**：全关的代价是「用户在陌生区域认不出这是哪」；全开的代价是地图变花、与「信息密度优先」冲突。留交通/地标是折中。
**这条没有外部依据，是判断**；范围需产品确认（见 §8）。

### 3.4 定位失败的降级（现状四档，只差一处）

| 情形 | 现状 | 建议 |
|---|---|---|
| 未授权 | 提示 + `Enable location` | 保留，并在提示里明说「仍可搜索或点地图」 |
| 已拒绝 | 只给「去设置」 | 加 `Try again`（从设置回来点一下即可） |
| 定位失败/超时 | `Retry`（仅可重试时） | 保留 |
| 精度不足 | 一句提示 | 保留 |

`LocationBanner` 结构已支持四档（`MapPickerView.swift:228` 起），**只差 denied 档加一个动作**。

### 3.5 差距汇总（带证据）

| 项 | 证据 |
|---|---|
| 搜索条 + 面板 + 选中落点 | ✅ `:708` / `:718` / `:723,798` |
| 定位四档提示条 | ✅ `:197-330` |
| 轻点落点 / 长按微调 | ✅ `:933`（`SpatialTapGesture`）、`:948`（长按微调） |
| **单点模式** | ❌ `:672,681` 双点签名（2 处） |
| **POI 策略** | ❌ `:919` |
| denied 的 `Try again` | ❌ 需改 `:320-331` 那一档 |

---

## 4. 落地顺序（按裁决调整）

| 顺位 | 项 | 改动面 | 难度 | 说明 |
|---|---|---|---|---|
| — | P1 | 归 **#122** | — | 本文不再排期；chevron 另开卡 |
| 1 | **P2 + P3 已发布屏** | 1 新组件 + 2 路由 + 6 key | ★★☆ | 组件签名见 §2.1；难点在「回来还能看到」（首页 / Carry 段数据） |
| 2 | **P4 单点模式 + POI** | 1 文件 + 1 调用方（B2）+ 一行 mapStyle | ★★☆ | **比 P2/P3 简单**：搜索已就绪，只剩契约改造 |

**P4 为什么不再是最难**：v1.0 把它评 ★★★ 的理由是「要新建搜索」，那是错的。
现在它只有「单点模式动契约」这一件硬活，而 P2/P3 要新组件 + 新路由 + 两块不同实体卡 —— **P2/P3 更难**。

**P4 仍要单独一张卡**：`MapPickerView` 同时被 B2 与 C1 使用，改契约要两边一起验收（C1 保留双点）。

---

## 5. 需要新增的 L10n key（只剩 6 个）

> v1.0 列 15 个，其中 9 个是已有 key 或不需要 —— 已删。

| key | en | 用在哪 |
|---|---|---|
| `publish.result.request.title` | `Request published` | P2 标题 |
| `publish.result.request.waiting` | `No carrier yet` | P2 等待标题 |
| `publish.result.request.waitingMessage` | `We're notifying carriers along your route. You'll get a notification when someone matches.` | P2 等待说明 |
| `publish.result.route.title` | `Route published` | P3 标题 |
| `publish.result.route.waiting` | `No requests along your route yet` | P3 等待标题 |
| `publish.result.route.waitingMessage` | `We'll notify you when a sender publishes along this route.` | P3 等待说明 |

复用已有：`Submit request` / `Publish route` / `Submitting…` / `Publishing…` / `Retry` / 四个取消原因 / `Tap the map to drop a pin` / `Search for a place` / `Pick up` / `Deliver to`。

---

## 6. 明确不做的

| 不做 | 理由 |
|---|---|
| 详情页放「推进状态」 | 承运方推进是 C8 的事，混进来会让寄件方看到不该做的按钮 |
| 「已发布」做成 Toast | 用户的问题是持续性的（在等谁），Toast 会消失 |
| 新建第 27 个页面做 P3 | Carry 段加「路线卡 + 沿途 N 单」即可 |
| **列表行内滑动取消**（v1.0 理由已换，见 §6.1） | 见下 |

### 6.1 取消为什么只放详情（v1.0 理由作废）

v1.0 写的是：「误触代价高（不可撤销），**而且我们已经有 B10 二次确认**；多一层入口只会让误触概率上升。」
**后半句把前半句取消了** —— 列表行入口同样要走 B10，确认层数一样，误触成本并不比详情更高。

换成两条站得住的：

1. **单一取消路径**：取消是终态操作，只留一个入口，用户和实现者都只需维护一条路径（这条也是 v1.0 §8 待确认 #1 自己提到的，那才是真理由）。
2. **手势冲突**：列表行已经整块可点（`.onTapGesture` + `.contentShape`，`OrdersListView.swift:507`），再叠 `swipeActions` 等于同一区域挂两个手势；滑动手势会先吃掉 touch，导致「想点却滑了」或「想滑却点进去了」。

---

## 7. 依据分级（按评审收紧）

| 结论 | 级别 | 说明 |
|---|---|---|
| 选点页需要搜索（已实现） | **代码** | `MapPickerView.swift:708/718/723/798` |
| 单点模式需要改契约 | **代码** | `:672/681` 双点签名，`:517-521` 调用方双写 |
| 已发布屏不存在 | **代码** | `grep -rn PublishResult` = 0 |
| 取消只放详情：单一路径 + 手势冲突 | **判断** | 无外部出处，靠代码事实（整块可点已存在）推理 |
| 「已发布」该独立成屏、不用 Toast | **判断**（自曝） | **本轮没有抓竞品原文**，只按「用户问题具有持续性」推理，不能当权威 |
| P2/P3 共用模板 | **团队规则 + 结构对照** | 见 §2.0 七槽位表 |
| 等待态给取消出口 | **产品裁定** | IA-FLOW §0：PENDING 可取消 |
| 骨架优先于 blocking spinner | **二手转述** | 来自 `ios-design-guidelines` 技能对 HIG 的转述，**未读 Apple 原文**（HIG 页面 JS 渲染，`web_fetch` 只拿到标题） |
| 搜索条在顶部、地图在下 | **判断** | v1.0 标成「调研」，实际 Grab 的页面结构我只读到文字描述（帮助中心说明「移动地图」与「点地址栏输入」并存），**没有截图为证**，故降级为判断 |
| POI 保留交通与地标 | **判断** | 无外部出处 |
| 卡片整块可点 + chevron 只做可见性 | **判断** | 44pt 触控是 HIG 转述，chevron 是审美/可发现性取舍 |

**自曝一条**：v1.0 把「搜索在上」写成调研结论，是把「Grab 帮助中心提到两种方式并存」过度解读成了「布局是搜索在上」。**这是本轮第二个应该被降级的地方。**

---

## 8. 待产品确认

| # | 分支 | 选项 | 我的倾向 |
|---|---|---|---|
| 1 | POI 保留范围 | 全关（现状）/ 只留交通与地标 / 全开 | 只留交通与地标 |
| 2 | 已发布屏的「取消请求」是否直达 | 直达 B10 / 先回 B9 再取消 | 直达 B10（少一步，且仍然只有一条取消路径） |
| 3 | P3 主操作 | 看沿途单 / 编辑路线 | 看沿途单 |
| 4 | 失败态是否允许「编辑详情」跳回上一步 | 允许 / 只有重试 | 允许 |
| 5 | 角色标签是否需要页面标题 | 不要（现状）/ 要 `Set drop-off` | **不要**：现有 `Pick up`/`Deliver to` 已区分，加标题是重复 |
