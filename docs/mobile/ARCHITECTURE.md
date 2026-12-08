# Onway 移动端架构方案

> 项目：AI-Driven Shared Delivery Platform for Intelligent Route Mapping
> 文档负责人：Lead 移动端开发
> 状态：**框架待决（Flutter / 原生 Swift 两条路线并行论证中）**
> 版本：v1.0
> 依据：`wiki W1 project-brief`（产品定位、7 项核心功能、订单状态机、匹配算法、REST 契约、NFR 清单）、`GRP08.MengZuze.pdf` 第 2.6 / 2.7 / 3.6 / 4.x 章

---

## 0. 文档定位与阅读顺序

这份文档解决一件事：**在移动端框架还没定的前提下，让团队现在就能开工，且无论最后选 Flutter 还是原生 Swift，已经写下的分层、契约、mock、测试都不用返工。**

阅读顺序建议：

| 读者 | 先读 | 再读 |
|---|---|---|
| 决策者（用户 / 评审） | §1 结论摘要 → §3 待决策清单 | §2 对比与判据 |
| Senior / Junior 开发 | §4 框架无关骨架 → §5 mock → §6 接口清单 | §8 目录结构 |
| 测试 / 评审 | §7 测试规范 → §9 评审门禁 | §10 契约问题 |

**必须理解的边界**：本期只做移动端，后端不做，数据全部走 mock。但 mock 的**字段、状态码、错误结构必须严格按 W1 §8 的 REST 契约造**，不许自己发明字段，否则后端接上时要返工。

---

## 1. 结论摘要

1. **框架尚未锁定，本文档不替用户拍板。** 报告 Table 2.6 / 2.7 里写 Flutter 为主框架，那是**提案阶段的选型论证**，不是最终决定。用户在 2026-12-08 明确说明 Flutter 与原生 Swift 两条路都还开着。本文档因此把框架选型当作一个**带判据的决策点**交上去（§2、§3）。
2. **无论选哪条路，以下五件事现在就可以定、且两条路都必须遵守**：分层与依赖方向（§4.1）、Repository 接口 + Mock 可互换（§4.2）、Network 层的错误与状态码语义（§4.4、§4.5）、Mock JSON 契约（§5）、unit + snapshot 双测试门禁（§7）。
3. **两条路线的测试工具链都能满足「unit test + snapshot test」硬门禁**，没有哪一条因为测试能力不足而被排除。Flutter 侧用 `flutter_test` 内置的 unit/widget/golden；Swift 侧用 XCTest（或 Swift Testing）+ `swift-snapshot-testing`。差异在工程组织和跨平台一致性，不在「能否测试」。
4. **真正的决策分水岭不是性能，是「Android 要不要」。** 只做 iOS 时原生 Swift 明显更强；一旦要求一套代码同时覆盖 Android 和 iOS，原生路线的成本是写两套 App 或引入 KMP，这是数量级的差别。这是 §2.2 判据里权重最高的一项，也是最需要用户确认的一项（D-02）。

---

## 2. 两条路线对比

### 2.1 并排对比表

| 维度 | 路线 A：Flutter / Dart | 路线 B：原生 Swift（+ Kotlin 覆盖 Android） | 谁更强 |
|---|---|---|---|
| 代码库数量 | 1 套代码同时出 Android + iOS | iOS 一套 Swift；若要 Android 需再写一套 Kotlin，或引入 KMP 共享层 | **A** |
| 开发速度（本期范围） | 单一 UI 代码库、热重载，7 项功能页面可快速铺开 | SwiftUI + Preview 开发体验好，但 Android 侧要么缺失要么另写 | **A** |
| 地图性能 | `google_maps_flutter` 走 platform view，中低端 Android 上地图与长列表叠加时需实测；列表用 `ListView.builder` 惰性构建基本够用 | MapKit 原生渲染，滚动与手势跟手度最好；长列表 `LazyVStack` 同样惰性 | **B** |
| 原生能力（定位 / 推送 / 权限） | 依赖插件生态，边界情况需写 platform channel 补 | 直接用 CoreLocation / APNs / Info.plist，无封装损耗 | **B** |
| 测试工具链（硬门禁） | `flutter_test`：unit + widget + `matchesGoldenFile` golden，`flutter test --update-goldens` 更新基线；纯 Dart 层可脱离设备跑 | XCTest / Swift Testing + `swift-snapshot-testing`：`assertSnapshot(of:as:.image(layout:.device(...)))`，支持 light/dark traits | **平** |
| 快照测试成熟度 | golden 需固定字体与画布尺寸，否则跨机器易漂移；`diffTolerance` 可设像素容差 | `swift-snapshot-testing` 是 iOS 事实标准，设备布局与配色 trait 一等公民 | **B（略优）** |
| 与 REST 契约的契合度 | JSON 映射靠 `json_serializable` 代码生成，字段拼错在运行时才炸 | `Codable` 编译期强约束，DTO 与契约对齐更硬 | **B** |
| 团队学习成本 | Dart 相对小众，需学习期；但语法接近 Kotlin/C#，上手不难 | 若团队本来会 Swift，零学习成本 | **取决于团队存量技能（D-01）** |
| 后期维护 | 一份逻辑，两平台行为一致 | 两平台分支维护；iOS 单独演进 | **A** |
| 本期交付风险 | 地图/定位插件的坑需提前验证 | Android 缺位是范围风险；换框架等于重写报告 Table 2.6/2.7 论证 | 见 D-02 |
| 构建环境 | 需要 Flutter SDK + Xcode（出 iOS 仍需 Mac） | 只需 Xcode | **B（略优）** |
| 与提案一致性 | 与 Table 2.6 已选结论一致，报告无需改 | 与 Table 2.6 冲突，需同步修改报告选型章节 | **A** |

