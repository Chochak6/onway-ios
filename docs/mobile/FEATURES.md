# Onway 移动端 —— 功能实现说明（现状）

> 最后对照代码核对：2026-12-12。**每一条都去代码里核过**，没有推测。
> 架构与分层见 `README.md`；本文只管「功能怎么走、每页管什么、校验是什么」。

---

## 0. 一句话总览

已实现两条完整下单流程（寄件 4 步、承运 3 步）和一套认证流程。
**只有认证真正连着 `AuthRepository`**；首页、订单页、承运首页、个人页的数据都是页面内静态样例（没有后端）。

四个根 Tab：`Send` / `Carry` / `Orders` / `Me`（`OnwayApp.swift` 的 `MainTab` 枚举）。

---

## 1. 认证流程：A1 → 注册 / 登录 → 主 Tab

### 入口与状态机

`OnwayApp.swift` 的 `RootView` 只有一个布尔 `isAuthenticated`：

```
未认证 → NavigationStack { AuthFlowRoot }
已认证 → MainTabView
```

`AuthFlowRoot` 内部三态（`OnwayApp.swift:207`）：

```swift
private enum Step {
    case welcome                      // 首屏
    case login(prefillEmail: String)  // 登录，可带预填邮箱
    case register
}
```

### 页面链路

| 步 | 页面 | 源文件 | 关键点 |
|---|---|---|---|
| A1 | 欢迎页 | `Auth/A1WelcomeView.swift` | 全屏居中 icon + 两个按钮：`Create an account` → `.register`；`I already have one` → `.login` |
| A2 | 注册页 | `Auth/RegisterView.swift` | 四字段；**注册成功后自动登录**（见下） |
| A3 | 登录页 | `Auth/LoginStepView.swift` | **两步**：先邮箱、再密码（`LoginStep` 枚举 `.email` / `.password`） |

### 注册成功后自动登录 —— 两个失败态必须分开

`RegisterResult` 里**没有 token**（安全投影，NFR-13），token 只在登录时签发。所以注册成功后必须立刻用同一份凭据再调一次 `login`。

于是产生两种**完全不同**的失败，`AuthPhase` 把它们在类型上分开（`Auth/AuthState.swift`）：

| 情况 | 状态 | 用户该做什么 |
|---|---|---|
| 注册请求本身失败（400 / 409 / 网络 / 500） | `.registrationFailed(AuthFailure)` | 改输入重试 |
| **注册成功、自动登录失败** | `.registeredButLoginFailed(email:)` | 去登录（账号已建好） |

合并成一个「注册失败」提示的后果是真实的：用户会再注册一次 → 收到 409 → 彻底困惑。

`AuthFailure` 里还有一个值得知道的 case：

- `.createdButUnreadable` —— 注册返回 2xx 但响应读不出。**账号其实已经建好了**，不能归进 `.unexpected`（那个语义是「账号没有被创建」）。

### 校验规则（`Auth/AuthValidation.swift`）

| 字段 | 规则 | 依据 |
|---|---|---|
| 邮箱 | trim → Unicode NFC → `en_US_POSIX` 转小写，再校验格式；≤ 254 | 两端都归一化，否则「注册成功却永远登录不上」 |
| 密码 | **≥ 8 字符**，且 **UTF-8 ≤ 72 字节** | BCrypt 只处理前 72 字节，超出**静默截断**。64 个汉字 = 192 字节，用户以为设了强密码，实际只有前 24 个汉字生效 |
| 显示名 | ≤ 80 字符 | 以后端 80 为准（decisions.md 交叉冲突已裁） |
| 确认密码 | 必须与密码一致 | — |

401 只说「账号或密码错误」，**绝不区分是邮箱错还是密码错** —— 否则等于给攻击者一个邮箱枚举接口。

### 归一化归属

归一化（trim / NFC / POSIX 小写）唯一实现在 `AuthViewModel.normalizeEmail`。Repository 与页面都不做第二遍——两处规则必然改漏一处。

---

## 2. 寄件流程：B1 → B2 → B3 → B4

