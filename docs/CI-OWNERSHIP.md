# CI 与门禁归口所有

> 归属：自动化测试工程师 1（CI 基建）· 2026-12-08
> 本文档只写**基建的机制、边界与漏洞**，不评价业务功能
> 所有结论都带行号或实测输出，可在对应文件复核

---

## 0. 一句话总览

本地 hook 是**真门禁**（19 条规则 + 260 测试，7 秒）；云端 CI 是**一份手抄的重复实现**（4 条规则 + 有 bug 的数量断言），两边早已不同步。

本文档要解决的核心问题不是「CI 怎么配」，而是**「哪些守卫其实是空的」**。

---

## 1. 快照环境指纹机制：它守住了什么，放弃了什么

### 1.1 机制

实现在 `mobile_app/Tests/OnwayUIKitTests/SnapshotHarness.swift`。

指纹定义（第 241-249 行）：

```swift
static var environmentFingerprint: String {
    let v = ProcessInfo.processInfo.operatingSystemVersion
    #if arch(arm64)
    let arch = "arm64"
    #else
    let arch = "x86_64"
    #endif
    return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion) \(arch)"
}
```

基线登记在 `__Snapshots__/__environment.json`。实测当前 **77 张基线全部记录为 `macOS 27.2.1 arm64`**（Python 复核 `Counter({'macOS 27.2.1 arm64': 77})`）。

比对时的三层判定（第 114-169 行），**顺序很重要**：

| 顺序 | 检查 | 位置 | 跨环境时是否仍执行 |
|---|---|---|---|
| 1 | `render()` 能否产出位图 | L114 | ✅ 仍执行 |
| 2 | 是不是「只有背景」的空白图 | L133-155 | ✅ 仍执行 |
| 3 | 环境指纹是否相同 | L163-169 | ❌ 不同则 `append` 后 `return` |

第 3 层命中时（L165-168）：

```swift
let recorded = loadEnvMap()[name]
if let recorded, recorded != environmentFingerprint {
    skippedCrossEnvironment.append(name)
    return          // ← 直接返回，像素比对完全不执行
}
```

**注意顺序的后果**：空白判定在跳过**之前**，所以 CI 上「能渲染、不是空白、不崩」这三件事仍然被守住。这是这个设计唯一保住的东西。

### 1.2 代价：CI 不再看守视觉（必须写在明处）

| 能力 | 本机（macOS 27.2.1） | CI（macOS 26） |
|---|---|---|
| 编译通过 | ✅ | ✅ |
| 逻辑/单元测试 | ✅ | ✅ |
| 集成测试 | ✅ | ✅ |
| 能渲染出图、不崩 | ✅ | ✅ |
| 渲染结果非空白 | ✅ | ✅ |
| **逐像素视觉比对** | ✅ | **❌ 全部跳过** |
| **深色态/AX3 是否正确** | ✅ | **❌ 全部跳过** |

**这就是取舍的全部**：CI 只守「能跑」，不守「长得对不对」。

为什么不能靠调大容差解决：容差 0.5%，而实测单张 358×160 基线只允许 **286 像素**差异，同时抗锯齿边缘像素占 31%–51%（这是字体光栅化漂移时最先变化的部分，数量是容差上限的 62–102 倍）。调到能容忍跨版本漂移的 3%，真回归（颜色改了、布局错位）也会一起放过。**调容差不是修，是把守卫关掉并假装它还开着。**

### 1.3 失效场景（5 条，按严重度排序）

#### ① 全部跳过 —— 最严重

如果哪天所有基线都在**别的环境**录制（例如换了一台 Mac 重录、或在 CI 上直接 `UPDATE_SNAPSHOTS=1`），那么本机跑也会全部跳过。

**后果**：77 张快照全部 `return`，测试全绿，**本机和 CI 都不再看守视觉**。

**为什么现在发现不了**：`skippedCrossEnvironment` 只被 `append`（L166），唯一消费点是 `AppKitTests.swift:609` 的 `testPrintCrossEnvironmentSkips`，而它**只有 `print`，零断言**（实测 `grep -cE "XCTAssert|XCTFail"` = 0）：

```swift
func testPrintCrossEnvironmentSkips() {
    let skipped = SnapshotHarness.skippedCrossEnvironment
    guard !skipped.isEmpty else { return }
    print("""
    ⚠️ 本环境（...）有 \(skipped.count) 张基线是在别的环境录制的，已跳过像素比对。
    """)          // ← 打印完就结束，测试仍然通过
}
```

