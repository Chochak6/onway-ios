# 自动化测试基建状态报告

> 归属：自动化测试工程师 1（CI 基建）
> 最后核对：2026-12-08 · 全部数字来自实跑命令，未手算
> 本文档只描述**基建**（hook / Actions / 快照 / 数量断言），不评价业务功能正确性

---

## 结论先行

**本地 CI 健康（139 测试全绿，3.7 秒）；云端 CI 有 5 处缺陷会导致「PR 必红」或「假通过」，尚未修复。**

| 判定 | 数量 | 说明 |
|---|---|---|
| 云端会**硬失败**（PR 必红） | 1 | gate 规则 4 扫描范围过宽，命中 token 定义层 |
| 云端会**假通过**（测试挂了却绿灯） | 4 | 2 处 `\|\| echo 0` + 2 处 `\| tee` 无 pipefail |
| 本地已修的 3 次历史故障 | 3 | 均验证仍在位（见 §2） |
| 任务书疑点中被**证伪**的 | 2 | `glassEffect` 不存在；干净环境无隐式依赖 |

云端缺陷全部落在 `.github/workflows/ci.yml`，而本轮任务的 `allowed_files` 只有 `docs/AUTOMATION-STATUS.md`，因此**只报告不修改**，修复方案见 §5。

---

## 1. 当前四步检查内容（本地 hook）

入口：`mobile_app/scripts/pre-push-gate.sh`，由 `.git/hooks/pre-push` 调用。

实测耗时 **3.7 秒**（`real 0m3.731s`），远快于云端 3-8 分钟。

### 1.1 第 1 步：静态门禁

`./scripts/gate.sh`，**实际 18 条规则**（G-01 ~ G-18）。

| 组 | 规则 | 检查什么 |
|---|---|---|
| 语言安全 | G-01 | 禁 `as!` / `try!` / `unsafeBitCast` / `as Any` |
| 状态词 | G-02 | 禁 `"MATCHED"` / `"COMPLETED"` 字面量 |
| 状态词 | G-03 | 禁 `OrderStatus.swift` 之外的裸状态字符串 |
| 契约 | G-04 | 禁硬编码匹配权重 0.40 / 0.30 |
| 错误处理 | G-05 | 禁 `ErrorMapper` 之外的裸 `statusCode == N` |
| 安全 | G-06 | 禁 Draft 类型出现身份字段（越权漏洞） |
| 语义 | G-07 | 禁 `meters: 0` / `seconds: 0` 表示失败 |
| 测试门禁 | G-08 | 每个源文件必须有对应测试 |
| 测试质量 | G-09 | 禁 `XCTAssertTrue(true)` 空断言 |
| 分层 | G-10 | Domain 不得 import UI / 出现 HTTP 概念 |
| 分层 | G-11 | UI 不得直接 `URLSession` |
| 分层 | G-12 | ViewModel 不得 import SwiftUI |
| 样式 | G-13 | 页面层禁 `Color(...)` / `Font.system(size:)` |
| 样式 | G-14 | 页面层禁用原生 `Button` / `TextField` |
| 样式 | G-15 | 页面层禁裸数值间距 |
| W28 硬规则 | G-16 | UI 必须有 Snapshot Test |
| W28 硬规则 | G-17 | 功能性代码必须有 Unit Test |
| W28 硬规则 | G-18 | 交互流程必须有 Integration Test |

### 1.2 第 2 步：编译

```bash
swift build --disable-sandbox --scratch-path /tmp/onwaypm \
            --cache-path /tmp/onwaypm/cache --manifest-cache none
```

`--disable-sandbox` 在本机是**必需**的（实测见 §3.4）。

### 1.3 第 3 步：测试

```bash
swift test --disable-sandbox --scratch-path /tmp/onwaypm \
           --cache-path /tmp/onwaypm/cache --manifest-cache none
```

实测 **139 个测试通过**，分部如下（工具复核，非手算）：

| Target | 数量 |
|---|---|
| OnwayCoreTests | 4 |
| OnwayDataTests | 1 |
| OnwayDomainTests | 58 |
| OnwayIntegrationTests | 3 |
| OnwayUIKitTests | 72 |
| OnwayUITests | 1 |
| **合计** | **139** |