外壳与路由：`OnwayUI/Home/HomeView.swift` 的 `HomeRoute` 枚举 + `destination(for:)`。

```
HomeRoute: sendParcel → sendPlace → sendTime → sendReview
```

### B1 包裹信息 — `Send/SendParcelView.swift`

| 项 | 内容 |
|---|---|
| 标题 / 步 | `Parcel` / `Step 1 of 4` |
| 字段 | 包裹类型（`ParcelKind`：documents / parcel / box / fragile）、尺寸（长宽高，cm）、重量（kg） |
| 类型 | `ParcelDimensions`（三个 `String`，不是 `Int` —— 用户输入到一半也要能显示） |
| 校验 | `ParcelValidation` 逐字段返回 `FieldError`（每个字段下方有独立提示位） |
| 上限 | 单边 ≤ **3000 cm**；重量 ≤ **500 kg**；都必须是正整数 |
| 阻塞 | `ParcelStepBlocker.first(...)` 只报**一个**原因（尺寸非法 → 重量非法），按字段顺序取第一个 |

**为什么只报一个**：同时列出两个「你还没填完」会把表单变成错误清单，用户反而不知道先改哪个。

**为什么有上限**：不是真实性约束，是挡住输入法误触（多按一个 0 就变 10 倍）+ 避免服务端 400。

**不接受小数**（`2.5`）、负数、零、带单位输入（`10cm`）、全角数字——单位由组件另行显示。

### B2 取件地与送达地 — `Send/SendPlaceView.swift`

| 项 | 内容 |
|---|---|
| 标题 / 步 | `Places` / `Step 2 of 4` |
| 字段 | `pickup` / `dropoff`，纯手输文本 |
| 草稿类型 | `SendPlaceDraft`（两个 `String`） |
| 校验 | `SendPlaceDraft.validate()`：任一为空 → `errorRequired`；两个都空时**只报一次** |
| 交互 | 中间有对调按钮，启用条件由 `canSwap`（两个都非空）决定 |

地址**不做格式校验**：本期是纯手输文本，没有坐标、没有行政区划，任何「格式校验」都是猜的。地图（M-03）未做，C1 也是同一处境。

### B3 取件时间 — `Send/SendTimeView.swift`

| 项 | 内容 |
|---|---|
| 标题 / 步 | `Schedule` / `Step 3 of 4` |
| 模式 | `SendTimeMode`：`.exact`（精确时刻）/ `.window`（时间窗） |
| 草稿类型 | `SendTimeDraft`：`mode` + `exact` + `earliest` + `latest` |
| 校验 | `validate()`：**仅** `.window` 模式下 `latest <= earliest` 时报 `errorLatestBeforeEarliest` |
| 默认值 | 固定日期（2026-12-12）的整点，**不是 `Date()`** |

**为什么默认值不用 `Date()`**：快照与测试需要可复现的值，当前时间每次都不同。

### B4 核对与提交 — `Send/SendReviewView.swift`

| 项 | 内容 |
|---|---|
| 标题 / 步 | `Review` / `Step 4 of 4` |
| 结构 | `SendReviewDraft` 三段：`route`（起终点）/ `when`（时间）/ `cargo`（货物），每段是 `[SendReviewItem]`（label + value） |
| 汇总来源 | `HomeView.reviewDraft()` 把前几步的草稿拼成三段——**标签走 L10n、值取草稿原文** |
| 价格 | 本期显示 `—`（`HomeView.swift:331`）。建议价要等后端（Q-04 裁定：随创建响应返回） |
| 提交后 | `path.removeAll()` 回首页 |

**本期提交不建单**：真正的 `POST /delivery-requests` 要等后端接上（M-04 提交后订单进 PENDING）。现在只把流程走通。

---

## 3. 承运流程：C1 → C2 → C3

有两个入口，**各自一栈**：

- `OnwayUI/Carry/CarryHomeView.swift` 的 `Route` 枚举（承运 Tab 根页）
- `OnwayUI/Home/HomeView.swift` 的 `HomeRoute`（首页内容层的承运段）

两个枚举都指向同一批页面，但互不影响：从 Carry Tab 进的 C1 返回时回承运首页，从首页进的回首页。这就是「每个 Tab 各自一栈」。