「跳过必须看得见」的注释写在第 237-238 行，但**看得见 ≠ 会失败**。在一个 260 个测试的日志流里，几行 print 不可能被看到。

**建议加的检查**（下一轮任务卡）：

```bash
# 在 pre-push-gate.sh 第 3 步之后加：跳过率守卫
SKIP=$(grep -c "是在别的环境录制的" /tmp/test-out.txt || echo 0)
TOTAL=77
if [ "$SKIP" -ge $((TOTAL * 8 / 10)) ]; then
  echo "✗ 有 $SKIP/$TOTAL 张基线因环境不同被跳过 —— 视觉守卫已失效"
  exit 1
fi
```

判定阈值取 80%：单张或少量基线是别的环境录的属正常（换机器录一张新的），超过八成说明「这台机器不再是基线的主场」，必须人工介入。

#### ② 静默累积漂移

每换一次机器录新基线，`__environment.json` 里就多一个环境值。若长期在不同机器上补录，会形成「一半 27.2.1、一半 26.x」的分裂状态。

**后果**：本地跑时，一半基线被跳过，你看到的绿是「一半真比对 + 一半跳过」的混合结果，而日志里只有一行 `print`。**你会误以为视觉守卫还是完整的。**

**怎么发现**：审计 `__environment.json` 的 value 去重数。当前是 1 种（全 27.2.1），健康；一旦变成 ≥2 种，就需要人工决定「统一重录」还是「接受分裂」。

#### ③ 环境指纹粒度太粗 —— 同 OS 不同 Xcode 无法识别

指纹只有 `macOS <版本> <架构>`，**不含 Xcode 版本**。

**后果**：同一台机器上从 Xcode 27.2 升到 27.3，指纹不变，于是会继续做像素比对，但字体光栅化可能已经变了 → **从「跳过」变成「集体误红」**。这正是当初 26 个测试全红的成因之一，指纹机制只挡 OS 变化，挡不住工具链变化。

**建议**：指纹追加编译期版本，例如 `"macOS 27.2.1 arm64 Xcode 27.2"`。Swift 内可用 `#if swift(>=6.4)` 或运行时读 `ProcessInfo` 之外的 toolchain 信息；最简做法是在录制时把 `swift --version` 输出的一行也存进 `__environment.json`。

#### ④ `__environment.json` 缺失时静默降级

`loadEnvMap()`（L253-258）在文件读不到或解析失败时 `return [:]`。

**后果**：`if let recorded` 拿到 `nil`，条件不成立，**不做跳过、直接比像素**。于是所有基线在异环境全部误红。

好在 `SnapshotEnvironmentTests.testEveryBaselineHasEnvironmentFingerprint`（AppKitTests.swift:575-603）会拦「有 png 没登记」，但没有拦「整个 json 文件都不存在」。属边缘场景，但值得加一条「json 文件必须存在」。

#### ⑤ 基线与代码不同步

`UPDATE_SNAPSHOTS=1` 在任何环境都能重录并覆写基线，没有保护。

**后果**：有人在 CI 环境（或一台配色/字体不同的机器）跑一次 `UPDATE_SNAPSHOTS=1` 并提交，就把 77 张基线全换成新环境的了 —— 直接触发场景 ①。同时旧基线的真实视觉契约永久丢失（git 里还能找回，但没人会去找）。

**建议**：`UPDATE_SNAPSHOTS=1` 时打印强警告并要求 `SNAPSHOT_REVIEW_TOKEN` 环境变量，或至少在 CI 里显式禁止该变量（`ci.yml` 加一条 `grep -q UPDATE_SNAPSHOTS` 检查）。

### 1.4 小结

| 问题 | 现状 | 严重度 |
|---|---|---|
| 全部跳过无人知 | 只有 print，零断言 | **高** |
| 指纹不含 Xcode | 只区分 OS + 架构 | 中 |
| json 缺失静默降级 | `return [:]` | 低 |
| 重录无保护 | `UPDATE_SNAPSHOTS=1` 直接覆写 | 中 |

---

## 2. 验收任务卡的写法约束

### 2.1 工具只认 `run` 字段，判定只看退出码

实现在 `.team/lib.mjs:1097` 与 `.team/b.mjs:654`：