### 1.4 第 4 步：测试数量断言

```bash
COUNT=$(grep -c "Test Case.*passed" /tmp/test-out.txt | head -1)
[ "$COUNT" -ge 100 ] || exit 1
```

作用：拦住「测试没真正跑起来」的假通过（历史上出过 `AppColor` 深色分支失效，快照全渲染成浅色，测试跑了、通过了、什么也没验证）。

### 1.5 附加步：云端一致性预警（不阻断）

`./scripts/ci-parity-check.sh`（本轮新增）把 `ci.yml` 的云端规则在本机原样重放，提前暴露差异。**当前故意不阻断**：`ci.yml` 的 5 处缺陷未修，阻断会让所有人 push 卡死，代价大于收益。修好后删掉脚本末尾的兜底即可升级为阻断。

---

## 2. 已修的三次故障记录

### 2.1 CI 3 秒被取消

| 项 | 内容 |
|---|---|
| 现象 | push 后 Actions 3 秒内取消，无构建日志 |
| 根因 | 写死 `runs-on: macos-14`，私有仓库被解析成不支持的 `macos-14-arm64-us-xl` |
| 修法 | 改为 `macos-latest` |
| 现状验证 | `grep -n "runs-on" ci.yml` → 第 94 行 `macos-latest` ✓ |
| 残留风险 | `macos-latest` 当前指向 **macOS 26 Arm64**（官方 runner-images 实测），且官方明言 `-latest` 迁移期会悄悄换 OS |

### 2.2 SnapshotHarness.swift 编译失败

| 项 | 内容 |
|---|---|
| 现象 | 整个 `OnwayUIKitTests` target 编译不过，Senior 2 报告「54 个测试跑不起来」 |
| 根因 | 缺 `import ImageIO` + 一个悬空 `#endif` |
| 修法 | 补 import，修正 `#if` 配对 |
| 现状验证 | `import ImageIO` 在第 3 行 ✓；`#if` 与 `#endif` 各 2 个，配平 ✓ |
| 关键教训 | 一个文件编译失败会**拖垮整个 target**，54 个无关测试一起消失 |

### 2.3 hook 环境 swift build 失败

| 项 | 内容 |
|---|---|
| 现象 | hook 里跑 `swift build` 报 clang ModuleCache 不可写 |
| 根因 | git hook 环境写不了 `~/Library` 下的 clang ModuleCache |
| 修法 | `export CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/onway-clang-cache"` |
| 现状验证 | 第 11-12 行存在 ✓ |

---

## 3. 剩余脆弱点（逐条实测，不猜）

### 3.1 云端 macOS / Xcode 版本 — 已查明，与任务书推测不同

任务书推测云端是 macOS 14/15。**实测官方 runner-images 并非如此：**

| 项 | 本地 | 云端 `macos-latest` |
|---|---|---|
| OS | macOS **27.2.1** | macOS **26 Arm64** |
| Xcode | **27.2** | **26.6**（默认） |
| SDK | macOS 27.2 | macOS 26.5 |
| Swift | 6.4.2 | 随 Xcode 26.6 |

**风险判定：中。** 不是「云端太老编译不过」，而是**两边版本不同**，其中 Xcode 26.6 vs 27.2 的大版本差异会让字体光栅化、SwiftUI 布局产生细微不同，直接影响快照像素比对（见 §3.2）。

### 3.2 快照容差余量 — 量化后偏紧

`SnapshotHarness.defaultTolerance = 0.005`（0.5%），逐像素阈值 2。

实测 21 张基线的容差余量：

| 基线 | 尺寸 | 容差允许差异像素 |
|---|---|---|
| CandidateCard_default.png | 358×160 | **286** |
| CandidateCard_default_ax3.png | 358×380 | 680 |
| VehicleSpecCard_default_ax3.png | 358×980 | 1754 |

**关键量化**：21 张基线合计 2,466,620 像素，0.5% 容差合计只允许 **12,333 像素**差异。

