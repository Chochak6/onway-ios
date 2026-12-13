# 性能基线（T349）

> 本文件只记录**实测数字**与**测量方法**。没有一项是估计值；凡未测到的，明确标「未测」并写清为什么测不了。
> 测量环境：macOS 27.2 / Xcode 27.2 / Swift 6.4.2 / iPhone 17 Pro 模拟器（iOS 26.0，UDID `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`）/ commit `f54f398`（分支 `onway-ios`）。
> 测量日期：2026-12-13。
> **返工记录（T361）**：本文件第一版有两处数字错（用例合计 596、快照占比 41.0%），已按评审更正，更正过程保留在第五节第 3 点。

## 一、结论先行

1. **启动到首屏 739 ms**（中位，5 次 732–977）。其中进程起来之前（spawn + pre-main）约占 294 ms，进程内 445 ms。
2. **打字不是瓶颈**：遮蔽串重建路径 100 位逐键累计 60.9 µs = 一帧的 0.37%。任何以「打字卡」为由优化它都是无效优化。
3. **全量测试的耗时主要由两块构成，跟产品代码快慢无关**：快照相关、两条故意等定位超时的测试。两轮暖跑里这两块合计占 **62.1%–98.4%**（见 ⑤）。看到「测试跑十几二十秒」就想优化产品代码，是误判。
4. **页面切换与列表滚动 fps 目前无法测量**：仓库里零性能仪表，`simctl` 不支持点击，寄件三步页中两步没有任何测试构建它。**这不是「测了没问题」，是「没有数据」。**
5. 当前项目**没有任何启动/切换/帧率的门禁门槛**，所以下面「是否达标」一列只能给出建议值，不是既定标准。

## 二、五项基线

| 项 | 现在 | 方法 | 是否达标 |
|---|---|---|---|
| ① 启动到首屏 | **739 ms**（中位；5 次 732 / 977 / 736 / 739 / 884）<br>其中进程内 **445 ms**（中位；409–542）<br>推导 pre-main + spawn ≈ **294 ms** | `simctl launch` 前打毫秒时间戳，`log stream` 抓 UIKit `Launch Background Task for Coalescing` 的 `Created` / `Ending task` 时间戳，两者相减 | 无既定门槛。建议冷启动首帧 ≤ 400 ms → **不达标（超 339 ms）** |
| ② 首页→寄件 1→2→3 | **未测** | 见第三节「为什么测不了」 | **无数据，不能判定** |
| ③ 订单列表 20+ 条滚动 fps | **未测**（且样本只有 **6 条**，不足 20+） | 无帧率手段；可测代理见下 | **无数据，不能判定** |
| ④a 打字：遮蔽串重建成本 | 100 位逐键累计 **60.9 µs**，单次构造 **1.71 µs**<br>占一帧（16.67 ms）**0.37% / 0.01%** | 跑已有 `AppTextFieldShadowCostTests`，取它打印的实测值 | 达标（远低于一帧）<br>**注意：这一行测的是字符串构造成本，不是打字延迟** |
| ④b 打字：首字延迟 | **未测** | 需「键盘事件 → 首帧」的 signpost，仓库无此仪表（见第三节） | **无数据，不能判定** |
| ⑤ 离屏渲染成本 | 快照相关 **247 用例 / 7.41–7.98 s**；全量 **15.04–24.81 s**；占 **约 40–50%**（实测 32.2%–49.2%，见下表）<br>仓库现有 **160 张**基线 PNG | `swift test --filter Snapshot` 与全量 `swift test` 的 XCTest 自报耗时，**同一轮内相除** | 无既定门槛（见第四节第 2 点） |

> **④ 为什么拆成两行**：第一版把「遮蔽串重建成本」写成「打字首字延迟」，并在同一格里标「达标」——那等于用「字符串构造很快」冒充「打字不卡」。二者不是同一件事，拆开后 ④b 老老实实是「未测」。

### ⑤ 的全量分项（两轮暖跑，同一台机，XCTest 自报秒数）

| target | 用例数 | 第 1 轮 | 第 2 轮 |
|---|---|---|---|
| OnwayUITests | 320 | 14.131 s | 5.188 s |
| OnwayUIKitTests | 183 | 3.245 s | 2.439 s |
| OnwayDataTests | 66 | 7.424 s | 7.398 s |
| OnwayDomainTests | 118 | 0.010 s | 0.011 s |
| OnwayIntegrationTests | 9 | 0.002 s | 0.002 s |
| **合计** | **696** | **24.812 s** | **15.038 s** |