```js
// b.mjs:654 —— 直接取 a.run，不做任何校验
const r = runAcceptanceOne(a.run)
const good = r.ok === true      // 判定只看 ok，不看 stdout
```

`runAcceptanceOne`（lib.mjs:1097-1107）把 `cmd` 原样交给 `execSync`：

```js
const out = execSync(cmd, { encoding: 'utf8', stdio: ['ignore','pipe','ignore'], timeout: 120000 })
```

**如果任务卡漏了 `run` 字段**：`execSync(undefined)` 实测抛 `TypeError: The "command" argument must be of type string. Received undefined`。被 catch 后返回：

```json
{"ok":false,"code":null,"actual":"","threw":true}
```

**后果**：`ok=false` → 该项**恒定失败**，且 `exit` 列显示 `n/a`（因为 `err.status` 是 undefined）。任务卡永远绿不了，而报错信息里看不到「你只是忘了写 run」。

真实发生过：`kind:"cmd"` 之外还传过别的形态，工具不认，静默变成恒定失败。

**写作铁律**：

| 必须 | 禁止 |
|---|---|
| 字段名就叫 `run`，值是**完整可执行**的一行 shell | 漏写 `run` |
| 判定靠**退出码**（`test` / `grep -q` / `[ ] && echo`） | 靠 stdout 输出"看起来对" |
| 路径写**真实存在**的 | 引用还没创建的文件 |
| 期望值写成 `expect` 说明文字（工具只回显不判定） | 以为 `expect` 参与判定 |

注意 `expect` 在当前实现里**只是说明文字**（b.mjs:660 明确注释 `note only — the verdict is the exit code`），不要指望它做校验。

### 2.2 三个坏验收样例与改法

#### 坏样例 1：`| tail` 吞掉退出码

```yaml
run: cd mobile_app && ./scripts/pre-push-gate.sh | tail -5
```

实测：`false | tail -1` 的退出码是 **0**。管线只返回最后一个命令的退出码，`tail` 成功了，于是门禁失败也被判为通过。

**改法**——用 `grep -q` 抓关键成功标记（本身退出码真实）：

```yaml
run: cd mobile_app && ./scripts/pre-push-gate.sh 2>&1 | grep -q '本地 CI 全部通过'
```

或者保留完整输出、用 `PIPESTATUS`：

```yaml
run: |
  cd mobile_app
  set -o pipefail
  ./scripts/pre-push-gate.sh 2>&1 | tail -5
```

#### 坏样例 2：恒真模式

```yaml
run: echo "验收通过"        # 退出码 0，永远绿
run: ls docs/ || true       # 不存在也绿
```

实测 `echo ok; echo $?` → 0；`grep -q "不存在的词" /etc/hosts || true` → 0。`|| true` 是**取消验收**的写法，不是在验收。

**改法**——让命令有真实的失败路径：

```yaml
run: test -f docs/CI-OWNERSHIP.md && echo ok
run: grep -qi '环境指纹' docs/CI-OWNERSHIP.md
```

#### 坏样例 3：引用不存在的路径 / 用 `wc -l` 没做数值校验

```yaml
run: wc -l docs/NOT-YET-WRITTEN.md     # 文件不存在，但 wc 可能仍退出 0 并报错到 stderr
run: test $(wc -l < docs/X.md) -ge 60  # 若文件不存在，$( ) 为空 → test 报错，反而"失败"
```

**改法**——先确认存在，再判数值，且把空值兜住：

```yaml
run: test -f docs/CI-OWNERSHIP.md && test $(wc -l < docs/CI-OWNERSHIP.md) -ge 60
```

### 2.3 自检清单（写任务卡时逐条过）

- [ ] 每条都有 `run` 字段，值是字符串
- [ ] 没有 `| tail` / `| head` 在末尾（除非配了 `pipefail`）
- [ ] 没有 `|| true` / `echo ok` 这类恒真写法
- [ ] 引用的文件/目录在**提交时**真实存在
- [ ] 数值比较前先确认被测对象存在
- [ ] `expect` 只当说明写，不当判定用

---

## 3. 现有门禁的弱规则清单

`mobile_app/scripts/gate.sh` 共 **337 行、19 条规则**（编号存在断层：无 G-19，且 G-20 物理位置在 G-17/G-18 之前）。

下面每条都做过**对照实验**，证明能被绕过。

### 3.1 G-17：功能性代码必须有 Unit Test —— 按总数判断（弱）

**位置**：`gate.sh:264-272`

