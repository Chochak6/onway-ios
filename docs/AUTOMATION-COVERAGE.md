# Onway 自动化测试覆盖报告

> 归属：自动化测试工程师 2（用例覆盖）。任务 T34。
> 生成时间：2026-12-08。所有数字均来自真实命令，命令与输出见每节「证据」。

---

> ## 处理状态（2026-12-08 06:30，主 agent 补记）
>
> 这份报告是 T34 的审计快照，**下面这些条目已经修掉了**。保留原文是为了留审计痕迹，
> 不是表示它们还开着。
>
> | 报告条目 | 状态 | 证据 |
> |---|---|---|
> | §5.4 `HardFilter` 是形式测试 | **已修** | `MatchResult.swift` 现在真的执行四条规则：容量三维 / 温度 / 货物限制 / 时间窗；每条都有正反用例 |
> | §5.1 `AuthToken` 空断言行 | **已修** | `init` 由 `fileprivate` 改 `internal`，`@testable` 可测；另修出「纯空白串被当有效 token」的真 bug |
> | §5.1 `PlaceholderTests` 空断言 | **已删** | 换成 `OnwayUIStructureTests`，校验 ViewModel 不得 import SwiftUI 等三条架构约束 |
> | §5.6 G-09 豁免词放过空断言 | **已修** | 豁免词删除，扫描全部测试目录 |
> | §5.6 G-16 只判 0 不判比例 | **已修** | 改为按 View 数量算覆盖率；现在正确报红（19 View / 21 基线，需 38） |
> | §6 P0-#4 AC-M08-1 四类过滤零覆盖 | **已修** | 新增 25 个用例覆盖 M-08 §6.4 的六条淘汰条件 |
> | §5.3「合法值非 nil 不算证明业务规则」 | **已修** | 新增用例全部断言 `XCTAssertNil(非法值)` 或 `rejectReason == 某原因`，不再用 `NotNil(合法值)` 充数 |
>
> **仍然开着的唯一一条**：G-16 快照基线不足（19 个 View 只有 21 张，需 38）。
>
> 另有一处报告没提到、我这次一并改掉的问题：`MatchScorer` 之前在**客户端自己加权求和**，
> 违反 AC-NFR-08-1（权重不得硬编码在客户端）与 DOMAIN-SKELETON §4.3
> （客户端只展示服务端算出的分数）。现在客户端只排序 + 按服务端阈值筛，
> 分项分数改为 `MatchScoreBreakdown` 原样带回供详情页展示（AC-FR-06-6）。
>
> 当前测试总数：**183 个，0 失败**（Domain 99 / UIKit 72 / Integration 4 / Core 4 / UI 3 / Data 1）。

---

## 0. 结论（先看这段）

**139 个测试全绿是真的，但它守住的只有「Domain 纯逻辑」和「3 个组件的像素」两块，产品本身一次都没被验证过。**

| 结论 | 数字 | 依据 |
|---|---|---|
| 全仓验收标准（AC）总数 | **302 条** | `docs/**/*.md` 去重统计 |
| 其中 12 模块细分功能的 AC | **166 条**（`AC-Mxx-N`） | `docs/product/MODULES/*.md` |
| 测试里标注了 AC 编号的用例 | **0 条** | `grep -rn 'AC-' mobile_app/Tests/` = 0 |
| 12 个业务模块中，页面逻辑有自动化覆盖的 | **0 个** | `Sources/OnwayUI/` 只有 `Placeholder.swift` |
| 明确「部分覆盖」的 AC | **约 9 条**（占 166 的 5.4%） | 见 §2 逐模块表 |
| 零覆盖的 AC | **约 157 条** | 同上 |
| Integration 测试 | **3 个，且是「假集成」** | 见 §3，`LoginFlow` 不在生产代码里 |
| 19 个 View 中有快照基线的 | **3 个**（其余 16 个 0 张） | 见 §4 |
| 形式测试（空断言/恒真/同义反复） | **8 处**，含 2 处 `XCTAssertTrue(true)` | 见 §5，逐条给文件:行号 |
| 代码覆盖率工具 | **未接入** | 无 `--enable-code-coverage`、无 `llvm-cov` |

**一句话给主 agent**：现在这个绿灯只能证明「状态机 36 格和金额格式化没写错」。它证明不了「用户能注册、能发布、能被匹配、能接单、能推进状态」——因为这 5 件事的代码还不存在。**139 个测试全绿 ≠ 产品能用。**

---

## 1. 现有测试盘点（实测）

### 1.1 命令与结果

```
$ cd mobile_app && ./scripts/pre-push-gate.sh
▶ 1/4 静态门禁（分层与禁用模式）  ✓ 9 条规则全过
▶ 2/4 编译                        ✓ Build complete
▶ 3/4 测试                        ✓ 139 个测试通过
▶ 4/4 测试数量断言                ✓ 测试数量 139 ≥ 100
```

