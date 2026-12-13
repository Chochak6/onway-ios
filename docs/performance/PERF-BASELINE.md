# 性能基线（T349）

> 本文件只记录**实测数字**与**测量方法**。没有一项是估计值；凡未测到的，明确标「未测」并写清为什么测不了。
> 测量环境：macOS 27.2 / Xcode 27.2 / Swift 6.4.2 / iPhone 17 Pro 模拟器（iOS 26.0，UDID `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`）/ commit `f54f398`（分支 `onway-ios`）。
> 测量日期：2026-12-13。

## 一、结论先行

1. **启动到首屏 739 ms**（中位，5 次 732–977）。其中进程起来之前（spawn + pre-main）约占 294 ms，进程内 445 ms。
2. **打字不是瓶颈**：遮蔽串路径 100 位逐键累计 60.9 µs = 一帧的 0.37%。任何以「打字卡」为由优化它都是无效优化。
3. **全量测试 19.78 s 由两块构成，跟产品代码快慢无关**：快照相关 8.118 s（41.0%）+ 两条故意等定位超时的测试 7.14 s（36.1%）。两块合计 77%，剩下 4.52 s 才是其它所有用例。看到「测试跑 20 秒」就想优化产品代码，是误判。
4. **页面切换与列表滚动 fps 目前无法测量**：仓库里零性能仪表，`simctl` 不支持点击，寄件三步页中两步没有任何测试构建它。这不是「测了没问题」，是「没有数据」。
5. 当前项目**没有任何启动/切换/帧率的门禁门槛**，所以下面「是否达标」一列只能给出建议值，不是既定标准。

## 二、五项基线

| 项 | 现在 | 方法 | 是否达标 |
|---|---|---|---|
| ① 启动到首屏 | **739 ms**（中位；5 次 732 / 977 / 736 / 739 / 884）<br>其中进程内 **445 ms**（中位；409–542）<br>推导 pre-main + spawn ≈ **294 ms** | `simctl launch` 前打毫秒时间戳，`log stream` 抓 UIKit `Launch Background Task for Coalescing` 的 `Ending task` 时间戳，两者相减 | 无既定门槛。建议冷启动首帧 ≤ 400 ms → **不达标（超 339 ms）** |
| ② 首页→寄件 1→2→3 | **未测** | 见第三节「为什么测不了」 | **无数据，不能判定** |
| ③ 订单列表 20+ 条滚动 fps | **未测**（且样本只有 **6 条**，不足 20+） | 无帧率手段；可测代理见下 | **无数据，不能判定** |
| ④ 打字首字延迟 | 遮蔽串路径：100 位逐键累计 **60.9 µs**，单次构造 **1.71 µs**<br>占一帧（16.67 ms）**0.37% / 0.01%** | 跑已有 `AppTextFieldShadowCostTests`，取它打印的实测值 | 达标（远低于一帧）<br>**首字延迟本身未测** |
| ⑤ 离屏渲染成本 | 快照相关 **247 用例 / 8.118 s**（UITests 145 + UIKitTests 102）；全量 XCTest 累计 **19.78 s**；渲染相关占 **41.0%**<br>仓库现有 **160 张**基线 PNG | `swift test --filter Snapshot` 与全量 `swift test` 的 XCTest 自报耗时 | 无既定门槛（见第四节第 2 点） |

### ⑤ 的分项（全量 `swift test`，暖跑，XCTest 自报秒数）

| target | 用例数 | 耗时 |
|---|---|---|
| OnwayUITests | 320 | 9.655 s |
| OnwayDataTests | 66 | 7.435 s |
| OnwayUIKitTests | 183 | 2.675 s |
| OnwayDomainTests | 118 | 0.011 s |
| OnwayIntegrationTests | 9 | 0.002 s |
| **合计** | **596** | **19.78 s** |

> 墙钟 `real` 为 17.52 s / 23.66 s（两次），差值来自构建检查与 5 个测试进程启动，不属用例执行时间。

### ⑤ 的快照子集（`swift test --filter Snapshot`，同一台机）

| bundle | 命中用例 | 耗时 | 该 bundle 全量耗时 | 占比 |
|---|---|---|---|---|
| OnwayUITests | 145 | 5.587 s | 9.655 s | 57.9% |
| OnwayUIKitTests | 102 | 2.531 s | 2.675 s | 94.6% |
| **合计** | **247** | **8.118 s** | 19.778 s | **41.0%** |