### C1 路线起终点与出行时间 — `Carry/CarryRouteView.swift`

| 项 | 内容 |
|---|---|
| 标题 / 步 | `Carry route` / `Step 1 of 3` |
| 字段 | 起点、终点（手输）、出发、到达（`Date?`）、可载重量（kg）、可载空间（L） |
| 草稿类型 | `CarryRouteDraft`（时间是 `Date?`，`nil` = 未选） |
| 阻塞枚举 | `CarryRouteBlocker`：`originMissing` / `destinationMissing` / `departureMissing` / `arrivalMissing` / `arrivalBeforeDeparture` |
| 校验 | `CarryRouteValidation.firstBlocker(for:)` 按字段顺序返回第一个 |
| 容量上限 | 重量 ≤ **2000 kg**；空间 ≤ **20000 L** |

**时间用 `Date?` 而不是给个默认时刻**：`AddressInputRow` / `AppDatePicker` 只能显示已有值，表达不了「未选」。塞一个假默认值再在旁边提示「请先选择」，界面就自相矛盾（B1 踩过这个坑）。

**到达早于出发才拦，相等不拦**：同一时刻出发并到达是合法的（极短程）。任一时间为 `nil` 时不判顺序——那是「还没填」，由对应的 `xxxMissing` 报，两件事混在一起会让提示说错话。

**容量不是必填**，所以 `capacityIssue(_:isWeight:)` 必须区分三种结果：空串 → `nil`（没问题，也没填）；非空但不合法 → `.notPositive`；超上限 → `.exceedsLimit(limit:)`。这与 B1 的 `parseInt` 不同——那里重量必填，「空」和「非法」都归成 `nil`。

**容量错误不复用 `FieldError`**：`FieldErrorCode.tooShort` 的文案是「至少需要 %@ 个字符」，对数字字段是错的话。容量要「必须大于 0」与「最多 N」两句独立说法。

### C2 运输方式与可用容量 — `Carry/CarryCapacityView.swift`

| 项 | 内容 |
|---|---|
| 标题 | `CarryCapacityCopy.title`（无 step 徽标） |
| 模式 | `CarryVehicleMode`：car / bicycle / walk |
| 车型 | `CarryVehicleClass`：**10 个**芯片（motorcycle / car / small / fourWheel / miniVan / van / medium / large / iveco / microCargo） |
| 容量 | `capacityText: String`（存原文，不存 `Double`——解析失败与空串要区分） |
| 校验 | `validate()`：空 → `errorMustBePositive`；`Double(t) <= 0` 或解析失败 → 同一条 |

### C3 货物限制与发布 — `Carry/CarryRestrictionsView.swift`

| 项 | 内容 |
|---|---|
| 标题 / 副标题 | `CarryRestrictionsCopy.title` / `What you can carry` |
| 限制项 | `CarryRestriction`：`smallCargo` / `coldChain` / `noFragile` / **`noLimit`** |
| 互斥规则 | `noLimit` 是**独占项**：勾上它 → 其余全部清空；取消它 → 其余恢复可选 |
| 其他 | `sharedDelivery`（是否参与拼单，默认 true）、`capacitySummary`（上一步带回的只读回显） |
| 校验 | `validate()` 恒返回 `nil`——本页没有阻塞条件 |
| 发布后 | 连退三层回承运首页 |

**互斥规则在 `CarryRestrictionsDraft` 里，不在视图里**：`toggle(_:)` 与 `normalized(_:)` 都在值类型上，`init` 里也归一化（外部可能传 `[.coldChain, .noLimit]` 进来，不归一化就会造出 UI 表达不了的非法态）。

**本期不真的建路线**：真正的 `POST /routes` 等后端（M-06-15）。

---

## 4. 四个 Tab 的页面

| Tab | 页面 | 源文件 | 数据来源 |
|---|---|---|---|
| Send | `HomeView` | `Home/HomeView.swift` + `HomeContent.swift` | 静态样例（`HomeSampleData`） |
| Carry | `CarryHomeView` | `Carry/CarryHomeView.swift` | 静态样例（`CarryHomeSampleData`） |
| Orders | `OrdersListView` | `Orders/OrdersListView.swift` | 静态样例（`OrdersListSampleData`） |
| Me | `ProfileView` | `Profile/ProfileView.swift` | 静态样例 |

