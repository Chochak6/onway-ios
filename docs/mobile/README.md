# Onway 移动端 —— 架构总览（现状）

> 最后一次对照代码核对：2026-12-12。文中的文件数与行号都以那天的 `mobile_app/` 为准。
> 如果你读到的时候数字对不上，**以代码为准，回来改这份文档**——它的价值全部在于「可以当现状读」。

---

## 0. 这份文档是什么，以及该先读哪份

`docs/mobile/` 下现在有三份，分工不同：

| 文档 | 写的是什么 | 能不能当现状读 |
|---|---|---|
| `README.md`（本文） | **当前的**技术栈、分层、依赖方向、怎么跑 | ✅ 能 |
| `FEATURES.md` | 两条下单流程与认证流程的实际页面链路 | ✅ 能 |
| `ARCHITECTURE.md` | 2026-12-08 的**选型论证**：Flutter 还是原生 Swift | ❌ **不能** |
| `DOMAIN-SKELETON.md` | 语言中立的领域类型骨架（设计稿） | ❌ 只作设计意图参考 |

关于 `ARCHITECTURE.md`：那份文档里有一张「待决策清单」，两条路线并列论证。**那些决策已经全部落地了**——项目就是 SwiftUI + SPM，没有 Flutter。所以它不该被当现状读。

但它不该删：它记录了「为什么当时没有直接选 Flutter」，那是这个决策链里唯一留下的证据。将来有人问「你们当初为什么不走跨平台」，答案在那份文档里，不在代码里。

**阅读顺序建议**：本文 → `FEATURES.md`（想知道功能怎么走）→ 具体源文件（想知道细节）。

---

## 1. 技术栈

| 项 | 取值 | 出处 |
|---|---|---|
| 语言 / UI | Swift + SwiftUI（`@Observable` 做状态） | `Package.swift` |
| 构建系统 | Swift Package Manager，**没有手写 `.xcodeproj`** | `mobile_app/Package.swift` |
| 最低版本 | iOS 17 / macOS 14 | `Package.swift:25` |
| 包名 | `Onway` | `Package.swift:21` |
| 依赖 | 第三方零依赖，全部用系统框架 | `Package.swift` |

**为什么用 SPM 而不是 `.xcodeproj`**：验收命令要能被机器判定（`swift build` / `swift test` 有明确退出码），而 `.xcodeproj` 只能在 Xcode 里点。另外依赖方向由 `Package.swift` 的 target 依赖强制，反向引用会编译不过——这一条是本文第 3 节那套分层的地基。

`mobile_app/DesignPreview/` 是**独立的 Xcode 预览工程**，不参与 SPM 构建，也不在 `swift test` 的扫描范围里。它的作用是「设计图的可运行基准」（见第 8 节）。

---

## 2. 四层分层与依赖方向

```
              ┌──────────────┐
              │   OnwayApp   │  3 个文件：App 入口、依赖容器、环境开关
              └──────┬───────┘
                     │
              ┌──────▼───────┐
              │   OnwayUI    │ 29 个文件：页面（外壳 + 内容层）+ ViewModel
              └──┬────────┬──┘
                 │        │
        ┌────────▼──┐  ┌──▼──────────┐
        │ OnwayData │  │ OnwayUIKit  │  34 个文件：设计令牌 + 基础组件
        │ 8 个文件  │  └──┬──────────┘
        └────────┬──┘     │
                 │        │
              ┌──▼────────▼──┐
              │ OnwayDomain  │  8 个文件：协议、值类型、状态机
              └──────────────┘
```

依赖方向是**单向**的，由 `Package.swift` 的 `dependencies` 强制：

```
OnwayUI → OnwayData  → OnwayDomain
OnwayUI → OnwayUIKit → OnwayDomain
OnwayDomain → （什么都不依赖）
```