### 2.2 决策判据（可打分的收敛方法）

不要用「哪个更先进」来选，用**约束**来选。按下面顺序逐条过，哪一条先命中就按它定：

**判据 1（一票否决级）：交付范围是否要求同时覆盖 Android 与 iOS。**
- 只交 iOS → 原生 Swift 有实质优势（地图、权限、快照测试都更省事）。
- 必须双平台 → 除非团队能承受两套客户端，否则 Flutter。这一条权重最高，因为它改变的是工作量量级，不是百分比。

**判据 2：团队现有技能存量。**
统计团队里有几人能独立交付 Swift/SwiftUI、几人能独立交付 Dart/Flutter。若 Flutter 人力为 0 且工期紧，学习成本会吃掉跨平台收益。

**判据 3：地图与实时交互的真实需求强度。**
本项目已明确「不做实时车辆追踪、不做实时地图移动」（W1 §5），地图在移动端只是「选点 + 看路线示意」，不是持续高频刷新。**这条大幅削弱路线 B 的性能优势**——为不存在的实时地图去换双平台能力，性价比不成立。

**判据 4：测试门禁的可执行性。**
团队能否在 CI 里稳定跑 golden / snapshot。两平台都需要固定渲染环境；若当前没有 macOS CI runner，iOS 快照测试只能本地跑，这会削弱进度可见性。

**判据 5：与既有交付物的一致性成本。**
报告已用一整节论证 Flutter（2.6.1–2.6.4 + Table 2.6/2.7）。改选原生 Swift 需同步改报告，属于额外返工。

**综合建议（非结论，供决策参考）**：在「双平台 + 不做实时地图 + 已有提案论证」三个前提下，**Flutter 是更省成本的默认项**；只有出现「本期只要 iOS」或「团队 Swift 存量显著高于 Dart」时，才翻转到原生 Swift。**最终由用户在 §3 清单上签字确认，本文档不预设结果。**

---

## 3. 待决策清单（交用户拍板）

以下每一项我都**不能自己定**，需要用户确认。每项给出推荐项与理由，但推荐不是决定。

| ID | 决策项 | 为什么必须用户定 | 推荐 | 理由 |
|---|---|---|---|---|
| **D-01** | 移动端框架：Flutter 还是原生 Swift | 直接决定整个客户端的工程结构、人员分工与报告论证 | 倾向 Flutter（在双平台前提下） | 见 §2.2 判据 1/3/5：双平台 + 无实时地图 + 提案已论证 |
| **D-02** | 若选原生 Swift：**Android 怎么办**（不做 / Kotlin 另写 / KMP 共享） | 这是范围问题，不是技术问题，只有用户能决定交付边界 | 若选 Swift，建议本期**只交 iOS**，Android 明确写入 out of scope | 否则工作量翻倍且 KMP 引入额外学习成本 |
| **D-03** | 最低支持版本（iOS 版本 / Android API level） | 影响能否用 `@Observable`（需 iOS 17+）、并发模型、以及可用组件 | iOS 16+ / Android API 24+ | 覆盖面与现代化能力的平衡点；若允许 iOS 17+ 则原生路线可用 Observation 框架 |
| **D-04** | 地图 SDK：Google Maps 还是 Apple MapKit | 涉及 API Key、计费、账号，属于外部依赖决策 | 与最终框架绑定：Flutter → Google Maps；Swift → 先用 MapKit | 报告中 Google Routes 由**后端服务端调用**，移动端只需展示，可降低 Key 暴露风险 |
| **D-05** | 订单状态机里 `Matched` 由谁触发、客户端是否可见 | W1 的状态机含 Matched，但契约表里没有对应接口，语义不明 | 由服务端在匹配产生候选时置位，客户端只读渲染 | 客户端不得本地推导状态（见 §4.6） |
| **D-06** | 取消订单的接口路径 | `POST /orders/{id}/cancel` 出现在报告 4.3.3，但**不在** W1 §8 契约表内 | 以 `POST /orders/{id}/cancel` 为准，并请后端补进契约 | 取消是必需功能（Sender/Carrier 都要能取消），契约表漏项 |
| **D-07** | Token 存储与刷新策略（登出、丢设备、吊销、密钥轮换） | 报告 §4.4 明确写「团队必须决定」，属安全策略 | 存系统安全存储（Keychain / EncryptedSharedPreferences），单 token + 过期强制重新登录，本期不做 refresh token | 本期无支付，安全需求可裁剪；但不许明文存 token |
| **D-08** | 移动端是否做 Admin 视图 | W1 说 Admin 是**只读 Web 看板**，与移动端是两个呈现层 | 移动端**不做** Admin | 报告 4.1 明确 Admin Interface 是独立 Web 呈现，不属于移动端范围 |
| **D-09** | Mock 数据的负责人与更新流程 | W1 说后端工程师后期负责 mock JSON，但本期要先用 | 契约由我（移动端 Lead）定，JSON 由后端负责人产出，移动端只消费 | 避免移动端自己编字段，接真后端时返工 |
| **D-10** | CI 与快照测试运行环境 | 决定快照是否能在流水线自动化 | 至少能在本地一条命令跑全量；CI 若有 macOS runner 则接入 | 无 runner 时快照只能本地跑，需接受进度可见性下降 |