```bash
LOGICFILES=$(find Sources/OnwayDomain -name "*.swift" | wc -l)
DOMAINTESTS=$(find Tests/OnwayDomainTests -name "*.swift" | wc -l)
if [ "$LOGICFILES" -gt 0 ] && [ "$DOMAINTESTS" -eq 0 ]; then fail ...
```

**为什么弱**：判据是 `DOMAINTESTS -eq 0`。只要有 **1 个**测试文件，无论 7 个源文件里 6 个没测，都放行。

**实测**：造 7 个源文件 + 1 个测试文件 → `LOGICFILES=7 DOMAINTESTS=1` → **pass（放行）**。

**改法**：逐文件核对，与 G-16 的逐组件思路一致 —— 对每个 `Sources/OnwayDomain/*.swift`，要求 `Tests/OnwayDomainTests/` 下存在同名测试文件，或该文件里实际出现至少一个 `func test`。

### 3.2 G-18：必须有 Integration Test —— 数文件名（弱）

**位置**：`gate.sh:278-290`

```bash
INTFILES=$(find "$INTDIR" -name "IT*.swift" | wc -l)
if [ "$INTFILES" -eq 0 ]; then fail ...
```

**为什么弱**：只看文件名是否匹配 `IT*.swift`，不看文件里有没有测试。

**实测**：`IT01_FakeTests.swift` 内容只有一行注释 → `INTFILES=1` → **pass（放行）**。

**改法**：要求文件内至少有一个 `func test`，且总数与 `ci.yml` 里的「集成测试 ≥3」对齐 —— 现在本地是 `>0`、云端是 `≥3`，两个数字不一致。

### 3.3 G-16：UI 必须有 Snapshot Test —— 抓取模式漏 View（弱）

**位置**：`gate.sh:186-196`

```bash
grep -rhoE "public struct [A-Za-z0-9]+: View \{" ...
grep -rhoE "public struct [A-Za-z0-9]+<[^>]*>: View[ {]" ... | grep -v "ViewModifier"
```

**为什么弱**：两个正则都要求 `public struct` + 冒号紧跟 `View` + 同一行。以下三类 View **完全抓不到**，因而永远不要求基线：

1. `internal struct Foo: View {`（非 public）
2. 声明换行：`public struct Foo:\n    View {`
3. `final class Foo: View`（少见但合法）

**实测**：造 `InternalView`（internal）、`SplitView`（换行声明）、`PublicOK`（public 单行），抓取结果**只有 `PublicOK`**。

**改法**：放宽为「任意访问级别 + 允许换行」的粗抓，宁可多抓几个再进 EXEMPT 清单：

```bash
grep -rhoE "(public |internal |private |fileprivate )?(final )?struct [A-Za-z0-9]+[^{]*: *View\b" \
  Sources/OnwayUIKit Sources/OnwayUI | sed -E 's/.*struct ([A-Za-z0-9]+).*/\1/' | sort -u
```

配合「扫不出就报警」：若 `VIEWCOUNT` 为 0 但目录存在，应 fail 而不是静默通过。

**另**：G-16 只要求「每个 View ≥2 张基线」，但没校验这 2 张**内容不同**。实测 `AppButton` 有 6 张。用 `default` + `default_dark` 两张同色图凑数在技术上可行（虽然会被 1.3 的空白判定挡一部分）。

### 3.4 G-09：禁空断言 —— 只认一个字符串（弱）

**位置**：`gate.sh:320-328`

```bash
EMPTY_ASSERTS=$(grep -rn --include="*.swift" 'XCTAssertTrue(true' Tests/ ...)
```

**为什么弱**：精确匹配字面量 `XCTAssertTrue(true`。以下**全部天然恒真、却一个都不拦**：

- `XCTAssertTrue(1 == 1)`
- `XCTAssertEqual(1, 1)`
- `XCTAssertEqual(x, x)`
- `XCTAssertNoThrow(try f())`（不崩就算过，等于没验结果）
- `XCTAssertNotNil(thing)`（只验非空）

**实测**：三份测试分别写上述写法 → 命中 `[]` → **pass（放行）**。

**改法**：增加「恒真模式」正则集合：

```bash
grep -rnE 'XCTAssertTrue\(\s*true|XCTAssertTrue\(\s*1\s*==\s*1|XCTAssert(Equal|True)\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*,?\s*\1' Tests/
```