| 层 | 文件数 | 装什么 | 不准装什么 |
|---|---|---|---|
| `OnwayDomain` | 8 | 仓储协议、值类型（`Money` / `PositiveInt` / `OrderStatus`）、状态机、`AppError` | 任何 `import SwiftUI` / `UIKit`；任何 HTTP 概念（`URLSession` / `statusCode`） |
| `OnwayData` | 8 | `*RepositoryMock` / `*RepositoryLive`、`HTTPClient`、`HTTPErrorMapper` | 看不见 `OnwayUI`（这是第 3 节的全部前提） |
| `OnwayUIKit` | 34 | 设计令牌（颜色/字号/间距/圆角/图标）+ 基础组件（`AppButton` / `AppScreen` / `CardContainer` / `StatusChip` …） | 业务实体判断 |
| `OnwayUI` | 29 | 页面（`*View` 外壳 + `*Content` 内容层）、ViewModel、校验、文案映射 | 直接调网络（`URLSession`）；自绘颜色与字号 |

`OnwayDomain` 那 8 个文件是：

```
AppError.swift        错误语义 + Loadable 四态 + AuthToken
AuthTokenStore.swift  token 存储契约（见第 3 节末）
FormState.swift       泛型表单状态（FormField / FormSubmission / FormState）
MatchResult.swift     匹配四态 + FieldError
OrderStatus.swift     6 值状态机 + 流转权威
Primitives.swift      PositiveInt / GeoPoint / Distance / Duration_ / Score / MatchWeights
Repositories.swift    5 个仓储协议 + 实体（OrderSummary / Money / Page / OrderQuery …）
ServiceType.swift     服务类型枚举（ServiceType）
```

⚠️ `Repositories.swift` 一个文件里既有**协议**又有**实体**，是有意的：它们互相引用（协议签名用实体类型），拆两个文件只会制造循环依赖的错觉。但新增协议时请加到这一份里，别另起文件——第 3 节解释为什么这件事必须集中。

---

## 3. 为什么仓储协议在 `OnwayDomain`，不在 `OnwayUI`

**这是整个架构里最容易搞错、且搞错了不会报错的一处。** 单独给一节。

### 错误写法长什么样

```swift
// Sources/OnwayUI/Protocols/CarryRepository.swift
public protocol CarryRepository: Sendable { … }   // ← 看起来完全合理，其实是错的
```

看起来没问题：协议只被页面用，放页面层顺理成章。**但它在 `OnwayData` 里永远无法实现。**

### 为什么

`Package.swift` 里：

```swift
.target(name: "OnwayData", dependencies: ["OnwayDomain"])                        // :39
.target(name: "OnwayUI",   dependencies: ["OnwayDomain", "OnwayData", "OnwayUIKit"])  // :54
```

`OnwayData` 只依赖 `OnwayDomain`，**看不见 `OnwayUI`**。于是：

```swift
// 放在 Sources/OnwayData/Carry/CarryRepositoryLive.swift
struct CarryRepositoryLive: CarryRepository { … }
// error: cannot find type 'CarryRepository' in scope
```

这个问题 **`swift build` 单独跑是发现不了的**——协议放错层时项目照样编译通过，只是永远没有人能 conform 它。它只在「接后端」那一刻才暴露，而那时你已经写完了页面。

### 后果有多严重

「接后端只换实现、UI 一行不改」这条路会被**这个声明位置**直接堵死。剩下两条绕法都更糟：

- 让 `OnwayData` 反向依赖 `OnwayUI` → 分层崩，而且会引入更严重的循环
- 把网络实现写进 `OnwayUI` → 门禁 G-11 直接判违规

### 这个债还过一次，值得记住

`AuthTokenStore` 原本声明在 `OnwayUI/Auth/AuthState.swift`，症状一模一样：`OnwayData` 里的 `HTTPClient` 与所有 `*RepositoryLive` 都取不到 token，`AuthenticatedHTTPClient` 根本没法写。

