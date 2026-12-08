# wf —— 多 Agent 的 PR 流程工具

一个 PR 要盖两个章才能进主干：**同组评审人**一个，**主 Agent**一个。
Agent 只跑 `wf <命令>`，不碰 git / gh。身份从任务卡自动注入。

---

## 装

```bash
# 已经放在 FinalProject/tools/wf/
# 加个别名方便
alias wf="node /Users/Chochak/Documents/FinalProject/tools/wf/wf.mjs"
```

## 换项目

改 `wf.config.json` 里的一行：

```json
{ "project": "../.." }      // 相对 wf.config.json 所在目录，或绝对路径
```

再跑 `wf doctor`，九项全绿就能用。

## 命令

```
wf doctor                体检
wf prompt                子 Agent 提示词
wf prompt --lead         主 Agent 提示词（含全部人员名单）
wf prompt --check        自检：提示词里的命令是否都实现了

wf board                 全部 PR 状态 + 该派谁
wf start --task T60      开工
wf submit --task T60     交 PR
wf peers                 同组名单
wf pending               我该审的
wf show --pr 13          看 diff
wf review --task T61 --pr 13   打回
wf approve --task T61 --pr 13  批准
wf merge --pr 13         合并
wf merged                已合并清单
```

---

## 它防什么

| 点 | 拦什么 | 强度 |
|---|---|---|
| `pre-push` 钩子 | 不许推主干；分支名必须带卡号；必须基于最新主干 | 硬 |
| `gate.sh` | 分层、组件复用、i18n、快照 | 硬 |
| `wf merge` | 缺任一道门、CI 红、有冲突 | 硬（脚本层） |
| CI 检查 | 缺批准时显示红叉 | 可见，拦不住 |
| 提示词禁止 | 不许直接 `gh pr merge` | 软 |

## 已知限制

**这四条写在这里，是为了不让后来的人误以为有保护。「以为有保护」比「知道没有保护」更危险。**

| 做不到 | 原因 |
|---|---|
| 物理阻止 Agent 绕过 `wf` 直接 `gh pr merge` | Bot 有 bash 权限；GitHub 免费私有仓没有分支保护（实测 `GET /branches/<branch>/protection` 返回 403 Upgrade to GitHub Pro） |
| 验证「你真的是某个角色」 | 所有 Bot 同一台机器、同一个 GitHub 账号，`--as` 是声明不是证明 |
| 让 CI 红叉真正阻止合并 | 需要分支保护（Pro 或公开仓库） |
| Bot 主动干活 | Bot 是请求-响应模式，不会自己醒；必须由主 Agent 或定时任务唤醒 |

---

## 前提

- GitHub 仓库 + `gh` 已登录
- `.team/` 任务卡（DSH 团队技能产生）
- 角色表（谁属于哪个组），格式见 `wf.config.json` 的 `rolesFile`

## 角色表格式

```json
{
  "groups": ["产品", "设计", "移动端", "后端", "质量"],
  "roles": {
    "Senior 移动端开发 1": { "bot_id": "bot_xxx", "group": "移动端" }
  },
  "_主Agent": { "name": "lead", "session": "session-xxx" }
}
```

`_主Agent` 必须有 `session` —— 校验主 Agent 批准时靠它。