逐 target 实测（`grep 'Test Case.*passed' /tmp/test-out.txt`）：

| Target | 实测数 | 任务卡写的 | 说明 |
|---|---|---|---|
| OnwayDomainTests | **58** | 58 | 一致 |
| OnwayUIKitTests | **72** | 74 | ⚠ **差 2 个，任务卡数字有误**（实测 18+7+18+7+15+7=72） |
| OnwayCoreTests | **4** | 4 | 一致 |
| OnwayIntegrationTests | **3** | 3 | 一致，但内容有问题（§3） |
| OnwayDataTests | **1** | 1 | 占位 |
| OnwayUITests | **1** | 1 | 占位 |
| **合计** | **139** | 139 | 总数对得上 |

### 1.2 逐类分布（19 个 XCTestCase 类）

| 测试类 | 用例数 | 测的是什么 |
|---|---|---|
| `OrderStateMachineTests` | 11 | 6×6=36 格流转表、终态、跳步、权威归属、解码 |
| `MatchResultTests` | 7 | 无候选 vs 路线失败的类型区分 |
| `MatchTypeFenceTests` | 3 | 候选/已接单类型不同、阈值过滤、降序 |
| `PrimitivesTests` | 4 | GeoPoint / Distance / Score / PositiveInt 构造校验 |
| `ContractFenceTests` | 8 | 草稿无身份字段、Money 整数分、分组映射 |
| `FormStateTests` | 7 | 400 后保留已填值、改字段清错误、提交态 |
| `AppErrorTests` | 5 | 401/403/409 语义、可重试性 |
| `LoadableTests` | 5 | 五态互斥、空态≠失败 |
| `SessionStateTests` | 2 | authenticated 才可用 |
| `StatusUpdateTests` | 6 | 历史事件、承运方推进链、越权 |
| `HTTPErrorMapperTests` | 4 | 状态码→AppError 映射 |
| `CandidateCardLogicTests` | 18 | 价格/match%/ETA/头像/请求态文案 |
| `OrderCardLogicTests` | 18 | 金额正负前缀、地址缺失、读屏名、6 值防线 |
| `VehicleSpecCardLogicTests` | 15 | 容量区间文案、Access/Temperature 标签、四态 |
| `CandidateCardSnapshotTests` | 7 | 7 张基线 |
| `OrderCardSnapshotTests` | 7 | 7 张基线 |
| `VehicleSpecCardSnapshotTests` | 7 | 7 张基线 |
| `IT01_LoginFlowTests` | 3 | 登录流程（⚠ 假集成，§3） |
| `OnwayDataModuleTests` / `OnwayUIModuleTests` | 1 / 1 | 占位 |

**结构判断**：58 个 Domain + 72 个 UIKit 全部是**单层单函数**测试。没有一条测试同时穿过 2 个以上的生产层。

---

## 2. 对照 133 条细分功能：覆盖缺口

`docs/product/PRODUCT.md` 第四块实测 **133 条**（9+7+12+4+10+15+10+12+13+15+18+8），与任务描述一致。
对应 AC 编号实测 **166 条**（`grep -oh 'AC-M[0-9A-Za-z-]*' docs/product/MODULES/*.md | sort -u`）。

### 2.1 逐模块覆盖表

「部分覆盖」= 该模块有若干 AC 在 Domain 层被断言，但 UI/交互/网络侧全空。
「零覆盖」= 没有任何一条测试的断言指向该模块的行为。

| # | 模块 | 细项 | AC 数 | 部分覆盖 | 零覆盖 | 判定 |
|---|---|---|---|---|---|---|
| 1 | M-12 统一结果表达 | 9 | 15 | 4（AC-M12-4/6/7/10） | 11 | ⚠ 仅 Domain 层 |
| 2 | M-01 注册与登录 | 7 | 12 | 3（AC-M01-3/5/6） | 9 | ⚠ 仅 Domain 层 |
| 3 | M-03 地图与选点 | 12 | 12 | 0 | 12 | ❌ 零覆盖 |
| 4 | M-02 我的账号 | 4 | 12 | 0 | 12 | ❌ 零覆盖 |
| 5 | M-04 发布寄件请求 | 10 | 17 | 1（AC-M04-3） | 16 | ❌ 基本零覆盖 |
| 6 | M-06 发布承运路线 | 15 | 12 | 1（AC-M06-3） | 11 | ❌ 基本零覆盖 |
| 7 | M-08 智能匹配与建议价 | 10 | 14 | 5（AC-M08-2/3/5/6/14） | 9 | ⚠ 但 AC-M08-1 是**假覆盖**（§5.4） |
| 8 | M-07 浏览可接任务 | 12 | 13 | 0 | 13 | ❌ 零覆盖 |
| 9 | M-09 接单与订单归属 | 13 | 14 | 1（AC-M09-13 部分） | 13 | ❌ 基本零覆盖 |
| 10 | M-10 状态更新与追踪 | 15 | 15 | 4（AC-M10-1/4/5/7） | 11 | ⚠ 仅状态机，UI 全空 |
| 11 | M-11 订单历史 | 18 | 16 | 1（AC-M11-2） | 15 | ❌ 基本零覆盖 |
| 12 | M-05 管理我的寄件 | 8 | 14 | 0 | 14 | ❌ 零覆盖 |
| | **合计** | **133** | **166** | **约 20** | **约 146** | |