2026-12-11 晚，它被搬到 `Sources/OnwayDomain/AuthTokenStore.swift`，头注释就记着这件事：

> 为什么在 Domain 而不是 UI：`OnwayData` 只依赖 `OnwayDomain`。协议若在 `OnwayUI`，`HTTPClient` 与所有 `*RepositoryLive` 都取不到 token，「接后端只换实现、UI 一行不改」当场失效。

同一天，`CarryRepository` 也踩了同一个坑（评审时用探针才验出来），随后搬进 `Repositories.swift`。

### 判断方法（照做就不会错）

新加一个协议前问一句：**「`OnwayData` 里的某个类型需要 conform 它吗？」**

- 需要 → 放 `OnwayDomain`（这就是为什么**所有仓储协议**都在那儿）
- 不需要，只是页面之间的接口 → 才可以放 `OnwayUI`

`OnwayUI/Protocols/` 目录现在放的是 `Unimplemented*` **空壳**（conform 到 Domain 协议的 struct），**不是协议**。空壳放 UI 合法：方向是 UI → Domain。别在这里找 `protocol`，找不到是正常的。

### 怎么验证一个协议放对了

别靠 `swift build`。在 `Sources/OnwayData/` 里临时放一个探针：

```swift
struct Probe: CarryRepository { … }   // 能编译 = 放对了
```

编得过才算通，编完删掉。这是这件事唯一有判别力的证据。

---

## 4. 依赖注入：Mock / Live 的切换点

两个文件，分工清楚：

| 文件 | 职责 |
|---|---|
| `OnwayApp/AppEnvironment.swift` | 只有**一个常量**：`static let mode: Mode = .mock`。三种模式 `.mock` / `.live(BackendConfig)` / `.mixed(Mixed)` |
| `OnwayApp/AppDependencies.swift` | 按 `mode` 构造全部仓储，持有为 `let`，App 启动时建一次 |

业务代码只依赖协议，**从不认识具体类型**：

```swift
let auth: any AuthRepository
let orders: any OrderRepository
let requests: any RequestRepository
let routes: any RouteRepository
let carry: any CarryRepository
```

**怎么切到真后端**：把 `AppEnvironment.mode` 从 `.mock` 改成 `.live(BackendConfig(...))`。如果后端只接通了一部分，用 `.mixed`，它对每个仓储单独指定，`nil` 的项回落到 Mock。

**为什么不用环境变量 / xcconfig**（`AppEnvironment.swift` 里有同样的论证）：环境变量在 iOS **真机上没有**，只有模拟器能设，等于只在测试里有效；xcconfig 把「用哪套」藏进构建配置，出问题时第一眼看不出。一个文件里一个常量，改起来最直接，也最好 review。

**已知限制**：`.live` 模式现在用的 token 存储是 `InMemoryAuthTokenStore`，进程重启就丢 token。接真后端时要换成 Keychain 实现，否则每次启动都要重新登录（`AppDependencies.swift` 里有 ⚠️ 标注）。

---

## 5. 外壳与内容层的拆分

**每一条带视觉的页面都拆成两个类型**，这是全项目 15 个页面共同遵守的约定：

```
XxxView     外壳：套 AppScreen +（如果它是 Tab 根页）套 NavigationStack，持有状态与路由
XxxContent  内容层：纯视觉，无导航、无滚动容器、无 @State 业务状态
```

例子（都在 `Sources/OnwayUI/`）：

| 外壳 | 内容层 |
|---|---|
| `Home/HomeView.swift` | `Home/HomeContent.swift` |
| `Send/SendParcelView.swift` | `SendParcelContent` |
| `Carry/CarryRouteView.swift` | `CarryRouteContent` |
| `Orders/OrdersListView.swift` | `OrdersListContent` |
| `Profile/ProfileView.swift` | `ProfileContent` |
| `Auth/RegisterView.swift` | `Auth/RegisterContent` |