> 用例合计 **696**（320+183+66+118+9）。第一版误写 596——抄数未加。墙钟 `real` 另计 17.52 / 23.66 / 24.81 / 15.04 s 等多轮，差值来自构建检查与测试进程启动，不属用例执行时间。

### ⑤ 的快照子集（`swift test --filter Snapshot`，与上表同两轮）

| bundle | 命中用例 | 第 1 轮 | 第 2 轮 |
|---|---|---|---|
| OnwayUITests | 145 | 5.386 s | 5.056 s |
| OnwayUIKitTests | 102 | 2.594 s | 2.349 s |
| **合计** | **247** | **7.980 s** | **7.405 s** |

**占比（必须是同一轮内相除）**

| 轮次 | 快照 / 全量 | 占比 | 定位超时 | 占比 |
|---|---|---|---|---|
| 第 1 轮 | 7.980 / 24.812 | **32.2%** | 7.424 | 29.9% |
| 第 2 轮 | 7.405 / 15.038 | **49.2%** | 7.398 | 49.2% |
| 评审第 1 轮 | — | 47.2% | — | — |
| 评审第 2 轮 | — | 48.4% | — | — |

**结论取区间：约 40–50%**，四个有效观测里三个落在 **47–49%**，第 1 轮低到 32.2% 是因为该轮 `OnwayUITests` 全量异常慢（14.131 s，而第 2 轮只要 5.188 s）。