> 说明：`D-01` 未定之前，§4 的骨架仍然有效——那部分刻意写成框架无关的，两条路线都能直接用。

---

## 4. 框架无关架构骨架（两条路线都必须遵守）

这一节的规则**与框架无关**：不管你最后选 Flutter 还是 Swift，分层、依赖方向、契约、错误语义、状态机校验、mock 策略都必须照做。语言层面的差异放在 §8。

### 4.1 分层与依赖方向

四层，依赖**只能向内**：

```
        ┌─────────────────────────────────────┐
        │  presentation（UI + 状态容器 + 路由） │
        └───────────────┬─────────────────────┘
                        │ 依赖
        ┌───────────────▼─────────────────────┐
        │  domain（实体 + 用例 + 仓库接口 + 失败类型）│  ← 纯净层，不 import 任何框架/网络/IO
        └───────────────▲─────────────────────┘
                        │ 实现
        ┌───────────────┴─────────────────────┐
        │  data（DTO + 映射 + Remote/Mock 数据源）│
        └───────────────┬─────────────────────┘
                        │ 依赖
        ┌───────────────▼─────────────────────┐
        │  core（网络客户端、错误基类、时钟、日志、配置）│
        └─────────────────────────────────────┘
```

**层职责与硬约束**

| Layer | 放什么 | 禁止什么 |
|---|---|---|
| `presentation` | 页面、组件、状态容器、路由表 | 禁止直接发 HTTP；禁止 import data 层的 DTO；禁止写业务规则 |
| `domain` | 实体（Order/Route/DeliveryRequest/User）、用例（AcceptTask、UpdateStatus…）、`XxxRepository` 抽象接口、`AppFailure` 失败类型、状态机校验函数 | **禁止** import UI 框架、HTTP 客户端、`dart:io` / `Foundation` 网络类型；这一层必须能纯单测 |
| `data` | `XxxDto`、`XxxRepositoryImpl`、`RemoteDataSource`（真实 HTTP）、`MockDataSource`（读 assets） | 禁止把 DTO 泄露给 presentation；禁止在 DTO 里塞业务判断 |
| `core` | `ApiClient` 抽象、错误/状态码映射、配置（baseUrl、数据源开关）、时钟 | 禁止依赖上面三层 |

**依赖方向铁律**：`presentation → domain ← data → core`。
关键点是 **data 实现 domain 的接口，而不是 domain 依赖 data**。这就是依赖倒置，也是「Mock 与真实后端可互换」能成立的前提。

**跨层禁令**（评审时直接打回）：
1. presentation 引用 `data` 层的任何 `*Dto` 类 → 打回。
2. domain 层出现 `import 'package:flutter/...'` 或 `import UIKit` / `import Foundation` 的网络相关符号 → 打回。
3. 状态容器里出现 `if (status == 409)` 这类 HTTP 码判断 → 打回，应由 data 层翻译成 `AppFailure.conflict`。
4. 任何层直接 `print` / `NSLog` 输出 token、密码、完整坐标 → 打回（NFR-13）。

### 4.2 Repository 接口 + Mock 实现可互换

这是本期最关键的机制：**后端不存在，但 UI 必须能跑完整流程**。

```
domain/repositories/
  auth_repository.dart        (Swift: AuthRepository protocol)
  delivery_request_repository.dart
  route_repository.dart
  order_repository.dart

data/repositories/
  auth_repository_impl.dart         → 依赖 AuthRemoteDataSource
  auth_repository_mock.dart         → 依赖 MockDataSource（读 assets/mock/*.json）
```

约定：
1. **接口只出现在 domain**，命名 `XxxRepository`（Swift 用 `protocol XxxRepository`）。
2. **两个实现必须同时存在**，且都满足同一份接口契约测试（见 §7.1）。
3. **切换只在一个地方发生**：`core/config/app_config.dart` 读一个数据源开关，默认 `mock`。
   - Flutter：`--dart-define=DATA_SOURCE=mock|remote`
   - Swift：编译配置 `#if DEV_MOCK` 或 `AppEnvironment.current`
4. **禁止在页面里出现 `if (useMock)` 分支**。页面永远只认接口。
5. 真实后端接入时，只新增 `RemoteDataSource` 并切换开关，**presentation 与 domain 零改动**——这是验收标准。

### 4.3 State Management（状态管理）

两条路线都遵循同一套原则，只是载体不同：

**框架无关原则**

| 原则 | 说明 |
|---|---|
| 单向数据流 | UI 只读状态、只发意图（intent/event），不直接改状态 |
| 状态分三类 | 瞬时 UI 状态（输入框内容、展开收起）留在页面内；跨页共享状态进状态容器；服务端数据用「加载/成功/失败/空」四态建模 |
| 四态必须显式 | `initial / loading / success(data) / failure(AppFailure)`，**不允许用 `null` 同时表示"还没加载"和"确实为空"**（NFR-12 要求区分「无匹配」与「路线失败」） |
| 空 ≠ 错 | 候选为空是正常业务结果，必须渲染成「暂无匹配」空态，不能弹错误 |
| 可取消 | 页面退出时取消在途请求，避免 setState-after-dispose 类问题 |
| 可测试 | 状态容器必须能在无 UI、无网络的情况下单测 |

**Flutter 侧候选与取舍**