> 注：部分覆盖按「该 AC 至少有一条断言指向它的核心判定」计入，且多为 Domain 单点（如只测了状态枚举、没测界面）。若按「AC 原文要求的验证方式」严格计，实际达标不足 10 条。

### 2.2 为什么页面逻辑是零覆盖（根因，不是态度问题）

```
$ find mobile_app/Sources/OnwayUI -name '*.swift'
mobile_app/Sources/OnwayUI/Placeholder.swift          ← 只有一个 @Observable 占位类
$ find mobile_app/Sources/OnwayData -name '*.swift'
mobile_app/Sources/OnwayData/Placeholder.swift        ← 只有一个 version 常量
$ grep -rln 'ViewModel' mobile_app/Sources/          ← 只有 Placeholder 与 AppAlert 提到字样
```

**结论**：`OnwayUI`（页面 + ViewModel）和 `OnwayData`（Repository 实现）目前是空壳。
12 个模块的页面逻辑零覆盖**不是因为没写测试，是因为页面还没开发**。
所以现在补页面测试是无源之水——**正确顺序是：页面开发落地 → 同步补 AC 用例**。

### 2.3 零覆盖清单（按模块，给可执行的补测对象）

| 模块 | 零覆盖的典型 AC | 补测前提 |
|---|---|---|
| M-03 | AC-M03-1~12（长按落点、拖动、起终点互换、路线胶囊、手工兜底） | MapKit 页面 |
| M-02 | AC-M02-1~12（三行资料、登出确认、清 token、首字母头像） | Mine 页 |
| M-04 | AC-M04-1/4/5/6/7/8/9/10/13/16/17 | 发布寄件表单页 |
| M-06 | AC-M06-1/2/4/5/6/7/8/10/11/12 | 发布路线页 |
| M-07 | AC-M07-1~13（计数一致、四项齐全、三态区分） | Nearby requests 页 |
| M-09 | AC-M09-1/2/3/5/6/7/11/12/13/14 | Review Job 页 |
| M-11 | AC-M11-1/3/4/5/6/7/8/9/10/11/12/13/14 | Orders 页 |
| M-05 | AC-M05-1~14 | Sender 管理页 |
| M-01 | AC-M01-1/2/4/7/8/9/10/11/12 | 登录注册页 + 网络层 |
| M-12 | AC-M12-1/2/3/5/8/9/11/12/13/14/15 | 错误呈现层 |

---

## 3. Integration 测试缺口（W28 要求 ≥10，现有 3 且是假集成）

### 3.1 现状

W28 §3 规定必须有 IT-01 ~ IT-10 十个场景。实测：

```
$ ls mobile_app/Tests/OnwayIntegrationTests/
IT01_LoginFlowTests.swift
README.md
```

| 编号 | W28 要求的场景 | 状态 |
|---|---|---|
| IT-01 | 登录成功 → token 保存 → 后续请求携带 | ⚠ 有文件，但**假集成**（§3.2） |
| IT-02 | token 过期 → 401 → 清会话 → 跳登录 | ❌ 缺失 |
| IT-03 | 创建请求 → PENDING → carrierId 为空 | ❌ 缺失 |
| IT-04 | 匹配产出候选 → hasCandidates=true 但状态仍 PENDING | ❌ 缺失 |
| IT-05 | 候选无结果 → noMatch 空态 | ❌ 缺失 |
| IT-06 | 路线超时 → routeFailure 可重试 | ❌ 缺失 |
| IT-07 | 接受任务 → 409 → 刷新不重试 | ❌ 缺失 |
| IT-08 | 状态推进 → history 追加 → 旧记录不变 | ❌ 缺失 |
| IT-09 | 取消订单 → CANCELLED + history | ❌ 缺失 |
| IT-10 | 表单 400 失败 → 已填内容保留 | ❌ 缺失 |

**缺口：9 个场景。**

### 3.2 IT-01 为什么是「假集成」（这是本次最重要的发现之一）

`IT01_LoginFlowTests.swift` 看起来是跨层协作，实际测的是**测试文件自己写的代码**：