### 首页 `HomeView`

内容层 `HomeContent<CarryContent: View>` 是**泛型**：它不认识 `CarryHomeContent`，承运内容由外壳以 `@ViewBuilder carryContent:` 注入。这样内容层不必 import 承运页，两边可以独立演进。

分段 `HomeSegment`（`.send` / `.carry`）是**页内视图切换**，不是身份选择：同一个账号两种工作流，没有「我是谁」这件事。

`HomePhase` 四态：`.loading` / `.loaded([HomeSampleOrder])` / `.empty` / `.failed(message:)`。`.loaded([])` 按「没有进行中的订单」处理，与 `.empty` 同一渲染。

### 承运首页 `CarryHomeView`

三处交互点，处理方式**刻意不同**（T183）：

| 交互点 | 处理 | 为什么 |
|---|---|---|
| `Edit` | 接真路由 → `CarryRouteView` | C1 已存在 |
| 顺路任务整卡 | **纯展示**（去掉 `isInteractive` / 箭头 / `.isButton`） | 目标页（顺路任务列表）没做。灰掉的入口仍在说「这里通向别处」，用户会反复点；纯展示撤回这个承诺，同时留下「3 单可接、绕行 0.8 km」这条有价值的信息 |
| `I have delivered it` | 保留按钮形状 + `isEnabled: false` | 送达确认页没做。这是本屏唯一动作，抽掉会让在途订单只剩空壳；禁用态是平台既有的「暂不可用」表达 |

### 订单页 `OrdersListView`

两段 `OrdersListSection`：`.active`（`!isTerminal` = PENDING + ACCEPTED + PICKED_UP + IN_TRANSIT）/ `.completed`（`isTerminal` = DELIVERED + CANCELLED）。

⚠ **与 Domain 的三组口径不一致**：`OrderGroup` 是 `pending` / `active` / `completed` 三组，且 `.active` **不含** PENDING。UI 这两段是设计图要的两段。接后端时要用「两次查询的并集」（`.pending` + `.active`）或先统一口径——这件事已记在 req 里，别在接接口时临时决定。

---

## 5. 状态怎么传：草稿提在栈宿主，不走 `@Observable`

多步流程的中间输入统一由**栈宿主视图**用 `@State` 持有，逐层往下传 `initial:`，回来时收 `onNext(draft:)`：

```swift
// HomeView.swift
@State private var sendPlace = SendPlaceDraft()
@State private var sendTime  = SendTimeDraft()

case .sendPlace:
    SendPlaceView(initial: sendPlace) { draft in
        sendPlace = draft
        path.append(.sendTime)      // 收到草稿 → 存下来 → 压下一层
    }
```

承运侧同构（`CarryHomeView` 的 `@State capacity`）。

**为什么不用 `@Observable` 的共享 ViewModel**：

1. 草稿是**一个流程内**的临时数据，流程结束（`path.removeAll()`）就该消失。放进长生命周期对象，就要额外管「什么时候清空」，而漏清就是「上一个人的地址出现在下一单里」。
2. 多一层对象后，「这个值从哪来」要跳三处才能回答：视图 → ViewModel → 谁的 `@State`。而 `@State` 在栈宿主上时，读代码的人抬头就能看见。
3. 每个 `*Content` 保持无状态（只接收 `@Binding` 或值），才能离屏渲染拍基线。

认证是例外，用了 `AuthViewModel`（`@MainActor @Observable`）——因为它的状态要跨页面存活（`phase` / `session` / `lastSubmittedEmail`），而且必须能脱离界面被单测。这条边界是「流程内的临时草稿」vs「跨页面的会话状态」。

---

## 6. 校验规则汇总