> **247 个用例对 160 张 PNG**：不是一一对应。`*SnapshotTests.swift` 里混着**不出图的结构性断言**（例如 `OrdersListSnapshotTests.swift:135-141` 断言 `activeIDs.union(completedIDs).count` 等于总数），它们命中了 `--filter Snapshot` 但不写 PNG。所以「247」是**快照相关用例**的数量，「160」才是**实际基线图**的数量。

## 三、每一项怎么测的（可复现）

### ① 启动到首屏

```bash
DEV=F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8; BID=com.onway.app
xcrun simctl terminate $DEV $BID
xcrun simctl spawn $DEV log stream --style compact --predicate 'process == "OnwayApp"' > /tmp/al.txt &
sleep 1.5
T0=$(python3 -c 'import time;print(int(time.time()*1000))')   # 命令发出时刻
xcrun simctl launch $DEV $BID
# 等 5s 后 kill 日志进程，再取两行时间戳：
grep "Created background task" /tmp/al.txt   # 进程内起点
grep "Ending task with identifier 1" /tmp/al.txt   # 首帧就绪（UIKit 启动任务结束）
```

- **739 ms** = `T0` → `Ending task` 那一行的时间戳。
- **445 ms** = `Created background task` → `Ending task`，即进程起来之后到首帧就绪。
- **294 ms** = 739 − 445，是 `simctl launch` 到进程打出第一行日志之间的间隔（进程创建 + dyld + 静态初始化）。**这是推导值，不是直接测量值**——本机没抓到 `DYLD_PRINT_STATISTICS` 输出（`simctl launch --console-pty` 被 timeout 截断，stderr 未落盘）。
- 取 5 次，中位数；模拟器冷启动前均 `terminate` 并等 1 s。

**启动路径里没有网络。** `OnwayApp.swift:80` 的 `@State private var dependencies = AppDependencies()`，而 `AppEnvironment.swift:45` 默认 `static let mode: Mode = .mock`，`AppDependencies.swift:66` 的 `init` 只 `switch` 出 6 个内存 Mock/Live 对象，没有 `await`、没有网络请求。**所以 739 ms 全是 dyld + UI 构建 + 首次布局，网络不是原因。**

### ② 页面切换 —— 为什么测不了

三条硬证据，缺任何一条我都能测：

1. **仓库里零性能仪表。**
   ```bash
   grep -rn "OSLog\|signpost\|CFAbsoluteTime\|ContinuousClock" Sources/ --include="*.swift"
   grep -rn "measure" Tests/ --include="*.swift"
   ```
   两条命令**输出均为空**。没有 signpost 就没有「按下→新页面首帧」的分界点。

2. **`simctl` 不能点击。** `xcrun simctl help` 里只有 `io`（截图/录屏）与 `ui`（外观/选项），没有 tap/touch 子命令；`xcrun simctl io` 子命令只接受 `--display` 录屏参数。没有点击就无法驱动「首页→寄件1→2→3」。

3. **三步里两步没有任何测试构建它。**
   ```bash
   for v in SendPlaceView SendTimeView SendReviewView; do grep -rln "$v(" Tests/; done
   ```
   三条**全部为空**。只有 `SendParcelView` 被 `SendParcelStructureTests` 构建。所以连「用现有测试计时当代理」这条路都断了。

**补测方案（建议另开卡，属「加仪表」不属「改产品逻辑」）**：在 `Tests/OnwayUITests` 加一个 `measure` 用例，分别构建 `SendPlaceView` / `SendTimeView` / `SendReviewView` 并 `measure` 其 `body` 求值 + 首次布局；真机切换延迟再用 signpost 包住 `navigationDestination` 的触发点。**在此之前，任何「页面切换很快/很慢」的说法都没有数据支撑。**

### ③ 列表滚动 fps —— 为什么测不了，以及能测的代理