### 为什么必须拆

`AppScreen` 的 `body` 根节点是 `ScrollView`，而 `ImageRenderer`（快照测试用的离屏渲染）**不布局 scroll content**。

实测数据（写在 `AppScreen.swift:182` 附近）：ScrollView 里放 6 张卡片，渲染结果 `uniqueColors = 1`——只剩背景色。

也就是说：**整页既基线在这个工具链里做不到。** 内容层必须是一个普通的 `VStack`，才能被 `ImageRenderer` 拍下来。所以快照永远只拍 `*Content`。

这条不是风格偏好，是工具链的边界。想「让整页也有基线」而去改 `AppScreen` 的滚动模型，会撞上第 7 节里那串键盘缺陷，已经试过两次了。

### 外壳要不要自己套 `NavigationStack`

**要。** `MainTabView` 外层不套栈（它只管 Tab 切换），所以每个 Tab 根页必须自己套——因为 `AppScreen` 用 `.navigationTitle` 渲染大标题、用 `.toolbar` 渲染右上按钮，**两者都要求 `NavigationStack` 祖先**。

没有栈的后果不是崩溃，是**标题缩成正文、工具栏整块不渲染**。编译、单测、内容层基线**全都发现不了**。

门禁里已有一条机器检查盯着这个（`gate.sh` 的「Tab 根页面 NavigationStack 检查」）。现在的四个 Tab 根页都套了：`HomeView` / `CarryHomeView` / `OrdersListView` / `ProfileView`。

### 导航结构：每个 Tab 一个独立栈

```
OnwayApp.swift ── MainTabView
                    ├── home   → HomeView      → NavigationStack(path: [HomeRoute])
                    ├── carry  → CarryHomeView → NavigationStack(path: [Route])
                    ├── orders → OrdersListView
                    └── me     → ProfileView
```

Tab 之间不共享导航栈。理由：共享栈会让「从订单页返回」回到首页。`HomeView` 与 `CarryHomeView` 各自有一套路由枚举，**它们指向同一个 C1 页面但互不影响**——从 Carry Tab 进的 C1 返回时回承运首页，从首页承运段进的回首页。

路由用 `enum` 而不是字符串：新增一页时 `destination(for:)` 的 `switch` 会编译报错，逼着人补目标页；字符串路由漏一个只会静默什么都不发生。

---

## 6. 测试与门禁

### 测试分层（与源分层一一对应）

| 测试 target | 测什么 | 依赖 |
|---|---|---|
| `OnwayDomainTests` | 状态机 36 格、值类型边界、契约围栏 | `OnwayDomain` |
| `OnwayDataTests` | Mock 行为、`HTTPErrorMapper`、`Live` 的错误映射 | `OnwayData` + `OnwayDomain` |
| `OnwayUIKitTests` | 组件逻辑 + **127 张像素基线** | `OnwayUIKit` + `OnwaySnapshotSupport` |
| `OnwayUITests` | 页面结构断言 + 内容层基线 | 全部 UI 相关 |
| `OnwayIntegrationTests` | 跨层协作（ViewModel + Repository + Domain） | Domain + Data + UIKit |

共 41 个测试文件。

`OnwaySnapshotSupport` 是一个**独立 target**，不是测试目录里的文件。原因写在 `Package.swift:58`：SPM 的 testTarget 不能被别的 target 依赖，harness 住在测试目录时只有它自己那个 target 能用。抽成 library 才能让 UI 与 UIKit 两套测试共用同一个 harness。

**基线位置**：`Tests/OnwayUIKitTests/__Snapshots__/`（所有层级的基线都放这一处，`OnwayUITests` 也用这个目录）。同名 `__environment.json` 记录每张基线录制时的系统指纹，环境变了会报「跳过」而不是假绿。

**重录基线**：`UPDATE_SNAPSHOTS=1 swift test`。重录后要人工看一遍图，不能盲信。

