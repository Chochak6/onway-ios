#!/bin/bash
# 安装 git hooks
#
# 为什么需要这个：git hook 不会随 clone 自动同步（安全设计），
# 每个成员 clone 后必须跑一次这个脚本。

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# ─────────────────────────────────────────────────────────────────────
# 定位 hooks 目录：用 git 自己判，不用 [ -d .git ]
# ─────────────────────────────────────────────────────────────────────
#
# 为什么不能写 [ -d .git ]（T104，Lead 裁决）：
#   在 **git worktree** 里 `.git` 是一个**文件**（内容是 `gitdir: <主仓库>/
#   .git/worktrees/<name>`），不是目录。所以 `[ ! -d .git ]` 会把一个合法
#   的 worktree 判成「不是 git 仓库」，脚本直接退出 —— T100 当时只能手工
#   把 hook 装过去，绕开了这个脚本。
#
# 为什么用 --git-path hooks 而不是拼 "$GIT_DIR/hooks"：
#   worktree 的 GIT_DIR 是 `.git/worktrees/<name>`，拼出来是
#   `.git/worktrees/<name>/hooks` —— 那个目录通常不存在，而且 git 也**不**
#   从那里读 hook。worktree 与主工作区共用同一份 hooks，真实位置是主仓库的
#   `.git/hooks`。`--git-path hooks` 会正确处理这个差别，在 worktree 里返回
#   主仓库的 hooks 目录。
#
# 非 git 目录下 `git rev-parse` 会以 128 退出并打印 fatal，正好当作判定条件。
if ! git rev-parse --git-dir >/dev/null 2>&1; then
  echo "✗ 当前目录不在 git 仓库里（git rev-parse --git-dir 失败）"
  exit 1
fi

GIT_DIR="$(git rev-parse --git-dir)"
HOOKS_DIR="$(git rev-parse --git-path hooks)"

# --git-path 可能返回相对路径（普通仓库下是 `.git/hooks`），转成绝对路径，
# 便于打印时一眼看出到底装到哪了。
case "$HOOKS_DIR" in
  /*) ;;
  *) HOOKS_DIR="$ROOT/$HOOKS_DIR" ;;
esac

mkdir -p "$HOOKS_DIR"

# pre-push：push 前跑本地 CI
#
# 为什么 hook 里要 set -o pipefail（R4，评审 T92）：
#   hook 用 `门禁 | tee 日志` 同时留档和显示。但管道的退出码默认只看最后一个
#   命令 —— tee 永远成功，于是门禁返回 1 也会被判定为「放行」，push 静默通过。
#   最小复现：`if ! false | tee /tmp/x; then echo blocked; fi` → 什么都不打印。
#   加 pipefail 后管道整体取最右失败值，门禁红才会真的拦住 push。
#   注意 pipefail 是**安装后的 .git/hooks 副本**里生效的；改了本模板必须重跑
#   ./scripts/install-hooks.sh，否则本机那份不会变。
cat > "$HOOKS_DIR/pre-push" <<'HOOK'
#!/bin/bash
set -o pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1

LOG="/tmp/pre-push-gate.$$.log"

echo ""
echo "════════════════════════════════════════"
echo "  本地 CI 门禁（push 前检查）"
echo "════════════════════════════════════════"
echo "工作目录: $(pwd)"
echo ""

if ! ./mobile_app/scripts/pre-push-gate.sh 2>&1 | tee "$LOG"; then
  echo ""
  echo "╔══════════════════════════════════════╗"
  echo "║  ✗ CI 未通过，push 被阻止             ║"
  echo "║                                       ║"
  echo "║  修复后重试。紧急情况可跳过：          ║"
  echo "║    git push --no-verify                ║"
  echo "╚══════════════════════════════════════╝"
  echo ""
  echo "完整日志: $LOG"
  exit 1
fi

echo ""
echo "✓ 本地 CI 通过，继续 push"
# 通过时也清掉日志，避免 /tmp 无限累积（失败时保留，供排障）。
python3 -c "import os,sys; os.path.exists(sys.argv[1]) and os.unlink(sys.argv[1])" "$LOG" 2>/dev/null || true
exit 0
HOOK

chmod +x "$HOOKS_DIR/pre-push"
echo "✓ pre-push hook 已安装"
echo ""
echo "  安装位置: $HOOKS_DIR/pre-push"
# worktree 与主工作区共用同一份 hooks，说清楚装的是共享的那份，
# 免得人在 worktree 里装完，又在主工作区重装一遍。
if [ -f "$ROOT/.git" ]; then
  echo "  注意: 当前是 git worktree，装的是**与主工作区共用**的那份 hooks"
  echo "        （worktree 的 .git 是文件，git 不从 .git/worktrees/<name>/hooks 读）"
fi
echo ""
echo "现在 push 前会自动跑："
echo "  1) 静态门禁 9 条规则"
echo "  2) 编译"
echo "  3) 全部测试"
echo "  4) 测试数量断言"
echo ""
echo "耗时约 5 秒。紧急跳过用：git push --no-verify"