| 方案 | 取舍 | 结论 |
|---|---|---|
| **Riverpod 3.x（推荐）** | 编译期安全、可测试性强、`AsyncValue` 原生表达四态、支持 overrides 在测试里注入 mock | **首选** |
| Bloc | 事件/状态边界清晰，样板代码多 | 团队若已熟悉可用 |
| Provider + ChangeNotifier | 上手最快，但跨页面依赖与测试隔离弱 | 只允许在小组件内用，不做全局方案 |
| setState | 仅限单页面瞬时状态 | 禁止承载服务端数据 |

Riverpod 使用约定（版本以 pubspec 锁定为准）：
- 优先用**代码生成**写法（`riverpod_annotation` + `riverpod_generator` + `build_runner`），官方目前把它作为推荐路径；MVP 阶段若不想引入生成步骤，可先手写 provider，但需在 PR 里说明。
- 每个 Repository 提供一个 provider，测试里用 `ProviderScope(overrides: [...])` 替换成 Mock 实现。
- 异步状态统一用 `AsyncValue`，禁止自己造 `isLoading` + `data` + `error` 三个布尔。

**Swift 侧候选与取舍**

| 方案 | 取舍 | 结论 |
|---|---|---|
| **`@Observable`（Observation 框架）** | 语法最轻，属性粒度追踪 | 若最低版本允许 iOS 17+ 则**首选**（见 D-03） |
| `ObservableObject` + `@Published` | 兼容到 iOS 13，成熟稳定 | 若需支持 iOS 16 及以下，用这个 |
| TCA（The Composable Architecture） | 可测试性极强，学习曲线陡 | 团队有余力再考虑，不默认引入 |
| 直接在 View 里 `@State` | 仅限瞬时状态 | 禁止承载服务端数据 |

Swift 侧对应四态建模建议用 `enum Loadable<Value> { case initial, loading, loaded(Value), failed(AppFailure) }`，与 Flutter 的 `AsyncValue` 语义对齐——这样两套实现的**验收测试用例可以共用同一份表格**（见 §7.1）。

### 4.4 Network 层方案

**唯一入口原则**：全 App 只有一个 HTTP 客户端，页面和状态容器都不许自己 new 一个。

```
core/network/
  api_client.dart            ← 抽象接口：send(ApiRequest) -> ApiResponse
  http_api_client.dart       ← 真实实现（Flutter: http/dio；Swift: URLSession）
  mock_api_client.dart       ← 读 assets/mock/*.json，模拟延迟与错误
  api_request.dart           ← method / path / query / body / headers
  api_response.dart          ← statusCode / body
  error_mapper.dart          ← HTTP 状态码 → AppFailure
```

**必须实现的行为**

| 行为 | 要求 | 依据 |
|---|---|---|
| 认证头注入 | 除 `/auth/register`、`/auth/login` 外，所有请求自动带 `Authorization: Bearer <token>` | W1 §8.1 |
| 超时 | 每个请求有明确超时（建议连接 10s / 读取 20s），超时映射为**可重试失败** | NFR-07 |
| 重试 | 只对**幂等**的 GET 自动重试（最多 1 次，指数退避）；POST/PATCH **绝不自动重试**（会造成重复接受订单） | NFR-03 抢占原子性 |
| 错误信封解析 | 服务端错误体形如 `{status, code, message}`，解析失败时降级为按 HTTP 状态码处理 | 报告 3.6 |
| 不泄露 | 日志中禁止输出 token、密码、完整坐标；只允许输出 method + path + statusCode | NFR-13 |
| 契约版本 | `baseUrl` 与数据源开关集中在 `core/config`，不散落在调用点 | 可维护性 |

**为什么 POST/PATCH 不自动重试**：`POST /delivery-requests/{id}/accept` 是抢占操作。网络超时后重发，可能造成「第一次其实成功了、第二次拿 409」，用户看到的是莫名其妙的冲突。正确做法是失败后**重新拉取订单状态**再决定，而不是盲目重试。这一点必须在 data 层写死，不能靠调用方自觉。

### 4.5 错误与状态码处理（全团队统一）

**统一失败类型**（domain 层定义，两套实现语义一致）：

```
AppFailure
├── validation(message)      ← 400
├── unauthenticated()        ← 401
├── forbidden(message)       ← 403
├── notFound(message)        ← 404
├── conflict(message)        ← 409（被别人抢了 / 非法状态流转）
├── dependency(message)      ← 路线服务超时等外部依赖失败，可重试
└── unexpected(message)      ← 500 及其他，不展示内部堆栈
```

**映射表**

| HTTP | AppFailure | UI 必须做的事 | UI 禁止做的事 |
|---|---|---|---|
| 400 | `validation` | 定位到具体字段报错，**保留用户已填内容** | 清空表单；弹一个笼统「操作失败」 |
| 401 | `unauthenticated` | 跳登录，回来后尽量恢复未提交内容 | 静默失败 |
| 403 | `forbidden` | 说明「你没有该订单的权限/关系」 | 显示「服务器错误」 |
| 404 | `notFound` | 说明记录不存在，提供返回 | 崩溃 |
| 409 | `conflict` | 说明订单状态已变化，**提供刷新**，并重新拉取 | 当成普通错误；自动重试 accept |
| 500 | `unexpected` | 通用提示 + 重试入口 | 展示服务端堆栈 |
| 200 + 空数组 | **不是失败** | 渲染「暂无可用任务」空态 | 弹错误对话框 |
| 路线服务超时 | `dependency` | 提示可重试，**明确不是「没有匹配」** | 显示「无匹配」（NFR-12 明令禁止） |

**NFR-11 的可恢复性要求**：任何失败后，用户已填的表单内容必须还在。这条会被写进评审检查项（§9）。

### 4.6 订单状态机（domain 纯函数，必须单测）