注意 `XCTAssertNoThrow` 不能一刀切禁（有些测「不该崩」是合理的），应改为「若一个测试文件里**只有** NoThrow 而无任何值断言，则报警」。

### 3.5 G-08：每个源文件必须有测试 —— 注释即可过（弱）

**位置**：`gate.sh:293-311`

```bash
if ! ls Tests/OnwayDomainTests/ | grep -qi "$base"; then
  if ! grep -rq "$base" Tests/ 2>/dev/null; then fail ...
```

**为什么弱**：退化检查是「`Tests/` 下任何位置出现过这个类型名」。**注释里写一句也算**。

**实测**：`Sources/OnwayDomain/PaymentRouter.swift` + `Tests/ZzUnrelated.swift` 内容仅 `// TODO: 以后给 PaymentRouter 补测试` → **pass（放行）**。

**改法**：退化检查改为「该名字必须出现在 `func test` 附近」，或直接要求同名测试文件存在：

```bash
[ -f "Tests/OnwayDomainTests/${base}Tests.swift" ] || fail ...
```

### 3.6 G-01：注释过滤用 `\s` 在 ERE 下无效（误报源）

**位置**：`gate.sh:33`

```bash
grep -rn --include="*.swift" -E '\bas!|\btry!|unsafeBitCast|\bas Any\b' "$SOURCES_DIR" | grep -v '^\s*//'
```

**为什么弱（方向相反：不是漏报而是误报）**：`grep -E`（POSIX ERE）**不识别 `\s`**，它被当作字面量 `s`。所以 `^\s*//` 实际是「行首零个或多个 s，然后 //」，永远匹配不到缩进注释。

**实测**：一行 `    // 历史遗留：曾经用过 as! ...` 加一行真实 `as!` → 违规输出**包含那行注释**，过滤计数为 0。

**后果**：正确写法被误报 → 人开始不信任门禁 → 或用 `--no-verify` 跳过。这比漏报更伤。

**改法**：用 POSIX 字符类 `[[:space:]]`：

```bash
grep -v '^[[:space:]]*//'
```

### 3.7 编号与顺序混乱（非功能性，但影响可维护）

- **G-19 不存在**，全项目零引用，属历史断层
- G-20 物理位置在 G-17/G-18 之前（`gate.sh:228` vs `262`/`275`）
- `pre-push-gate.sh` 用动态计数（本轮之前是写死「9 条」），现在正确显示 19 条 —— 但**文档 `DEVELOPMENT-WORKFLOW.md` 仍写「9 条规则」**，已过期

**改法**：要么补齐 G-19，要么重排编号并全局搜索同步；文档中的「9 条」改为动态或直接写 19。

### 3.8 汇总表

| 规则 | 弱在哪 | 实测能否绕过 | 改法一句话 |
|---|---|---|---|
| G-17 | 只判「测试文件数 = 0」 | ✅ 7 源/1 测试放行 | 逐文件核对同名测试 |
| G-18 | 只数 `IT*.swift` 文件名 | ✅ 空文件放行 | 要求文件内含 `func test`，且与云端阈值统一 |
| G-16 | 正则需要 `public` + 单行 + 冒号紧跟 | ✅ internal/换行 View 漏抓 | 放宽抓取，抓不到就 fail |
| G-09 | 只精确匹配 `XCTAssertTrue(true` | ✅ 4 种恒真变体放行 | 加恒真模式正则集合 |
| G-08 | 退化检查允许「注释提及」 | ✅ TODO 注释放行 | 要求同名测试文件 |
| G-01 | `\s` 在 ERE 无效 | ⚠ 误报（非漏报） | 改 `[[:space:]]` |
| G-16 次 | 只数张数不比对内容 | ✅ 同色两张凑数 | 校验两张图差异率 > 阈值 |

**共查出 7 处，其中 5 处可绕过、1 处误报、1 处编号混乱。**

---

## 4. CI 与本地 hook 的职责分工

### 4.1 云端 CI 跑什么（`.github/workflows/ci.yml`，182 行，4 个 job）

| Job | Runner | 守什么 | 计费 |
|---|---|---|---|
| `docs` | ubuntu | 必需文档存在、模块文档 ≥12 份、截图路径可解析 | 1x |
| `gate` | ubuntu | **只有 4 条**：类型绕过、废弃状态词、Domain 不依赖 UI、硬编码颜色 | 1x |
| `test` | `macos-latest` | 编译、跑测试、数量断言、集成测试 ≥3、零失败断言 | 10x |
| `ci` | ubuntu | 汇总上游三个 job 的结果 | 1x |