- 无帧率手段：`MetricKit` 只在真机、且需代码接入；`xctrace` 的 `Animation Hitches` 模板需要驱动 UI 滚动，而滚动同样需要点击/手势（见 ② 第 2 条）。
- **样本量本身不够**：`Sources/OnwayUI/Orders/OrdersListView.swift:226` 的 `OrdersListSampleData.allOrders` 只有 **6 条**（`OrdersListOrder(` 出现 6 次）。卡里要求「20+ 条」，现有样本达不到该场景。
- 能测的代理：`swift test --filter OrdersListSnapshotTests` → **13 用例 0.433 s**，平均 **33.3 ms/张**。这是「离屏渲染一屏列表 + PNG 编码」，**不是滚动 fps**，只能用于比较同一列表改动的相对成本。

### ④ 打字响应

```bash
swift test --scratch-path /tmp/onway-perf --filter AppTextFieldShadowCostTests
```

实测输出：

```
[T320] 输入 30 位：逐键重建累计 8.5µs；单次构造 0.71µs
[T320] 输入 50 位：逐键重建累计 18.9µs；单次构造 1.00µs
[T320] 输入 100 位：逐键重建累计 60.9µs；单次构造 1.71µs
```

**必须先读这个测试自己的结论**（`Tests/OnwayUIKitTests/AppTextFieldShadowCostTests.swift:4-41`）：它是一份**记录，不是一道看守**。全文不引用 `AppTextField` / `ObservableField`，所以「有人把每键重建加回输入路径」它照样绿。它测的是「这个字符串操作有多贵」，不是「它有没有被调用」。

它钉住的数字（`:21` 附近注释）就是「100 位逐键累计约 61 µs、占一帧 0.37%」，价值在于**防过度优化**，而真正的浪费在别处（该注释点名 T320 找到的是「同一段文字被排版两次」，那要渲染管线才量得到）。

**首字延迟本身未测**：需要真机键盘事件 → 首帧的 signpost，当前无仪表（同 ② 第 1 条）。

### ⑤ 离屏渲染成本

```bash
swift test --scratch-path /tmp/onway-perf --filter "Snapshot"   # 247 用例 / 8.118 s（两个 bundle 相加）
swift test --scratch-path /tmp/onway-perf                        # 596 用例 / 19.78 s（XCTest 自报合计）
find Tests -path "*__Snapshots__*" -name "*.png" | wc -l         # 160
```

- **247 用例 8.118 s = 全量 19.78 s 的 41.0%**。这是全量测试里最大的一块。
- 8.118 s 是「渲染 + PNG 编码 + 像素比对」的合计，不改代码无法再把三者拆开。
- **160 张 PNG 对应 247 个用例**：差额是 `*SnapshotTests.swift` 里的结构性断言（不出图），不是漏测。
- 单张成本按图算：8120 ms / 160 ≈ **50.8 ms/张**（含编码与比对）。

> ⚠️ 这一项的结论与「160 张听起来多但很便宜」的直觉相反：**它确实是测试时间最大的一块**，占 41%。见第五节第 3 点。

## 四、最该优化的 3 个点（按 影响 × 改动风险 排序）

| # | 问题 | 实测影响 | 改动风险 | 建议 |
|---|---|---|---|---|
| 1 | `Tests/OnwayDataTests/LocationServiceLiveTests.swift:254` 硬编码 `Task.sleep(6_000_000_000)` | 单条 **6.09 s**；另一条 `testTimeoutProducesTimedOut`（`:199`，`timeoutSeconds: 1`）**1.05 s**。合计 **7.14 s = 全量 19.78 s 的 36.1%** | **低**（但见下） | 被测超时只有 1 s，6 s 是「防挂死」余量，测试自己的注释写明「不参与断言」。可降到 **2 s**，语义不变、省 4 s |
| 2 | 快照相关 **247 用例 8.118 s**，占全量 **41.0%** | 全量测试里最大的一块；每次 CI/pre-push 固定支出 | **中** | 里面混着不出图的结构性断言（见第三节 ⑤）。先把它们从 `*SnapshotTests` 拆出去（不用渲染就能断言），再考虑批量渲染/复用 `ImageRenderer`。**不能删基线**——那是用户硬规则 |
| 3 | **零性能仪表**（无 signpost / 无 measure / 无门槛） | 五项里两项（②③）根本测不了；本卡只能手搓 log 时间戳 | **低** | 加 signpost 与 XCTest `measure`，并给启动/切换设门槛进 CI。这是「让后面所有性能结论有据」的前置条件 |