状态词表来自 W1 §6，**全团队统一，不许自造**：

```
Pending → Matched → Accepted → In Transit → Completed
                                          ↘ Cancelled
```

domain 层提供一个纯函数：`CanTransition(from, to) -> bool`，并配套 `StatusTransition` 用例。

**允许的流转**（本文档认定，标注部分需确认）：

| From | Allowed To | 触发方 |
|---|---|---|
| Pending | Matched、Cancelled | 服务端匹配 / 寄件方取消 |
| Matched | Accepted、Cancelled | 承运方接受 / 双方取消 |
| Accepted | In Transit、Cancelled | 承运方开始运输 / 取消（**需确认**：Accepted 后是否仍可取消） |
| In Transit | Completed | 承运方送达 |
| In Transit | Cancelled | **需确认** —— 运输中能否取消，需业务确认 |
| Completed | （终态，无出边） | — |
| Cancelled | （终态，无出边） | — |

**三条铁律（写进代码，不是写在文档里就算）**：
1. 客户端**永不本地推进状态**。UI 上的按钮只是「发请求」，状态以服务端返回为准。
2. 客户端对不合法的目标状态**不展示按钮**（这是体验优化），但仍必须处理服务端返回 409。
3. 状态历史是 append-only，客户端只读展示，不提供编辑与删除入口。

### 4.7 路由方案

**框架无关要求**：路由要有唯一事实来源（路由表），页面跳转用**具名/类型化路由**，禁止散落的字符串硬编码；深链（未来推送到订单详情）能映射到路由。

| 框架 | 推荐方案 | 说明 |
|---|---|---|
| Flutter | `go_router` | 声明式、支持 URL 与深链、与 Router API 对齐；路由表集中在 `app/router.dart` |
| Swift | `NavigationStack` + 类型化 `enum Route` | iOS 16+；`navigationDestination(for:)` 驱动，避免字符串 segue |

**页面组织原则**：同一个 User 账号有 sender / carrier 两套工作流，路由树按**工作流**分，不按「角色」分——因为角色不是账号属性（W1 §3）。建议根级 Tab 为：寄件、承运、订单、我的。

---

## 5. Mock 数据策略

**目标**：UI 能在没有任何后端的情况下跑完 7 项功能的所有分支，且 mock 与真后端可无缝替换。

### 5.1 目录与命名

```
assets/mock/
  auth/login_200.json
  auth/login_401.json
  auth/register_201.json
  auth/register_409.json
  delivery_requests/create_201.json
  delivery_requests/create_400.json
  delivery_requests/available_200.json
  delivery_requests/available_200_empty.json
  delivery_requests/available_500.json
  delivery_requests/accept_200.json
  delivery_requests/accept_409.json
  delivery_requests/accept_403.json
  delivery_requests/accept_404.json
  routes/create_201.json
  routes/create_400.json
  orders/status_200.json
  orders/status_409.json
  orders/status_400.json
  orders/mine_200.json
  orders/mine_200_empty.json
  orders/cancel_200.json
  orders/cancel_409.json
```

命名规则：`<资源组>/<动作>_<http状态码>.json`。**文件名即场景**，测试里直接引用文件名，不允许在测试里内联构造大段 JSON。

### 5.2 必须覆盖的场景（缺一不可）

| 场景 | 必须存在的 mock | 验证的目标 |
|---|---|---|
| 正常成功 | `*_200/201.json` | 主流程 |
| 空结果 | `available_200_empty.json`、`mine_200_empty.json` | 空态渲染，**不能当错误** |
| 入参非法 | `*_400.json` | 字段级错误提示 + 内容保留 |
| 未认证 | `login_401.json` | 跳登录 |
| 无权限 | `accept_403.json` | 关系校验提示 |
| 不存在 | `accept_404.json` | 404 提示 |
| **抢占冲突** | `accept_409.json` | 刷新引导，**不允许自动重试** |
| 服务端异常 | `available_500.json` | 通用错误 + 重试 |
| **超时** | 由 `MockApiClient` 的延迟配置模拟（如 30s），不必单独文件 | `dependency` 失败，**不能显示为「无匹配」** |

### 5.3 Mock 数据硬要求

1. **字段名、嵌套结构、错误信封必须与 W1 §8 契约逐字一致**。评审会拿契约表逐字段比对。
2. **错误体统一结构**：`{"status": 409, "code": "ORDER_ALREADY_ACCEPTED", "message": "…"}`。
3. **禁止真实个人信息**（NFR-13）。姓名用 `张三/Siti Aminah` 此类明显虚构值，手机号用 `012-0000000`，坐标用吉隆坡/深圳等公开地标附近的合理值，不要用真实住址。
4. **数据要能串成故事**：同一组 mock 里订单 ID、用户 ID、路线 ID 要互相引用得上，否则跨页面流程走不通。
5. **时间字段用固定值**（如 `2026-12-01T09:00:00Z`），不要用 `now()`，否则快照测试会天天漂移。
6. **MockApiClient 支持三个开关**：延迟（模拟网络）、错误注入（指定 path 返回指定状态码）、离线（全部抛 `dependency`）。这三项让 §7 的异常分支测试成为可能。

---

## 6. 接口清单 ↔ mock 文件对照

接口以 **W1 §8 / 报告 Table 3.6 为准**（权威契约）。`Table 3.10` 里的 `/delivery-request`、`/carrier-route`、`/match`、`/order-history` 是早期测试计划里的简写，**不是契约**，移动端不得采用（详见 §10 Q-01）。