**触发条件**：仅 `pull_request` + `workflow_dispatch`，不在每次 push 跑（省钱）。

**审批裁决不在 CI 里**：审批裁决在仓库外的 wf 工具（`/Users/Chochak/Documents/wf`），CI 只跑 app 的四个 job（文档完整性 / 代码门禁 / 编译与测试 / CI 汇总）。原先随 app 仓库维护的 `pr-approval.yml` 与 `mobile_app/scripts/check-approval.py`（含自测脚本）已退役删除——它们是团队工具、不是 app 代码，且已被 wf 的 `gate.mjs`（九条规则 + 29 条测试）取代。

裁决于 2026-12-09 由 Owner 生效（`wf merge` 为唯一裁决方，本文件所述旧检查器为 CI 可见层）；`REMOVAL-PLAN` 的执行状态以该文件头部为准，本引用只指向**裁决内容**，不指向**执行进度**。

上述三个文件的最后一次完整版本在删除提交 `45d9a45` 的父提交 `f79a482` 里，需要时按路径取回：

```bash
# 恢复三个被删文件（在仓库根执行）
git show f79a482:.github/workflows/pr-approval.yml > .github/workflows/pr-approval.yml
git show f79a482:mobile_app/scripts/check-approval.py > mobile_app/scripts/check-approval.py
git show f79a482:mobile_app/scripts/check-approval-selftest.sh > mobile_app/scripts/check-approval-selftest.sh
```

**什么时候需要恢复**：仅当新的 CI 可见层（T97）出故障、且需要一个旧检查器临时兜底时。恢复后要明确这是一次临时回退，并在故障消除后重新移除——不要让它悄悄变回常驻机制。


### 4.2 本地 hook 跑什么（`mobile_app/scripts/pre-push-gate.sh`）

实测 **7.06 秒**，260 个测试全绿。

| 步骤 | 内容 | 耗时量级 |
|---|---|---|
| 1/4 | `gate.sh` **19 条规则** | 0.21 秒（实测） |
| 2/4 | `swift build --disable-sandbox` | 秒级 |
| 3/4 | `swift test` 260 个 | 秒级 |
| 4/4 | 数量断言 ≥100（带 `head -1` + 非数字归零兜底） | ~0 |
| 附加 | `ci-parity-check.sh` 云端规则重放（**不阻断**） | 秒级 |

### 4.3 两边不一致的地方（这是最容易漏的）

| 项 | 本地 | 云端 | 风险 |
|---|---|---|---|
| 门禁规则数 | **19 条** | **4 条**（手抄重复实现，不调用 `gate.sh`） | 云端只守住 4/19 |
| 测试数量断言 | 正确（`head -1` + 非数字归零） | `COUNT=$(grep -c ... \|\| echo 0)` → 0 匹配时变量变 `"0\n0"`，整数比较报错但不 fail | **0 tests 假通过** |
| 测试退出码 | 直接判 `swift test` 退出码 | `swift test ... \| tee file` 无 `pipefail` | **测试挂了 CI 绿** |
| 集成测试阈值 | 无（G-18 只管 >0） | `IT -lt 3` 失败（同样有 `\|\| echo 0` 缺陷） | 阈值不一致 |
| 环境 | macOS 27.2.1 arm64 | macOS 26 Arm64 / Xcode 26.6 | 快照全部跳过 |
| 文档检查 | 无 | 3 项 | 云端独有 |
| 沙箱 | 必须 `--disable-sandbox` | 可用可不用 | 带上了不坏 |

**关于 `gate` job 的 4 条规则**：它是**手抄**的副本，不是调用 `gate.sh`。实测 `grep -n "gate.sh\|scripts/" ci.yml` 返回空 —— 云端**从未运行过那 19 条规则**。这是「两份真相对跑」的经典结构：谁改本地都不会同步云端。

**另**：云端 gate 规则 4 扫 `Sources/OnwayUI` **+ `Sources/OnwayUIKit`**，而本地 G-13 只扫 `Sources/OnwayUI`。`OnwayUIKit` 是 token 定义处，`AppColor` 必须构造具体颜色，云端这条会**恒定误报**。

### 4.4 出红了谁看、看哪里