### 门禁

```bash
cd mobile_app && ./scripts/gate.sh
```

共 22 条检查，编号最大到 `G-23`：20 条顶层规则（`G-01`…`G-13`、`G-16`、`G-17`、`G-18`、`G-20`、`G-21`、`G-22`、`G-23`）加上嵌在 `G-13` 段内的 `G-14` / `G-15`；**没有 `G-19`**（编号不复用，缺号是历史原因）。它们的共同作用是把「同一类评审意见出现第二次」转成机器检查。几条值得先知道的：

| 规则 | 禁什么 |
|---|---|
| G-01 | `as!` / `try!` / `unsafeBitCast` / `as Any` |
| G-05 / G-11 | UI 与 Domain 层出现 HTTP 状态码裸判断；UI 直接调网络 |
| G-10 | Domain 层 `import SwiftUI` |
| G-13 / G-14 | 页面自绘样式（`Color(` / `Font.system(size:`）、裸 `Button` / `TextField` |
| G-16 | 每个 `: View` 至少 2 张基线（外壳按结构自动豁免） |
| G-22 | 含输入框的页面必须登记在键盘×布局验证矩阵里 |

报错信息都按「禁止什么 + 为什么 + 用什么替代」三段式写，不需要回来查文档。

另外 `scripts/` 下还有几个单点 lint（`lint-no-cjk-literals.py` / `lint-xcstrings-keys-used.py` / `lint-strings-sync.sh` 等），`gate.sh` 会调用其中一部分。

---

## 7. 怎么跑

所有命令都在 `mobile_app/` 下执行。

```bash
cd mobile_app

# 编译
swift build

# 全量测试（快照渲染占大头，约 2–4 分钟，别中途打断）
swift test

# 只跑某一层
swift test --filter OnwayDomainTests
swift test --filter OnwayUITests

# 门禁
./scripts/gate.sh

# 重录快照基线（录完要人看图）
UPDATE_SNAPSHOTS=1 swift test
```

### 关于 `--scratch-path`

并行跑多个构建（或者想让某次构建不污染默认产物的）时，用独立 scratch 目录：

```bash
swift build --scratch-path /tmp/onway-mine
swift test  --scratch-path /tmp/onway-mine
```

同一个 scratch 路径不要被两个进程同时用——会互相锁住。如果 `swift test` **长时间没有任何输出**（不是慢，是完全不动），先查有没有残留的 `xctest` 占着这个 scratch：

```bash
ps aux | grep xctest
```

2026-12-11 有过一次真实事故：机器上残留 6 个陈旧 `xctest`（最久的挂了 8 小时，来自别的 scratch 路径），导致 CI 的测试步骤超时被 cancelled，看起来像代码问题。清掉就恢复了。

### 模拟器 / 真机

SPM 包本身能跑 iOS，但**没有 `.xcodeproj`，所以「点一下看界面」要靠 `mobile_app/OnwayApp/OnwayApp.xcodeproj`**（那个工程引用本地 SPM 包）。

`DesignPreview/` 是另一个独立工程，用来跑设计图基准页；`DesignPreview/capture.sh` 可以批量出图。

---

## 8. 视觉基准在哪

改动任何页面之前，先看这三处，别凭印象：

| 位置 | 是什么 |
|---|---|
| `docs/design/glass-shots-v2/*.png` | 设计图的渲染效果（`04-send-home.png` / `14-carry-home.png` …） |
| `mobile_app/DesignPreview/DesignPreview/Screens/` | 设计图的**可运行**基准源码（`SendHomeScreen.swift` 等） |
| `Tests/OnwayUIKitTests/__Snapshots__/*.png` | 当前实现的像素真身 |

`DesignPreview` 与产品代码是**两套平行实现**，不共享代码。这是有意的：产品代码要守门禁（不许自绘样式，所以必须从 `OnwayUIKit` 取组件），而设计基准要能快速表达设计意图。两边的差异就是「实现与设计的距离」，评审时看这个差。