| # | 方法 + 路径 | 用途 | 成功 | 受控失败 | Mock 文件 | 移动端页面 |
|---|---|---|---|---|---|---|
| 1 | `POST /auth/register` | 注册 | 201 | 400, 409 | `auth/register_201/400/409.json` | 注册页 |
| 2 | `POST /auth/login` | 登录 | 200 token | 400, 401 | `auth/login_200/401.json` | 登录页 |
| 3 | `POST /delivery-requests` | 发布寄件请求 | 201 | 400, 401 | `delivery_requests/create_201/400.json` | 发布寄件页 |
| 4 | `POST /routes` | 发布承运路线 | 201 | 400, 401 | `routes/create_201/400.json` | 发布路线页 |
| 5 | `GET /delivery-requests/available` | 浏览可接任务 | 200 数组（可空） | 401, 500 | `delivery_requests/available_200/200_empty/500.json` | 承运任务大厅 |
| 6 | `POST /delivery-requests/{id}/accept` | 接受任务（抢占） | 200 | 403, 404, 409 | `delivery_requests/accept_200/403/404/409.json` | 任务详情 |
| 7 | `PATCH /orders/{id}/status` | 更新订单状态 | 200 | 400, 403, 404, 409 | `orders/status_200/400/409.json` | 承运状态管理 |
| 8 | `GET /orders/mine` | 我的订单/历史 | 200 | 401, 500 | `orders/mine_200/200_empty.json` | 订单列表 / 历史 |
| 9 | `GET /delivery-requests/{id}` | 查看单条请求（相关用户或管理员） | 200 | 401, 403, 404 | `delivery_requests/detail_200/404.json` | 请求详情 |
| 10 | `POST /orders/{id}/cancel` | 取消订单 | 200 | 401, 403, 404, 409 | `orders/cancel_200/409.json` | 订单详情 |
| 11 | `GET /admin/users`、`GET /admin/orders` | 管理员只读 | 200 | 401, 403 | **不在移动端范围**（D-08） | — |

> 第 9、10 项来自报告 §4.3.3，未列入 W1 §8 汇总表，属于契约补全项，见 §10 Q-02。在契约确认前，mock 可以按此结构先造，但需在卡片上标注「待契约确认」。

**不在移动端范围的接口**：管理员两组（D-08）；支付相关（本期无支付，线下现金结算）；实时位置流（本期不做实时追踪）。

---

## 7. 测试规范（硬门禁）

**门禁规则（我作为移动端 Lead 会据此打回）**：任何功能或 bug 修复，**必须同时提交 unit test 与 snapshot test**。只有其中之一 → 打回。只有「不崩溃」断言 → 视为形式测试，打回（W1 §12）。

### 7.1 单元测试（unit test）

**必须覆盖的对象**

| 对象 | 必须测什么 | 反例（会被打回） |
|---|---|---|
| 状态机 `CanTransition` | 全部合法流转 + 全部非法流转（覆盖到每条边） | 只测 `Pending→Accepted` 为 true |
| DTO ↔ 实体映射 | 字段齐全、嵌套、缺失字段、类型异常、多余字段 | 只测 happy path |
| 错误映射 `ErrorMapper` | 400/401/403/404/409/500 + 畸形错误体 → 正确 `AppFailure` | 只测 500 |
| Repository 实现（Mock 与 Remote） | **同一份接口契约测试跑两遍**，确保可互换 | 只测 Remote 或只测 Mock |
| 业务用例 | accept 成功 / 409 冲突 / 403 无权；状态更新合法与非法 | 只断言不抛异常 |
| 空 vs 错 | 空数组 → 空态；`dependency` 失败 → 可重试错误 | 两者都映射成「错误」 |

**命名与位置**
```
test/                        （Flutter）        Tests/                （Swift）
  domain/                                         DomainTests/
    order_state_machine_test.dart                   OrderStateMachineTests.swift
  data/
    error_mapper_test.dart                          ErrorMapperTests.swift
    order_repository_contract_test.dart             OrderRepositoryContractTests.swift
  presentation/
    order_list_notifier_test.dart                   OrderListModelTests.swift
```
命名模式：`<被测对象>_test.dart` / `<被测对象>Tests.swift`，一个被测文件对应一个测试文件。

**断言要求**：必须断言**具体值**（状态、错误类型、字段），不允许只断言 `expect(result, isNotNull)` 或 `XCTAssertNotNil`。

### 7.2 快照测试（snapshot / golden test）

**Flutter 侧：golden test**

| 项 | 要求 |
|---|---|
| 机制 | `flutter_test` 内置 `matchesGoldenFile`；基线用 `flutter test --update-goldens` 生成 |
| 第三方包 | **不要用 `golden_toolkit`（已停止维护）**；若确需辅助工具用 `alchemist`，或在 `flutter_test_config.dart` 里自己做统一配置 |
| 字体 | 测试默认只有 Ahem 测试字体，**必须显式加载真实字体**，否则基线难看且与设计不符 |
| 画布 | 固定尺寸（如 390×844），用 `tester.view.physicalSize` + `devicePixelRatio` 固定，`addTearDown` 复原 |
| 容差 | 跨机器渲染可能微差，可用 `matchesGoldenFile(..., diffTolerance: 0.01)` 给 1% 容差；**不允许用容差掩盖真实视觉回归** |
| 目录 | `test/**/goldens/<页面>_<状态>.png` |
| 命名 | `<页面>_<状态>.png`，状态取 `loading / empty / error / success / conflict` |

**Swift 侧：swift-snapshot-testing**