| 场景 | 谁看 | 看哪里 | 判据 |
|---|---|---|---|
| PR 页面 CI 红 | **我（CI 基建）先判性质** | Actions 日志 + `swift --version` | 本地也红 → 代码问题，转开发；本地绿 → 基建问题，我修 |
| 本地 push 被 hook 拦 | 提交者自己 | 终端输出 + `/tmp/gate-out.txt` | 门禁规则命中的直接修 |
| 快照像素差异红 | **我** | `/tmp/test-out.txt` + `__diff__*.png` | 同环境差异 → 真回归；异环境 → 应已跳过，若没跳说明指纹缺失 |
| 快照「全部跳过」 | **我**（目前只能靠人看 print） | 测试日志里找「是在别的环境录制的」 | 见 §1.3 场景 ① |
| 门禁误报 | 我 | `gate.sh` 对应规则行号 | 见 §3.6 的 `\s` 问题 |

### 4.5 一句话分工

- **本地 hook 是主力**：快（7 秒）、严（19 条 + 260 测试）、能真正阻止 push
- **云端 CI 是记录与兜底**：慢、松、但**在别人的机器上**验证一遍，且留痕
- **云端不该比本地严，但绝不能比本地松** —— 现状是反过来：云端 4 条比本地 19 条松得多，而它那 4 条里还有 1 条误报、2 处假通过

---

## 5. 下周最该先修的一条

**`ci.yml` 的数量断言与 `tee` 退出码（合并为一组，共 4 行改动）。**

理由，按重要性排序：

1. **它让 CI 的结论不可信**。一个会说谎的门禁比没有门禁更糟——「CI 绿了」目前不代表测试跑过且通过。其他 6 处弱规则是「少守了一点」，这一处是「守的东西在骗人」。
2. **它恰好放过的正是最危险的场景**：`swift test` 崩溃 / 0 tests / 全部失败，全都是「测试没真正跑」，而这正是数量断言存在的唯一目的。它失效等于这条防线不存在。
3. **改动量极小、风险极低**：4 行 shell，不碰任何业务代码、不碰测试。

具体改法（下一轮任务卡执行）：

```yaml
# ci.yml:113-118 跑测试：加 pipefail
- name: 跑测试
  run: |
    cd mobile_app
    set -o pipefail
    swift test --disable-sandbox 2>&1 | tee /tmp/test-output.txt

# ci.yml:120-130 数量断言：去掉 || echo 0 的多值缺陷
- name: 断言真的跑了测试
  run: |
    COUNT=$(grep -c "Test Case.*passed" /tmp/test-output.txt | head -1)
    COUNT=${COUNT:-0}
    case "$COUNT" in ''|*[!0-9]*) COUNT=0 ;; esac
    echo "通过测试数: $COUNT"
    if [ "$COUNT" -lt 100 ]; then
      echo "::error::测试数量异常（$COUNT < 100）"
      exit 1
    fi
```

集成测试那一步（L124/L132）同样处理。

**修它的连带收益**：修完后，`pre-push-gate.sh` 附加步的「云端一致性预警」可以从**不阻断**升级为**阻断**，那时本地就能拦住「会让 PR 变红」的提交。

**第二优先**（下一轮一起做）：把 `ci.yml` 的 gate job 从「手抄 4 条」改成直接调用 `./mobile_app/scripts/gate.sh` —— 一份实现、两个入口，从结构上消灭「两边不同步」。

---

## 6. 附：本轮实测数据留档

| 项 | 值 | 命令 |
|---|---|---|
| 本地门禁规则数 | 19 | `grep -cE '^\s*#\s*G-[0-9]+' gate.sh` |
| 本地测试总数 | 260 | `grep -c 'Test Case.*passed' /tmp/test-out.txt` |
| 测试分部 | Core 4 / Data 1 / Domain 99 / Integration 4 / UIKit 149 / UI 3 | 同上，按 target 分组 |
| 本地 CI 耗时 | 7.06 秒 | `time ./scripts/pre-push-gate.sh` |
| 快照基线数 | 77 张 | `ls __Snapshots__/*.png \| wc -l` |
| 基线录制环境 | 全部 `macOS 27.2.1 arm64` | Python 读 `__environment.json` |
| 云端 runner | macOS 26 Arm64 + Xcode 26.6 | GitHub runner-images README |
| 跳过断言 | 0 处 | `grep -cE 'XCTAssert\|XCTFail'` 在 print 函数内 |
