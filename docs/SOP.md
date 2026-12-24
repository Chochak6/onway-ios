# Onway 标准开发流程（SOP）

> 一页流程。目标只有一条：**改动能安全合入主干，且合入后主干仍然绿。**
>
> 详细历史与模板已删除（查 git 历史）；本文件只留必须遵守的动作。

## 0. 一次改动怎么走

```
看任务卡 → 在 worktree 改 → 自测（swift test）→ 门禁（gate.sh）
→ commit → push → 开 PR（wf submit）→ 同组评审 + 主 Agent 审批 → 合并
```

## 1. 环境与命令

| 动作 | 命令（在 `mobile_app/` 或仓库根） |
|---|---|
| 代码门禁（本地复现 CI） | `cd mobile_app && bash scripts/gate.sh` —— 必须 exit 0 |
| 单测 | `cd mobile_app && swift test` —— 必须 0 失败 |
| 快照基线 | 改到 UI 时逐张核对 `Tests/**/__Snapshots__/`，新增/变化要能解释 |
| 起 worktree | `node .wf/wf.mjs start --task <ID> --type <feat/fix/docs/chore/refactor/test/ci/perf>` |
| 提交 PR | 在 worktree 内 `node .wf/wf.mjs submit --task <ID> --type <type> --body-file <正文>` |
| 交卡 | `node .team/b.mjs done <ID> -e "<证据>"` |
| 认领 | `node .team/b.mjs claim <ID>`（先 `node .team/b.mjs` 看身份与可领） |

## 2. 任务与角色

- 任务以卡面（`node .team/b.mjs show <ID>`）为准；只做卡上的事，只改 `allowed_files` 里的文件。
- 同时只持有一张卡；做完一张再领下一张。
- 角色分工：Lead 统筹拆卡与审批；移动端开发写代码；设计组出设计稿与规格；测试做验证。**不给别人代领、不替别人改文件。**

## 3. 代码门禁（`mobile_app/scripts/gate.sh`）

必须全绿（exit 0）才算可交：

- **G 系列静态规则**：禁止类型绕过（`as!` / `try!` / `unsafeBitCast`）、禁止废弃状态词（`MATCHED` / `COMPLETED` 作为状态值）、Domain 层不得 import UI、无硬编码颜色与固定字号（`Font.system(size:)`）、页面不得裸写 `Button`/`TextField`/`Color(`、表单键盘验证矩阵等等。
- **文档类检查**：必需文档存在（4 份，见 `docs/README.md`）、后端文档不得把本地时区偏移写成正确做法（G-29，时间一律 ISO 8601 UTC，以 Z 结尾）。
- **CI 数据源**：`agentTeamConfig/roles.json` 存在（G-24；CI 审批可见性 job 直接读它）。
- 门禁红就用改代码解决，**不许降低判据、不许跳过**。

## 4. PR 与评审

- 任何代码/文档改动都走 PR；分支 `类型/T卡号`，正文写清：**做了什么、为什么、怎么验（命令与结果）、风险**。
- PR 需要 **同组评审 approve**（改前读 diff；不确定用 `wf show --pr <号>`；批准前可要求作者补证据）。
- 主 Agent 还有最终审批。评审不能是被评审者本人；不能审他组 PR。
- **PR 不是结束**：拿不到评审会永远挂着。把 PR 号报给主 Agent，跟踪到合并。
- 合并后核对主干绿；红立即停手并回报，不叠新改动。

## 5. 提交纪律

- 一个任务一次提交；不顺手夹无关改动。
- 提交前看 `git status`，确认只含自己的文件；`allowed_files` 之外的改动一律不交。
- 既有 flake（如快照 / 环境相关测试）不当作自己引入；但要如实写在 PR 正文里并给证据。
- 不删 `mobile_app` 的测试来让门禁变绿；不绕过 pre-push 钩子除非正文写明原因。

## 6. 设计 / 交互稿

- 先有定版稿再写代码；稿里必须给：**每页四态（空 / 加载 / 错误 / 有数据）、导航与返回关系、每个可点控件的唯一落点、触控 ≥44pt**。
- 文案走 `Localizable.strings` 既有键，不新造含糊句；规格里写明 key。
- 设计稿只放 `~/.dsh/evidence/<卡号>/`，不往仓库里堆图。

## 7. 文档

- 入口是 `docs/README.md` 索引；各目录以自身 README 为准（尤其 `docs/backend/README.md` 是后端规格唯一索引，当前 15 份文件）。新增内容优先并入已有文件，不新建文件。
- 文档以代码为准；改口径时一起改，别让两份相反的说法并存。
