#!/bin/bash
# 本地 CI 门禁：push 前必须全过
# 这是 GitHub Actions 的本地等价物，但快得多（5 秒内）且不消耗额度

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# git hook 环境写不了 ~/Library 下的 clang ModuleCache（沙箱限制），
# 显式把模块缓存指到 /tmp 可写目录。
export CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/gp08-clang-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" 2>/dev/null || true

FAIL=0
step() { echo ""; echo "▶ $1"; }
ok()   { echo "  ✓ $1"; }
bad()  { echo "  ✗ $1"; FAIL=1; }

step "1/4 静态门禁（分层与禁用模式）"
if ./scripts/gate.sh > /tmp/gate-out.txt 2>&1; then
  ok "9 条规则全过"
else
  bad "门禁失败，详见 /tmp/gate-out.txt"
  tail -5 /tmp/gate-out.txt
fi

step "2/4 编译"
if swift build --disable-sandbox --scratch-path /tmp/gp08pm --cache-path /tmp/gp08pm/cache --manifest-cache none > /tmp/build-out.txt 2>&1; then
  ok "Build complete"
else
  bad "编译失败"
  grep "error:" /tmp/build-out.txt | head -5
fi

step "3/4 测试"
if swift test --disable-sandbox --scratch-path /tmp/gp08pm --cache-path /tmp/gp08pm/cache --manifest-cache none > /tmp/test-out.txt 2>&1; then
  COUNT=$(grep -c "Test Case.*passed" /tmp/test-out.txt 2>/dev/null | head -1)
COUNT=${COUNT:-0}
  ok "${COUNT} 个测试通过"
else
  bad "测试失败"
  grep -E "error:|failed" /tmp/test-out.txt | head -5
fi

step "4/4 测试数量断言（防 0 tests 假通过）"
COUNT=$(grep -c "Test Case.*passed" /tmp/test-out.txt 2>/dev/null | head -1)
COUNT=${COUNT:-0}
if [ "$COUNT" -ge 100 ]; then
  ok "测试数量 ${COUNT} ≥ 100"
else
  bad "测试数量异常偏低（${COUNT}），可能没真正跑起来"
fi

echo ""
if [ $FAIL -eq 0 ]; then
  echo "═══════════════════════════════════"
  echo "  ✓ 本地 CI 全部通过，允许 push"
  echo "═══════════════════════════════════"
  exit 0
else
  echo "═══════════════════════════════════"
  echo "  ✗ 本地 CI 未通过，禁止 push"
  echo "═══════════════════════════════════"
  exit 1
fi