| 证据 | 内容 |
|---|---|
| `IT01_LoginFlowTests.swift:109` | `struct LoginFlow { ... }` —— **定义在测试文件内部** |
| `grep -rn 'struct LoginFlow' Sources/` | **空输出：生产代码里没有 LoginFlow** |
| `IT01_LoginFlowTests.swift:76` | `struct StubAuthRepository: AuthRepository` —— 测试替身，正常 |
| `IT01_LoginFlowTests.swift:2` | 只 `@testable import OnwayDomain` |
| `Package.swift:56-59` | 声明依赖 `OnwayDomain, OnwayData, OnwayUIKit, OnwayCore`，但测试文件**一个都没 import** |

**后果**：这条「集成测试」验证的是「一个只存在于测试文件里的流程对象，能不能把 Repository 和 FormState 串起来」。
它**没有验证产品的任何一行代码**——因为产品的登录流程（ViewModel）还没写。
一旦真实 ViewModel 落地，这 3 个测试**不会随之失败**，也不会保护它。

**判定**：IT-01 名义上存在，实质上是**第 4 类形式测试**——「自己搭一个桥，再测自己的桥能不能走」。

### 3.3 集成测试的结构性障碍

`Package.swift` 已经给了 Integration target 依赖 `OnwayData/OnwayUIKit/OnwayCore`，方向是对的。
但 IT-02~IT-10 全部依赖尚未存在的 `ViewModel` 与 `Repository` 实现。
**所以集成测试的缺口无法在当前阶段补齐**——它不是遗漏，是被上游开发阻塞。这一点必须在排期里说清，否则会变成「测试没做好」的锅。

---

## 4. 快照覆盖缺口（W28：UI 必须有 Snapshot）

### 4.1 现状：19 个 View，只有 3 个有基线

```
$ for f in Sources/OnwayUIKit/{Components,Primitives}/*.swift; do 统计 __Snapshots__ 里 <名字>_*.png; done
AddressInputRow      0        ← 缺口
CandidateCard        7        ✅
EmptyStateView       0        ← 缺口
OrderCard            7        ✅
SectionHeader        0        ← 缺口
ServiceTypeBadge     0        ← 缺口
StatusChip           0        ← 缺口
VehicleSpecCard      7        ✅
AppAlert             0        ← 缺口
AppButton            0        ← 缺口
AppDatePicker        0        ← 缺口
AppList              0        ← 缺口
AppPicker            0        ← 缺口
AppSheet             0        ← 缺口
AppTextField         0        ← 缺口
AppToast             0        ← 缺口
AppToggle            0        ← 缺口
CardContainer        0        ← 缺口
LoadingIndicator     0        ← 缺口
```

**覆盖 3/19 = 15.8%。缺口 16 个组件，0 张基线。**

### 4.2 W28 与 COMPONENTS.md §5.2 的要求差距

`docs/design/COMPONENTS.md:1455-1464` 要求每个组件交付时必须齐：5 态 + 深色 + AX3 至少一张。
按此口径，19 个组件应至少 **19 × 5 态 + 19 深色 + 19 AX3 ≈ 133 张**基线。
现状 21 张，**覆盖率约 16%**。

### 4.3 已落地组件也缺态（对照 §3.x.8 清单）

| 组件 | 规范要求 | 已有 | 缺 |
|---|---|---|---|
| CandidateCard | default/lowMatch/loading/disabled/error/dark/ax3 | 7 | — 齐 |
| OrderCard | sender_delivered/pending/carrier_delivered/inTransit/cancelled/dark/ax3 | 7 | — 齐 |
| VehicleSpecCard | default/loading/disabled/error/empty/dark/ax3 | 7 | — 齐 |
| StatusChip | 6 值 + hasCandidates + dark + ax3 | 0 | **9 张全缺** |
| ServiceTypeBadge | 5 值 + dark + ax3 | 0 | **7 张全缺** |
| EmptyStateView | noData/noMatch/routeFailure + dark + ax3 | 0 | **5 张全缺** |
| AddressInputRow | pickup_filled/dropoff_placeholder/dropoff_error/readonly + dark + ax3 | 0 | **6 张全缺** |
| SectionHeader | titleOnly/withTrailing + dark + ax3 | 0 | **4 张全缺** |

**注意**：`StatusChip` 与 `EmptyStateView` 的基线缺失最危险——
- StatusChip 承载「Picked up / In transit 靠文字区分」这条色觉障碍可用性底线；
- EmptyStateView 承载「noMatch ≠ routeFailure」这条产品铁律。
两者都没有像素级看守，回归时无人发现。

### 4.4 快照「从不更新」的机制问题

| 检查 | 结果 |
|---|---|
| `git log -- Tests/OnwayUIKitTests/__Snapshots__` | **只有 1 个 commit**（`47f319b` 初始版本），21 张一次性提交，此后从未更新 |
| `grep -rn UPDATE_SNAPSHOTS scripts/ .github/` | **空输出：没有任何脚本/hook/Actions 调用过更新模式** |
| `SnapshotHarness.swift:33-35` | `UPDATE_SNAPSHOTS=1` 能力存在，但**没有任何入口文档化或脚本化** |
| `.gitignore:17` | 只忽略 `__diff__/`，基线正常入库 ✅ |

