#!/bin/bash
# ci-parity-check.sh 的自测（自动化测试工程师 1 维护）
#
# ─────────────────────────────────────────────────────────────────────
# 为什么检查器本身必须有测试
#
# 2026-12-08 的真实事故：ci-parity-check.sh 有两处误报，而它**坏了没人知道**，
# 因为它坏掉的表现是「一直报警」——和「一直在正确工作」在输出上几乎一样：
#
#   ✗ 云端会硬失败：云端数量断言在 0 匹配时会假通过   ← 假红
#   ✗ 云端会硬失败：云端跑测试用 | tee 但没有 pipefail ← 假红
#   ✓ 本地 CI 全部通过，允许 push
#
# 每次 push 都打印这两条，人看两次就开始无视整段输出了。等到真有缺陷那天，
# 它照样被无视 —— 和「假红训练人忽略快照失败」是同一个毛病。
#
# 检查器没有测试时，它有两类失败模式无法区分：
#   · 正确工作（真缺陷 → 报红）
#   · 永远报红（什么都报红，包括注释和正确代码）
#   · 永远不报（判定写错，什么都放过）
# 只有用「已知该报 / 已知不该报」的夹具去跑，才能把这三者分开。
#
# ─────────────────────────────────────────────────────────────────────
# 做法
#
# 用 mktemp 建一个临时目录，用**当前仓库真实的 ci.yml** 作基线，
# 然后复制出若干变体，每个变体只注入一处已知缺陷。
# 跑检查器（--ci-yml 指向夹具），断言退出码符合预期。
#
# 为什么不手写一份假的 ci.yml 当夹具：
#   手写的假文件随真实 ci.yml 一起漂移时不会告警，测试会一直绿但已失去意义。
#   用真实文件做基线，至少「真实文件被改坏」这件事会被第一条用例抓到。
#
# 用法：
#   cd mobile_app && ./scripts/ci-parity-selftest.sh
#   退出码 0 = 全部用例通过；1 = 有用例失败
# ─────────────────────────────────────────────────────────────────────

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$ROOT/.." && pwd)"

CHECK="${CI_PARITY_CHECK_UNDER_TEST:-$SCRIPT_DIR/ci-parity-check.sh}"
REAL_CI="$REPO_ROOT/.github/workflows/ci.yml"

if [ ! -f "$CHECK" ]; then
  echo "✗ 找不到被测试的检查器：$CHECK" >&2
  exit 1
fi
if [ ! -f "$REAL_CI" ]; then
  echo "✗ 找不到真实 workflow：$REAL_CI" >&2
  exit 1
fi

FIXTURES="$(mktemp -d "${TMPDIR:-/tmp}/ciparity-selftest.XXXXXX")" || {
  echo "✗ 无法创建临时目录" >&2; exit 1
}

PASS=0
FAILN=0

# 跑检查器，只关心退出码。
run_check() {
  bash "$CHECK" --ci-yml "$1" >/dev/null 2>&1
  echo $?
}

# 断言：用例名 / 夹具路径 / 期望退出码
# 期望 0 = 不该报（夹具是干净的）；期望 1 = 必须报（夹具含真缺陷）
assert_case() {
  local name="$1" fixture="$2" expect="$3"
  local actual
  actual="$(run_check "$fixture")"

  if [ "$actual" -eq "$expect" ]; then
    echo "PASS: ${name}（退出码 ${actual}，符合期望 ${expect}）"
    PASS=$((PASS + 1))
  else
    echo "FAIL: ${name}（期望退出码 ${expect}，实际 ${actual}）"
    echo "      ── 检查器实际输出 ──"
    bash "$CHECK" --ci-yml "$fixture" 2>&1 | sed 's/^/      /'
    FAILN=$((FAILN + 1))
  fi
}

echo "=== ci-parity-check.sh 自测 ==="
echo "    被测：scripts/ci-parity-check.sh"
echo "    夹具：$FIXTURES"
echo ""

# ─────────────────────────────────────────────────────────
# 用例 1：当前仓库的真实 ci.yml —— 不该报警
#
# 这条守的是「误报」。仓库里那份 ci.yml 已经是正确写法
# （数量断言用 head -1 + ${COUNT:-0}；tee 的块里有 set -o pipefail），
# 检查器在它身上报红就是误报。
#
# 这条用例的历史意义：它就是 2026-12-08 那次误报的回归测试。
# ─────────────────────────────────────────────────────────
assert_case "真实 ci.yml 无缺陷 → 不报警" "$REAL_CI" 0