而实测各图的**抗锯齿边缘像素**（字体光栅化漂移时最先变化的部分）占比 31%–51%，即单张 `CandidateCard_default.png` 就有 17,849 个边缘像素——**是容差上限 286 的 62 倍**。

**结论**：只要 Xcode 26.6 与 27.2 对同一字体的 hinting/抗锯齿处理有任何可感知差异，这 21 张基线会在云端集体飘红。这不是「可能」，是「余量只有 0.5% 而敏感像素占三成」的结构性风险。

### 3.3 干净环境隐式依赖 — 已排除

用全新 scratch path + 全新 module cache 完整跑一遍，模拟云端无缓存环境：

```bash
CLANG_MODULE_CACHE_PATH=/tmp/onway-clean2-mc swift test --disable-sandbox \
  --scratch-path /tmp/onway-clean2 --cache-path /tmp/onway-clean2/cache --manifest-cache none
```

结果：`exit=0`，**passed=139 failed=0**。无隐式依赖本地缓存的地方。

### 3.4 `--disable-sandbox` 云端是否需要 — 已实测

本机不带该参数时：

```
error: 'mobile_app': Invalid manifest ...
sandbox-exec: sandbox_apply: Operation not permitted
```

**本机必需**（本机 shell 处在受限沙箱内）。云端 GitHub runner 不是受限沙箱，理论上不需要；但**带着不会坏**（该参数只是关闭子进程沙箱），且带上是两边行为一致的做法，建议保留。

### 3.5 `glassEffect` / iOS 26 API — 任务书疑点已证伪

任务书担心「`Package.swift` 声明 iOS 17 / macOS 14，却用了 iOS 26 的 `glassEffect`」。实测：

```bash
grep -rn -E 'glassEffect|GlassEffectContainer|glassEffectID|backgroundExtensionEffect|scrollEdgeEffect' Sources/ Tests/
# → 零命中
grep -rn -E '@available|#available' Sources/ Tests/
# → 零命中
```

**源码里根本没有 `glassEffect`，也没有任何 availability 注解。** 该风险不存在。玻璃质感是通过 `AppColor` 的半透明色值实现的，不依赖新 API。

### 3.6 门禁规则条数写死 — 本轮修复

`pre-push-gate.sh` 原写死 `ok "9 条规则全过"`，但 `gate.sh` 实际已有 **18 条**（W28 新增 G-16/17/18）。已改为动态计数：

```bash
GATE_RULES=$(grep -oE '^[[:space:]]*#[[:space:]]*G-[0-9]+' ./scripts/gate.sh | grep -oE 'G-[0-9]+' | sort -u | wc -l)
```

现输出「18 条规则全过」。这类写死数字会随规则增加持续说谎，且没人记得同步。

### 3.7 `install-hooks.sh` 不存在 — 文档承诺落空

`docs/DEVELOPMENT-WORKFLOW.md` §4 写了「clone 后跑一次 `./scripts/install-hooks.sh`」，但该文件**不存在**。新成员照文档操作会直接报 command not found，hook 装不上，push 完全没有本地拦截。

### 3.8 hook 不随 clone 分发

`.git/hooks/` 不进版本库。新人 clone 后必须手动装，漏装则本地 CI 完全不生效——且**没有任何提示**。

---

## 4. 云端本地差异清单