**问题**：基线更新只能靠人肉记得敲 `UPDATE_SNAPSHOTS=1 swift test`，且没有任何 review 流程。
结果就是两种坏结局之一：
1. 改坏了 → 有人图省事 `UPDATE_SNAPSHOTS=1` 一键覆盖 → **基线失去看守作用**；
2. 不敢改 → 视觉改动的 PR 永远红 → 最后把快照测试删掉。

（按 W27 分工，「快照渲染不出来」归自动化 1；**「快照覆盖不全」与「基线更新流程」归本岗**，已在此列明。）

### 4.5 快照有一条硬性盲区：验证不了键盘行为

这一节不是覆盖率问题，是**方法本身的边界**，必须单独写清，否则「快照全绿」会被误读成「页面没问题」。

**为什么快照拍不到键盘**：

- 快照/离屏渲染走 `ImageRenderer`，它在一个**没有键盘**的环境里画视图。真实键盘不存在，`safeAreaInsets.bottom` 就是 0。
- 因此 `safeAreaPadding(.bottom, …)` 这类「为键盘让位」的修饰符，在离屏环境里**效果恒为 0** —— 写得对不对，快照都长得一样。
- 结果是：键盘相关布局缺陷在 `swift test` 里**必然全绿**，与代码是否正确无关。

**两次真实事故（都不是测试能挡住的）**：

| 次数 | 事件 | 离屏测试表现 |
|---|---|---|
| 第 1 次 | T159 加 `safeAreaPadding`，以为修好 | 全绿，但真机标题压内容 |
| 第 2 次 | T162 发现还有第二个根因（`stack` 里 96pt Tab Bar 留白在认证页白占，与前者叠加把标题顶进状态栏） | 仍然全绿，返工一轮 |

**因此的规矩**：

1. **键盘相关缺陷必须有真机验证这一环**，不能只靠 `swift test`；`swift test` 通过**不能**作为「键盘没问题」的证据。
2. 唯一的验证记录处是 **`.team/evidence/t165-keyboard-matrix.md`**（键盘 × 布局验证矩阵）。每个含输入框的页面在表里有一行，标 `未验证` / `已验证` / `已修复` / `不适用` / `待修`，`已验证` 与 `已修复` 必须带截图路径。
3. 这条规矩已经**机器化**：`mobile_app/scripts/gate.sh` 的 **G-22** 会检查 `Sources/OnwayUI/` 下每个含 `AppTextField` / `SecureField` 的页面是否都在矩阵里有表格行，缺了就拦 push。它挡的是「忘了登记」，挡不了「登记了但没验」—— 后者只能靠人看证据列。
4. `不适用` 不是免死金牌：它断言「该页面不会有键盘」，写错了比不写更糟（下一个人会照着它跳过验证）。

> 按守则阶段 7：同一类问题出现第二次，就转成机器检查。G-22 + 矩阵就是这条的落地。

### 4.6 快照豁免登记（G-16 的 `EXEMPT` 为什么有这些名字）

G-16 要求每个 View 至少 2 张基线，但有一部分 View **在机制上就拍不出可看守的内容**。
它们由 `scripts/gate.sh` 的 `EXEMPT` 清单豁免。**清单里每一个名字都必须在这里有对应的登记**，
否则「为什么它不用基线」就只剩代码里一个没人解释的字符串。

| View | 豁免的机制原因 | 它的视觉由谁看守 |
|---|---|---|
| `AppList` | 建在 `List`（`NSTableView`）之上，`ImageRenderer` 渲染直接 SIGSEGV —— 不是断言失败，是整个 target 崩掉 | 行内容由 `AppListRow` 的基线看守 |
| `AppScreen` | body 是 `ScrollView`，而 `ImageRenderer` 不布局 scroll content，渲染出来只剩 `AppBackdrop` | 内容层（`XxxContent`）的基线 + 真机截图 |
| `AppFormDivider` | 0.5pt 发丝线，以 scale=1 渲染落在亚像素上；实测两张基线各 142 字节纯背景，「线在不在」看不出来 | `Tests/OnwayUITests/AppFormRowStructureTests.swift` 数值断言（高度 / 颜色 / 缩进） |
| **`MapPickerView`** | **见下** | 内容层 `MapPickerContent` 的 4 张基线 + 真机截图 |

#### `MapPickerView`（2026-12-12 登记，T250）

**结论：不补基线，登记豁免。**

