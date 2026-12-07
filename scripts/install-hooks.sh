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
cat > .git/hooks/pre-push <<'HOOK'
#!/bin/bash
echo ""
echo "════════════════════════════════════════"
echo "  本地 CI 门禁（push 前检查）"
echo "════════════════════════════════════════"

if ! ./mobile_app/scripts/pre-push-gate.sh; then
  echo ""
  echo "╔══════════════════════════════════════╗"
  echo "║  ✗ CI 未通过，push 被阻止             ║"
  echo "║                                       ║"
  echo "║  修复后重试。紧急情况可跳过：          ║"
  echo "║    git push --no-verify                ║"
  echo "╚══════════════════════════════════════╝"
  exit 1
fi

echo ""
echo "✓ 本地 CI 通过，继续 push"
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