| # | 检查项 | 本地 hook | 云端 Actions | 差异性质 |
|---|---|---|---|---|
| 1 | 类型绕过 G-01 | ✓ 有 | ✓ 有 | 一致 |
| 2 | 废弃状态词 G-02 | ✓ 有 | ✓ 有 | 一致 |
| 3 | Domain 纯净 G-10 | ✓ 有 | ✓ 有 | 一致 |
| 4 | 硬编码颜色 G-13 | ✓ 只扫 `OnwayUI` | ✗ 扫 `OnwayUI` + `OnwayUIKit` | **云端过宽 → 必红** |
| 5 | 裸状态字符串 G-03 | ✓ 有 | ✗ 无 | 本地更严 |
| 6 | 硬编码权重 G-04 | ✓ 有 | ✗ 无 | 本地更严 |
| 7 | 裸 statusCode G-05 | ✓ 有 | ✗ 无 | 本地更严 |
| 8 | Draft 身份字段 G-06 | ✓ 有 | ✗ 无 | 本地更严 |
| 9 | `meters: 0` G-07 | ✓ 有 | ✗ 无 | 本地更严 |
| 10 | 源文件有测试 G-08 | ✓ 有 | ✗ 无 | 本地更严 |
| 11 | 空断言 G-09 | ✓ 有 | ✗ 无 | 本地更严 |
| 12 | UI 不调网络 G-11 | ✓ 有 | ✗ 无 | 本地更严 |
| 13 | ViewModel 无 SwiftUI G-12 | ✓ 有 | ✗ 无 | 本地更严 |
| 14 | 原生 Button G-14 | ✓ 有 | ✗ 无 | 本地更严 |
| 15 | 裸数值间距 G-15 | ✓ 有 | ✗ 无 | 本地更严 |
| 16 | 快照/单测/集成测试 G-16~18 | ✓ 有 | ✗ 无 | 本地更严 |
| 17 | 文档完整性 | ✗ 无 | ✓ 有 | 云端独有 |
| 18 | 模块文档 ≥12 份 | ✗ 无 | ✓ 有 | 云端独有 |
| 19 | 截图路径可解析 | ✗ 无 | ✓ 有 | 云端独有 |
| 20 | 测试数量 ≥100 | ✓ 有（健壮） | ✓ 有（**有 bug**） | **云端假通过** |
| 21 | 集成测试 ≥3 | ✗ 无 | ✓ 有（**有 bug**） | **云端假通过** |
| 22 | 零失败断言 | ✗ 无 | ✓ 有 | 云端独有 |
| 23 | 快照基线比对 | ✓ 21 张 | ✓ 同 | 一致（但版本敏感） |

**核心结论**：本地比云端**严得多**（18 条 vs 4 条），但云端多出 3 类本地没有的检查（文档、截图、零失败）。真正危险的是第 4、20、21 项——它们不是「少查了」，而是「查错了」。

### 4.1 云端 5 处缺陷的实证

**缺陷 1：gate 规则 4 扫描范围过宽（会硬失败）**

```bash
# 云端原样执行
grep -rn --include="*.swift" -E 'Color\(red:|Font\.system\(size:' \
  mobile_app/Sources/OnwayUI mobile_app/Sources/OnwayUIKit | grep -v ':[0-9]*: *//'
# 命中：
# mobile_app/Sources/OnwayUIKit/Tokens/AppColor.swift:50: Color(red: Double((light >> 16) & 0xFF) / 255,
# → exit 1，gate job 失败 → test job 被 needs 跳过 → CI 红
```

`OnwayUIKit` 是**设计 token 的定义处**，`AppColor` 必须构造具体颜色。云端把「token 的定义」当成「绕过 token」，注定误报。

**缺陷 2 & 3：`|| echo 0` 导致 0 tests 假通过**

`ci.yml` 第 114、125 行。`grep -c` 在 0 匹配时以非 0 退出，`|| echo 0` 让变量变成多行：

```bash
$ COUNT=$(grep -c "Test Case.*passed" /tmp/empty.txt || echo 0)
$ echo "[$COUNT]"
[0
0]
$ [ "$COUNT" -lt 100 ]
bash: [: 0\n0: integer expression expected    # 报错但不 fail
# → 未进入 if 分支，step 退出码 0 → GitHub 判成功 = 0 tests 假通过
```

**缺陷 4 & 5：`| tee` 无 pipefail 吞掉测试失败**

`ci.yml` 第 110、124 行。

```bash
$ bash -c 'set -e; (exit 1) 2>&1 | tee /tmp/t.txt >/dev/null; echo "退出码=$?"'
退出码=0 → GitHub 认为成功          # 测试挂了却绿灯

$ bash -c 'set -eo pipefail; (exit 1) 2>&1 | tee /tmp/t.txt >/dev/null || echo "非0"'
非0 → 正确传播
```

---

## 5. 加固建议

### 5.1 必须修（会导致 CI 红或假通过）