- **形态**：`body` 是 `MapReader { ZStack { Map(position:) + overlay } }`，**全屏 MapKit 页**，不含 `AppScreen`。所以 G-16 的 shell 结构判定（`is_shell_view` 查 body 里有没有 `AppScreen`）抓不到它 —— 必须在 `EXEMPT` 里显式登记。
- **为什么不能补基线**：`ImageRenderer` 渲染 MapKit 得到的**不是空白，而是 MapKit 自己的失败占位图**。实测 `MapPickerView(358×500)` 出图 **1110 种颜色 / 716KB**，打开是「黄底 + 一条红色圆弧」。
- **补基线等于造假网**：那 1110 种颜色是 Apple 的占位图，不是我们的界面。给它录基线，守的是占位图的像素 —— 界面改坏了它也不会红。这正是本仓明令禁止的「画假地图让基线好看」，只不过这次的假图由框架画。
- **内容层没有免检**：`MapPickerContent` 有 4 张基线，守的是真实排版：

  | 基线 | 守的是 |
  |---|---|
  | `MapPickerContent_empty` | 未选点空态 |
  | `MapPickerContent_located` | 已选点（距离胶囊 + 确认卡） |
  | `MapPickerContent_located_dark` | 深色态 |
  | `MapPickerContent_denied` | 定位被拒（提示条） |

  已实测：把 `MapPickerContent` 的基线全部挪走后，G-16 **仍然报 `MapPickerContent(0张)`** —— 豁免只作用于 `MapPickerView` 这一个 View，不是整个 Map 模块免检。
- **地图部分靠什么验**：真机/模拟器截图（瓦片加载、蓝点、拖动行为），**不靠离屏快照**。这类行为 `ImageRenderer` 原理上就验不了，和 §4.5 的键盘盲区同一性质。
- **什么时候该删掉这条豁免**：若将来 MapKit 换成可离屏渲染的方案（或改用自绘地图），必须删掉 `EXEMPT` 里的这个名字并补基线。

> ⚠ 口径：`EXEMPT` 是「这个 View 拍不出可看守的内容」，**不是「这个模块免检」**。
> 加名字时必须同时在本表登记机制原因，否则下一个人会以为「拍不出来 = 可以硬补两张糊过去」。

---

## 5. 形式测试审查（逐条给文件:行号）

判定标准：断言无法区分「实现正确」与「实现错误」。

### 5.1 空断言（`XCTAssertTrue(true)`）—— 2 处

| 位置 | 代码 | 问题 |
|---|---|---|
| `Tests/OnwayUITests/PlaceholderTests.swift:8` | `XCTAssertTrue(true, "UI target 可被测试导入即视为结构成立")` | 永远通过。连 import 是否成功都不需要它证明——import 失败根本编译不过 |
| `Tests/OnwayDomainTests/AppErrorTests.swift:87` | `XCTAssertTrue(true, "AuthToken 构造受 fileprivate 保护...")` | 永远通过。**且测试名 `testAuthTokenRejectsEmpty` 与实际断言不符**——名字说测空 token 被拒，实际什么都没测 |

### 5.2 恒真分支（编译器已知为真）

| 位置 | 代码 | 问题 |
|---|---|---|
| `MatchResultTests.swift:32-38` | `if case .noEligibleCandidate = MatchResult.noEligibleCandidate { } else { XCTFail(...) }` | `.noEligibleCandidate` 是**无载荷 case**，该 if-case 恒成立。断言无法失败，等于没写 |
| `ContractFenceTests.swift:82-88` | `XCTAssertNil({ guard let page = PositiveInt(0) else { return nil }; return Page(...) }())` | 实际测的是 `PositiveInt(0) == nil`，与 `Page` 类型毫无关系。而 `PositiveInt(0)==nil` 已被 `PrimitivesTests.testPositiveIntRejectsZero`（`MatchResultTests.swift:149`）覆盖。**重复 + 名不副实** |

### 5.3 同义反复（断言与构造器行为等价）

| 位置 | 代码 | 问题 |
|---|---|---|
| `StatusUpdateTests.swift:31` | `XCTAssertNotNil(event.note)` | `StatusHistoryEvent.note` 是 `String?` 且构造器直接赋值（`Repositories.swift:167,175`）。传入非 nil 字符串 → 必然非 nil。**断言恒真** |
| `MatchResultTests.swift:131` | `XCTAssertNotNil(GeoPoint(latitude: 3.1390, longitude: 101.6869))` | 合法值必然非 nil，与「拒绝非法值」的防线无关 |
| `MatchResultTests.swift:137` | `XCTAssertNotNil(Distance(meters: 1))` | 同上 |
| `MatchResultTests.swift:144-146` | `XCTAssertNotNil(Score(0.0))` / `Score(1.0)` / `Score(0.4)` | 同上，3 条恒真 |
| `MatchResultTests.swift:152` | `XCTAssertNotNil(PositiveInt(1))` | 同上 |
| `MatchResultTests.swift:88` | `XCTAssertNotNil(AcceptedOrder.make(... .accepted))` | 合法输入必然成功 |
| `ComplexBusinessCardTests.swift:409` | `XCTAssertNotNil(VehicleSpecLoadState.ready(catalog).catalog)` | `.ready` 携带 catalog，必然非 nil |

