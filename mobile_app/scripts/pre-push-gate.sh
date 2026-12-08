#!/bin/bash
# 本地 CI 门禁：push 前必须全过
# 这是 GitHub Actions 的本地等价物，但快得多（5 秒内）且不消耗额度

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# git hook 环境写不了 ~/Library 下的 clang ModuleCache（沙箱限制），
# 显式把模块缓存指到 /tmp 可写目录。
export CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/onway-clang-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" 2>/dev/null || true

FAIL=0
step() { echo ""; echo "▶ $1"; }
ok()   { echo "  ✓ $1"; }
bad()  { echo "  ✗ $1"; FAIL=1; }

step "1/4 静态门禁（分层与禁用模式）"
# 规则条数从 gate.sh 动态数，不写死。
# 为什么：这里原本硬编码「9 条规则全过」，而 gate.sh 实际已有 18 条
# （G-01~G-15 加 W28 新增的 G-16/17/18）。写死的数字会随规则增加持续说谎，
# 且没人会记得同步——这正是「基建静默漂移」的典型样本。
GATE_RULES=$(grep -oE '^[[:space:]]*#[[:space:]]*G-[0-9]+' ./scripts/gate.sh 2>/dev/null | grep -oE 'G-[0-9]+' | sort -u | wc -l | tr -d ' ')
GATE_RULES=${GATE_RULES:-0}
if ./scripts/gate.sh > /tmp/gate-out.txt 2>&1; then
  ok "${GATE_RULES} 条规则全过"
else
  bad "门禁失败，详见 /tmp/gate-out.txt"
  tail -5 /tmp/gate-out.txt
fi

step "2/4 编译"
if swift build --disable-sandbox --scratch-path /tmp/onwaypm --cache-path /tmp/onwaypm/cache --manifest-cache none > /tmp/build-out.txt 2>&1; then
  ok "Build complete"
else
  bad "编译失败"
  grep "error:" /tmp/build-out.txt | head -5
fi

step "3/4 测试"
if swift test --disable-sandbox --scratch-path /tmp/onwaypm --cache-path /tmp/onwaypm/cache --manifest-cache none > /tmp/test-out.txt 2>&1; then
  COUNT=$(grep -c "Test Case.*passed" /tmp/test-out.txt 2>/dev/null | head -1)
COUNT=${COUNT:-0}
  ok "${COUNT} 个测试通过"
else
  bad "测试失败"
  grep -E "error:|failed" /tmp/test-out.txt | head -5
fi

step "4/4 测试数量断言（防 0 tests 假通过）"
# 注意：grep -c 在 0 匹配时会以非 0 退出，若写成 `|| echo 0` 会让变量变成
# 多行 "0\n0"，随后 `[ "$COUNT" -ge 100 ]` 报 "integer expression expected"
# 并且**不进入 bad 分支** —— 0 tests 反而判通过。这里用 head -1 + 兜底保住单值。
COUNT=$(grep -c "Test Case.*passed" /tmp/test-out.txt 2>/dev/null | head -1)
COUNT=${COUNT:-0}
case "$COUNT" in
  ''|*[!0-9]*) COUNT=0 ;;   # 非数字（含多行）一律归零，宁可误报不可漏报
esac
if [ "$COUNT" -ge 100 ]; then
  ok "测试数量 ${COUNT} ≥ 100"
else
  bad "测试数量异常偏低（${COUNT}），可能没真正跑起来"
fi

# ─────────────────────────────────────────────────────────
# 附加步（非阻断）：云端一致性预警
#
# 为什么放在这里而不阻断：ci.yml 目前有 3 处云端会硬失败的缺陷，
# 但 ci.yml 不在本脚本的 allowed_files 内（已提 req 待批）。
# 阻断会让所有人的 push 全部卡死，代价大于收益。
# 所以这里只做「提前告诉你 PR 会红」，不拦 push。
# ci.yml 修好后，把下面这行的 FAIL=0 兜底删掉即可升级为阻断。
# ─────────────────────────────────────────────────────────
step "附加：云端一致性预警（不阻断）"
if ./scripts/ci-parity-check.sh > /tmp/parity-out.txt 2>&1; then
  if grep -q '⚠' /tmp/parity-out.txt; then
    echo "  ⚠ 两边检查项有差异（不会拦 push，但 PR 时云端可能报不同结果）"
    grep -E '⚠|✗' /tmp/parity-out.txt | head -3
  else
    ok "云端与本地一致"
  fi
else
  echo "  ⚠ 云端有硬失败风险，PR 会红（详见 /tmp/parity-out.txt）"
  grep -E '✗' /tmp/parity-out.txt | head -3
  echo "  处理建议见 docs/AUTOMATION-STATUS.md"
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
