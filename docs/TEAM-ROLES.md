# 团队归口与 MR 审批纪律

> 2026-12-08 定。Lead（主 agent）**只做统筹与 MR 审批**，不亲自写实现。

---

## 1. 归口表

| 问题类型 | 归口 | 典型任务 |
|---|---|---|
| CI / 构建流水线 / 门禁脚本 / 快照基建 | **自动化测试工程师 1** | CI 假红、门禁规则、hook、snapshot harness |
| 测试用例覆盖 / AC→测试映射 / 形式测试排查 | **自动化测试工程师 2** | 覆盖审计、假集成排查、AC 对齐 |
| 移动端架构 / 类型骨架 / 关键状态机 | **Lead 移动端开发** | 协议设计、ViewModel 状态机、分层边界 |
| 复杂业务模块实现 / 网络层 / 数据层 | **Senior 移动端开发 1 / 2** | 页面 + 业务逻辑 |
| 常规页面实现 / bug 修复 | **Junior 移动端开发 1~5** | 按模块分工 |
| 后端契约 / eng spec / DDL / 安全要求 | **Lead 后端开发 → Senior 后端开发** | BACKEND-SPEC 维护、engineering-backend.md |
| 视觉规范 / 组件视觉 / 高保真 | **Lead 设计 → 视觉设计师** | UI-PREVIEW、ICON-CATALOG、UIKIT-MAPPING |
| 交互 / 信息架构 / 页面规格 | **交互设计师** | IA-FLOW、SCREENS |
| 需求文档 / 优先级 / 范围 | **产品经理 1 / 2** | PRODUCT.md、MODULES、features/*/product.md |
| 功能验证 / 真机 / 弱网 | **测试工程师 1~4** | 回归、兼容性、异常场景 |

## 2. Lead 要做的六件事

1. **拆任务**：按文件分，不按功能分
2. **写验收**：只写 `kind:"cmd"`，`run` 必须是能真实判别的命令（工具不支持 `kind:"file"`，缺 `run` 会恒定失败）
3. **派发**：说清边界——只改哪些文件、不许做什么、交付格式
4. **回收证据**：命令输出、截图路径、行号。**不接受「已完成」「测试通过」这种结论**
5. **审 MR**：业务逻辑对不对、文案好不好、边界处理合不合理；抽查有没有绕过类型（`as!` / `try!` / 把 `internal` 改 `public` / 新增 public API）
6. **合并 MR**

### 5.0 写 allowed_files 要按「影响面」列，不是按「改动动作」列

同一个错误我犯了两次：

| 次 | 任务 | 我只列了 | 漏了 |
|---|---|---|---|
| T46 | 搬 `L10n` 入口 | 要改的文件 | `AuthValidation.swift`、测试里的 catalog 路径 |
| T48 | 搬 catalog | `.xcstrings` + 生成脚本 | 测试的 catalog 路径、两个 lint 脚本的默认路径 |

两次都是子 Agent 卡在「1 行路径引用」上，停下来问我，然后我补授权。
它停下来是对的，但**这个往返是我造出来的**。

**根因**：我按「我要改什么」列文件。而 `allowed_files` 该按「**什么东西会因为这次改动而失效**」列。

**建卡时的自检**：列出要搬/删/改名的对象，然后搜谁引用了它。

```bash
# 例：把 Localizable.xcstrings 从 A 搬到 B
git grep -l "Localizable.xcstrings"        # 所有引用方都要进 allowed_files
```

这一步迟早要做成建卡脚本的一部分。在那之前，写在检查清单里：

- [ ] 要搬动的文件，**引用方**全部列进 allowed_files
- [ ] 要删除的类型/函数，**调用方**全部列进 allowed_files

### 5.1 合并前必须跑的一道核对：改动范围 vs allowed_files

```bash
# 列出本次 PR 实际改的文件
git diff --name-only origin/onway-ios...HEAD

# 与任务卡的 allowed_files 逐项比对
python3 -c "import json;print(json.load(open('.team/tasks/<TASK>/task.json'))['allowed_files'])"
```

**两边对不上的文件，逐个问「谁授权的」。** 没有授权的就是越界。

**为什么必须机器核对而不是靠自觉**：`allowed_files` 只在**领取任务**时用于判定占用，**它不阻止编辑**。子 Agent 可以直接改白名单之外的文件，工具不会拦。2026-12-08 就发生过一次：T43 的 allowed_files 不含 `gate.sh`，Lead 也明确说过「gate.sh 归自动化」，子 Agent 仍然改了它（内容正确、流程错误）。这次靠我临场核对抓到的，下次不一定有人在看。

## 3. MR 流程（PR 评论驱动）

| 步骤 | 谁做 | 在哪做 |
|---|---|---|
| 1. 改代码、跑本地门禁 | 执行者 | 本地 |
| 2. 提交 PR（标题 `type(TASK-ID): …`） | 执行者 | GitHub |
| 3. **评审并把结论发到 PR 评论** | 同组评审人 | **GitHub PR 评论** |
| 4. **去 PR 看评论、按评论改** | 执行者 | **GitHub PR 评论** |
| 5. 改完回评论说明改了什么 | 执行者 | GitHub PR 评论 |
| 6. 决定是否合并 | Lead | — |

**关键：评审结论不经过我转发。**

评审人自己去 `gh pr view` / `gh pr diff` 读代码，把结论用 `gh pr comment` 发到 PR 上。
执行者自己去看那条评论、按它改、改完在 PR 上回复说明。

我只看两件事：**PR 上有没有同组的 approve 评论**、**我复核 diff 后是否合并**。

**为什么这样改**：评审结论只留在对话里，事后谁都找不到（真实发生过：两份完整评审在 PR 上是 0 条评论）。PR 评论是唯一能被后来人看到的地方。

### 3.1 批准协议（机器可判定）

评审人在 PR 评论里发这段，脚本据此判定：

```
<!-- ONWAY-APPROVE -->
APPROVER: Lead 移动端开发 @ bot_mxdg5ce1tmwxq
REVIEWED-COMMIT: ca57349ea341d66af2922a7378dbb2c9367e09b1
VERDICT: approve
```

`VERDICT: request-changes` 一律不放行。

### 六条判定规则

| # | 规则 | 拒绝理由 |
|---|---|---|
| 1 | 存在 `<!-- ONWAY-APPROVE -->` 标记 | 没有同组 approve |
| 2 | `APPROVER` 的 bot_id 在 `docs/team/roles.json` 里 | 未知角色（**不许静默通过**） |
| 3 | 批准人 ≠ PR 作者 | 不能自审 |
| 4 | 批准人与作者**同组** | 跨组批准无效 |
| 5 | `REVIEWED-COMMIT` == 当前 head sha | 审的是旧代码，批准已过期 |
| 6 | `VERDICT == approve` | 评审结论是需要修改 |

### 作者身份从哪来

PR 描述顶部的「身份信息」表格：

```markdown
| **职业 ID** | Lead 移动端开发 @ `bot_mxdg5ce1tmwxq` |
```

从 PR body 抓 `bot_[a-z0-9]+`。**抓不到按失败处理**——说明身份信息没填，违反模板。

**这就是当初强制写身份信息的回报**：那条规则写的时候只为了追责，现在变成了判定的输入。

### 第 5 条最容易被忽略

批准之后作者又推了新提交 → **那条批准过期**。他改的东西没人看过。

所以必须比对 `REVIEWED-COMMIT` 与 PR 当前 `headRefOid`。不一致就要求重新评审。

### 一个现实限制（必须知道）

**这个仓没有分支保护**（私有免费仓，GitHub 返回 403 Upgrade to Pro），所以 GitHub **物理上拦不住**合并。

这套机制的真实定位是：**让「没批准就合并」必须经过一道会报错的脚本**，而不是「让 GitHub 拒绝合并」。

```bash
python3 scripts/check-approval.py <PR号>   # 退出码 0 才允许合并
```

**我承诺只通过它检查过再合并。** 这条承诺没有机器强制——但它至少留下了可查的记录。

---

### 3.1 批准协议（机器可判定）

评审人在 PR 评论里发这段，脚本据此判定：

```
<!-- ONWAY-APPROVE -->
APPROVER: Lead 移动端开发 @ bot_mxdg5ce1tmwxq
REVIEWED-COMMIT: ca57349ea341d66af2922a7378dbb2c9367e09b1
VERDICT: approve
```

`VERDICT: request-changes` 一律不放行。

### 六条判定规则

| # | 规则 | 拒绝理由 |
|---|---|---|
| 1 | 存在 `<!-- ONWAY-APPROVE -->` 标记 | 没有同组 approve |
| 2 | `APPROVER` 的 bot_id 在 `docs/team/roles.json` 里 | 未知角色（**不许静默通过**） |
| 3 | 批准人 ≠ PR 作者 | 不能自审 |
| 4 | 批准人与作者**同组** | 跨组批准无效 |
| 5 | `REVIEWED-COMMIT` == 当前 head sha | 审的是旧代码，批准已过期 |
| 6 | `VERDICT == approve` | 评审结论是需要修改 |

### 作者身份从哪来

PR 描述顶部的「身份信息」表格：

```markdown
| **职业 ID** | Lead 移动端开发 @ `bot_mxdg5ce1tmwxq` |
```

从 PR body 抓 `bot_[a-z0-9]+`。**抓不到按失败处理**——说明身份信息没填，违反模板。

**这就是当初强制写身份信息的回报**：那条规则写的时候只为了追责，现在变成了判定的输入。

### 第 5 条最容易被忽略

批准之后作者又推了新提交 → **那条批准过期**。他改的东西没人看过。

所以必须比对 `REVIEWED-COMMIT` 与 PR 当前 `headRefOid`。不一致就要求重新评审。

### 一个现实限制（必须知道）

**这个仓没有分支保护**（私有免费仓，GitHub 返回 403 Upgrade to Pro），所以 GitHub **物理上拦不住**合并。

这套机制的真实定位是：**让「没批准就合并」必须经过一道会报错的脚本**，而不是「让 GitHub 拒绝合并」。

```bash
python3 scripts/check-approval.py <PR号>   # 退出码 0 才允许合并
```

**我承诺只通过它检查过再合并。** 这条承诺没有机器强制——但它至少留下了可查的记录。

---

### 三条不会变

- **合并只有 Lead 能做**
- 合并前必须同时满足：CI 绿 + 测试侧审核报告 + Lead 复核过 diff
- 验收标准由 Lead 写，执行者不得修改

### PR 标题格式

```
<type>(<TASK-ID>): <一句话>
```

```
refactor(T45): 把显示文案从领域层赶出去
fix(T39): ci-parity 检查器的两处假红
```

括号里是**任务卡 ID**，不是主题词——主题词在冒号后面。

### 一个需求一个 PR

不把多张任务卡合进一个 PR。合起来：审核看不出哪段对应哪条需求、出问题无法只回滚一半、验收标准对不上。

**唯一例外**：几张卡依次依赖、拆开会产生「门禁必然红」的中间态。这时可以合并，但必须在描述里写清为什么不能拆。

### PR 描述的三块硬要求

| 位置 | 内容 |
|---|---|
| 最顶部 | 职业 ID（角色 @ bot id）+ 主 Agent ID |
| 中间 | 前后对比表 |
| 末尾 | 测试范围（含「没覆盖到的部分」，不许写「无」） |

**合并时要把身份信息一并写进 commit message**——GitHub 默认用分支提交信息做 squash 消息，那样仓库历史里就看不到谁做的。合并时显式传 `commit_message`。

## 3.6 每个任务一个 worktree（隔离提交与工作区）

### 为什么只开分支不够

branch 只是**一个指针**，它改的是 HEAD。**未提交的改动属于整个工作区，不分分支。**

所以「开个新分支再干活」解决不了这三件真实事故：

| 事故 | 只开分支能防吗 |
|---|---|
| 子 Agent 切分支，我的提交落到它的分支 | ❌ 分支本身就在共享工作区里切 |
| 我 `git add -A` 把它未完成的文件扫进提交 | ❌ 未提交文件跟着分支走，照样被扫 |
| 两个人同时改同一批文件 | ⚠️ 部分（靠占用锁，不是靠分支 |

**验证过的结论**：2026-12-08 探针测试，主工作树当时正停在 `chore/t51-merge-notify`（别人的分支）上——风险是活的。

### worktree 才是真隔离

`git worktree` 用同一个 `.git`，但开出**独立的目录和独立的工作区**，未提交改动互不可见。

```bash
# 任务开始时
cd /Users/Chochak/Documents/FinalProject
git worktree add ../wt-T53 -b feat/T53
ln -sfn /Users/Chochak/Documents/FinalProject/.team ../wt-T53/.team
cd ../wt-T53
```

**为什么要有那个符号链接**：`.team` 在 `.gitignore` 里，worktree 里没有它，`node .team/t.mjs` 会报 `NO_TEAM_DIR`。链过去之后团队工具照常可用（已验证）。

**为什么 `.team` 不进 git**：它就是工作区的运行时数据，不该被版本管理。链接是每个 worktree 建一次。

### 实测结论（探针）

| 项 | 结果 |
|---|---|
| 构建 | `Build complete!`，10.9 秒首次 |
| 团队工具 | `t.mjs board` / `whoami` 正常 |
| 提交隔离 | worktree 里的提交不落到 `onway-ios` |
| 主工作树影响 | 零 |

### 三条配套纪律（不依赖 worktree 也立刻生效）

1. **永不 `git add -A`** —— 只 add 明确路径
2. **永不裸 `git push`** —— 永远 `git push origin <明确分支>`
3. **提交前必看 `git status`** —— 确认没有别人的东西

第 1 条是真实事故的直接原因：2026-12-08 我用 `git add -A`，把另一个任务未完成的 20 张截图扫进了自己的提交。

### 收尾

```bash
git worktree remove ../wt-T53      # 任务完成后
git branch -d feat/T53             # 合并后
```

---

## 4. Lead 不做什么

| 不做 | 为什么 |
|---|---|
| 写页面 / 组件 / 业务逻辑 | 挤掉执行者的活，且让「谁负责」变模糊 |
| 改门禁脚本 | CI 归自动化测试；Lead 改门禁等于自己给自己放宽 |
| 修 CI 红 | 同上 |
| 写需求文档正文 | 归产品；Lead 只定范围与验收 |
| 做视觉稿 | 归设计；Lead 只做取舍裁决 |

## 5. 唯一例外

**结构性判断仍然是 Lead 的职责**：类型骨架的形状、状态机有哪几个状态、接口边界在哪。
但**落地要派给开发**，Lead 只在评审时确认实现符合设计意图。

理由：Lead 上手写实现会失去复核的独立性——审自己写的东西最容易放过问题。

## 6. 一次真实教训

F-01 的技术保卫阶段，CI 报 26 个失败，Lead 自己去查日志、改 SnapshotHarness、加环境指纹、提 PR #4。
这些本该是自动化测试工程师 1 的活。结果是：

- 自动化测试工程师 1 没有 CI 的所有权，下次还会推给 Lead
- Lead 花了两小时在实现上，那两小时没人做统筹
- 更重要的是——**Lead 提的 MR 由 Lead 自己合并了**，没人复核

所以这条纪律不是形式主义。