---

## 9. 目录速查

```
mobile_app/
├── Package.swift                 四层 target + 测试 target 依赖，改依赖方向只能改这里
├── OnwayApp/                     App 入口（3 文件）
│   ├── OnwayApp.swift            根视图、MainTabView、AuthFlowRoot
│   ├── AppEnvironment.swift      Mock/Live 开关（一个常量）
│   └── AppDependencies.swift     按开关构造全部仓储
├── Sources/
│   ├── OnwayDomain/              8 文件：协议 + 值类型 + 状态机
│   ├── OnwayData/                8 文件：Mock/Live + HTTPClient + ErrorMapper
│   ├── OnwayUIKit/              34 文件：Tokens/ + Primitives/ + Components/
│   ├── OnwayUI/                 29 文件：按功能分 Auth/ Send/ Carry/ Home/ Orders/ Profile/
│   ├── OnwaySnapshotSupport/     快照 harness（library target）
│   └── PreviewRenderer/          命令行出图工具（只在 macOS）
├── Tests/                        41 个测试文件 + 127 张基线
├── scripts/                      gate.sh 与各 lint
├── localization/                 Localizable.xcstrings（**唯一源**）
└── DesignPreview/                独立的 Xcode 设计基准工程
```

### 文案在哪

文案**只有一份源**：`mobile_app/localization/Localizable.xcstrings`。各语言的 `.lproj/*.strings` 是**生成物**，由 `scripts/gen-strings.sh` 产出并入库（不靠构建期生成——旧版 Swift 在 CI 上不会编译 `.xcstrings`，运行时就会显示 key 本身）。

代码里只写 key：`L10n.text("home.title.send")`。页面里不许出现可见文案字面量（门禁查这个）。

---

## 10. 两处已知的陈旧注释（读代码时别被骗）

诚实记两笔，因为这两处会让人怀疑自己的判断：

1. **`HomeView.swift` 顶部注释**（第 17–30 行附近）说「已删掉页内分段，本文件不再有 `AppSegmentedControl` / `segmentState`」。
   **但代码里分段又回来了**（`HomeContent.init(segment:onSelectSegment:…)`，`HomeSegment` 枚举在 `HomeContent.swift:320`）。按 Owner 后来「整体对齐设计图」的要求加回来的。**以代码为准。**

2. **`CarryHomeView.swift` 的 `destination(for:)` 注释**说「现在只有一个 case」。
   实际有 3 个（`carryRoute` / `carryCapacity` / `carryRestrictions`）。**以代码为准。**

两处都是注释没跟上实现，不是实现有问题。改注释属于文档整理，不在任何一张卡的范围内——记在这里，谁顺手谁改。

---

## 11. 想改点什么，先看这张表

| 你想做的事 | 该改的地方 | 读之前先看 |
|---|---|---|
| 加一个后端接口 | `OnwayDomain/Repositories.swift` 加协议 → `OnwayData` 加实现 → `OnwayApp/AppDependencies.swift` 接线 | 第 3 节 |
| 切到真后端 | 只改 `OnwayApp/AppEnvironment.swift` 的 `mode` | 第 4 节 |
| 加一页 | `OnwayUI/<功能>/XxxView.swift` + `XxxContent` 两个类型 | 第 5 节 |
| 改一个页面的视觉 | 只改 `*Content`，别碰外壳 | 第 8 节的基准图 |
| 加组件 | `OnwayUIKit/Primitives/` 或 `Components/` | 门禁 G-13/G-14 的口径 |
| 加文案 | `localization/Localizable.xcstrings` + 跑 `scripts/gen-strings.sh` | 第 9 节末 |
| 加路由 | 对应 Tab 的 `Route` / `HomeRoute` 枚举加 case | 第 5 节 |