> **为什么占比不能给单值**：`OnwayUITests` 全量耗时在两轮暖跑之间波动 **5.188 s → 14.131 s（2.7 倍）**，而它的快照子集很稳（5.386 / 5.056）。分子稳、分母不定，占比就跟着分母摆。**能精确复现的是用例数（247、696），不是时间占比。**
>
> 247 个用例对 160 张 PNG 不是一一对应：`*SnapshotTests.swift` 里混着**不出图的结构性断言**（例如 `OrdersListSnapshotTests.swift:135-141` 断言 `activeIDs.union(completedIDs).count` 等于总数），它们命中 `--filter Snapshot` 但不写 PNG。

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
grep "Created background task" /tmp/al.txt        # 进程内起点
grep "Ending task with identifier 1" /tmp/al.txt  # 首帧就绪（UIKit 启动任务结束）
```

- **739 ms** = `T0` → `Ending task` 那一行的时间戳。
- **445 ms** = `Created background task` → `Ending task`，即进程起来之后到首帧就绪。
- **294 ms** = 739 − 445，是 `simctl launch` 到进程打出第一行日志之间的间隔（进程创建 + dyld + 静态初始化）。**这是推导值，不是直接测量值**——本机没抓到 `DYLD_PRINT_STATISTICS` 输出（`simctl launch --console-pty` 被 timeout 截断，stderr 未落盘）。所以第四节里明确写了「补测前不要按这个数动工程结构」。
- 取 5 次，中位数；每次前均 `terminate` 并等 1 s。

**启动路径里没有网络。** `OnwayApp.swift:80` 的 `@State private var dependencies = AppDependencies()`，而 `AppEnvironment.swift:45` 默认 `static let mode: Mode = .mock`，`AppDependencies.swift:70` 的 `init` 只 `switch` 出 6 个内存 Mock/Live 对象，没有 `await`、没有网络请求。**所以 739 ms 全是 dyld + UI 构建 + 首次布局，网络不是原因。**

### ② 页面切换 —— 为什么测不了

三条硬证据，缺任何一条我都能测：

1. **仓库里零性能仪表。** 用**加宽词表**搜，证明的是「不存在」而不是「我没找到」：

   ```bash
   grep -rnE "os_signpost|OSSignposter|OSLog|MetricKit|CADisplayLink|CFAbsoluteTimeGetCurrent|mach_absolute_time|ContinuousClock|kdebug" Sources/ --include="*.swift"
   # → 0 行

   grep -rnE "os_signpost|OSSignposter|OSLog|MetricKit|CADisplayLink|mach_absolute_time|ContinuousClock|DispatchTime|\.measure" Tests/ --include="*.swift"
   # → 仅 4 行，全部是 AppTextFieldShadowCostTests.swift:48/52/62/68 的 DispatchTime.now()
   #    即那个微基准自己，没有任何 .measure / XCTest 性能 API
   ```

   **生产代码（`Sources/`）里一个观测点都没有**；测试里唯一的计时原语是那个微基准的 `DispatchTime`。没有 signpost 就没有「按下 → 新页面首帧」的分界点。

2. **`simctl` 不能点击。** `xcrun simctl help` 的 `io` 子命令只接受 `--display`（截图/录屏），`ui` 子命令只有外观/选项，**没有 tap / touch**。没有点击就无法驱动「首页→寄件1→2→3」。

3. **三步里两步没有任何测试构建它。**

   ```bash
   for v in SendPlaceView SendTimeView SendReviewView; do grep -rln "$v(" Tests/; done
   # → 三条全部为空
   ```

   只有 `SendParcelView` 被 `SendParcelStructureTests` 构建。连「用现有测试计时当代理」这条路也断了。

**补测方案（建议另开卡，属「加仪表」不属「改产品逻辑」）**：在 `Tests/OnwayUITests` 加一个 `measure` 用例，分别构建 `SendPlaceView` / `SendTimeView` / `SendReviewView` 并 `measure` 其 `body` 求值 + 首次布局；真机切换延迟再用 signpost 包住 `navigationDestination` 的触发点。**在此之前，任何「页面切换很快/很慢」的说法都没有数据支撑。**

### ③ 列表滚动 fps —— 为什么测不了，以及能测的代理

- 无帧率手段：`MetricKit` 只在真机且需代码接入（且上面加宽 grep 证明仓库没接）；`xctrace` 的 `Animation Hitches` 模板需要驱动 UI 滚动，而滚动同样需要点击/手势（见 ② 第 2 条）。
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

**所以这一行能证明的是「遮蔽串重建不贵」，不能证明「打字不卡」。** 首字延迟需要「键盘事件 → 首帧」的 signpost，仓库无此仪表，故 ④b 标未测。

### ⑤ 离屏渲染成本

```bash
swift build --build-tests --scratch-path /tmp/onway-perf3      # 先预热构建，避免冷跑污染
swift test --scratch-path /tmp/onway-perf3                     # 全量 696 用例
swift test --scratch-path /tmp/onway-perf3 --filter "Snapshot" # 快照相关 247 用例（两个 bundle 相加）
find Tests -path "*__Snapshots__*" -name "*.png" | wc -l        # 160
```

- 快照相关 **7.41–7.98 s**，全量 **15.04–24.81 s**，占比 **约 40–50%**（详见第二节占比表）。
- 这部分耗时是「渲染 + PNG 编码 + 像素比对」的合计，不改代码无法再把三者拆开。
- 单张成本按图算：约 **46–50 ms/张**（7410–7980 ms / 160），含编码与比对。

> ⚠️ 这一项**不是**「数量吓人但很便宜」。它是全量测试里与「定位超时」并列的最大一块。但它受用户硬规则保护（UI 必须有 Snapshot Test），只能优化「不出图的断言」与「重复渲染」。

## 四、最该优化的 3 个点（按 影响 × 改动风险 排序）

| # | 问题 | 实测影响 | 改动风险 | 建议 |
|---|---|---|---|---|
| 1 | `Tests/OnwayDataTests/LocationServiceLiveTests.swift:253` 硬编码 `Task.sleep(6_000_000_000)` | 单条 **6.09 s**；另一条 `testTimeoutProducesTimedOut`（`:199`，`timeoutSeconds: 1`）**1.05 s**。合计 **7.14 s**，占全量 **29.9%–49.2%**（随分母摆） | **低** | 被测超时只有 1 s，6 s 是「防挂死」余量。**建议落 2.5 s**（见下），省约 3.5 s |
| 2 | 快照相关 **247 用例 7.41–7.98 s**，占 **约 40–50%** | 全量测试最大的一块之一；每次 CI/pre-push 固定支出 | **中** | 里面混着不出图的结构性断言（见第三节 ⑤）。先把它们从 `*SnapshotTests` 拆出去（不用渲染就能断言），再考虑批量渲染/复用 `ImageRenderer`。**不能删基线**——那是用户硬规则 |
| 3 | **零性能仪表**（`Sources/` 无 signpost / Tests 无 `.measure` / 无门槛） | 五项里 ②③④b 三项测不了；本卡只能手搓 log 时间戳 | **低** | 加 signpost 与 XCTest `measure`，并给启动/切换设门槛进 CI。这是「让后面所有性能结论有据」的前置条件 |

### 第 1 点为什么是 2.5 s 而不是 2 s

降 2 s 是安全的：`consumer` 收到 `.failed` 就 `break`，`for await` 立刻退出，后面那 6 s 纯属盲等（`LocationServiceLiveTests.swift:243-248` 的注释记录了「第一版写成循环内 `if elapsed > N { break }`，跑变异时实测挂住了两分钟」，所以兜底用外部取消）。

**但余量会从 5 s 收窄到 1 s** —— 被测超时 1 s，留 2 s 只多 1 s。慢机器或 CI 抖动下容易变成假红。所以**建议落 2.5 s**（余量 1.5 s，仍省 3.5 s）。改完必须验证「位置一直不来」这条路径仍然不会挂死，不能只看变绿。

### 第 2 点为什么不能靠删基线解决

基线快照是用户硬规则（「UI 必须有 Snapshot Test」）的载体，删掉等于用「测试变快」换「回归看不见」。可做的只有「把不出图的断言搬走」与「减少重复渲染」，不是砍覆盖。

### 启动里那 294 ms 为什么没进前 3

它是**推导值不是测量值**（739 − 445），本机没抓到 `DYLD_PRINT_STATISTICS`。在补测之前不要按这个数动工程结构（减动态库 / 合并 target 会动 `Package.swift`，风险中-高）。**先补测量（第 3 点），再决定动不动。**

## 五、看起来慢但其实不慢（本卡最该被记住的部分）

### 1. 打字遮蔽串 —— 被怀疑要优化，实测不值得

100 位逐键累计 **60.9 µs**，一帧是 16.67 ms，占 **0.37%**；单键 **1.71 µs**，占 **0.01%**。

如果按「用户觉得打字卡」去优化这条路径，改的是帧预算的千分之三，用户不可能感知到，却要引入缓存/差分渲染的复杂度与新 bug。**这条路径不该动。** 真浪费在「同一段文字被排版两次」（T320），那要渲染管线才量得到。

### 2. 全量测试「十几二十秒」—— 大头不是产品代码

两轮暖跑里，快照 + 定位超时两块合计占 **62.1%** 与 **98.4%**。看到「测试慢」就去优化产品代码，改一百行也不会变快。

### 3. 160 张快照 —— 这条我算错过两次，都留在这里

**第一次错**：我把 `--filter Snapshot` 输出里最大的那个数当成总数，取成「102 用例 / 2.424 s → 占 12.3%」，据此写了「快照数量吓人但成本不大」。实际 `swift test` 分 bundle 输出，是 145+102=**247 用例 / 7.41–7.98 s**。**差 2.4 倍，结论方向相反。**

**第二次错（本次返工）**：我用「某一轮的快照耗时」除以「**另一轮**的全量耗时」得出 41.0%。分子分母不同轮，这个除法本身不成立，所以复现不出来（评审测出 47.2% / 48.4%）。现在改为**同一轮内相除**，并因为 `OnwayUITests` 全量在 5.188–14.131 s 之间摆动，只给区间 **约 40–50%**，不给单值。

> 留这两次错在文档里，是因为它们正是这张卡要防的事：**拿顺手看到的数字当结论**、**两个数不在同一条件下却相除**。第一次让占比差了 2.4 倍，第二次让占比看起来「精确」其实不可复现。
>
> 能精确复现的只有用例数（247、696）；时间是区间。

### 4. 启动慢不是网络

`mode = .mock`，启动只构造内存对象，无网络、无 `await`。把启动慢归因到「后端没接」或「接口慢」，在当前代码下是错的。

### 5. 一项「以为快其实不能当证据」的

订单列表快照 13 用例 **0.433 s**（33 ms/张）看起来很快，但那是**离屏渲染 6 条数据**，与真机 20+ 条滚动毫无对应关系。**不要拿这个数当「列表很快」的证据。**

## 六、给门禁的建议（本卡不实施，交后续卡）

| 项 | 建议门槛 | 现状 |
|---|---|---|
| 冷启动首帧 | ≤ 400 ms | 739 ms，超 339 ms |
| 打字路径占帧 | ≤ 1% | 0.37%（仅指遮蔽串重建，不代表首字延迟） |
| 页面切换 | ≤ 100 ms（首帧） | **无数据，先补仪表** |
| 列表滚动 | 掉帧率 ≤ 1% | **无数据，先补仪表** |
| 全量测试 | ≤ 15 s | 15.04–24.81 s（快照 + 固定等待占大头，且 `OnwayUITests` 波动大） |

> 门槛值均为建议，未经项目确认；落地前需与主 Agent 确认目标，不要直接当既定标准写进 `gate.sh`。
> 另：全量测试门槛要慎设——`OnwayUITests` 单 bundle 在同样条件下能从 5.188 s 跳到 14.131 s，先查清波动来源再定门槛，否则会变成随机红。