> 说明：上述「合法值非 nil」不是完全无价值（它们防的是构造器被改成更严格），但**它们不能证明业务规则**，且与真正的防线（`XCTAssertNil(非法值)`）混在同一测试里，会让人误以为分支已覆盖。

### 5.4 【最严重】`testHardFilterMustRunBeforeScoring` 是假覆盖

`Tests/OnwayDomainTests/MatchResultTests.swift:93` 名字叫「硬过滤必须先于打分」，断言「低于阈值被淘汰」。
但生产实现 `Sources/OnwayDomain/MatchResult.swift:128-138` 是：

```swift
public enum HardFilter {
    public static func evaluate(candidates: [MatchCandidate], minimumScore: Score) -> [HardFiltered] {
        candidates
            .filter { $0.score >= minimumScore }   // ← 只按分数过滤
            .map { HardFiltered(candidate: $0) }
    }
}
```

**实现里根本没有容量、温度、货物限制、时间窗四类过滤。** 注释写着「硬过滤条件：容量、货物限制、时间窗」，代码只做了阈值。

而 AC-M08-1 原文要求：

> 硬过滤生效：构造「容量不足」「温度不支持」「违反货物限制」「时间窗无交集」四类路线，均**不出现在候选列表**（逐类断言）。

**结论**：AC-M08-1 是 4 类过滤 × 0 覆盖。更糟的是——这条测试的存在会让任何人打开报告时以为「硬过滤测过了」。
**这是形式测试的典型形态：测试名描述了规范，断言只验证了实现碰巧做的那一小块。**

### 5.5 分支未覆盖（实现了但从未被断言）

| 分支 | 位置 | 状态 |
|---|---|---|
| `AppError.unexpected` 的 `isRetryable == true` | `AppError.swift:29` | **从未断言**。`grep -rn 'unexpected.isRetryable' Tests/` = 空 |
| `AppError.isRetryable` 的 401 分支 | `AppError.swift:30` | 未断言（只测了 `shouldForceLogout`，没测 `isRetryable == false`） |
| `AuthToken` 的空串拒绝 | `AppError.swift:113-115` | `fileprivate init` 无法直接测 → 用 `XCTAssertTrue(true)` 糊过去（§5.1） |
| `Loadable.idle/loading` 的 `isRetryable`/`shouldRefreshing` | `AppError.swift:66-74` | 只测了 `.failed` 分支 |
| 5 态之外的第 6 态 | — | `Loadable` 有五态，测试只两两比较 `Set` 大小，未逐态断言 `isRetryable` |

### 5.6 门禁本身的盲区（G-09 / G-16 形同虚设）

| 门禁 | 声明 | 实际 | 后果 |
|---|---|---|---|
| **G-09** 断言质量 | 禁止 `XCTAssertTrue(true)` | 只扫 `Tests/OnwayDomainTests`（`gate.sh:239`），且 `grep -v 'fileprivate 保护'`（`gate.sh:243`）**恰好放过了 `AppErrorTests.swift:87`** | `OnwayUITests:8` 完全不在扫描范围；Domain 里那条被豁免词放过 → **2 处空断言全部漏网** |
| **G-16** UI 必须有快照 | 有 View 就必须有快照 | 条件是 `SNAPCOUNT -eq 0`（`gate.sh:174`）——**只要存在 1 张基线就永远通过** | 19 个 View 只有 3 个有基线，**16 个缺口全部漏网**，门禁仍报绿 |
| **G-17** 功能必须有单测 | Domain 有文件就必须有测试 | 条件是 `DOMAINTESTS -eq 0`（`gate.sh:190`）——只数文件个数 | 6 个 Domain 文件 8 个测试文件，永远通过，**不校验 AC 对应关系** |
| **G-18** 交互必须有集成 | 必须有 IT*.swift | 条件是 `INTFILES -eq 0`（`gate.sh:205`）——有 1 个文件就过 | W28 要 10 个，**现有 1 个即放行** |

> 按 W27 分工：门禁脚本属于 CI 基建（自动化 1 的归属），**我不修改它**。
> 但「G-16 只判 0 不判比例」「G-09 豁免词放过空断言」这两条是**覆盖度被虚报的直接原因**，必须记录在此，由主 agent 分诊给自动化 1。

---

## 6. 缺口汇总（按优先级）

### P0 — 让「绿灯」不再误导（当前 139 全绿但结论失真的根源）