**为什么第 1 点风险标「低」但要谨慎**：那条 6 s 不是随手写的。`:243-248` 的注释记录了「第一版写成循环内 `if elapsed > N { break }`，跑变异时实测挂住了两分钟」——它是防挂死的兜底，且注释强调兜底必须是**外部取消**。缩到 2 s 保留同样的外部取消语义即可，但改完必须验证「位置一直不来」这条路径仍然不会挂死，不能只看变绿。

**第 2 点为什么不能靠删基线解决**：基线快照是用户硬规则（「UI 必须有 Snapshot Test」）的载体，删掉等于用「测试变快」换「回归看不见」。可做的只有「把不出图的断言搬走」与「减少重复渲染」，不是砍覆盖。

**第 2 点之前还有一个未测项**：启动里 pre-main + spawn ≈ **294 ms**（占 739 ms 的 39.8%），但它**是推导值不是测量值**（739 − 445），本机没抓到 `DYLD_PRINT_STATISTICS`。在补测之前不要按这个数动工程结构（减动态库/合并 target 会动 Package.swift，风险中-高）。

## 五、看起来慢但其实不慢（本卡最该被记住的部分）

### 1. 打字遮蔽串 —— 被怀疑要优化，实测不值得

100 位逐键累计 **60.9 µs**，一帧是 16.67 ms，占 **0.37%**；单键 **1.71 µs**，占 **0.01%**。

如果按「用户觉得打字卡」去优化这条路径，改的是帧预算的千分之三，用户不可能感知到，却要引入缓存/差分渲染的复杂度与新 bug。**这条路径不该动。** 真浪费在「同一段文字被排版两次」（T320），那要渲染管线才量得到。

### 2. 全量测试「20 秒」—— 36% 是测试自己在睡

19.78 s 里 **7.14 s** 是两条测试故意等超时（6.09 s + 1.05 s），其中 6 s 是硬编码 sleep。

看到「测试跑 20 秒」就想优化产品代码，是典型的误判：**这段慢跟产品性能无关，改产品一行都不会变快。**

### 3. 160 张快照 —— **这条不能算「不慢」**（我一开始算错了）

第一版我按「`--filter Snapshot` 输出里最大的那个数」取成 102 用例 / 2.424 s，得出「渲染只占 12.3%，数量吓人成本不大」。

**那个数是错的。** `swift test` 会分 bundle 输出，`--filter Snapshot` 实际命中两个 bundle：

- OnwayUITests **145 用例 / 5.587 s**
- OnwayUIKitTests **102 用例 / 2.531 s**
- 合计 **247 用例 / 8.118 s = 全量的 41.0%**

所以快照**是**全量测试里最大的一块，不是小头。结论要反过来写：**要缩短测试时间，快照比 sleep 更值得看**，但它受用户硬规则保护（UI 必须有 Snapshot Test），只能优化「不出图的断言」与「重复渲染」，不能砍基线。

> 留这段错误在文档里，是因为它正好是这张卡要防的事：**拿一个顺手看到的数字当结论**。102 和 247 差 2.4 倍，如果没人复核，就会去优化一个只占 12% 的地方。

### 4. 启动慢不是网络

`mode = .mock`，启动只构造内存对象，无网络、无 `await`。把启动慢归因到「后端没接」或「接口慢」，在当前代码下是错的。

### 5. 一项「以为快其实不确定」的

订单列表快照 13 用例 **0.433 s**（33 ms/张）看起来很快，但那是**离屏渲染 6 条数据**，与真机 20+ 条滚动毫无对应关系。**不要拿这个数当「列表很快」的证据。**

## 六、给门禁的建议（本卡不实施，交后续卡）

| 项 | 建议门槛 | 现状 |
|---|---|---|
| 冷启动首帧 | ≤ 400 ms | 739 ms，超 339 ms |
| 打字路径占帧 | ≤ 1% | 0.37%，已达标 |
| 页面切换 | ≤ 100 ms（首帧） | **无数据，先补仪表** |
| 列表滚动 | 掉帧率 ≤ 1% | **无数据，先补仪表** |
| 全量测试 | ≤ 15 s | 19.78 s（快照 8.118 s + 固定等待 7.14 s + 其它 4.52 s） |

> 门槛值均为建议，未经项目确认；落地前需与主 Agent 确认目标，不要直接当既定标准写进 gate.sh。