| 项 | 要求 |
|---|---|
| 机制 | `assertSnapshot(of:as:.image(layout:.device(config:.iPhone13)), traits: .init(userInterfaceStyle: .light))` |
| 目录 | 默认 `__Snapshots__/<测试文件名>/`，与测试文件同级；入库 |
| 记录 | 首次或改版用 `record: .all`（或环境变量 `SNAPSHOT_TESTING_RECORD=all`）录制，**录制后必须 review 图片 diff 再提交** |
| 暗色 | 每个关键页面额外出一张 `userInterfaceStyle: .dark` 基线（HCI 明确要求配色不能只在浅色下成立） |
| 画布 | 固定在具体设备档（iPhone SE 13 各一档），不用 `.sizeThatFits` 做唯一基线 |

**两条路线共有的快照纪律**
1. **每个有数据态的组件 = 5 张快照**：loading、empty、error、success、（有冲突语义的加 conflict）。缺一张即视为覆盖不全。
2. **快照必须可复现**：禁止在快照测试里用 `DateTime.now()`、随机数、真实网络。mock 时间固定（§5.3-5）。
3. **基线必须入库**，且**更新基线必须单独成为一次提交**并写明原因，不能和逻辑改动混在一起——混在一起等于「顺手把回归也更新掉了」。
4. **禁止 `--update-goldens` 进了 CI**。只允许本地手动执行。
5. **快照不是万能的**：它证明「长这样」，不证明「逻辑对」。所以 §7.1 的 unit test 不能省——这也是为什么门禁是「两个都要」。

### 7.3 覆盖率期望

| 层 | 期望 |
|---|---|
| domain | ≥ 80%（纯逻辑，没有理由低） |
| data | ≥ 70%（重点是错误映射与契约测试） |
| presentation | 状态容器 ≥ 60%；纯展示组件靠快照兜底 |

覆盖率是参考线，不是免死金牌：**有覆盖率但没断言到点上，照样打回**。

---

## 8. 目录结构（两条路线各一版）

### 8.1 路线 A：Flutter

```
mobile_app/
  pubspec.yaml
  analysis_options.yaml
  assets/
    mock/                    ← §5 的 mock JSON
  lib/
    main.dart
    app/
      app.dart               ← 根 Widget、主题、ProviderScope
      router.dart            ← go_router 路由表（唯一事实来源）
    core/
      config/app_config.dart ← baseUrl、DATA_SOURCE 开关
      network/
        api_client.dart
        http_api_client.dart
        mock_api_client.dart
        api_request.dart
        api_response.dart
        error_mapper.dart
      error/app_failure.dart
      utils/clock.dart
    domain/
      entities/{user,delivery_request,route,order,order_status_event}.dart
      repositories/{auth,delivery_request,route,order}_repository.dart
      usecases/
        accept_task.dart
        update_order_status.dart
        cancel_order.dart
      services/order_state_machine.dart
    data/
      dto/{user,delivery_request,route,order}_dto.dart
      datasources/{remote,mock}_data_source.dart
      repositories/{auth,delivery_request,route,order}_repository_impl.dart
    presentation/
      features/
        auth/{login,register}_page.dart
        sender/{create_request,my_requests}_page.dart
        carrier/{publish_route,available_tasks,task_detail}_page.dart
        orders/{order_list,order_detail,status_update}_page.dart
        profile/profile_page.dart
      shared/widgets/{error_view,empty_view,loading_view}.dart
  test/
    domain/                  ← unit
    data/                    ← unit + 契约测试
    presentation/            ← 状态容器 unit
    presentation/goldens/    ← golden 基线
  integration_test/          ← 端到端（可选，本期非门禁）
```

### 8.2 路线 B：原生 Swift

```
mobile_app/
  OnwayApp.xcodeproj
  OnwayApp/
    App/
      OnwayApp.swift
      AppRouter.swift            ← 类型化 enum Route + NavigationStack
      AppEnvironment.swift       ← baseUrl、mock 开关（#if DEV_MOCK）
    Core/
      Network/
        APIClient.swift
        URLSessionAPIClient.swift
        MockAPIClient.swift
        APIRequest.swift
        APIResponse.swift
        ErrorMapper.swift
      Error/AppFailure.swift
      Storage/KeychainStore.swift
    Domain/
      Entities/{User,DeliveryRequest,Route,Order,OrderStatusEvent}.swift
      Repositories/{AuthRepository,DeliveryRequestRepository,RouteRepository,OrderRepository}.swift   ← protocol
      UseCases/{AcceptTask,UpdateOrderStatus,CancelOrder}.swift
      Services/OrderStateMachine.swift
    Data/
      DTO/{UserDTO,DeliveryRequestDTO,RouteDTO,OrderDTO}.swift
      DataSources/{RemoteDataSource,MockDataSource}.swift
      Repositories/{AuthRepositoryImpl,DeliveryRequestRepositoryImpl,RouteRepositoryImpl,OrderRepositoryImpl}.swift
    Presentation/
      Auth/{LoginView,RegisterView}.swift
      Sender/{CreateRequestView,MyRequestsView}.swift
      Carrier/{PublishRouteView,AvailableTasksView,TaskDetailView}.swift
      Orders/{OrderListView,OrderDetailView,StatusUpdateView}.swift
      Shared/{ErrorView,EmptyView,LoadingView}.swift
    Resources/
      Assets.xcassets
      Mock/                       ← §5 的 mock JSON（bundle 资源）
  OnwayAppTests/
    DomainTests/
    DataTests/                    ← 含契约测试
    PresentationTests/
    __Snapshots__/                ← 快照基线
  OnwayAppUITests/                 ← 端到端（可选）
```

