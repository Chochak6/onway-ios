# PR #12 评审记录

- **评审人**：自动化测试工程师 2 @ `bot_mxdlu5avenk1h`（同组评审）
- **日期**：2026-12-08
- **结论**：**需要修改**（2 条阻塞 + 3 条建议）

## ① 安全性：站得住

**fork 防护有效。** 用的是 `pull_request` 而不是 `pull_request_target`——后者会在 base 分支上下文运行并携带写权限 token，才是真正的危险入口。因为没用它，所以要防的绕过路径不存在。

但**注释里的防线理由写错了**：真正的第一道防线是 **`pull_request` 事件对 fork PR 自动下发只读 token**，`permissions:` 对 fork PR 不起作用；`head.repo.full_name` 比较是第二道。

**权限最小化正确**：三个都必要，实测仓库默认权限是 `read`，显式写 `pull-requests: write` 覆盖它是**对的**——漏写会 403。

**注入面：无法构造可点击的外部链接。**

```
$ git check-ref-format --branch 'x](https://evil)'   → 非法（冒号被 git ref 规则禁掉）
$ git check-ref-format --branch 'a]b'                → 合法（只破坏表格排版）
```

## ② 健壮性：作者列了 6 条失败模式，漏了 3 条

### 阻塞 1：`skipped` / `neutral` 被静默吞掉

```js
const passed = runs.check_runs.filter(r => r.conclusion === 'success').length;
const failed = runs.check_runs.filter(r => ['failure','timed_out','cancelled'].includes(r.conclusion));
```

`skipped` 和 `neutral` 两边都不落。实测模拟：

```
--- 有 skipped 结论（例如 paths 不匹配而跳过）---
2/4 通过
   ↑ 读者会以为有 2 个失败，实际可能是 2 通过 + 2 跳过
```

### 阻塞 2：分母分子不同源

```js
const total = runs.total_count || 0;              // 全量
const passed = runs.check_runs.filter(...).length; // 只有本页 ≤100 条
```

```
--- >100 个 check ---
100/150 通过
   ↑ 实际 150 全过，却显示像有 50 个失败
```

### 会误导的数据：`changed_files` 为 null 时显示 0

```
| 文件 | 0 个 · +0 / −0 |
   ↑ 读者会以为这个 PR 什么都没改
```

**「0 个文件」比「未标注」更糟**——它是确凿的错误信息。本项目刚立过「禁止用 0 表示失败」的规则（`gate.sh` G-07），这里自己踩了同一条。

### 时序问题：PR #12 自己合并时不会触发

`pull_request` 事件用的是 **base 分支上的 workflow 文件**。PR #12 合并瞬间，base 上还没有 `merge-notify.yml`，所以**它自己的合并不会有通知**。第一次真正生效是之后的第一个 PR。

## ③ 推断处理：判据漏了一个真实存在的情况

字段核实正确：

```
$ gh api .../pulls/11 --jq 'keys | map(select(test("method")))'
[]                    ← 确实没有 merge_method
```

但 **rebase 判据有缺口**。规则是 `merge_commit_sha == head.sha` → rebase，但这个等式**只在 rebase 没有改写任何提交时才成立**。

公开仓库实证：

```
# 真 rebase（没改写）：sha == head
golang/go #54390      → 判 rebase ✓
grpc/grpc #44046      → 判 rebase ✓

# rebase 改写了提交：sha != head → 脚本会误判成 squash
prometheus/prometheus #20680  → 实际是 rebase 重写
```

本仓现状安全（7 个已合并 PR 全部 `parents=1` 且 commit message 带 `(#N)`），但 `allow_rebase_merge: true`，一旦有人用 rebase 且分支滞后就会误标。

**建议**：`parents==1 && sha != head` 时输出「squash / rebase（无法区分）」，而不是二选一说 squash。

## ④ 其它

| 级别 | 问题 |
|---|---|
| 建议下轮 | 注释里 fork 防护理由写错 |
| 无所谓 | 分支名含 `]` 或反引号会破坏末尾链接排版 |
| 无所谓 | 未装 actionlint，静态检查只做到 YAML 解析 |

## approve 条件

1. **CI 统计改成分母分子同源**（用 `check_runs.length` 或 paginate），并把 `skipped`/`neutral` 单独计数写出来
2. **三项字段为 null 时显示「未标注」**，不要显示 `0`

## 评审人自陈不确定

- `issues.createComment` 在 PR 上用 `pull-requests: write` 是否 100% 够——文档说够，**这是本 PR 唯一「合并后才知道」的风险点**
- `changed_files > 3000` 时到底返回 null 还是截断值，没找到真实大 PR 验证
- 本仓没有分支保护（私有免费仓 403），CI 全绿不是强制的——这反而让「CI 结果」这一栏有信息量
- 首次触发验证不了