# ─────────────────────────────────────────────────────────
# 用例 2：只有注释提到 || echo 0 —— 不该报警
#
# 这条是误报一的精确复现：ci.yml 里有一句注释在**解释**为什么不能用
# `|| echo 0`，旧版检查器把它当成了「正在用」。
# 注释不是代码；解释反模式不等于采用反模式。
# ─────────────────────────────────────────────────────────
COMMENT_ONLY="$FIXTURES/comment-only.yml"
cp "$REAL_CI" "$COMMENT_ONLY"
# 追加一句更露骨的注释（真代码一行不动）
python3 - "$COMMENT_ONLY" <<'PY' 2>/dev/null || true
import sys
p = sys.argv[1]
with open(p, 'a', encoding='utf-8') as f:
    f.write('\n# 示例（仅注释，不要照抄）：COUNT=$(grep -c "Test Case.*passed" /tmp/x.txt || echo 0)\n')
PY
assert_case "|| echo 0 只出现在注释里 → 不报警" "$COMMENT_ONLY" 0

# ─────────────────────────────────────────────────────────
# 用例 3：真代码里出现 || echo 0 —— 必须报警
#
# 误报一的反面：把缺陷真的写进 run 块，检查器必须抓到。
# 若这条不报，说明判定已经从「漏报」方向坏掉。
# ─────────────────────────────────────────────────────────
DEFECT_ECHO0="$FIXTURES/defect-echo0.yml"
cp "$REAL_CI" "$DEFECT_ECHO0"
python3 - "$DEFECT_ECHO0" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = 'COUNT=$(grep -c "Test Case.*passed" /tmp/test-output.txt 2>/dev/null | head -1)\n          COUNT=${COUNT:-0}'
new = 'COUNT=$(grep -c "Test Case.*passed" /tmp/test-output.txt || echo 0)'
if old not in s:
    sys.exit("锚点未找到，夹具构造失败")
open(p, 'w', encoding='utf-8').write(s.replace(old, new, 1))
PY
assert_case "真代码 || echo 0 → 必须报警" "$DEFECT_ECHO0" 1

# ─────────────────────────────────────────────────────────
# 用例 4：tee 所在 run 块里没有 pipefail —— 必须报警
#
# 误报二的反面。这里移除「跑测试」块的 set -o pipefail，
# 但保留文件别处（集成测试那步）的 pipefail。
# 这样同时验证了「按块判定」：跨块的 pipefail 不算数。
# ─────────────────────────────────────────────────────────
DEFECT_TEE="$FIXTURES/defect-no-pipefail.yml"
cp "$REAL_CI" "$DEFECT_TEE"
python3 - "$DEFECT_TEE" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = """      - name: 跑测试
        shell: bash
        run: |
          set -o pipefail"""
new = """      - name: 跑测试
        shell: bash
        run: |"""
if old not in s:
    sys.exit("锚点未找到，夹具构造失败")
open(p, 'w', encoding='utf-8').write(s.replace(old, new, 1))
PY
assert_case "含 | tee 的块缺 pipefail → 必须报警" "$DEFECT_TEE" 1

# ─────────────────────────────────────────────────────────
# 用例 5：pipefail 写在注释里 —— 必须报警
#
# 边界情况：`# set -o pipefail` 是注释，不生效。
# 若检查器把注释当代码，就会漏报这个真缺陷。
# 这条和用例 2 一起，把「注释 vs 代码」两侧都钉住。
# ─────────────────────────────────────────────────────────
DEFECT_PF_COMMENTED="$FIXTURES/defect-pipefail-commented.yml"
cp "$REAL_CI" "$DEFECT_PF_COMMENTED"
python3 - "$DEFECT_PF_COMMENTED" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = """        run: |
          set -o pipefail          # 关键：否则 tee 会吞掉 swift test 的失败退出码
          cd mobile_app
          swift test --disable-sandbox 2>&1 | tee /tmp/test-output.txt"""
new = """        run: |
          # set -o pipefail          ← 被注释掉了，实际不生效
          cd mobile_app
          swift test --disable-sandbox 2>&1 | tee /tmp/test-output.txt"""
if old not in s:
    sys.exit("锚点未找到，夹具构造失败")
open(p, 'w', encoding='utf-8').write(s.replace(old, new, 1))
PY
assert_case "pipefail 被注释掉 → 必须报警" "$DEFECT_PF_COMMENTED" 1

# ─────────────────────────────────────────────────────────
# 清理：把夹具目录送进废纸篓（不用 rm）
# 送不进去也不算失败 —— 测试结论不依赖清理是否成功。
# ─────────────────────────────────────────────────────────
if command -v trash >/dev/null 2>&1; then
  trash "$FIXTURES" >/dev/null 2>&1 || true
else
  echo "（提示：未找到 trash，夹具目录留在 ${FIXTURES}）"
fi

echo ""
echo "=== 结果：$PASS 通过，$FAILN 失败 ==="
if [ "$FAILN" -eq 0 ]; then
  echo "✓ 检查器判定逻辑符合预期"
  exit 0
else
  echo "✗ 有 $FAILN 个用例失败 —— 检查器判定逻辑已偏离预期"
  exit 1
fi