> 两条路线的**结构是完全同构的**：`core / domain / data / presentation` 四层、同样的分层规则、同样的测试分层。这不是巧合——正因为同构，框架切换才只影响语法，不影响设计与评审标准。

---

## 9. 评审门禁（我的硬门禁）

任何移动端提交，逐条检查；**任一条不过 → 打回，不合并**。

| # | 检查项 | 判定方式 |
|---|---|---|
| G-01 | 有 unit test | 新增/修改的 domain、data、状态容器均有对应测试文件 |
| G-02 | 有 snapshot/golden test | 新增/修改的**有 UI 的**组件有基线，且覆盖 loading/empty/error/success |
| G-03 | 测试有实质断言 | 不是只有「不崩溃」；断言到具体状态/字段/错误类型 |
| G-04 | 依赖方向正确 | presentation 不引用 DTO；domain 不 import 框架 |
| G-05 | 无硬编码 HTTP 判断在 UI | 状态码判断集中在 `ErrorMapper` |
| G-06 | 空态与错误态分开 | 空数组渲染空态，不弹错；路线超时渲染可重试错误 |
| G-07 | 无自动重试 POST/PATCH | accept / status 更新失败后是「重新拉取状态」而非重发 |
| G-08 | 表单失败保留内容 | 400 后已填字段还在（NFR-11） |
| G-09 | 无敏感信息 | 日志/快照/代码里无 token、密码、真实坐标、真实个人信息 |
| G-10 | 快照基线不与逻辑混提 | 更新基线单独成一次提交并说明原因 |
| G-11 | mock 与契约一致 | 字段名、错误结构逐字对齐 W1 §8 |
| G-12 | 状态机无本地推演 | UI 只发请求，状态以服务端返回为准 |

---

## 10. 契约问题与需确认项

以下是审阅 W1 与报告时发现的**真实不一致**，不属于我的决策范围，需要用户/后端确认。不确定的地方我标注为「需确认」，不自行认定。

| ID | 问题 | 依据 | 影响 | 建议 |
|---|---|---|---|---|
| **Q-01** | 报告 Table 3.10 的测试计划里出现 `/delivery-request`、`/delivery-request/{id}`、`/carrier-route`、`/carrier-route/{id}`、`/match`、`PUT /order/{id}/status`、`/order-history`，与权威契约 Table 3.6 的路径不一致 | 报告 §3.8.3 Table 3.10 vs §3.6 Table 3.6 | 若开发照 3.10 写，接后端必返工 | 以 Table 3.6 / W1 §8 为唯一权威；建议回头修正 3.10 的措辞 |
| **Q-02** | `POST /orders/{id}/cancel` 与 `GET /delivery-requests/{id}` 在报告 §4.3.3 有描述，但**未列入** W1 §8 的契约汇总表 | 报告 §4.3.3 vs W1 §8 | 取消是本项目必需功能（Sender/Carrier 均可取消），契约表漏项会导致实现无据 | 建议把这两个接口补进契约表 |
| **Q-03** | 状态机含 `Matched`，但没有任何接口显式把订单从 `Pending` 推进到 `Matched` | W1 §6 状态机 vs §8 契约表 | 客户端不知道何时该显示「已匹配」 | 需确认：Matched 是否由服务端在匹配产生候选时自动置位；客户端只读 |
| **Q-04** | 价格推荐（7 项核心功能之一）在契约表里没有独立接口，只在 `POST /delivery-requests` 的 201 响应里出现「请求+待处理订单摘要」 | W1 §8 第 3 行 | 无法单独给「发布前估价」，而功能要求是发布时就给建议价 | 需确认：建议价是随创建响应返回，还是另有 `POST /pricing/estimate` |
| **Q-05** | `Accepted → Cancelled`、`In Transit → Cancelled` 是否允许 | W1 §6 只说「非法流转要拒绝」，未列出边界 | 直接影响 UI 按钮与 409 处理 | 需确认取消窗口边界 |
| **Q-06** | 报告 §4.4 明确「团队必须决定登出、丢设备、token 吊销、密钥轮换」 | 报告 §4.4 | 安全策略缺失 | 见 D-07，建议本期简化为「单 token + 过期重登」 |

---

## 11. 变更记录

| 版本 | 日期 | 变更 | 作者 |
|---|---|---|---|
| v1.0 | 2026-12-08 | 首版：两条路线对比与决策判据、10 项待决策清单、框架无关四层骨架、mock 策略、接口清单、unit+snapshot 门禁、两版目录结构、契约问题 | Lead 移动端开发 |

---

## 附录：与提案文档的差异说明

报告 Table 2.6 / 2.7 把 Flutter 定为「Selected as primary mobile framework」。**本文档不推翻该论证，但也不把它当作已生效的决定**：该结论形成于提案阶段，用户在 2026-12-08 明确说明框架尚未最终定。

因此本文档的处理方式是：保留提案的论证作为**路线 A 的依据之一**，同时并列给出路线 B 的完整可行性，并把最终选择权交回用户（§3 D-01）。若用户确认 Flutter，本文档 §8.1 与 §4.3/§4.7 的 Flutter 列即可直接作为实施依据；若确认为原生 Swift，改用 §8.2 与对应 Swift 列，**§4.1、§4.2、§4.4、§4.5、§4.6、§5、§6、§7 完全不需要改**——这就是把骨架做成框架无关的价值。
