# 旧自动化机制移除方案

> 状态：**方案已备，未执行**。
>
> **执行前提（可复验技术判据，不依赖任何一次人的结论）**：
> 1. `wf merge` 在 ≥2 个真实 PR 上真合并成功（含 #16）；
> 2. 新 `wf-approval.yml` 在这些 PR 上绿，且与旧 `pr-approval.yml` 判定逐条一致；
> 3. 合并后的 commit 上 26 条测试全绿；
> 4. Lead 测试终检的阻塞项 1–3（主路径死锁 / 演习最后一环 / T71 claim）全部关闭。
>
> Lead 测试的「放行/拦截」只作为参考意见记录，**不作为闸门**——人的结论不可复验，技术判据可以。

## 〇、两套闸门的归属裁决（Lead，2026-12-09）

| 闸门 | 地位 |
|---|---|
| `wf merge`（gate.mjs 九条） | **合并的唯一裁决方**。我不跑它就不合。 |
| `check-approval.py` + `pr-approval.yml` | **CI 可见层**，只负责在 PR 页显示红/绿，不参与裁决。按本方案阶段 2 退役。 |

两者判定不一致时，以 wf 为准并开 bug 卡查因——不允许「看哪个顺眼用哪个」。
> 新机制：`tools/wf/`（10 命令 + 22 夹具 + 两道门）。
> 原则：先并行、再切换、后删除。任何一步发现新机制漏了什么，立刻停。

---

## 一、被取代的资产清单

| # | 资产 | 行数 | 被什么取代 | 处置 |
|---|---|---|---|---|
| 1 | `mobile_app/scripts/check-approval.py` | 575 | `tools/wf/lib/gate.mjs`（9 规则 + 22 夹具） | **删** |
| 2 | `mobile_app/scripts/check-approval-selftest.sh` | 345 | `tools/wf/tests/`（fixtures + run.mjs） | **删** |
| 3 | `.github/workflows/pr-approval.yml` | 169 | 新 workflow `wf-approval.yml`（调 `wf ci-check`） | **替换后删** |
| 4 | `docs/TEAM-ROLES.md` §3 手写批准协议 | ~60 行 | `wf prompt` 内置提示词 | **改写为指针** |
| 5 | `docs/DEVELOPMENT-WORKFLOW.md` | 全文 | `wf prompt` + 本工具 README | **删** |
| 6 | `docs/SOP.md` | 全文 | 同上 | **删** |
| 7 | 任务卡 T55（搬 team-ops） | — | 本方案第 5/6 项直接删文档，不必先搬 | **关（作废）** |
| 8 | 任务卡 T58（pending-reviews.py） | — | `wf pending` | **关（作废）** |
| 9 | 分支 `fix/post-review-root`（post-review.py） | 595 | `wf review` / `wf approve` | **删分支** |
| 10 | `docs/TEAM-ROSTER.md` 里对旧脚本的引用 | 几行 | 指向 wf | **改** |
| 11 | `docs/CI-OWNERSHIP.md` 里 pr-approval.yml 条目 | 几行 | wf-approval.yml | **改** |

## 二、明确**不**删的

| 资产 | 为什么留 |
|---|---|
| `mobile_app/scripts/gate.sh` + 6 个 lint | App 构建门禁，与 PR 流程无关，wf 还要调它 |
| `.team/` 任务卡体系 | wf 的身份来源就是任务卡 |
| `docs/team/roles.json` | wf 读它判组 |
| `.team/AGENT-BRIEF.md` | 已收口到 `wf prompt`（T75 完成） |
| `docs/reviews/` 评审归档 | 历史记录 |
| 分支 `t50-pr-clean` | PR #13 还在用，合并后再删 |

## 三、执行顺序（四阶段）

### 阶段 0：补齐新机制的 CI 可见性（前置，不做不能删旧的）

新增只读命令：

```
wf ci-check --pr N     # 跑 evaluate()，退出码 0/1，不发评论不合并
```

新增 `.github/workflows/wf-approval.yml`：

```yaml
on:
  pull_request: { types: [opened, synchronize, edited] }
  issue_comment: { types: [created] }
jobs:
  wf-check:
    runs-on: ubuntu-latest
    steps:
      - checkout（fetch-depth: 0）
      - run: node tools/wf/wf.mjs ci-check --pr ${{ github.event.pull_request.number }}
```

**验收**：在 PR #16 和 #13 上，新旧两个 workflow 的判定**必须一致**（都红或都绿），不一致就查。

### 阶段 1：并行观察（至少覆盖 2 个真实 PR 的完整生命周期）

新旧两套同时跑。每个 PR 合并前人工比对两者结论。

**退出条件**：连续 2 个 PR 判定一致，且新机制拦下过至少一次真实违规（或演习中已拦下：#16 的第 8 条）。

### 阶段 2：删代码（1、2、3 号资产）

```
trash mobile_app/scripts/check-approval.py
trash mobile_app/scripts/check-approval-selftest.sh
trash .github/workflows/pr-approval.yml
```

同步改：`docs/CI-OWNERSHIP.md`、`docs/TEAM-ROSTER.md` 的引用。

**验收**：`grep -rn "check-approval\|pr-approval" --include=*.md --include=*.yml .` 只剩历史归档（docs/reviews/、.team/log/）。

### 阶段 3：删文档与分支（4、5、6、9 号）

- `TEAM-ROLES.md` §3 整节替换为：「PR 流程以 `wf prompt` 为准」+ 三条规则性约束
- 删 `DEVELOPMENT-WORKFLOW.md`、`SOP.md`
- 删分支 `fix/post-review-root`
- 关 T55 / T58（若还没关）

**验收**：`wf doctor` 绿；`wf prompt --check` 绿；22 夹具绿；新 workflow 在下一个 PR 上绿。

## 四、回滚方案

每阶段一个 commit，删的东西都在 git 历史里：

```
git revert <阶段2 commit>   # 旧脚本回来
```

旧 workflow 删除后若新 workflow 出问题：revert 阶段 2 即恢复双跑。

## 五、风险

| 风险 | 缓解 |
|---|---|
| 新机制漏了旧机制的某条规则 | 阶段 1 双跑比对；gate.mjs 的 9 条与旧 6 条的对照表写在 T61 卡里 |
| runner 上没有 node 或版本不够 | 阶段 0 先验：ubuntu-latest 自带 node 20+；wf 只用内置模块 |
| 删文档后新人找不到流程 | `wf prompt` 就是入口；AGENT-BRIEF 已指向它 |
| 历史 PR 的批准评论是旧格式（冒号） | gate.mjs 解析器两种格式都认（T78 正在做） |