| # | 缺口 | 证据 | 建议归属 |
|---|---|---|---|
| 1 | 测试与 AC 零关联，无法回答「哪条 AC 有覆盖」 | `grep -rn 'AC-' Tests/` = 0 | 自动化 2（本岗） |
| 2 | G-16 只判 0 不判比例，16 个组件缺口漏网 | `gate.sh:174` | 自动化 1 |
| 3 | G-09 豁免词放过空断言，扫描范围不含 UITests | `gate.sh:239,243` | 自动化 1 |
| 4 | `HardFilter` 只过滤分数，AC-M08-1 四类过滤零覆盖 | `MatchResult.swift:128-138` | 开发 + 本岗补测 |
| 5 | IT-01 测的是测试文件内自建的 `LoginFlow` | `IT01_LoginFlowTests.swift:109` | 开发（先落 ViewModel） |

### P1 — 覆盖度本身

| # | 缺口 | 数量 |
|---|---|---|
| 6 | 16 个组件 0 张快照基线（含 StatusChip / EmptyStateView 两个高危） | 约 112 张 |
| 7 | Integration 缺 IT-02~IT-10 | 9 个场景 |
| 8 | 12 模块页面逻辑零覆盖 | 146 条 AC |
| 9 | 未接入代码覆盖率度量，无法量化行/分支覆盖 | 工具缺失 |

### P2 — 断言质量

| # | 缺口 | 数量 |
|---|---|---|
| 10 | 空断言 `XCTAssertTrue(true)` | 2 处 |
| 11 | 恒真分支 | 2 处 |
| 12 | 同义反复断言 | 7 处 |
| 13 | 未覆盖分支（`unexpected.isRetryable` 等） | 5 处 |

---

## 7. 关于「139 全绿」的正确读法

| 它证明了 | 它没证明 |
|---|---|
| 订单状态机 6×6=36 格，合法 6 / 非法 30，一格不差 | 用户能不能点出一个订单 |
| 金额用整数分，`RM 0.01` 不会变成 `RM 0.1` | 订单能不能被创建、被匹配、被接受 |
| 401 踢登录、403 不踢、409 刷新不重试 | 401 发生时界面会不会白屏 |
| 候选卡/订单卡/车型卡 3 个组件的 21 张像素基线 | 另外 16 个组件长什么样 |
| 无候选 ≠ 路线失败（类型层面） | 界面上的两个空态是否长得不一样 |

**给排期的建议**：在页面层落地之前，不要把「139 个测试全绿」当作质量指标上报。
能诚实的说法是：**「Domain 纯逻辑层 58 个用例覆盖了状态机与错误映射，UIKit 层 3 个组件有像素看守，其余 16 个组件与 12 个模块页面尚无自动化覆盖。」**

---

## 8. 本次盘点用到的命令（可复现）

```bash
# 1. 实测测试总数与分布
cd mobile_app && ./scripts/pre-push-gate.sh
grep -c 'Test Case.*passed' /tmp/test-out.txt
grep 'Test Case.*passed' /tmp/test-out.txt \
  | sed -E 's/.*-\[([A-Za-z0-9]+)\..*/\1/' | sort | uniq -c

# 2. AC 与用例的关联度（关键：0）
grep -rn 'AC-' mobile_app/Tests/ | wc -l

# 3. 133 条细分功能与 166 条 AC
sed -n '151,376p' docs/product/PRODUCT.md | grep -c '^| M-'
grep -oh 'AC-M[0-9A-Za-z-]*' docs/product/MODULES/*.md | sort -u | wc -l

# 4. 快照覆盖
ls mobile_app/Tests/OnwayUIKitTests/__Snapshots__/*.png | wc -l
for f in mobile_app/Sources/OnwayUIKit/{Components,Primitives}/*.swift; do
  b=$(basename "$f" .swift)
  echo "$b $(ls mobile_app/Tests/OnwayUIKitTests/__Snapshots__/ | grep -c "^${b}_")"
done

# 5. 假集成证据
grep -rn 'struct LoginFlow' mobile_app/Sources/          # 空 → 生产代码没有
grep -n 'struct LoginFlow' mobile_app/Tests/OnwayIntegrationTests/IT01_LoginFlowTests.swift

# 6. 形式测试
grep -rn 'XCTAssertTrue(true' mobile_app/Tests/
grep -rn 'unexpected.isRetryable' mobile_app/Tests/      # 空 → 分支未覆盖

# 7. 门禁盲区
sed -n '174p;190p;205p;239p;243p' mobile_app/scripts/gate.sh
```

---

## 9. 边界声明

本报告**只做盘点，未新增或修改任何测试**（T34 的 allowed_files 仅 `docs/AUTOMATION-COVERAGE.md`）。

- 未改 CI 配置、未改 `gate.sh`、未改 `SnapshotHarness`（自动化 1 的归属）；
- 未补任何测试用例（补测需另开任务，按 §6 优先级排）；
- 未改产品/设计文档。

按 W27 §6 铁律：**本岗不为自己的盘点结论打验收**，覆盖度判定由主 agent 或 Lead 测试复核。