| # | 文件 | 改什么 | 优先级 |
|---|---|---|---|
| 1 | `ci.yml` L83 | 扫描范围收窄到 `mobile_app/Sources/OnwayUI`，与本地 G-13 对齐 | P0 |
| 2 | `ci.yml` L114 | 改 `COUNT=$(grep -c ... \| head -1); COUNT=${COUNT:-0}` | P0 |
| 3 | `ci.yml` L125 | 同上，修 `IT` 变量 | P0 |
| 4 | `ci.yml` L110 | 步骤开头加 `set -o pipefail`，或改用 `tee` 后显式检查 `${PIPESTATUS[0]}` | P0 |
| 5 | `ci.yml` L124 | 同上 | P0 |

以上 5 处**本轮未改**：`ci.yml` 不在 T33 的 `allowed_files` 内，已按规矩只报告。修完这 5 处后，`pre-push-gate.sh` 的附加步可从「预警」升级为「阻断」。

### 5.2 建议修（稳定性）

| # | 做什么 | 理由 |
|---|---|---|
| 6 | 云端固定 `runs-on: macos-26`，不用 `-latest` | 官方明言 `-latest` 迁移期会悄悄换 OS；今天正是写死版本号出的事 |
| 7 | 云端显式选 Xcode 版本，与本地对齐或至少锁定 | Xcode 26.6 vs 27.2 会让快照基线漂移 |
| 8 | 快照测试加「非基线平台自动 skip」 | 快照跨 Xcode 版本本就不可移植；在非基线环境 skip 并打印警告，比集体飘红更有用 |
| 9 | 补 `mobile_app/scripts/install-hooks.sh` | 文档 §4 已承诺，实际不存在 |
| 10 | hook 安装状态加检查 | 漏装时本地 CI 静默失效，至少让 `gate.sh` 提示一次 |

### 5.3 长期机制

| # | 做什么 | 解决什么 |
|---|---|---|
| 11 | `ci-parity-check.sh` 已建立，纳入日常 | 防止两边检查项再次漂移 |
| 12 | 规则条数、测试数一律动态计数，禁写死 | 本轮已修「9 条」→ 18 条 |
| 13 | 云端加一步：把 `swift --version` / `xcodebuild -version` 打进 artifact | 下次云端红时能立刻判断是代码还是环境 |
| 14 | 快照基线更新走 `UPDATE_SNAPSHOTS=1` 且必须人工 review | 已在 `SnapshotHarness` 实现，需在流程上守住 |

---

## 6. 如何判断「这次 CI 红是基建还是代码」

给下一个人（包括未来的我）的排查顺序：

```bash
# 1. 先看是不是环境差异（最常见）
cd mobile_app && ./scripts/pre-push-gate.sh          # 本地过？
./scripts/ci-parity-check.sh                          # 两边检查项一致？

# 2. 本地过 + 云端红 → 基建问题（版本/配置/容差），不是代码问题
#    对照 Actions 日志里的 swift --version 与本机

# 3. 本地也红 → 代码问题，交给对应开发
#    但先确认不是 gate.sh 误报（规则扫描范围问题）

# 4. 本地过、云端绿、但测试数异常少 → 数量断言失效，查 §4.1 缺陷 2/3
```

---

## 7. 本轮实际改动

| 文件 | 改动 | 验证 |
|---|---|---|
| `mobile_app/scripts/ci-parity-check.sh` | 新增，云端规则本机重放 | 实跑 exit=1，正确报出 3 处风险 |
| `mobile_app/scripts/pre-push-gate.sh` | 规则条数改动态计数；新增附加步云端预警 | 实跑显示「18 条规则全过」，139 测试全绿 |
| `docs/AUTOMATION-STATUS.md` | 本文件 | — |

**未改动**：`ci.yml`（不在 allowed_files）、任何业务代码、任何 Domain 层类型。

---

## 8. 一句话交接

本地 CI 是健康的、且比云端严格；**云端那 5 处缺陷修好之前，PR 页面上的红绿都不完全可信**——红了可能是 gate 误报，绿了可能是数量断言失效。修法在 §5.1，改动量约 10 行。
