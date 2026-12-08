#!/bin/bash
# 安装 git hooks
#
# 为什么需要这个：git hook 不会随 clone 自动同步（安全设计），
# 每个成员 clone 后必须跑一次这个脚本。

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ ! -d .git ]; then
  echo "✗ 当前目录不是 git 仓库"
  exit 1
fi

mkdir -p .git/hooks

# pre-push：push 前跑本地 CI
#
# 为什么 hook 里要 set -o pipefail（R4，评审 T92）：
#   hook 用 `门禁 | tee 日志` 同时留档和显示。但管道的退出码默认只看最后一个
#   命令 —— tee 永远成功，于是门禁返回 1 也会被判定为「放行」，push 静默通过。
#   最小复现：`if ! false | tee /tmp/x; then echo blocked; fi` → 什么都不打印。
#   加 pipefail 后管道整体取最右失败值，门禁红才会真的拦住 push。
#   注意 pipefail 是**安装后的 .git/hooks 副本**里生效的；改了本模板必须重跑
#   ./scripts/install-hooks.sh，否则本机那份不会变。
cat > .git/hooks/pre-push <<'HOOK'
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

chmod +x .git/hooks/pre-push
echo "✓ pre-push hook 已安装"
echo ""
echo "现在 push 前会自动跑："
echo "  1) 静态门禁 9 条规则"
echo "  2) 编译"
echo "  3) 全部测试"
echo "  4) 测试数量断言"
echo ""
echo "耗时约 5 秒。紧急跳过用：git push --no-verify"