| 位置 | 规则 | 上限 | 失败表现 |
|---|---|---|---|
| 邮箱 | NFC + POSIX 小写 + 格式 + ≤ 254 字符 | — | 字段行内 `FieldError` |
| 密码 | ≥ 8 字符 **且** UTF-8 ≤ 72 字节 | 72 字节 | 行内 |
| 显示名 | ≤ 80 字符 | 80 | 行内 |
| B1 尺寸 | 正整数，单边 > 0 | 3000 cm | 行内 + `ParcelStepBlocker` |
| B1 重量 | 正整数，> 0 | 500 kg | 行内 + `ParcelStepBlocker` |
| B2 地址 | 非空（trim 后） | — | 整页一条（两个都空时只报一次） |
| B3 时间窗 | `latest > earliest` | — | 整页一条 |
| C1 地址 | 非空（trim 后） | — | `CarryRouteBlocker` |
| C1 时间 | 到达 ≥ 出发；`nil` 单独报 missing | — | `CarryRouteBlocker` |
| C1 容量 | 非负整数，> 0；空 = 未填（不算错） | 2000 kg / 20000 L | `CarryCapacityIssue` |
| C2 容量 | `Double` > 0 | — | 整页一条 |
| C3 | 无阻塞 | — | — |

**共同取舍**：阻塞类错误**只报第一个**（按字段顺序），不刷一屏；字段类错误逐字段报，因为每个字段下方有独立提示位。

---

## 7. 本期没接后端的地方（别当成 bug）

| 位置 | 现状 | 接真接口时改哪 |
|---|---|---|
| 首页进行中订单 | `HomeSampleData.activeOrders` 静态两条 | 换成 `HomePhase` 的输出 |
| 承运首页（路线/顺路任务/活跃任务/收益） | `CarryHomeSampleData` 静态 | 同上；收益要改成 `CarryRepository.monthlyEarnings` |
| 订单列表 | `OrdersListSampleData` 静态六单 | 换成 `OrderRepository.fetchOrders` |
| 个人中心 | 静态 | 待定 |
| B4 建议价 | 显示 `—` | 随创建响应返回（Q-04） |
| B4 提交 | 只回首页，不建单 | `RequestRepository.createRequest` |
| C3 发布 | 只回首页，不建路线 | `RouteRepository.publishRoute` |
| 认证 | **已接** `AuthRepository`（`AuthViewModel`） | 已通；`AppEnvironment.mode` 切 `.live` 即可 |

仓储协议在 `OnwayDomain/Repositories.swift`。Mock 与 Live 的切换点是 `OnwayApp/AppEnvironment.swift` 的一个常量（见 `README.md` 第 4 节）。

**为什么页面里不造假 Repository**：假 Repository 会让「接真接口」看起来只差一行注入，而实际上加载态、错误态、分页全都不存在 —— 那种「看起来快好了」比明摆着的空缺更容易出事。所以静态样例集中在 `*SampleData`，注释写明「骨架展示数据，接真接口时替换」。

---

## 8. 想改某一步，先看这张表

| 想改 | 改哪个文件 |
|---|---|
| 认证首屏（A1） | `Auth/A1WelcomeView.swift` + `OnwayApp.swift` 的 `AuthFlowRoot.Step` |
| 登录两步 | `Auth/LoginStep.swift`（状态机）+ `Auth/LoginStepView.swift` |
| 注册校验 | `Auth/AuthValidation.swift`（纯函数，可单测） |
| B1 字段或上限 | `Send/SendParcelView.swift` 的 `ParcelValidation` |
| B2 地址逻辑 | `Send/SendPlaceView.swift` 的 `SendPlaceDraft` |
| B3 时间模式 | `Send/SendTimeView.swift` 的 `SendTimeDraft` / `SendTimeMode` |
| B4 汇总行 | `Home/HomeView.swift` 的 `reviewDraft()` |
| C1 校验 | `Carry/CarryRouteView.swift` 的 `CarryRouteValidation` |
| C3 限制项 | `Carry/CarryRestrictionsView.swift` 的 `CarryRestriction` + `CarryRestrictionsDraft.toggle(_:)` |
| 加一步 | 对应 `HomeRoute` / `Route` 加 case → `destination(for:)` 补页面（编译器会提醒） |
